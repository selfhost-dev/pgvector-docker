#!/usr/bin/env bash
# Test 6: pg_dump -Fc of the 500K-row items table (with HNSW index) and restore into a fresh container.
# Needs the pgvblog-hn container from 04. Writes a dump of about 3.3 GB to $WORK and deletes it at the end.
set -u
. "$(dirname "$0")/common.sh"
cd "$WORK" || exit 1
docker volume inspect $P-hndata >/dev/null 2>&1 || { echo "Run scripts/04-hnsw-builds.sh first: it loads the $P-hndata table."; exit 1; }
docker container inspect $P-hn >/dev/null 2>&1 || { echo "Container $P-hn is missing: run scripts/04-hnsw-builds.sh first."; exit 1; }
echo "This writes a dump of about 3.3 GB to $WORK/items.dump (deleted at the end)."
echo "\$ time docker exec $P-hn pg_dump -U postgres -Fc -d postgres > items.dump"
s=$(date +%s.%N); docker exec $P-hn pg_dump -U postgres -Fc -d postgres > items.dump; e=$(date +%s.%N)
echo "dump_seconds=$(echo "$e - $s" | bc)"; ls -lh items.dump | awk '{print "dump_size="$5}'
docker rm -f -v $P-rs >/dev/null 2>&1; docker volume rm -f $P-rsdata >/dev/null 2>&1
docker run -d --name $P-rs --shm-size=4g -e POSTGRES_PASSWORD="$PGPW" -v $P-rsdata:/var/lib/postgresql/data pgvector/pgvector:0.8.7-pg17 -c shared_buffers=1GB -c max_wal_size=8GB >/dev/null
for i in $(seq 1 40); do docker exec $P-rs pg_isready -U postgres -q 2>/dev/null && break; sleep 1; done; sleep 2
echo "\$ time docker exec -i $P-rs pg_restore -U postgres -d postgres < items.dump"
s=$(date +%s.%N); docker exec -i $P-rs sh -c "PGOPTIONS='-c maintenance_work_mem=4GB -c max_parallel_maintenance_workers=3' pg_restore -U postgres -d postgres" < items.dump 2>&1 | tail -3; e=$(date +%s.%N)
echo "restore_seconds=$(echo "$e - $s" | bc)"
docker exec $P-rs psql -U postgres -Atc "SELECT count(*), (SELECT extversion FROM pg_extension WHERE extname='vector'), (SELECT count(*) FROM pg_indexes WHERE indexdef LIKE '%hnsw%') FROM items"
docker rm -f -v $P-rs >/dev/null; docker volume rm $P-rsdata >/dev/null
rm -f items.dump
