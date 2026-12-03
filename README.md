# pgvector in Docker: tested files

Files and results behind the blog post on running pgvector in Docker (Postgres 15 to 19).

- `compose/`: a Compose setup for pgvector on Postgres 18. Start it with `cd compose`, then `openssl rand -base64 32 > pg_password.txt && chmod 600 pg_password.txt`, then `docker compose up -d --wait`. The password file is in `.gitignore`.
- `dockerfile/`: the official postgres image plus the PGDG pgvector package.
- `scripts/`: the tests. Run them from the repo root, for example `scripts/04-hnsw-builds.sh`. Run 04 before 06 and 07: it loads the 500,000-row table they use. Each one names its containers and volumes `pgvblog-*`, removes only those, and removes its containers with their anonymous volumes. `scripts/99-cleanup.sh` removes any `pgvblog-*` container or volume a stopped run left.
- `results/` and `RESULTS.md`: the output of the run on 2026-12-03.

The scripts are throwaway local tests: they use a trivial password and publish no port. Do not copy their `docker run` lines into a real setup. Tests 04, 06 and 07 work on 500,000 vectors and need about 8 GB of RAM and 20 GB of disk; 06 writes a 3.3 GB dump to `./work` and deletes it at the end. None of them needs root.
