#!/bin/sh
set -eu
cd "$(dirname "$0")"
/usr/bin/swiftc -O main.swift -o ../../MacOS/Antigravity-Baili-Launcher
