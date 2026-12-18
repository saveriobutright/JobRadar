#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
pid=""
cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
  docker stop "$db" >/dev/null || true
}
db=$(docker run --rm -d -p 127.0.0.1::5432 -e POSTGRES_DB=jobradar_bench -e POSTGRES_PASSWORD=benchmark postgres:15.12)
trap cleanup EXIT
export SPRING_DATASOURCE_URL="jdbc:postgresql://127.0.0.1:$(docker port "$db" 5432/tcp | cut -d: -f2)/jobradar_bench"
export SPRING_DATASOURCE_USERNAME=postgres SPRING_DATASOURCE_PASSWORD=benchmark
export SERVER_PORT=18480 SERVER_ADDRESS=127.0.0.1
git archive f6f768801ebfe96331db43c09e8b71309435eda3 | tar -x -C "$work"
echo "Measurements and server logs: $work"
for variant in before after; do
  root="$PWD"
  if [[ "$variant" == before ]]; then root="$work"; fi
  (cd "$root/." && mvn -B -q -DskipTests clean package)
  jars=("$root/./target/"*.jar)
  java -jar "${jars[0]}" >"$work/$variant.log" 2>&1 &
  pid=$!
  for _ in {1..120}; do
    kill -0 "$pid" || { tail -60 "$work/$variant.log"; exit 1; }
    if curl -fs "http://127.0.0.1:18480/api/jobs" >/dev/null; then break; fi
    sleep 1
  done
  kill -0 "$pid"
  curl -fsS "http://127.0.0.1:18480/api/jobs" >/dev/null
  if [[ "$variant" == before ]]; then
    docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U postgres -d jobradar_bench < benchmarks/seed.sql
  fi
  docker exec "$db" psql -U postgres -d jobradar_bench -c "ANALYZE job_postings"
  echo "$variant"
  python3 benchmarks/measure.py "$work/$variant.csv"
  kill "$pid"
  wait "$pid" || true
  pid=""
done

# Verify the candidate after timing so test fixtures cannot affect the comparison.
(cd . && mvn -B test)
