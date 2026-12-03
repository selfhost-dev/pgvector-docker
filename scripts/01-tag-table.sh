#!/usr/bin/env bash
# Test 1: pull each pgvector/pgvector:pgNN tag, start it, record facts.
set -u
. "$(dirname "$0")/common.sh"
printf 'tag\tdigest\tpgvector\tpostgres\tos\tsize_mb\tstarted\n'
for v in 14 15 16 17 18 19; do
  tag="pgvector/pgvector:pg$v"
  docker pull -q "$tag" >/dev/null
  digest=$(docker image inspect --format '{{index .RepoDigests 0}}' "$tag" | cut -d@ -f2)
  size=$(( $(docker image inspect --format '{{.Size}}' "$tag") / 1024 / 1024 ))
  os=$(docker run --rm --entrypoint sh "$tag" -c '. /etc/os-release; echo $VERSION_CODENAME')
  docker rm -f -v $P-t$v >/dev/null 2>&1
  docker run -d --name $P-t$v -e POSTGRES_PASSWORD="$PGPW" "$tag" >/dev/null
  ok=no
  for i in $(seq 1 30); do docker exec $P-t$v pg_isready -U postgres -q 2>/dev/null && { ok=yes; break; }; sleep 1; done
  sleep 2
  pgv=$(docker exec $P-t$v psql -U postgres -Atc "CREATE EXTENSION vector; SELECT extversion FROM pg_extension WHERE extname='vector'" 2>&1 | tail -1)
  pg=$(docker exec $P-t$v psql -U postgres -Atc "SHOW server_version" 2>&1)
  docker rm -f -v $P-t$v >/dev/null
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$tag" "$digest" "$pgv" "$pg" "$os" "$size" "$ok"
done
