// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Quill-Editor",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Quill-Editor", targets: ["QuillEditor"])],
    targets: [
        .systemLibrary(name: "CSQLite"),
        .target(name: "QuillEditorCore", dependencies: ["CSQLite"]),
        .executableTarget(name: "QuillEditor", dependencies: ["QuillEditorCore"]),
        .testTarget(name: "QuillEditorTests", dependencies: ["QuillEditor", "QuillEditorCore", "CSQLite"]),
        .testTarget(name: "QuillEditorCoreTests", dependencies: ["QuillEditorCore", "CSQLite"])
    ]
)
