#!/usr/bin/env bash
# Test 7: container --memory=2g, maintenance_work_mem=3GB, parallel HNSW build on 500K x 1536.
# Needs the pgvblog-hndata volume (500K rows) from 04. Removes pgvblog-hn and starts it again with --memory=2g.
set -u
. "$(dirname "$0")/common.sh"
docker volume inspect $P-hndata >/dev/null 2>&1 || { echo "Run scripts/04-hnsw-builds.sh first: it loads the $P-hndata table."; exit 1; }
docker rm -f -v $P-hn >/dev/null 2>&1
docker run -d --name $P-hn --memory=2g --shm-size=4g -e POSTGRES_PASSWORD="$PGPW" -v $P-hndata:/var/lib/postgresql/data \
  pgvector/pgvector:0.8.7-pg17 -c shared_buffers=512MB -c max_wal_size=8GB >/dev/null
for i in $(seq 1 60); do docker exec $P-hn pg_isready -U postgres -q 2>/dev/null && break; sleep 1; done; sleep 3
echo '$ docker run --memory=2g --shm-size=4g ... ; SET maintenance_work_mem=3GB; CREATE INDEX ... USING hnsw'
docker exec $P-hn psql -U postgres -c 'DROP INDEX IF EXISTS items_hnsw' -c '\timing on' -c "SET statement_timeout='20min'" \
  -c "SET maintenance_work_mem='3GB'" -c 'SET max_parallel_maintenance_workers=3' \
  -c 'CREATE INDEX items_hnsw ON items USING hnsw (embedding vector_cosine_ops)' 2>&1
echo "== container state =="; docker inspect --format 'status={{.State.Status}} oomkilled={{.State.OOMKilled}} restarts={{.RestartCount}}' $P-hn
echo "== postgres log (OOM lines) =="; docker logs $P-hn 2>&1 | grep -i -E 'killed|terminated|signal 9|out of memory|recovery|all server processes' | head -10
echo "== kernel =="; { dmesg 2>/dev/null || echo '(dmesg needs root on this host; skipped)'; } | grep -i -E 'oom|killed process|skipped' | tail -4
