# Notebar

A fast, private notes app that lives in your Mac's menu bar. Click the icon, write, close. No Dock icon, no save button, no account.

![Notebar demo](docs/demo.gif)

## Features
- **Private notes**: lock any note behind Touch ID or your Mac password. Locked notes never show their text in the list.
- **Code tab**: a small editor with syntax highlighting (Python, JavaScript, Swift, C++, Java), line numbers, auto-indent, and Tab/Shift-Tab indenting. Smart quotes and autocorrect are off, so code stays code.
- **Scratch tab** for throwaway text, always one click away.
- **Tabs** to organize notes, with every note shown under **Notes**. Deleting a tab keeps its notes.
- **Autosave on every keystroke.**

## Install
Requires macOS 13+ and the Swift toolchain (`xcode-select --install`). No Xcode project needed.

    git clone https://github.com/neilhu0319/Notes-for-Mac-Menu-Bar.git
    cd Notes-for-Mac-Menu-Bar
    ./build.sh
    open MenubarNotes.app

To launch at login: copy `MenubarNotes.app` to `/Applications`, then System Settings → General → Login Items → "+".

## How it works
- **`NSStatusItem` + `NSPopover`** with `LSUIElement` set, so the app lives only in the menu bar. It started on SwiftUI's `MenuBarExtra`, but that panel closes whenever it loses focus, which cancelled the Touch ID/password prompt mid-unlock. Owning the popover lets the app keep it open during authentication and close it on outside clicks otherwise.
- **One source of truth:** an `ObservableObject` store whose `didSet` writes to disk on every change, so there's nothing to forget to save.
- **Crash-safe saves:** notes are written to `~/Library/Application Support/MenubarNotes/notes.json` with an atomic write (temp file, then swap), so a crash mid-save can't corrupt them.
- **Backward-compatible data:** newer fields are Optionals, so notes saved by older versions still load.
- **Private notes** use Apple's `LocalAuthentication` framework (Touch ID with password fallback).
- **The code editor** wraps `NSTextView` with regex-based highlighting and smart substitutions disabled.

## Usage
- Click a tab to filter; "+" adds a tab; right-click a tab to rename or delete it.
- Click a note to edit; edits save as you type. Right-click a note (or use the trash icon) to delete it.
- Use the lock switch in the editor to make a note private.
