#!/usr/bin/env bash
# Test 2: (a) vector type without CREATE EXTENSION; (b) init.sql runs only on an empty volume.
set -u
. "$(dirname "$0")/common.sh"
T=pgvector/pgvector:0.8.7-pg17
cd "$WORK" || exit 1
docker rm -f -v $P-t2 >/dev/null 2>&1; docker volume rm -f $P-t2data >/dev/null 2>&1
wait_ready(){ for i in $(seq 1 40); do docker exec $P-t2 pg_isready -U postgres -q 2>/dev/null && sleep 2 && return; sleep 1; done; }

echo '== (a) no CREATE EXTENSION =='
docker run -d --name $P-t2 -e POSTGRES_PASSWORD="$PGPW" -v $P-t2data:/var/lib/postgresql/data $T >/dev/null; wait_ready
echo '$ psql -c "CREATE TABLE items (id bigserial, embedding vector(3))"'
docker exec $P-t2 psql -U postgres -c "CREATE TABLE items (id bigserial, embedding vector(3))" 2>&1
docker rm -f -v $P-t2 >/dev/null

echo '== (b) add init.sql AFTER first start, restart on same volume =='
echo 'CREATE EXTENSION IF NOT EXISTS vector;' > init.sql
docker run -d --name $P-t2 -e POSTGRES_PASSWORD="$PGPW" -v $P-t2data:/var/lib/postgresql/data -v "$WORK/init.sql":/docker-entrypoint-initdb.d/init.sql:ro $T >/dev/null; wait_ready
echo "\$ docker logs $P-t2 | grep -i -E 'initdb|Skipping|init.sql'"
docker logs $P-t2 2>&1 | grep -i -E 'initdb|skipping|init.sql' || echo '(no init lines)'
echo '$ SELECT extversion FROM pg_extension WHERE extname = vector'
docker exec $P-t2 psql -U postgres -Atc "SELECT coalesce((SELECT extversion FROM pg_extension WHERE extname='vector'),'NOT INSTALLED')"
docker rm -f -v $P-t2 >/dev/null; docker volume rm $P-t2data >/dev/null

echo '== (c) same init.sql on an EMPTY volume =='
docker run -d --name $P-t2 -e POSTGRES_PASSWORD="$PGPW" -v $P-t2data:/var/lib/postgresql/data -v "$WORK/init.sql":/docker-entrypoint-initdb.d/init.sql:ro $T >/dev/null; wait_ready
docker logs $P-t2 2>&1 | grep -i 'init.sql'
docker exec $P-t2 psql -U postgres -Atc "SELECT coalesce((SELECT extversion FROM pg_extension WHERE extname='vector'),'NOT INSTALLED')"
echo '$ psql -d template1 / new db check: extension is per database'
docker exec $P-t2 psql -U postgres -c "CREATE DATABASE app2" >/dev/null
docker exec $P-t2 psql -U postgres -d app2 -Atc "SELECT coalesce((SELECT extversion FROM pg_extension WHERE extname='vector'),'NOT INSTALLED in app2')"
docker rm -f -v $P-t2 >/dev/null; docker volume rm $P-t2data >/dev/null
