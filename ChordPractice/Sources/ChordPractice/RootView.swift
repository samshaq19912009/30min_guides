import SwiftUI

/// App 里的各个练习模块
enum AppSection: String, CaseIterable, Identifiable {
    case chords, pentatonic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chords: return "和弦进行"
        case .pentatonic: return "五声音阶"
        }
    }

    var icon: String {
        switch self {
        case .chords: return "square.grid.3x3"
        case .pentatonic: return "point.3.connected.trianglepath.dotted"
        }
    }

    var subtitle: String {
        switch self {
        case .chords: return "和弦进行 · 按法 · 节拍"
        case .pentatonic: return "大调 / 小调 · 五个把位"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .chords: return "1"
        case .pentatonic: return "2"
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var section: AppSection = .chords
}

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var chordModel: PracticeModel
    @EnvironmentObject private var scaleModel: ScaleModel

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<AppSection?>(
                get: { appState.section },
                set: { if let s = $0 { appState.section = s } }
            )) {
                Section("练习") {
                    ForEach(AppSection.allCases) { section in
                        VStack(alignment: .leading, spacing: 2) {
                            Label(section.title, systemImage: section.icon)
                            Text(section.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 26)
                        }
                        .padding(.vertical, 2)
                        .tag(section)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
        } detail: {
            switch appState.section {
            case .chords: ContentView()
            case .pentatonic: ScalePracticeView()
            }
        }
        .navigationTitle(appState.section.title)
        .onChange(of: appState.section) { _ in
            // 切换模块时停止正在进行的练习
            if chordModel.isPlaying { chordModel.stop() }
            if scaleModel.isPlaying { scaleModel.stop() }
        }
    }
}
