import SwiftUI
import AppKit

@main
struct ChordPracticeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()
    @StateObject private var model = PracticeModel()
    @StateObject private var scaleModel = ScaleModel()
    @StateObject private var strumModel = StrumModel()
    @StateObject private var cagedModel = CagedModel()
    @StateObject private var jamModel = JamModel()
    @StateObject private var myLicks = MyLicksStore()
    @StateObject private var soundLibrary = SoundLibrary()

    var body: some Scene {
        WindowGroup("吉他练习") {
            RootView()
                .environmentObject(appState)
                .environmentObject(model)
                .environmentObject(scaleModel)
                .environmentObject(strumModel)
                .environmentObject(cagedModel)
                .environmentObject(jamModel)
                .environmentObject(myLicks)
                .environmentObject(soundLibrary)
                .task { soundLibrary.start() }
        }
        // 窗口大小不跟着内容变（避免布局死循环）；最小尺寸在 AppDelegate 里直接设给窗口
        .windowResizability(.automatic)
        .defaultSize(width: 1360, height: 880)
        .commands {
            CommandMenu("练习") {
                Button(isPlaying ? "停止" : "开始练习") { togglePlay() }
                    .keyboardShortcut(.space, modifiers: [])
                Button("重新生成和弦进行") { model.regenerate() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(appState.section != .chords && appState.section != .jam)
                Divider()
                ForEach(AppSection.allCases) { section in
                    Button(section.title) { appState.section = section }
                        .keyboardShortcut(section.shortcut, modifiers: .command)
                }
            }
        }
    }

    private var isPlaying: Bool {
        switch appState.section {
        case .chords: return model.isPlaying
        case .jam: return jamModel.isPlaying
        case .strumming: return strumModel.isPlaying
        case .pentatonic: return scaleModel.isPlaying
        case .caged: return cagedModel.isPlaying
        }
    }

    private func togglePlay() {
        switch appState.section {
        case .chords: model.togglePlay()
        case .jam: jamModel.togglePlay(chordModel: model)
        case .strumming: strumModel.togglePlay(chordModel: model)
        case .pentatonic: scaleModel.togglePlay()
        case .caged: cagedModel.togglePlay()
        }
    }
}

/// 用 `swift run` 直接启动（没有 .app 包）时，也让窗口正常出现在前台
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            for window in NSApp.windows { window.minSize = NSSize(width: 1100, height: 700) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
