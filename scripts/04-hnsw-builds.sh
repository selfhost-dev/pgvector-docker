#!/usr/bin/env bash
# Test 4: HNSW build times on 500K x 1536 random vectors, container with --shm-size=4g.
# Runs: mwm 4GB/3 workers, mwm 1GB/3 workers, mwm 64MB/2 workers (default). Each capped at 3h.
set -u
. "$(dirname "$0")/common.sh"
LOG="$WORK/t4-builds.log"; : > "$LOG"
docker rm -f -v $P-hn >/dev/null 2>&1
docker run -d --name $P-hn --shm-size=4g -e POSTGRES_PASSWORD="$PGPW" -v $P-hndata:/var/lib/postgresql/data \
  pgvector/pgvector:0.8.7-pg17 -c shared_buffers=1GB -c max_wal_size=8GB >/dev/null
for i in $(seq 1 60); do docker exec $P-hn pg_isready -U postgres -q 2>/dev/null && break; sleep 1; done; sleep 3
docker exec $P-hn df -h /dev/shm | tail -1 >> "$LOG"
# Load 500,000 random 1,536-dim vectors (4 sessions of 125,000 rows) unless the volume already has them.
if [ "$(docker exec $P-hn psql -U postgres -Atc "SELECT to_regclass('items') IS NOT NULL")" != t ]; then
  docker exec $P-hn psql -U postgres -qc "CREATE EXTENSION IF NOT EXISTS vector" -c "CREATE TABLE items (id bigserial PRIMARY KEY, embedding vector(1536))"
  for n in 1 2 3 4; do
    docker exec $P-hn psql -U postgres -qc "INSERT INTO items (embedding) SELECT ARRAY(SELECT random()::real FROM generate_series(1, 1536) WHERE g > 0)::vector FROM generate_series(1, 125000) g" &
  done
  wait
fi
docker exec $P-hn psql -U postgres -Atc "SELECT 'rows=' || count(*) FROM items" >> "$LOG"
run(){ # $1 mwm, $2 workers
  echo "=== maintenance_work_mem=$1 max_parallel_maintenance_workers=$2 start=$(date -u +%FT%TZ)" >> "$LOG"
  docker exec $P-hn psql -U postgres -c 'DROP INDEX IF EXISTS items_hnsw' -c '\timing on' \
    -c "SET statement_timeout='3h'" -c "SET maintenance_work_mem='$1'" -c "SET max_parallel_maintenance_workers=$2" \
    -c 'CREATE INDEX items_hnsw ON items USING hnsw (embedding vector_cosine_ops)' \
    -c "SELECT pg_size_pretty(pg_relation_size('items_hnsw')) AS index_size" >> "$LOG" 2>&1
  docker stats --no-stream --format 'mem_after={{.MemUsage}}' $P-hn >> "$LOG"
}
run 4GB 3
run 1GB 3
run 64MB 2
echo "ALL DONE $(date -u +%FT%TZ)" >> "$LOG"
