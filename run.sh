#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077

swift build -c release --product hanswitch
binary="$(swift build -c release --show-bin-path)/hanswitch"
"$binary" --test
install -m 755 "$binary" hanswitch.new
mv hanswitch.new hanswitch
pkill -x hanswitch || true
if [[ ${1:-} == --debug ]]; then
    # Debug output contains typed words. Keep it private.
    touch debug.log
    chmod 600 debug.log
    ./hanswitch --debug | tee debug.log
else
    exec ./hanswitch
fi
