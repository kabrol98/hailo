#!/usr/bin/env bash
# Every check in the project, in parallel: tools/test.sh [quick|changed|full|soak],
# --help for the rest. tools/test.py does the work.
exec python3 "$(dirname "$0")/test.py" "$@"
