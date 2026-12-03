# pgvector Docker: results sheet

Test date: 2026-12-03 (UTC). Server: amd64 cloud VM (4 vCPU / 8 GB, 150 GB disk), Ubuntu 24.04, kernel 6.8.0-151.
Docker Engine 29.10.1, Docker Compose v5.8.1, on a throwaway cloud VM made for these tests and deleted the same day. None of the scripts needs root.
arm64: see section 9. Docker Hardened `dhi.io/pgvector`: not tested (needs a login).
The scripts now name every container and volume `pgvblog-*` (the run used short names such as `hn`); the `.out` files keep the names from the run.

## 1. Tag table (`01-tag-table.tsv`)

| Tag | Digest | pgvector | Postgres | Base | Size | Started |
|---|---|---|---|---|---|---|
| pgvector/pgvector:pg14 | sha256:191aad5c6a53… | 0.8.7 | 14.25 | bookworm | 604 MB | yes |
| pgvector/pgvector:pg15 | sha256:e0b617fffc06… | 0.8.7 | 15.20 | bookworm | 608 MB | yes |
| pgvector/pgvector:pg16 | sha256:484e838076e0… | 0.8.7 | 16.16 | bookworm | 616 MB | yes |
| pgvector/pgvector:pg17 | sha256:b513c48566e4… | 0.8.7 | 17.12 | bookworm | 622 MB | yes |
| pgvector/pgvector:pg18 | sha256:38681dc6eaf5… | 0.8.7 | 18.7 | bookworm | 626 MB | yes |
| pgvector/pgvector:pg19 | sha256:89879f41d564… | 0.8.7 | 19.0 | bookworm | 631 MB | yes |

- Every tag on Docker Hub has amd64 and arm64 images (Hub API, 2026-12-03).
- The floating `pgNN` tag is the bookworm build. `-trixie` and `-bookworm` variants exist for each pinned version.
- `pg19` tags exist from 0.8.7 (2026-11-20). Pinned history on Hub: 0.8.3 (trixie only, 2026-06-18), 0.8.4 (2026-06-30), 0.8.5 (2026-07-08), 0.8.6 (2026-08-13), 0.8.7 (2026-11-12).
- `pgvector/pgvector:pg17` and `0.8.7-pg17` had the same digest on the test date.

## 2. CREATE EXTENSION and init.sql (`02-init-sql.out`)

- No `CREATE EXTENSION`: `ERROR: type "vector" does not exist`.
- init.sql added after the first start: log says `PostgreSQL Database directory appears to contain a database; Skipping initialization`; extension NOT INSTALLED.
- Same init.sql on an empty volume: `running /docker-entrypoint-initdb.d/init.sql`, extension 0.8.7.
- A second database created later does not have the extension (it is per database).

## 3. Postgres 18/19 data path (`03-pg18-volume.out`, `03b-pg18-volume.out`)

- Image VOLUME: pg17 `/var/lib/postgresql/data`; pg18 `/var/lib/postgresql`. PGDATA on pg18 = `/var/lib/postgresql/18/docker`, pg19 = `/var/lib/postgresql/19/docker`.
- pg18 and pg19 with `-v vol:/var/lib/postgresql/data`: container exits 1 at start with the "in 18+, these Docker images are configured to store database data in a format which is compatible with pg_ctlcluster" error (full text in the .out file). No silent data loss.
- pg18 with no mount: Docker creates an anonymous volume at `/var/lib/postgresql`. After `docker rm` + `docker run`, `relation "items" does not exist`. The old anonymous volume stays on disk as a dangling volume.
- `-v vol:/var/lib/postgresql` on pg18 and pg19: data survived a recreate (1 row).
- A pg17 volume started with the pg18 image, at either path: container exits 1 with the same error. A major upgrade needs pg_upgrade or dump/restore.

## 4. HNSW build in Docker (`04-hnsw-builds.sh`, `t4-builds.log`)

Data: 500,000 random 1,536-dim vectors (`random()::real`), table 3,975 MB, load 25 s (4 parallel INSERT sessions).
Index: `USING hnsw (embedding vector_cosine_ops)`, defaults m=16, ef_construction=64. Image `pgvector/pgvector:0.8.7-pg17`, shared_buffers 1 GB.

