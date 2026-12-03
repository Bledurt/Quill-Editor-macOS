// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Quill-Editor-Starter",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Quill-Editor-Starter", targets: ["QuillEditor"])],
    targets: [
        .executableTarget(name: "QuillEditor"),
        .testTarget(name: "QuillEditorTests", dependencies: ["QuillEditor"])
    ]
)
