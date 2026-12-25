# Quill Editor macOS

A small native macOS Markdown editor built with SwiftUI. Create a document,
write plain Markdown, and open or save UTF-8 text files using the standard
macOS File menu.

## Build and run

Requires macOS 14 or later and Xcode 16 or later with its command-line tools
selected. No third-party packages are needed.

```sh
./scripts/build-app.sh
open "dist/Quill Editor.app"
```

Use **File → New**, **File → Open**, and **File → Save** (⌘N, ⌘O, ⌘S).
New documents save as `.md`; existing `.md`, `.markdown`, and UTF-8 `.txt`
files can be opened. Editing uses native text selection and undo/redo.
Use **Edit → Find and Replace** (⌘F) to search the current document and
replace text with the native find bar.
The **Format** menu inserts Markdown for bold (⌘B), italic (⌘I), and links
(⌘K). Select text first, or use a shortcut at the caret to insert markup.
Link insertion selects the URL so you can type the destination immediately.
Formatting supports native undo/redo.

Live word and character counts appear below the editor. The word count uses
letter/number sequences, keeps contractions and hyphenated words together, and
ignores punctuation-only Markdown markers and emoji. Words in link destinations
are included. Character counts include spaces, line breaks, and Markdown syntax.

Use **Quill Editor → Settings** (⌘,) to choose the editor font, text
size, and system/light/dark appearance. Preferences are kept between launches;
Restore Defaults returns to system appearance and the system font at 18 pt.

## Project library

The app opens the three-pane project library by default. Choose
**File → Open Library** (⇧⌘L) to return to it from a Markdown document.
Create a project, add sheets, or use Inbox for unfiled writing.
New project sheets go into its Draft group. Sheet titles come from their text.
Choose Draft or Research beneath a project to browse and create sheets in that
group. Selecting the project shows its groups together.
Use **New Group** in the toolbar or File menu to add a writing group to the
selected project.
Right-click the library sidebar or sheet list, including empty space, for
**New Page**, **New Folder**, and **New Project**. Pages are created in the
clicked group (or a project's Draft group); folders are added to that project.
The menu's pages and folders use the same sheets and groups as the toolbar.
Right-click a group and choose **Rename Group** to change its name. Renaming
keeps its sheets, order, and current selection.
Right-click a sheet and choose **Move to** to file it in Inbox or any project
group. Pending edits are saved before a move, and the text stays intact.
Use **File → Import Markdown** (⇧⌘I) to bring UTF-8 `.md`, `.markdown`, or
`.txt` files into the selected group or Inbox. Selecting a project imports into
its Draft group. Current edits save first; all selected files are imported as
one batch, and an unreadable or invalid file leaves no partially imported sheets.
Source files stay unchanged.
Choose **Move to Trash** from a sheet's context menu to set it aside. Trash
keeps the original group, position, and text. Open Trash to preview a sheet
without editing it, then choose **Restore Sheet** to return it to its group.
Choose **Export Sheet as Markdown** (⇧⌘E) from the File menu or toolbar to save
the selected sheet as a UTF-8 `.md` file. Export includes the latest editor text,
including unsaved edits, and also works for sheets in Trash.
Choose **Back Up Library** from the File menu or toolbar to save a complete
SQLite snapshot, including projects, groups, and Trash. Pending edits must save
successfully first. Each backup uses a new file name and is a standalone file
that can be copied to another drive without its SQLite sidecars.
Search the current collection by title or body with the search field above the
sheet list. Filtering keeps the current sheet open until you select a result.

Library edits save automatically after a half-second pause in typing. Use
**Save Library** (⌘S) to save immediately. Switching sheets or projects, closing
the library, leaving the app, and quitting also save pending edits. The toolbar
shows whether edits are saved. A failed save keeps the buffer in memory and
offers Retry Save; quitting is cancelled until the library edits are saved.
Undo history resets when changing sheets.

Library data is stored in
`~/Library/Application Support/dev.quilleditor.starter.mac/Library.sqlite3`.
For isolated development, launch with `QUILL_LIBRARY_DIR` set to a temporary
directory. Individual Markdown documents still use the standard File menu.

The build produces a local, ad-hoc-signed app in `dist`. To work on the source,
open `Package.swift` in Xcode.

## Release packaging

```sh
./scripts/package-release.sh 0.1.0 1
```

This builds an optimized universal app for Apple silicon and Intel, then creates
a ZIP archive and SHA-256 checksum in `dist`. The arguments set the version and
build number. The archive is checked before it replaces an earlier build of the
same version. Local packages are ad-hoc signed; Developer ID signing and
notarization remain separate steps before public distribution.

For a local optimized build, use `./scripts/build-app.sh --release`. Add
`--universal` to include both architectures.

## Library core

`QuillEditorCore` defines projects, nested writing groups, and ordered sheets
with stable UUIDs. Sheet titles and previews come from their Markdown body
without changing the original text. Its SQLite repository creates projects
and sheets, preserves their ordering, and saves batches of edits atomically.
The core uses Foundation and the system SQLite library, with no UI dependency.

The library backend and save/navigation behavior are covered by persistence
tests. The app supports both project sheets and individual Markdown documents.

## Source

- `QuillEditorApp.swift` defines the app and native document lifecycle.
- `LibraryStore.swift` manages library selection and pending editor buffers.
- `LibraryView.swift` contains the three-pane project workspace.
- `MarkdownDocument.swift` reads and writes UTF-8 Markdown.
- `EditorView.swift` contains the writing view.
- `MarkdownEditor.swift` embeds the native AppKit editor and find bar.
- `MarkdownFormatting.swift` builds Markdown edits without changing
  surrounding text.
- `EditorCommands.swift` routes commands to the active document.
- `EditorSettings.swift` contains the appearance, font, and text-size preferences.
- `Sources/QuillEditorCore` contains library models, text metrics, and SQLite storage.
- `Sources/CSQLite` exposes the system SQLite headers to Swift.

## Tests

```sh
swift test
```

## License

[MIT](LICENSE). Copyright © 2026 Jakub Strzelecki.