| /dev/shm | maintenance_work_mem | parallel workers | Result |
|---|---|---|---|
| 64 MB (Docker default) | 1 GB | 3 | `ERROR: could not resize shared memory segment "/PostgreSQL.2177800636" to 1070648800 bytes: No space left on device` (fails at once) |
| 64 MB (Docker default) | 64 MB (default) | 2 (default) | no shm error; NOTICE graph no longer fits after 9,217 tuples (stopped by a 90 s timeout) |
| 4 GB | 4 GB | 3 | 5 min 47 s, graph fit, index 3,906 MB |
| 4 GB | 1 GB | 3 | 18 min 12 s, NOTICE no longer fits after 156,684 tuples |
| 4 GB | 64 MB | 2 | 29 min 34 s, NOTICE no longer fits after 9,218 tuples |

NOTICE text: `hnsw graph no longer fits into maintenance_work_mem after N tuples` / `DETAIL: Building will take significantly more time.` / `HINT: Increase maintenance_work_mem to speed up builds.`

mem_limit (`07-mem-limit.out`): `--memory=2g --shm-size=4g`, maintenance_work_mem 3 GB, 3 workers. The kernel memory-cgroup OOM killer killed a postgres process (`Memory cgroup out of memory: Killed process ... (postgres) ... shmem-rss:531712kB`). The container was NOT killed (`status=running oomkilled=true restarts=0`). Postgres dropped every connection (`terminating connection because of crash of another server process`), went into crash recovery, a second process (checkpointer) was killed during recovery, then it was ready again after about 10 s. The index was not built.

## 5. Updating pgvector (`05-extension-update.out`)

- On `0.8.3-pg17-trixie`: extversion 0.8.3.
- Recreated on `0.8.7-pg17-trixie`, same volume: extversion still 0.8.3; `pg_available_extensions` default_version 0.8.7, installed_version 0.8.3.
- `ALTER EXTENSION vector UPDATE;` then extversion 0.8.7; existing HNSW index and queries work. No reindex done. The pgvector CHANGELOG asks for no REINDEX in any release from 0.8.4 to 0.8.7.

## 6. pg_dump / restore (`06-dump-restore.out`)

- `docker exec pgvblog-hn pg_dump -U postgres -Fc -d postgres > items.dump`: 548 s (9 min 8 s), 3.3 GB (random floats do not compress).
- `pg_restore` into a fresh container (shm 4 GB, maintenance_work_mem 4 GB, 3 workers via PGOPTIONS): 359 s (5 min 59 s), including the HNSW rebuild. Result: 500,000 rows, pgvector 0.8.7, 1 HNSW index.

## 7. Other images (`08-dockerfile-compose.out`)

| Image | Maintained by | pgvector | Size | Notes |
|---|---|---|---|---|
| pgvector/pgvector:0.8.7-pg18-trixie | pgvector project | 0.8.7 | 645 MB | Hub last update 2026-11-20, 397M pulls |
| postgres:18-trixie + `postgresql-18-pgvector` (Dockerfile) | you (PGDG package) | 0.8.7-2.pgdg13+1 | 641 MB | build 11 s; base image 638 MB |
| ankane/pgvector | old name | 0.5.1 | not pulled | last push 2023-10-11 (`v0.5.1`, `latest`), 24.5M pulls; not updated since |
| dhi.io/pgvector | Docker Hardened Images | not tested | not tested | needs a login |

## 8. compose.yaml check (`compose/compose.yaml`)

`docker compose up -d --wait` healthy; extension 0.8.7 from init.sql; maintenance_work_mem 2GB, shared_buffers 1GB, /dev/shm 4.0G; port bound to 127.0.0.1:5432 only (`ss -tlnp`); data survived `--force-recreate` (1 row). Password from a Compose secret file. `mem_limit: 6g` was added to the file after this run (from the review); it was not part of the tested start.

## 9. arm64 (`results/01-tag-table-arm64.tsv`, `results/09-arm64-hnsw.out`)

Cloud VM, arm64, 4 vCPU / 8 GB, Ubuntu 24.04, Docker 29.10.1, 2026-12-03 (created and deleted the same day).
- All tags pg14-pg19 started, pgvector 0.8.7, same index digests as amd64 (multi-arch). Sizes 626/630/638/644/648/653 MB (22 MB larger than amd64).
- pg18: 20,000 x 1,536 random vectors, HNSW build with maintenance_work_mem 512 MB in 45.3 s; EXPLAIN shows `Index Scan using items_embedding_idx`.
- Note: Docker 29 refuses one-character container names (`name must be at least 2 characters`).
