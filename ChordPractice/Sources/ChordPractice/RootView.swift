import SwiftUI

/// App 里的各个练习模块
enum AppSection: String, CaseIterable, Identifiable {
    case chords, strumming, pentatonic, caged

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chords: return "和弦进行"
        case .strumming: return "扫弦节奏"
        case .pentatonic: return "五声音阶"
        case .caged: return "CAGED 大调音阶"
        }
    }

    var icon: String {
        switch self {
        case .chords: return "square.grid.3x3"
        case .strumming: return "arrow.up.arrow.down"
        case .pentatonic: return "point.3.connected.trianglepath.dotted"
        case .caged: return "rectangle.split.3x1"
        }
    }

    var subtitle: String {
        switch self {
        case .chords: return "和弦进行 · 按法 · 节拍"
        case .strumming: return "节奏型 · 切音 · Shuffle"
        case .pentatonic: return "大调 / 小调 · 五个把位 · 模进"
        case .caged: return "五个和弦形状 · 音阶指型"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .chords: return "1"
        case .strumming: return "2"
        case .pentatonic: return "3"
        case .caged: return "4"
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
    @EnvironmentObject private var strumModel: StrumModel
    @EnvironmentObject private var cagedModel: CagedModel

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<AppSection?>(
                get: { appState.section },
                set: { newValue in
                    // 等这次点击处理完再切换页面，不在表格的鼠标事件和布局过程中途换掉整个右侧内容
                    guard let s = newValue, s != appState.section else { return }
                    DispatchQueue.main.async { appState.section = s }
                }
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
            .safeAreaInset(edge: .bottom) { SoundPicker() }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } detail: {
            switch appState.section {
            case .chords: ContentView()
            case .strumming: StrumView()
            case .pentatonic: ScalePracticeView()
            case .caged: CagedView()
            }
        }
        .navigationTitle(appState.section.title)
        .onChange(of: appState.section) { _ in
            // 切换模块时停止正在进行的练习
            if chordModel.isPlaying { chordModel.stop() }
            if scaleModel.isPlaying { scaleModel.stop() }
            if strumModel.isPlaying { strumModel.stop() }
            if cagedModel.isPlaying { cagedModel.stop() }
        }
    }
}
