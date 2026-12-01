import SwiftUI
import AppKit

@main
struct ChordPracticeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = PracticeModel()

    var body: some Scene {
        WindowGroup("和弦进行练习") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 960, minHeight: 680)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandMenu("练习") {
                Button(model.isPlaying ? "停止" : "开始练习") { model.togglePlay() }
                    .keyboardShortcut(.space, modifiers: [])
                Button("重新生成进行") { model.regenerate() }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}

/// 用 `swift run` 直接启动（没有 .app 包）时，也让窗口正常出现在前台
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
