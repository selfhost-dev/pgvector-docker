# shellcheck shell=bash
# Sourced by every test script. Throwaway local tests only.
#
# - Every container and volume a script makes is named pgvblog-*. A script
#   force-removes only pgvblog-* names, never anything else on your machine.
#   Remove everything the tests left: scripts/99-cleanup.sh
# - PGPW is a trivial password for these throwaway containers. They publish no
#   port. Do not copy these docker run lines into a real setup, and never add
#   -p to them with this password.
# - No script needs root or sudo. Files go to $WORK (default ./work, gitignored).
P=pgvblog
PGPW=${PGPW:-test}
WORK=${WORK:-$PWD/work}
mkdir -p "$WORK"
