#!/bin/sh
# Chapter: Errors. Runs each error demo in order, showing only Tally's
# messages (a program's normal output goes to /dev/null).
#   sh examples/errors/run.sh
cd "$(dirname "$0")" || exit 1
for f in [0-9]_*.rhm; do
  echo
  echo "=== $f"
  sed -n '3p' "$f"
  if raco make "$f"; then
    racket "$f" > /dev/null
  fi
done
