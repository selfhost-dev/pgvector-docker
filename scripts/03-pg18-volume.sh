#!/usr/bin/env bash
# Test 3: old /var/lib/postgresql/data mount on pg18/pg19 images vs the new /var/lib/postgresql mount.
set -u
. "$(dirname "$0")/common.sh"
wait_ready(){ for i in $(seq 1 40); do docker exec $1 pg_isready -U postgres -q 2>/dev/null && sleep 2 && return 0; sleep 1; done; return 1; }
for v in 18 19; do
  T=pgvector/pgvector:0.8.7-pg$v
  echo "######## pg$v ########"
  echo '$ docker image inspect --format {{.Config.Volumes}} / PGDATA'
  docker image inspect --format '{{json .Config.Volumes}}' $T
  docker run --rm --entrypoint sh $T -c 'echo PGDATA=$PGDATA'
  docker rm -f -v $P-old$v >/dev/null 2>&1; docker volume rm -f $P-old$v >/dev/null 2>&1
  echo "== OLD mount: -v $P-old$v:/var/lib/postgresql/data =="
  docker run -d --name $P-old$v -e POSTGRES_PASSWORD="$PGPW" -v $P-old$v:/var/lib/postgresql/data $T >/dev/null
  sleep 8
  echo "$ docker ps -a status:"; docker ps -a --filter name=$P-old$v --format '{{.Status}}'
  echo '$ docker logs (last 8 lines):'; docker logs $P-old$v 2>&1 | tail -8
  if wait_ready $P-old$v; then
    docker exec $P-old$v psql -U postgres -c "CREATE EXTENSION vector; CREATE TABLE items (id int, embedding vector(3)); INSERT INTO items VALUES (1,'[1,2,3]');" >/dev/null
    echo '$ docker inspect mounts:'; docker inspect --format '{{range .Mounts}}{{.Type}} {{.Name}} -> {{.Destination}}{{"\n"}}{{end}}' $P-old$v
    docker rm -f -v $P-old$v >/dev/null
    docker run -d --name $P-old$v -e POSTGRES_PASSWORD="$PGPW" -v $P-old$v:/var/lib/postgresql/data $T >/dev/null; wait_ready $P-old$v
    echo '$ after recreate: SELECT count(*) FROM items'; docker exec $P-old$v psql -U postgres -Atc "SELECT count(*) FROM items" 2>&1
  fi
  docker rm -f -v $P-old$v >/dev/null 2>&1; docker volume rm -f $P-old$v >/dev/null 2>&1

  echo "== NEW mount: -v $P-new$v:/var/lib/postgresql =="
  docker rm -f -v $P-new$v >/dev/null 2>&1; docker volume rm -f $P-new$v >/dev/null 2>&1
  docker run -d --name $P-new$v -e POSTGRES_PASSWORD="$PGPW" -v $P-new$v:/var/lib/postgresql $T >/dev/null; wait_ready $P-new$v
  docker exec $P-new$v psql -U postgres -c "CREATE EXTENSION vector; CREATE TABLE items (id int, embedding vector(3)); INSERT INTO items VALUES (1,'[1,2,3]');" >/dev/null
  docker exec $P-new$v sh -c 'echo PGDATA=$PGDATA; ls /var/lib/postgresql'
  docker rm -f -v $P-new$v >/dev/null
  docker run -d --name $P-new$v -e POSTGRES_PASSWORD="$PGPW" -v $P-new$v:/var/lib/postgresql $T >/dev/null; wait_ready $P-new$v
  echo '$ after recreate: SELECT count(*) FROM items'; docker exec $P-new$v psql -U postgres -Atc "SELECT count(*) FROM items"
  docker rm -f -v $P-new$v >/dev/null; docker volume rm $P-new$v >/dev/null
done
echo "$ dangling anonymous volumes on this host (read-only count, nothing removed):"; docker volume ls -qf dangling=true | wc -l
