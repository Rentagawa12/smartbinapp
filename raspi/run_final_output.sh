#!/bin/bash
# Wrapper to run final_output5.py from this directory
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"
exec /usr/bin/python3 final_output5.py
