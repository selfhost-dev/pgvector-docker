#!/usr/bin/env bash
# Remove every pgvblog-* container and volume the test scripts made. Nothing else.
set -u
c=$(docker ps -aq --filter name=^pgvblog-); [ -n "$c" ] && docker rm -f -v $c
v=$(docker volume ls -q --filter name=^pgvblog-); [ -n "$v" ] && docker volume rm $v
echo "pgvblog-* containers and volumes removed. Delete ./work yourself if you no longer need it (06 leaves no dump there)."
