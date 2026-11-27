#!/bin/zsh
# Outcome test: build a fixture repo, drive differ with arrow keys, check the printed diff.
set -euo pipefail
root=${0:A:h:h}
fixture=$root/.build/fixture-repo
differ=$root/.build/debug/differ

xcrun swift build --package-path $root -q
rm -rf $fixture && mkdir -p $fixture && cd $fixture
git init -q && git config user.name tester && git config user.email tester@example.invalid
print "one" > a.txt && git add . && git commit -qm first
print "two" > a.txt && print "beta" > b.txt && git add . && git commit -qm second

failures=0
expect() { # keys, expected substring
  local output=$($differ $fixture --print --keys "$1")
  if [[ $output == *"$2"* ]]; then print "ok   [$1] $2"; else print "FAIL [$1] expected '$2' in:\n$output"; failures+=1; fi
}
expect ""            "second"
expect ""            "-one"
expect ""            "+two"
expect "down"        "+beta"
expect "down,down"   "first"
expect "right"       "+one"
expect "right,left"  "file 1/2  a.txt"
expect "up"          "file 1/2  a.txt"
exit $failures
