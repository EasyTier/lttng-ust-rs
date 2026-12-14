#!/usr/bin/env bash
# Run from the workspace root. Pass "blobs" with LTTng-UST and tools 2.16+.
set -euo pipefail

args=()
if [[ ${1:-} == blobs ]]; then
    args+=(--features blobs)
fi
cargo build -p my_first_tracepoint "${args[@]}"

work=$(mktemp -d "${TMPDIR:-/tmp}/rust-ust.XXXXXXXX")
session=${work##*/}
export LTTNG_HOME="$work"
cleanup() {
    if [[ -s "$work/pid" ]]; then
        kill "$(cat "$work/pid")" || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT
lttng-sessiond --daemonize --pidfile="$work/pid"
lttng create "$session" --output "$work/trace"
lttng enable-event --session "$session" --userspace 'hello_world:*'
lttng start "$session"
"${CARGO_TARGET_DIR:-target}/debug/my_first_tracepoint" rust-test </dev/null
lttng stop "$session"
lttng destroy "$session"
babeltrace2 "$work/trace" > "$work/events"
cat "$work/events"
grep -q 'hello_world:my_first_tracepoint:.*my_integer_field = 23,.*my_string_field = "hello world"' "$work/events"
grep -q 'hello_world:my_first_tracepoint:.*my_integer_field = 1,.*my_string_field = "rust-test"' "$work/events"
if [[ ${1:-} == blobs ]]; then
    # "test" and {"value":23} as raw bytes.
    grep -q 'hello_world:binary_message:.*id = { 74 65 73 74 }.*payload = { 7b 22 76 61 6c 75 65 22 3a 32 33 7d }' "$work/events"
fi
