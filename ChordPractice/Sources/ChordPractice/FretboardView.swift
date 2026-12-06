import SwiftUI
import AppKit
import ChordCore

/// 横向的整条指板：上面是 1 弦（高音 E），下面是 6 弦，和六线谱方向一致
struct FretboardView: View {
    /// 淡淡显示的音（整个指板上的音阶音）
    let backgroundNotes: [FretNote]
    /// 重点显示的音（当前把位）
    let notes: [FretNote]
    let highlighted: FretNote?
    /// 特别标出来的音（例如音阶里的和弦音），用青色
    var emphasized: Set<FretNote> = []
    let label: (FretNote) -> String
    var fretCount: Int { PentatonicScale.maxFret }
    var onTap: ((FretNote) -> Void)? = nil
    /// 自定义实心圆的颜色（返回 nil 用默认配色）
    var fill: ((FretNote) -> Color?)? = nil
    /// 用橙色方框圈出来的音（例如刚才弹的和弦按法）
    var played: [FretNote] = []

    var body: some View {
        GeometryReader { proxy in
            let geo = Geometry(size: proxy.size, fretCount: fretCount)
            Canvas { ctx, _ in draw(in: &ctx, geo: geo) }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { value in
                    if let note = hit(value.location, geo: geo) { onTap?(note) }
                })
        }
    }

    struct Geometry {
        let size: CGSize
        let fretCount: Int
        var left: CGFloat { 22 }
        var openX: CGFloat { 38 }
        var nutX: CGFloat { 54 }
        var right: CGFloat { 10 }
        var top: CGFloat { 16 }
        var bottom: CGFloat { 26 }
        var fretWidth: CGFloat { (size.width - nutX - right) / CGFloat(fretCount) }
        var stringGap: CGFloat { (size.height - top - bottom) / 5 }
        var radius: CGFloat { min(fretWidth * 0.36, stringGap * 0.42) }

        func x(fret: Int) -> CGFloat { fret == 0 ? openX : nutX + (CGFloat(fret) - 0.5) * fretWidth }
        func lineX(fret: Int) -> CGFloat { nutX + CGFloat(fret) * fretWidth }
        /// stringIndex 0 = 6 弦，画在最下面
        func y(string: Int) -> CGFloat { top + CGFloat(5 - string) * stringGap }
        func center(_ n: FretNote) -> CGPoint { CGPoint(x: x(fret: n.fret), y: y(string: n.stringIndex)) }
    }

    private func hit(_ p: CGPoint, geo: Geometry) -> FretNote? {
        let candidates = notes + backgroundNotes
        let nearest = candidates.min { a, b in
            hypot(geo.center(a).x - p.x, geo.center(a).y - p.y) < hypot(geo.center(b).x - p.x, geo.center(b).y - p.y)
        }
        guard let n = nearest, hypot(geo.center(n).x - p.x, geo.center(n).y - p.y) <= geo.radius * 1.6 else { return nil }
        return n
    }

    private func draw(in ctx: inout GraphicsContext, geo: Geometry) {
        let ink = Color.primary
        let w = geo.size.width

        // 指板底色
        let board = CGRect(x: geo.nutX, y: geo.y(string: 5) - geo.stringGap * 0.4,
                           width: w - geo.nutX - geo.right, height: geo.stringGap * 5.8)
        ctx.fill(Path(roundedRect: board, cornerRadius: 4), with: .color(Color.brown.opacity(0.12)))

        // 品位记号
        for fret in [3, 5, 7, 9, 15, 17] where fret <= geo.fretCount {
            let c = CGPoint(x: geo.x(fret: fret), y: (geo.y(string: 2) + geo.y(string: 3)) / 2)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(ink.opacity(0.12)))
        }
        if geo.fretCount >= 12 {
            for (a, b) in [(1, 2), (3, 4)] {
                let c = CGPoint(x: geo.x(fret: 12), y: (geo.y(string: a) + geo.y(string: b)) / 2)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(ink.opacity(0.12)))
            }
        }

        // 品丝 + 琴枕
        for fret in 0...geo.fretCount {
            var p = Path()
            p.move(to: CGPoint(x: geo.lineX(fret: fret), y: geo.y(string: 5)))
            p.addLine(to: CGPoint(x: geo.lineX(fret: fret), y: geo.y(string: 0)))
            ctx.stroke(p, with: .color(ink.opacity(fret == 0 ? 0.9 : 0.35)), lineWidth: fret == 0 ? 4 : 1)
            if fret > 0 {
                ctx.draw(Text("\(fret)").font(.system(size: 10)).foregroundColor(.secondary),
                         at: CGPoint(x: geo.x(fret: fret), y: geo.size.height - geo.bottom * 0.4))
            }
        }
        // 琴弦（越低音越粗）
        for s in 0..<6 {
            var p = Path()
            p.move(to: CGPoint(x: geo.openX - 8, y: geo.y(string: s)))
            p.addLine(to: CGPoint(x: w - geo.right, y: geo.y(string: s)))
            ctx.stroke(p, with: .color(ink.opacity(0.55)), lineWidth: 0.6 + CGFloat(5 - s) * 0.25)
            ctx.draw(Text("\(6 - s)").font(.system(size: 10, weight: .medium)).foregroundColor(.secondary),
                     at: CGPoint(x: geo.left * 0.5, y: geo.y(string: s)))
        }

        let r = geo.radius
        let focus = Set(notes)
        // 整个指板上的其他音阶音：淡淡的空心圆
        for n in backgroundNotes where !focus.contains(n) {
            let c = geo.center(n)
            let rr = r * 0.8
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                       with: .color(n.isRoot ? Color.accentColor.opacity(0.6) : ink.opacity(0.3)), lineWidth: 1.2)
            ctx.draw(Text(label(n)).font(.system(size: rr * 0.85)).foregroundColor(.secondary), at: c)
        }
        // 当前把位：实心圆
        for n in notes {
            let c = geo.center(n)
            let fill: Color = self.fill?(n) ?? (n.isRoot ? .accentColor
                : (n.degree.isBlue ? .purple : (emphasized.contains(n) ? .teal : ink.opacity(0.8))))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(fill))
            let text = label(n)
            ctx.draw(Text(text).font(.system(size: r * (text.count > 1 ? 0.8 : 0.95), weight: .bold))
                        .foregroundColor(Color(nsColor: .windowBackgroundColor)), at: c)
        }
        // 和弦按法：橙色圆角方框
        for n in played {
            let c = geo.center(n)
            let rr = r * 1.3
            ctx.stroke(Path(roundedRect: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2), cornerRadius: rr * 0.45),
                       with: .color(.orange), lineWidth: 2.5)
        }
        // 正在弹的音
        if let h = highlighted {
            let c = geo.center(h)
            let rr = r * 1.35
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                       with: .color(.orange), lineWidth: 3)
        }
    }
}
