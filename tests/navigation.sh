#!/bin/zsh
# Outcome test: build a fixture repo, drive differ with arrow keys, check the printed diff.
set -euo pipefail
root=${0:A:h:h}
fixture=$root/.build/fixture-repo
differ=$root/.build/debug/differ
key_events=$root/.build/key_events
export DIFFER_DEFAULTS_SUITE=differ-tests   # keeps the user's own last repository untouched
export DIFFER_PASTEBOARD=differ-tests       # copies never touch the user's clipboard
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/dev/null   # fixtures stay as written: no global hooks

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
expect_window "font size: 14"                             command+plus command+shift+plus
expect_window "font size: 11"                             command+minus
expect_window "window on screen: false"                   down
expect_window "selection stays on text: true"             select
expect_window "copied: diff"                              select control+c
expect_window "copied: diff"                              select command+c
# Second fixture: a 10-line file whose line 7 changes, for ⌘E's file:line.
lines_fixture=$root/.build/fixture-lines
rm -rf $lines_fixture && mkdir -p $lines_fixture && cd $lines_fixture && git init -q
print -l {1..10} > numbers.txt && git add . && git commit -qm numbers
sed -i '' 's/^7$/seven/' numbers.txt && git commit -qam seven
edit() { check "edit: $*[2,-1]" "$(DIFFER_EDITOR=/bin/echo $key_events $lines_fixture $*[2,-1])" "$lines_fixture/numbers.txt:$1"; } # line, steps...
edit 4  command+e              # no cursor: first hunk starts at line 4
edit 7  select:9 command+e     # the "+seven" line
edit 7  select:8 command+e     # the removed "-7" line: where it was
edit 8  select:10 command+e    # context line after the change
edit 7  select:9 control+plus command+e   # resizing keeps the cursor
# ⌘U undoes one file of a commit in the middle of the chain; a fresh fixture per case.
revert_fixture=$root/.build/fixture-revert
new_revert_fixture() {
  rm -rf $revert_fixture && mkdir -p $revert_fixture && cd $revert_fixture && git init -q
  print -l {1..10} > numbers.txt && print a > other.txt && git add . && git commit -qm numbers
  sed -i '' 's/^7$/seven/' numbers.txt && print b > other.txt && git commit -qam seven
  sed -i '' 's/^3$/three/' numbers.txt && git commit -qam three
}
state() { git -C $revert_fixture log --format=%s | tr '\n' '|'; print -n " "; tr '\n' ',' < $revert_fixture/numbers.txt; print -n " other=$(<$revert_fixture/other.txt) status=$(git -C $revert_fixture status --porcelain | tr '\n' ' ')"; }
new_revert_fixture
output=$($key_events $revert_fixture right command+u)
check "undo file: asks first" "$output" "confirm: Undo the changes to numbers.txt from"
check "undo file: shows the new commit" "$output" "title: commit 1/4  ·  file 1/1  numbers.txt"
check "undo file: only that file, later commits kept" "$(state)" "1,2,three,4,5,6,7,8,9,10, other=b status="
check "undo file: commit message" "$(git -C $revert_fixture log -1 --format=%s)" "revert: numbers.txt from"
new_revert_fixture
sed -i '' 's/^seven$/SEVEN/' numbers.txt && git commit -qam SEVEN
before=$(state)
output=$($key_events $revert_fixture right right command+u)
check "undo file: conflict is reported" "$output" "error: git apply"
check "undo file: conflict leaves the repo as it was" "$(state)" "$before"
new_revert_fixture
sed -i '' 's/^1$/mine/' numbers.txt
output=$($key_events $revert_fixture right command+u)
check "undo file: uncommitted edits are refused" "$output" "error: git apply"
check "undo file: uncommitted edits survive" "$(state)" "three|seven|numbers| mine,2,three,4,5,6,seven,8,9,10, other=b status= M numbers.txt"
# A file or subfolder limits differ to its own history; diff paths stay relative to the repository's top.
check "file: only its commits" "$($differ $fixture/b.txt --print)" "commit 1/1  ·  file 1/1  b.txt"
check "file: only its diff" "$($differ $fixture/a.txt --print --keys right)" "commit 2/2  ·  file 1/1  a.txt"
nested_fixture=$root/.build/fixture-nested
rm -rf $nested_fixture && mkdir -p $nested_fixture/sub && cd $nested_fixture && git init -q
print -l {1..5} > sub/x.txt && print top > top.txt && git add . && git commit -qm x
sed -i '' 's/^2$/two/' sub/x.txt && git commit -qam two
print changed > top.txt && git commit -qam top
check "file: relative path from a subfolder" "$(cd $nested_fixture/sub && $differ x.txt --print)" "commit 1/2  ·  file 1/1  sub/x.txt"
check "folder: only its history" "$($differ $nested_fixture/sub --print)" "+two"
check "edit from a subfolder: path from the top" "$(DIFFER_EDITOR=/bin/echo $key_events $nested_fixture/sub command+e)" "$nested_fixture/sub/x.txt:1"
check "missing path is reported" "$($differ $nested_fixture/nope.md --print 2>&1)" "nope.md does not exist"
# Started by another app (no terminal, no --print) a failure is reported to the user, not only to stderr.
check "started by another app: missing path is shown" "$($key_events $nested_fixture/nope.md 2>&1)" "error: $nested_fixture/nope.md does not exist"
check "started by another app: no repository is shown" "$($key_events /usr/share 2>&1)" "error: git rev-parse"
# Word diff: within a changed line only the words that differ are highlighted.
words_fixture=$root/.build/fixture-words
rm -rf $words_fixture && mkdir -p $words_fixture && cd $words_fixture && git init -q
print 'Each export keeps its header line for other languages and the dispatcher.' > text.md && git add . && git commit -qm first
print 'Each export keeps its header line for other languages and the dispatcher ONLY where the name is unclear.' > text.md && git commit -qam second
sed -i '' 's/unclear/ambiguous/' text.md && git commit -qam third
check "words: only the inserted phrase" "$($key_events $words_fixture right)" "added words:  ONLY where the name is unclear"
check "words: nothing removed" "$($key_events $words_fixture right)" "removed words: "$'\n'
check "words: a replaced word, removed side" "$($key_events $words_fixture)" "removed words: unclear"$'\n'
check "words: a replaced word, added side" "$($key_events $words_fixture)" "added words: ambiguous"$'\n'
check "words: lines with nothing in common stay plain" "$($key_events $lines_fixture)" "added words: "$'\n'
check "words: line colour spans the width" "$($key_events $words_fixture)" "added line spans the width: true"
# Moved line breaks are no change: a rewrapped paragraph shows as context, a rewrap with one new word marks only it.
wrap_fixture=$root/.build/fixture-wrap
rm -rf $wrap_fixture && mkdir -p $wrap_fixture && cd $wrap_fixture && git init -q
print -l 'Clean compiler first: the specification unfolds from a clean compiler' 'built on first principles, not the other way round.' '' 'Second paragraph.' > spec.md && git add . && git commit -qm first
print -l 'Clean compiler first: the specification' 'unfolds from a clean compiler built on first' 'principles, not the other way round.' '' 'Second paragraph.' > spec.md && git commit -qam rewrap
print -l 'Clean compiler first: the specification unfolds from a clean compiler built on' 'first principles, not the other way around.' '' 'Second paragraph.' > spec.md && git commit -qam around
wrapped=$($differ $wrap_fixture --print --keys right)
check "rewrap: shown in its new layout" "$wrapped" $'\n unfolds from a clean compiler built on first\n'
absent() { # label, output, forbidden substring
  if [[ $2 != *"$3"* ]]; then print "ok   [$1] no '$3'"; else print "FAIL [$1] unexpected '$3' in:\n$2"; failures+=1; fi
}
absent "rewrap: no removed lines" "${wrapped//---/}" $'\n-'
absent "rewrap: no added lines" "${wrapped//+++/}" $'\n+'
check "rewrap with a new word: only that word" "$($key_events $wrap_fixture)" "added words: around"$'\n'
check "rewrap with a new word: only the old word" "$($key_events $wrap_fixture)" "removed words: round"$'\n'
print -l 'Clean compiler first: the specification unfolds from a clean compiler built on' 'first principles, not the other way around.' 'Second paragraph.' > spec.md && git commit -qam joined
check "a removed blank line still counts" "$($differ $wrap_fixture --print)" $'\n-\n'
# Uncommitted changes (staged, unstaged and new files) come first, before the newest commit.
dirty_fixture=$root/.build/fixture-dirty
rm -rf $dirty_fixture && mkdir -p $dirty_fixture/sub && cd $dirty_fixture && git init -q
print one > a.txt && print x > sub/x.txt && git add . && git commit -qm first
print two > a.txt && print staged > sub/x.txt && git add sub/x.txt && print new > sub/new.txt && print junk > ignored.log && print '*.log' > .git/info/exclude
dirty=$($differ $dirty_fixture --print)
check "uncommitted: shown first" "$dirty" "uncommitted  "
check "uncommitted: one entry per changed file" "$dirty" "commit 1/2  ·  file 1/3  a.txt"
check "uncommitted: unstaged edit" "$dirty" "+two"
check "uncommitted: staged edit" "$($differ $dirty_fixture --print --keys down)" "+staged"
check "uncommitted: new file" "$($differ $dirty_fixture --print --keys down,down)" "+new"
absent "uncommitted: ignored files left out" "$($differ $dirty_fixture --print --keys down,down,down)" "junk"
check "uncommitted: right goes to the newest commit" "$($differ $dirty_fixture --print --keys right)" "first"
check "uncommitted: limited to the scope" "$($differ $dirty_fixture/sub/x.txt --print)" "commit 1/2  ·  file 1/1  sub/x.txt"
check "uncommitted: scope without changes has none" "$($differ $dirty_fixture/sub/x.txt --print --keys right)" "commit 2/2"
check "uncommitted: absent in a clean scope" "$(cd $nested_fixture && $differ top.txt --print)" "commit 1/2  ·  file 1/1  top.txt"
before=$(git -C $dirty_fixture status --porcelain)
check "uncommitted: ⌘U refuses" "$($key_events $dirty_fixture command+u)" "uncommitted changes are undone in the editor"
check "uncommitted: ⌘U changes nothing" "$(git -C $dirty_fixture status --porcelain)" "$before"
check "uncommitted: edit opens the working file" "$(DIFFER_EDITOR=/bin/echo $key_events $dirty_fixture command+e)" "$dirty_fixture/a.txt:1"
defaults delete $DIFFER_DEFAULTS_SUITE 2>/dev/null || true
check "no repo, none remembered" "$(cd / && $differ --print 2>&1)" "is not a git repository and none was opened before"
$differ $fixture --print >/dev/null
check "no repo, reopens last" "$(cd / && $differ --print)" "file 1/2  a.txt"
check "inside a repo, prefers it over the last one" "$(cd $root && $differ --print)" "$(git -C $root log -1 --format=%s)"
defaults delete $DIFFER_DEFAULTS_SUITE
exit $failures
