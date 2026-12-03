# Official postgres image + pgvector from the PGDG apt repo already configured in the image.
#
# Not byte-reproducible: the base tag and the apt package both float, so a later build
# can get a newer Postgres minor or pgvector than the 0.8.7-2.pgdg13+1 in RESULTS.md.
# To pin, use the base image digest (docker buildx imagetools inspect postgres:18-trixie)
# and the package version (apt-cache policy postgresql-18-pgvector). PGDG moves older
# package versions to apt-archive.postgresql.org, so a pinned version stops installing
# from the main repo once a newer one ships.
FROM postgres:18-trixie
RUN apt-get update \
 && apt-get install -y --no-install-recommends postgresql-18-pgvector \
 && rm -rf /var/lib/apt/lists/*
