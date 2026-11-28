#!/bin/zsh
# Outcome test: build a fixture repo, drive differ with arrow keys, check the printed diff.
set -euo pipefail
root=${0:A:h:h}
fixture=$root/.build/fixture-repo
differ=$root/.build/debug/differ
key_events=$root/.build/key_events
export DIFFER_DEFAULTS_SUITE=differ-tests   # keeps the user's own last repository untouched

xcrun swift build --package-path $root -q
sources=($root/Sources/differ/*.swift)
xcrun swiftc -o $key_events ${sources:#*/main.swift} $root/tests/key_events/main.swift
rm -rf $fixture && mkdir -p $fixture && cd $fixture
git init -q
print "one" > a.txt && git add . && git commit -qm first
print "two" > a.txt && print "beta" > b.txt && git add . && git commit -qm second

failures=0
check() { # label, output, expected substring
  if [[ $2 == *"$3"* ]]; then print "ok   [$1] $3"; else print "FAIL [$1] expected '$3' in:\n$2"; failures+=1; fi
}
expect() { check "$1" "$($differ $fixture --print --keys "$1")" "$2"; }
expect_window() { check "window: $*[2,-1]" "$($key_events $fixture $*[2,-1])" "$1"; } # expected, keys...
expect ""            "second"
expect ""            "-one"
expect ""            "+two"
expect "down"        "+beta"
expect "down,down"   "first"
expect "right"       "+one"
expect "right,left"  "file 1/2  a.txt"
expect "up"          "file 1/2  a.txt"
expect_window "file 1/2  a.txt"                           # no keys
expect_window "commit 2/2  ·  file 1/1  a.txt"            down right
expect_window "diff --git a/b.txt b/b.txt"                down
expect_window "diff --git a/a.txt b/a.txt"                down down up up
expect_window "title: commit 1/2  ·  file 1/2  a.txt"     # no keys
expect_window "title: commit 2/2  ·  file 1/1  a.txt"     down right
expect_window "font size: 12"                             # no keys
expect_window "font size: 14"                             control+plus control+plus
expect_window "font size: 11"                             control+minus
expect_window "font size: 14"                             control+plus down control+plus   # size survives a file change
expect_window "window on screen: false"                   down
expect_window "selection stays on text: true"             select
expect_window "copied: diff"                              select control+c
expect_window "copied: diff"                              select command+c
defaults delete $DIFFER_DEFAULTS_SUITE 2>/dev/null || true
check "no repo, none remembered" "$(cd / && $differ --print 2>&1)" "is not a git repository and none was opened before"
$differ $fixture --print >/dev/null
check "no repo, reopens last" "$(cd / && $differ --print)" "file 1/2  a.txt"
check "inside a repo, prefers it over the last one" "$(cd $root && $differ --print)" "$(git -C $root log -1 --format=%s)"
defaults delete $DIFFER_DEFAULTS_SUITE
exit $failures
