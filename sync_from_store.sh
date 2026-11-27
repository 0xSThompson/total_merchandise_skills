#!/usr/bin/env bash
# Refresh this repo from the store's copy of the skill (run from this folder).
set -euo pipefail
SRC="${1:-../dev/totalmerchandise/api/skills/total-merchandise}"
rm -rf total-merchandise && cp -r "$SRC" total-merchandise
find total-merchandise -name "__pycache__" -prune -exec rm -rf {} +
git status --short
