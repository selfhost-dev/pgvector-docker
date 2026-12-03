#!/usr/bin/env bash
# Test 3b: full error text for the old mount on pg18, no mount at all, and a pg17 volume on pg18.
set -u
. "$(dirname "$0")/common.sh"
wait_ready(){ for i in $(seq 1 40); do docker exec $1 pg_isready -U postgres -q 2>/dev/null && sleep 2 && return 0; sleep 1; done; return 1; }
T=pgvector/pgvector:0.8.7-pg18
echo '$ docker image inspect --format "{{json .Config.Volumes}}" (pg17, pg18)'
docker image inspect --format '{{json .Config.Volumes}}' pgvector/pgvector:0.8.7-pg17 $T
echo '== FULL error, old mount on pg18 =='
docker run --rm -e POSTGRES_PASSWORD="$PGPW" -v $P-x18:/var/lib/postgresql/data $T 2>&1; echo "exit=$?"
docker volume rm -f $P-x18 >/dev/null

echo '== NO mount at all on pg18: write, docker rm, docker run again =='
docker run -d --name $P-nom -e POSTGRES_PASSWORD="$PGPW" $T >/dev/null; wait_ready $P-nom || { echo "$P-nom did not start"; exit 1; }
docker exec $P-nom psql -U postgres -c "CREATE EXTENSION vector; CREATE TABLE items (id int, embedding vector(3)); INSERT INTO items VALUES (1,'[1,2,3]');" >/dev/null
echo '$ docker inspect mounts:'; docker inspect --format '{{range .Mounts}}{{.Type}} {{.Name}} -> {{.Destination}}{{"\n"}}{{end}}' $P-nom
anon=$(docker inspect --format '{{range .Mounts}}{{if eq .Type "volume"}}{{.Name}}{{"\n"}}{{end}}{{end}}' $P-nom | head -1)
[ -n "$anon" ] || { echo 'no anonymous volume found; the test did not run'; docker rm -f -v $P-nom >/dev/null; exit 1; }
docker rm -f $P-nom >/dev/null
docker run -d --name $P-nom -e POSTGRES_PASSWORD="$PGPW" $T >/dev/null; wait_ready $P-nom
echo '$ after recreate: SELECT count(*) FROM items'; docker exec $P-nom psql -U postgres -Atc "SELECT count(*) FROM items" 2>&1
echo '$ the first container'"'"'s anonymous volume is still on disk:'; docker volume ls -q --filter name="^$anon\$"
docker rm -f -v $P-nom >/dev/null; docker volume rm -f "$anon" >/dev/null

echo '== pg17 volume, then change tag to pg18 keeping the same /var/lib/postgresql/data mount =='
docker run -d --name $P-upg -e POSTGRES_PASSWORD="$PGPW" -v $P-up17:/var/lib/postgresql/data pgvector/pgvector:0.8.7-pg17 >/dev/null; wait_ready $P-upg
docker exec $P-upg psql -U postgres -c "CREATE EXTENSION vector; CREATE TABLE items (id int, embedding vector(3)); INSERT INTO items VALUES (1,'[1,2,3]');" >/dev/null
docker rm -f -v $P-upg >/dev/null
docker run -d --name $P-upg -e POSTGRES_PASSWORD="$PGPW" -v $P-up17:/var/lib/postgresql/data $T >/dev/null; sleep 8
docker ps -a --filter name=$P-upg --format '{{.Status}}'; docker logs $P-upg 2>&1 | head -12
docker rm -f -v $P-upg >/dev/null
echo '== same pg17 volume mounted at the NEW path on pg18 =='
docker run -d --name $P-upg -e POSTGRES_PASSWORD="$PGPW" -v $P-up17:/var/lib/postgresql $T >/dev/null; sleep 8
docker ps -a --filter name=$P-upg --format '{{.Status}}'; docker logs $P-upg 2>&1 | tail -6
docker exec $P-upg psql -U postgres -Atc "SELECT count(*) FROM items" 2>&1 | tail -2
docker rm -f -v $P-upg >/dev/null; docker volume rm -f $P-up17 >/dev/null
