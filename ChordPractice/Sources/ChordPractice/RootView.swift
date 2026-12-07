import SwiftUI

/// App 里的各个练习模块
enum AppSection: String, CaseIterable, Identifiable {
    case chords, jam, strumming, pentatonic, caged

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chords: return "和弦进行"
        case .jam: return "即兴 Solo"
        case .strumming: return "扫弦节奏"
        case .pentatonic: return "五声音阶"
        case .caged: return "CAGED 大调音阶"
        }
    }

    var icon: String {
        switch self {
        case .chords: return "square.grid.3x3"
        case .jam: return "guitars"
        case .strumming: return "arrow.up.arrow.down"
        case .pentatonic: return "point.3.connected.trianglepath.dotted"
        case .caged: return "rectangle.split.3x1"
        }
    }

    var subtitle: String {
        switch self {
        case .chords: return "和弦进行 · 按法 · 节拍"
        case .jam: return "乐队伴奏 · 音阶 · 目标音"
        case .strumming: return "节奏型 · 切音 · Shuffle"
        case .pentatonic: return "大调 / 小调 · 五个把位 · 模进"
        case .caged: return "五个和弦形状 · 音阶指型"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .chords: return "1"
        case .jam: return "2"
        case .strumming: return "3"
        case .pentatonic: return "4"
        case .caged: return "5"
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
    @EnvironmentObject private var jamModel: JamModel

    var body: some View {
        // 不用 NavigationSplitView / List：它们底层是 AppKit 的分栏视图和表格，
        // 在某些窗口尺寸下点击切换会触发布局约束死循环导致崩溃。这里用纯 SwiftUI 布局。
        HStack(spacing: 0) {
            sidebar
                .frame(width: 230)
                .background(Color(nsColor: .underPageBackgroundColor).opacity(0.5))
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(appState.section.title)
        .onChange(of: appState.section) { _ in
            // 切换模块时停止正在进行的练习
            if chordModel.isPlaying { chordModel.stop() }
            chordModel.stopAudition()
            if scaleModel.isPlaying { scaleModel.stop() }
            if strumModel.isPlaying { strumModel.stop() }
            if cagedModel.isPlaying { cagedModel.stop() }
            if jamModel.isPlaying { jamModel.stop() }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch appState.section {
        case .chords: ContentView()
        case .jam: JamView()
        case .strumming: StrumView()
        case .pentatonic: ScalePracticeView()
        case .caged: CagedView()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("练习")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.top, 14)
                .padding(.bottom, 2)
            ForEach(AppSection.allCases) { section in
                SidebarRow(section: section, isSelected: section == appState.section) {
                    appState.section = section
                }
            }
            Spacer(minLength: 0)
            SoundPicker()
        }
        .padding(.horizontal, 8)
    }
}

private struct SidebarRow: View {
    let section: AppSection
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: section.icon)
                    .frame(width: 20)
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(section.title)
                        .font(.body.weight(isSelected ? .semibold : .regular))
                    Text(section.subtitle)
                        .font(.caption)
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(isSelected ? Color.accentColor : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
