#!/usr/bin/env bash
# Kept for the scripts, notes and habits that call it: tools/godot.py does the
# work and takes the same arguments (--name= --timeout= --expect= -- <godot args>).
exec python3 "$(dirname "$0")/../godot.py" "$@"
