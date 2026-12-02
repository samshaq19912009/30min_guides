# 和弦练习（ChordPractice）

一个 macOS 小工具，用来练习吉他和弦进行：

- **选调**：12 个主音，**大调 / 小调**一键切换（小调的 V 级会按需用和声小调的大三 / 属七）
- **生成和弦进行**：内置常用进行（流行 I–V–vi–IV、卡农、ii–V–I、王道进行、安达卢西亚……），也可以按功能和声规则**随机生成** 4 或 8 个和弦
- **六线谱按法**：每个和弦都有指板图 + 六线谱写法（如 `x32010`），根音用 **R** 标出；优先显示开放和弦，点“›”可以切换到 6 弦根音 / 5 弦根音的横按
- **布鲁斯**：12 小节标准版、Quick Change、8 小节、爵士布鲁斯（含半小节的 ii–V 回转），小调里还有小调 12 小节布鲁斯
- **和弦详解**：点任意和弦卡片，弹出讲解——组成音和公式（如 1 3 5）、在调里的功能（主 / 下属 / 属、副属和弦等），以及每根弦弹什么（如“6弦 第8品 → C（根音）”），指板图上标出 R / 3 / 5 / 7 和音名，并附横按、闷音、空弦等演奏提示
- **七和弦**开关：三和弦 ↔ 七和弦（maj7、m7、7、m7♭5）
- **练习模式**：节拍器 + 吉他扫弦声，可调 BPM 和每个和弦的拍数，当前和弦高亮，并提示下一个和弦
- 点击任意和弦卡片试听；底部列出该调的 7 个调内和弦和音阶

快捷键：`空格` 开始 / 停止，`⌘R` 重新生成。

## 运行

需要 macOS 13+ 和 Xcode（或 Command Line Tools，`xcode-select --install`）。

```bash
cd ChordPractice

# 直接运行
swift run

# 打包成可双击的 .app（输出到 dist/和弦练习.app）
./build_app.sh

# 运行测试（检查所有调、所有和弦的按法是否正确）
# 只装了 Command Line Tools、没装 Xcode 也能跑
./test.sh
```

也可以用 Xcode 直接打开 `Package.swift`，选择 `ChordPractice` 目标运行。

## 代码结构

| 路径 | 内容 |
|---|---|
| `Sources/ChordCore/Theory.swift` | 音名拼写、调式、和弦性质、罗马数字 |
| `Sources/ChordCore/Progressions.swift` | 进行模板、随机生成（主 → 下属 → 属） |
| `Sources/ChordCore/Guitar.swift` | 开放和弦库 + 可移动横按指型（E 型 / A 型） |
| `Sources/ChordPractice/` | SwiftUI 界面、指板图绘制、声音（系统自带 GM 吉他音色） |
| `Tests/ChordCoreTests/` | 乐理和按法的单元测试 |
