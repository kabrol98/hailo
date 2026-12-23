#!/usr/bin/env bash
# A few lines of GDScript in a built level: see --help.
exec python3 "$(dirname "$0")/probe.py" "$@"
