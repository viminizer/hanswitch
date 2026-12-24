#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077

debug=false
policy=
for arg in "$@"; do
    case "$arg" in
        --debug) debug=true ;;
        --shadow|--rules-only|--assisted) policy="$arg" ;;
        *) echo "Usage: ./run.sh [--debug] [--shadow | --rules-only | --assisted]" >&2; exit 2 ;;
    esac
done

swift build -c release --product hanswitch
binary="$(swift build -c release --show-bin-path)/hanswitch"
"$binary" --test ${policy:+"$policy"}
install -m 755 "$binary" hanswitch.new
mv hanswitch.new hanswitch
pkill -x hanswitch || true
if "$debug"; then
    # Debug output contains typed words. Keep it private.
    touch debug.log
    chmod 600 debug.log
    ./hanswitch --debug ${policy:+"$policy"} | tee debug.log
else
    exec ./hanswitch ${policy:+"$policy"}
fi
