#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077

swiftc -O main.swift -o hanswitch
./hanswitch --test
pkill -x hanswitch || true
if [[ ${1:-} == --debug ]]; then
    # Debug output contains typed words. Keep it private.
    touch debug.log
    chmod 600 debug.log
    ./hanswitch --debug | tee debug.log
else
    exec ./hanswitch
fi
