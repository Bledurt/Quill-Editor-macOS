# Quill-Editor Starter

A small native macOS Markdown editor built with SwiftUI. Create a document,
write plain Markdown, and open or save UTF-8 text files using the standard
macOS File menu.

## Build and run

Requires macOS 14 or later and Xcode 16 or later with its command-line tools
selected. No third-party packages are needed.

```sh
./scripts/build-app.sh
open dist/Quill-Editor-Starter.app
```

Use **File → New**, **File → Open**, and **File → Save** (⌘N, ⌘O, ⌘S).
New documents save as `.md`; existing `.md`, `.markdown`, and UTF-8 `.txt`
files can be opened. Editing uses native text selection and undo/redo.

The build produces a local, ad-hoc-signed app in `dist`. To work on the source,
open `Package.swift` in Xcode.

## Source

- `QuillEditorApp.swift` defines the app and native document lifecycle.
- `MarkdownDocument.swift` reads and writes UTF-8 Markdown.
- `EditorView.swift` contains the writing view.

## License

[MIT](LICENSE). Copyright © 2026 Jakub Strzelecki.
