#!/usr/bin/env bash
set -euo pipefail
source .github/ci/pull.sh

start() {
  local name=$1 port=$2 health=$3 id state
  shift 3
  id=$(docker run --pull=never -d --name "$name" -p "127.0.0.1:$port" \
    --health-cmd "$health" --health-interval 2s --health-timeout 5s --health-retries 30 \
    "$@" "$image")
  for _ in {1..90}; do
    state=$(docker inspect --format '{{.State.Status}}:{{.State.Health.Status}}' "$id")
    case "$state" in
      running:healthy) return 0 ;;
      running:starting) sleep 1 ;;
      *) break ;;
    esac
  done
  echo "::error::$name did not become healthy ($state)" >&2
  return 1
}

case "$1" in
  15|16|17) pg=$1 ;;
  cross) pg=16 ;;
  *) exit 2 ;;
esac

pull_official "postgres:$pg"
start pg 15432:5432 'pg_isready -h127.0.0.1 -U postgres' -e POSTGRES_PASSWORD=trueup-ci-only
echo 'TRUEUP_TEST_PG=postgres://postgres:trueup-ci-only@127.0.0.1:15432' >> "$GITHUB_ENV"

if [[ $1 == cross ]]; then
  pull_official mysql:8.4
  start mysql 13306:3306 'mysqladmin ping -h127.0.0.1 --silent' \
    -e MYSQL_ROOT_PASSWORD=trueup-ci-only -e MYSQL_ROOT_HOST=%
  pull_official mariadb:11.4
  start mariadb 13307:3306 'mariadb-admin ping -h127.0.0.1 --silent' \
    -e MARIADB_ROOT_PASSWORD=trueup-ci-only -e MARIADB_ROOT_HOST=%
  {
    echo 'TRUEUP_TEST_MYSQL=mysql://root:trueup-ci-only@127.0.0.1:13306'
    echo 'TRUEUP_TEST_MARIADB=mariadb://root:trueup-ci-only@127.0.0.1:13307'
  } >> "$GITHUB_ENV"
fi
