#!/usr/bin/env bash
# Online (no VPS) check: a WebSocket dedicated server that takes its rooms from signed tickets.
#   bash tests/run_online_test.sh
# It starts the server in ws mode with a test secret, makes tickets the way the online API does,
# then checks: two players with valid tickets get a match, a forged ticket is refused, an expired
# ticket is refused, and a ticket for another room is refused while the server is busy.
# Set GODOT=/path/to/godot if the binary is not on PATH. Set PORT to change the port.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
PORT="${PORT:-8080}"
SECRET="test-secret-123"
LOG="${LOG_DIR:-$(mktemp -d)}"
PIDS=""

cleanup() {
    for p in $PIDS; do kill "$p" 2>/dev/null; done
    wait 2>/dev/null
}
fail() { echo "FAIL: $1"; echo "logs in $LOG"; cleanup; exit 1; }

# wait_for FILE PATTERN SECONDS: true once PATTERN appears in FILE.
wait_for() {
    local t=0
    while ! grep -q "$2" "$1" 2>/dev/null; do
        sleep 1; t=$((t + 1))
        [ "$t" -ge "$3" ] && return 1
    done
    return 0
}

# make_ticket ROOM USER TEAM EXPIRES SECRET [SETTINGS_JSON]: prints "<base64 payload>.<hex HMAC-SHA256>".
make_ticket() {
    local payload b64 sig
    payload="{\"r\":\"$1\",\"u\":\"$2\",\"t\":\"$3\",\"e\":$4${6:+,\"s\":$6}}"
    b64=$(printf '%s' "$payload" | base64 -w0)
    sig=$(printf '%s' "$b64" | openssl dgst -sha256 -hmac "$5" | awk '{print $NF}')
    printf '%s.%s' "$b64" "$sig"
}

# join NAME TICKET LOGFILE SECONDS: a test player that joins over WebSocket. Runs in the background.
join() {
    "$GODOT" --headless --path . -s res://tests/dedicated_client_test.gd -- \
        --ip=127.0.0.1 --port="$PORT" --ticket="$2" --name="$1" --token="test-$1" --seconds="$4" > "$3" 2>&1 &
    PIDS="$PIDS $!"
    LAST_PID=$!
}

echo "logs: $LOG"
"$GODOT" --headless --path . --import > "$LOG/import.log" 2>&1

STRIKE_TRANSPORT=ws STRIKE_TICKET_SECRET="$SECRET" STRIKE_PORT="$PORT" \
    "$GODOT" --headless --path . -s res://scripts/dedicated_server.gd > "$LOG/server.log" 2>&1 &
PIDS="$!"
wait_for "$LOG/server.log" "DEDICATED_SERVER_READY" 60 || fail "server did not start"
grep -q "transport=ws" "$LOG/server.log" || fail "server did not start in ws mode"
echo "online server is up"

NOW=$(date +%s); EXP=$((NOW + 3600))
SETTINGS='{"mode":"tdm","bots":true,"team_size":2,"kill_limit":10}'
ALPHA_T=$(make_ticket 4821 Alpha BLUE "$EXP" "$SECRET" "$SETTINGS")
BRAVO_T=$(make_ticket 4821 Bravo RED "$EXP" "$SECRET" "$SETTINGS")

join Alpha "$ALPHA_T" "$LOG/alpha.log" 0;  ALPHA_PID=$LAST_PID
join Bravo "$BRAVO_T" "$LOG/bravo.log" 25; BRAVO_PID=$LAST_PID
wait_for "$LOG/alpha.log" "MATCH_STARTED" 150 || fail "match did not start for Alpha"
wait_for "$LOG/bravo.log" "MATCH_STARTED" 60 || fail "match did not start for Bravo"
grep -q "DEDICATED_ROOM_SETTINGS mode=tdm bots=true team_size=2 kill_limit=10" "$LOG/server.log" || fail "server did not apply the settings from the ticket"
echo "match started with two tickets, settings from the API applied"

# Refused cases, run while the match is on.
FORGED=$(make_ticket 4821 Mallory RED "$EXP" "wrong-secret")
join Mallory "$FORGED" "$LOG/forged.log" 0
wait_for "$LOG/forged.log" "CLIENT_RESULT" 60 || fail "forged ticket test did not finish"
grep -q "CLIENT_RESULT name=Mallory ok=false" "$LOG/forged.log" || fail "forged ticket was not refused"
echo "forged ticket refused"

EXPIRED=$(make_ticket 4821 Dave BLUE "$((NOW - 60))" "$SECRET")
join Dave "$EXPIRED" "$LOG/expired.log" 0
wait_for "$LOG/expired.log" "CLIENT_RESULT" 60 || fail "expired ticket test did not finish"
grep -q "CLIENT_RESULT name=Dave ok=false" "$LOG/expired.log" || fail "expired ticket was not refused"
echo "expired ticket refused"

OTHER=$(make_ticket 1234 Carol BLUE "$EXP" "$SECRET")
join Carol "$OTHER" "$LOG/busy.log" 0
wait_for "$LOG/busy.log" "CLIENT_RESULT" 60 || fail "busy test did not finish"
grep -q "CLIENT_RESULT name=Carol ok=false" "$LOG/busy.log" || fail "ticket for another room was not refused"
grep -q "busy" "$LOG/busy.log" || fail "refusal did not say the server is busy"
echo "ticket for another room refused while busy"

wait "$BRAVO_PID"
grep -q "CLIENT_RESULT name=Bravo ok=true" "$LOG/bravo.log" || fail "Bravo got no match snapshots: $(grep CLIENT_RESULT "$LOG/bravo.log")"

if grep -l "SCRIPT ERROR" "$LOG"/*.log > /dev/null 2>&1; then
    grep -h "SCRIPT ERROR" "$LOG"/*.log | head -5
    fail "script errors found (see logs)"
fi
echo "PASS: online server took rooms from tickets, refused bad ones, and ran a match"
cleanup
