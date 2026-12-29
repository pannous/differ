# differ  

A small, keyboard-driven macOS app for reading git history: one file's diff at a time, added lines green, removed lines red.  

## Keys  

| Key | Action |  
|---|---|  
| ↓ / ↑ | next / previous file of the commit (continues into the neighbouring commit) |  
| → / ← | older / newer commit |  
| ⌘+ / ⌘− (or ⌃) | larger / smaller text |  
| ⌘C (or ⌃C) | copy the selection |  
| ⌘E | open the file in Sublime Text at the line under the cursor |  
| ⌘U | undo this file's change from the shown commit, as a new commit (any commit, not only the newest) |  
| q / Esc | quit |  

## Use  

```sh
differ                 # the repository you are in (else the last one opened, else a folder picker)
differ ~/code/project  # a repository
differ docs/guide.md   # only the commits that changed this file (a folder works too)
```

Uncommitted changes (staged, unstaged, new files) come first, before the newest commit; ⌘U skips them.  

From Sublime Text (menu and palette entries in the `User` package that run `differ`, not installed by this repository): right-click in the text or on a side bar file or folder → *Git History in differ*, or the command palette (type `differ`).  
From MarkdownPreview: the *History* button (⌘⌥⇧D).  

`differ <path> --print --keys down,right` prints the selected diff instead of opening a window.  

## Install  

Requires macOS 14 and Xcode.  

```sh
./install.sh   # builds ~/Applications/differ.app and links the differ command into ~/dev/bin
```

Set `DIFFER_EDITOR` to use another editor than `/usr/local/bin/subl` (it receives `path:line`).  

## Tests  

```sh
tests/navigation.sh
```

Outcome tests against throwaway repositories under `.build/`, including real key events sent to an invisible window.  
