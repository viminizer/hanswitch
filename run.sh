#!/bin/bash
# Rebuild hanswitch, stop the old copy, and start it again with the debug log.
set -e
cd "$(dirname "$0")"

swiftc -O main.swift -o hanswitch
./hanswitch --test
pkill -x hanswitch || true
./hanswitch --debug | tee debug.log
