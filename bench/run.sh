#!/usr/bin/env bash
# Builds each server with --release and measures requests per second with wrk.
#
# cd bench && shards install && ./run.sh
# Options via environment: THREADS (4), CONNECTIONS (64), DURATION (10s), SERVERS ("stdlib radbas kemal grip").
set -euo pipefail
cd "$(dirname "$0")"

THREADS=${THREADS:-4}
CONNECTIONS=${CONNECTIONS:-64}
DURATION=${DURATION:-10s}
SERVERS=${SERVERS:-stdlib radbas kemal grip}
ENDPOINTS=(/plaintext /json /users/42 /chain)
PORT=3099

mkdir -p bin
for server in $SERVERS; do
  crystal build --release --no-debug -o "bin/$server" "$server.cr"
done

printf '| server | %s |\n' "$(IFS='|'; echo "${ENDPOINTS[*]}" | sed 's/|/ | /g')"
printf '|---|%s\n' "$(printf -- '---:|%.0s' "${ENDPOINTS[@]}")"
for server in $SERVERS; do
  "bin/$server" "$PORT" >/dev/null 2>&1 &
  pid=$!
  trap 'kill $pid 2>/dev/null' EXIT
  until curl -sf -o /dev/null "http://127.0.0.1:$PORT/plaintext"; do sleep 0.1; done

  row="| $server |"
  for endpoint in "${ENDPOINTS[@]}"; do
    url="http://127.0.0.1:$PORT$endpoint"
    wrk -t"$THREADS" -c"$CONNECTIONS" -d2s "$url" >/dev/null # warm-up
    rps=$(wrk -t"$THREADS" -c"$CONNECTIONS" -d"$DURATION" "$url" | awk '/Requests\/sec/ { printf "%.0f", $2 }')
    row="$row $rps |"
  done
  echo "$row"

  kill "$pid"
  wait "$pid" 2>/dev/null || true
done
