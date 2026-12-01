// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ChordPractice",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ChordPractice", targets: ["ChordPractice"])
    ],
    targets: [
        // 纯乐理逻辑：调式、和弦、进行生成、吉他按法（不依赖 UI，可单独测试）
        .target(name: "ChordCore"),
        // macOS SwiftUI 界面 + 声音
        .executableTarget(name: "ChordPractice", dependencies: ["ChordCore"]),
        .testTarget(name: "ChordCoreTests", dependencies: ["ChordCore"])
    ]
)
