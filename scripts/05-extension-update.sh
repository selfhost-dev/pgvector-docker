#!/usr/bin/env bash
# Test 5: start on pgvector 0.8.3 (pg17), create the extension, move to the 0.8.7 image, check extversion.
set -u
. "$(dirname "$0")/common.sh"
wait_ready(){ for i in $(seq 1 40); do docker exec $P-up pg_isready -U postgres -q 2>/dev/null && sleep 2 && return 0; sleep 1; done; }
docker rm -f -v $P-up >/dev/null 2>&1; docker volume rm -f $P-updata >/dev/null 2>&1
OLD=pgvector/pgvector:0.8.3-pg17-trixie; NEW=pgvector/pgvector:0.8.7-pg17-trixie
docker pull -q $OLD >/dev/null; docker pull -q $NEW >/dev/null
docker run -d --name $P-up -e POSTGRES_PASSWORD="$PGPW" -v $P-updata:/var/lib/postgresql/data $OLD >/dev/null; wait_ready
docker exec $P-up psql -U postgres -qc "CREATE EXTENSION vector; CREATE TABLE items (id int, embedding vector(3)); INSERT INTO items VALUES (1,'[1,2,3]'); CREATE INDEX ON items USING hnsw (embedding vector_l2_ops);"
echo "== on $OLD =="
docker exec $P-up psql -U postgres -c "SELECT extversion FROM pg_extension WHERE extname='vector'" -c "SELECT default_version, installed_version FROM pg_available_extensions WHERE name='vector'"
docker rm -f -v $P-up >/dev/null
docker run -d --name $P-up -e POSTGRES_PASSWORD="$PGPW" -v $P-updata:/var/lib/postgresql/data $NEW >/dev/null; wait_ready
echo "== after recreate on $NEW, before ALTER =="
docker exec $P-up psql -U postgres -c "SELECT extversion FROM pg_extension WHERE extname='vector'" -c "SELECT default_version, installed_version FROM pg_available_extensions WHERE name='vector'"
echo '$ ALTER EXTENSION vector UPDATE;'
docker exec $P-up psql -U postgres -c "ALTER EXTENSION vector UPDATE" -c "SELECT extversion FROM pg_extension WHERE extname='vector'" -c "SELECT embedding <-> '[1,2,4]' FROM items"
docker rm -f -v $P-up >/dev/null; docker volume rm $P-updata >/dev/null
