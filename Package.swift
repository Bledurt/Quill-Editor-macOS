// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Quill-Editor-Starter",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Quill-Editor-Starter", targets: ["QuillEditor"])],
    targets: [
        .systemLibrary(name: "CSQLite"),
        .target(name: "QuillEditorCore", dependencies: ["CSQLite"]),
        .executableTarget(name: "QuillEditor", dependencies: ["QuillEditorCore"]),
        .testTarget(name: "QuillEditorTests", dependencies: ["QuillEditor", "QuillEditorCore", "CSQLite"]),
        .testTarget(name: "QuillEditorCoreTests", dependencies: ["QuillEditorCore", "CSQLite"])
    ]
)
