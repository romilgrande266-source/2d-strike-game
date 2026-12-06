#!/usr/bin/env bash
# End-to-end check of the dedicated server. Run from anywhere:
#   bash tests/run_dedicated_test.sh
# It starts a headless server, joins two test players, waits for a match to start, drops one
# player, checks that the server holds the seat, reconnects with the same token and checks that
# the seat comes back and snapshots keep arriving. It fails on any SCRIPT ERROR in any log.
# Set GODOT=/path/to/godot if the binary is not on PATH. Set ROOM and PORT to change them.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
ROOM="${ROOM:-4821}"
PORT="${PORT:-24580}"
LOG="${LOG_DIR:-$(mktemp -d)}"
SERVER_PID=""; ALPHA_PID=""; ALPHA2_PID=""; BRAVO_PID=""

cleanup() {
    for p in $SERVER_PID $ALPHA_PID $ALPHA2_PID $BRAVO_PID; do kill "$p" 2>/dev/null; done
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

echo "logs: $LOG"
"$GODOT" --headless --path . --import > "$LOG/import.log" 2>&1

"$GODOT" --headless --path . -s res://scripts/dedicated_server.gd -- --room="$ROOM" --port="$PORT" > "$LOG/server.log" 2>&1 &
SERVER_PID=$!
wait_for "$LOG/server.log" "DEDICATED_SERVER_READY" 60 || fail "server did not start"

"$GODOT" --headless --path . -s res://tests/dedicated_client_test.gd -- --room="$ROOM" --name=Alpha --token=test-alpha --seconds=0 > "$LOG/alpha.log" 2>&1 &
ALPHA_PID=$!
"$GODOT" --headless --path . -s res://tests/dedicated_client_test.gd -- --room="$ROOM" --name=Bravo --token=test-bravo --seconds=25 > "$LOG/bravo.log" 2>&1 &
BRAVO_PID=$!

wait_for "$LOG/alpha.log" "MATCH_STARTED" 120 || fail "match did not start for Alpha"
wait_for "$LOG/bravo.log" "MATCH_STARTED" 30 || fail "match did not start for Bravo"
echo "match started on the server"
sleep 5

kill "$ALPHA_PID"; wait "$ALPHA_PID" 2>/dev/null; ALPHA_PID=""
echo "dropped Alpha, waiting for the server to notice"
wait_for "$LOG/server.log" "holding their seat" 60 || fail "server did not hold Alpha's seat after the drop"

"$GODOT" --headless --path . -s res://tests/dedicated_client_test.gd -- --room="$ROOM" --name=Alpha --token=test-alpha --seconds=8 > "$LOG/alpha2.log" 2>&1 &
ALPHA2_PID=$!
wait_for "$LOG/server.log" "took back their seat" 30 || fail "server did not let Alpha resume the seat"
wait_for "$LOG/alpha2.log" "MATCH_STARTED" 30 || fail "Alpha did not get the match back after reconnecting"
echo "Alpha reconnected into the running match"

wait "$BRAVO_PID"; BRAVO_PID=""
wait "$ALPHA2_PID"; ALPHA2_PID=""

if grep -l "SCRIPT ERROR" "$LOG"/*.log > /dev/null 2>&1; then
    grep -h "SCRIPT ERROR" "$LOG"/*.log | head -5
    fail "script errors found (see logs)"
fi
grep -q "CLIENT_RESULT name=Bravo ok=true" "$LOG/bravo.log" || fail "Bravo got no match snapshots: $(grep CLIENT_RESULT "$LOG/bravo.log")"
grep -q "CLIENT_RESULT name=Alpha ok=true" "$LOG/alpha2.log" || fail "Alpha got no snapshots after reconnecting: $(grep CLIENT_RESULT "$LOG/alpha2.log")"

grep -h "CLIENT_RESULT\|CLIENT_TICK" "$LOG/bravo.log" "$LOG/alpha2.log" | tail -4
grep -h "DEDICATED_EVENT" "$LOG/server.log" | tail -6
echo "PASS: dedicated server ran a match, held a dropped seat and resumed it"
cleanup
