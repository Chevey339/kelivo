#!/bin/sh
# The private staging directory lives on the target volume. The caller has
# finished staging the replacement before it asks the current process to exit.
parent=$1
target=$2
stage=$3
kind=$4
failure=$5
while kill -0 "$parent" 2>/dev/null; do sleep 0.2; done

reopen() {
  if [ "$kind" = macos ]; then
    /usr/bin/open -n "$target"
  else
    "$target" >/dev/null 2>&1 &
    launched=$!
    sleep 1
    kill -0 "$launched" 2>/dev/null || wait "$launched"
  fi
}
failed() {
  : > "$failure"
  if reopen; then rm -rf "$stage"; fi
  exit 1
}
if [ "$kind" = macos ]; then
  mv "$target" "$stage/previous" || failed
else
  ln "$target" "$stage/previous" || cp -p "$target" "$stage/previous" || failed
fi
if mv -f "$stage/new" "$target" && reopen; then
  rm -rf "$stage"
  exit 0
fi
: > "$failure"
if [ -e "$target" ]; then mv "$target" "$stage/rejected" || exit 1; fi
mv "$stage/previous" "$target" || exit 1
failed
