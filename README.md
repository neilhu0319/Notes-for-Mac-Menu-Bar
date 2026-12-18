# MenubarNotes

A tiny menu bar notes app (SwiftUI `MenuBarExtra`). Notes save automatically to
`~/Library/Application Support/MenubarNotes/notes.json`.

## Build & run
    ./build.sh
    open MenubarNotes.app

## Install + launch at login
    cp -R MenubarNotes.app /Applications/
    open /Applications/MenubarNotes.app
Then System Settings → General → Login Items → "+" → pick /Applications/MenubarNotes.app.

## Use
- Tabs row: click to filter, "+" to add, right-click a tab to rename/delete (deleting keeps its notes under "Notes").
- Click a note to edit; edits save as you type. Right-click a note (or the trash icon in the editor) to delete.
