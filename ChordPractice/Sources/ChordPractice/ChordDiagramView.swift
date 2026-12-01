import SwiftUI
import ChordCore

/// 吉他和弦指板图：竖线是琴弦（左边 6 弦），横线是品丝
struct ChordDiagramView: View {
    let voicing: GuitarVoicing
    var rootPitchClass: Int? = nil
    /// 在高亮（深色）背景上绘制
    var inverted: Bool = false

    private let fretCount = 5

    var body: some View {
        Canvas { ctx, size in
            let ink: Color = inverted ? .white : .primary
            let rootColor: Color = inverted ? .white : .accentColor
            let dotTextColor: Color = inverted ? .accentColor : .white

            let left = size.width * 0.2
            let right = size.width * 0.08
            let top = size.height * 0.15
            let bottom = size.height * 0.04
            let stringGap = (size.width - left - right) / 5
            let fretGap = (size.height - top - bottom) / CGFloat(fretCount)
            let radius = min(stringGap, fretGap) * 0.36
            let base = voicing.baseFret

            func x(_ string: Int) -> CGFloat { left + CGFloat(string) * stringGap }
            func y(row: Int) -> CGFloat { top + (CGFloat(row) + 0.5) * fretGap }

            // 琴弦
            for s in 0..<6 {
                var p = Path()
                p.move(to: CGPoint(x: x(s), y: top))
                p.addLine(to: CGPoint(x: x(s), y: size.height - bottom))
                ctx.stroke(p, with: .color(ink.opacity(0.7)), lineWidth: 1)
            }
            // 品丝
            for f in 0...fretCount {
                var p = Path()
                let yy = top + CGFloat(f) * fretGap
                p.move(to: CGPoint(x: x(0), y: yy))
                p.addLine(to: CGPoint(x: x(5), y: yy))
                let isNut = f == 0 && base == 1
                ctx.stroke(p, with: .color(ink.opacity(isNut ? 1 : 0.5)), lineWidth: isNut ? 4 : 1)
            }
            // 起始品位
            if base > 1 {
                ctx.draw(Text("\(base)fr").font(.system(size: max(9, fretGap * 0.38))).foregroundColor(ink),
                         at: CGPoint(x: left * 0.45, y: y(row: 0)))
            }
            // 横按
            if let barre = voicing.barre {
                let row = barre.fret - base
                let rect = CGRect(x: x(barre.fromString) - radius, y: y(row: row) - radius,
                                  width: x(barre.toString) - x(barre.fromString) + radius * 2,
                                  height: radius * 2)
                ctx.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(ink))
            }
            // 每根弦的标记
            let markerY = top * 0.5
            let fontSize = max(8, radius * 1.3)
            for (s, fret) in voicing.frets.enumerated() {
                guard let fret else {
                    ctx.draw(Text("×").font(.system(size: fontSize * 1.2, weight: .medium)).foregroundColor(ink),
                             at: CGPoint(x: x(s), y: markerY))
                    continue
                }
                let pc = (GuitarVoicing.openStringMIDI[s] + fret) % 12
                let isRoot = pc == rootPitchClass
                if fret == 0 {
                    let r = radius * 0.7
                    let circle = Path(ellipseIn: CGRect(x: x(s) - r, y: markerY - r, width: r * 2, height: r * 2))
                    ctx.stroke(circle, with: .color(isRoot ? rootColor : ink), lineWidth: isRoot ? 2 : 1.2)
                    continue
                }
                let row = fret - base
                guard row >= 0, row < fretCount else { continue }
                let center = CGPoint(x: x(s), y: y(row: row))
                let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                 width: radius * 2, height: radius * 2))
                ctx.fill(dot, with: .color(isRoot ? rootColor : ink))
                if isRoot {
                    ctx.draw(Text("R").font(.system(size: fontSize * 0.85, weight: .bold)).foregroundColor(dotTextColor),
                             at: center)
                }
            }
        }
        .accessibilityLabel("和弦按法 \(voicing.tabString)")
    }
}
