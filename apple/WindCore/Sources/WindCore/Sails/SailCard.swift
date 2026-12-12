import SwiftUI

/// The Sail Replays card (docs/design/sail-replays/HANDOFF.md §1–2) as one Canvas, drawn on the
/// 1080 grid and scaled to whatever frame it gets. `time` is seconds into the 14 s replay; the
/// default (14) is the still, so the share PNG and the MP4's last frame are the same drawing.
///
///     SailCard(model: SailCardModel(track))                 // still
///     SailCard(model: model, time: t)                       // replay frame (TimelineView / exporter)
///
/// Port of web/lib/sailcard.js `cardSVG` + lib/replay.js; compare with
/// docs/design/sail-replays/reference/renders/Sail-Card.png and reference/sail-replay-1080.mp4.
public struct SailCard: View {
    public let model: SailCardModel
    public let time: Double

    public init(model: SailCardModel, time: Double = SailCardLayout.duration) {
        self.model = model
        self.time = time
    }

    static let ground = Color(hex: "#0B0E12"), hair = Color(hex: "#2A2F36"), ink = Color.white
    static let body = Color(hex: "#C7CED8"), sec = Color(hex: "#9AA4B1"), dis = Color(hex: "#5C6B7A")
    static let gybe = Color(hex: "#EC5A2A")
    static let land = Color(hex: "#171C23"), coastline = Color(hex: "#323A45")

    static func speed(_ kt: Double) -> Color {
        let (r, g, b) = SailMath.speedRGB(kt)
        return Color(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
    }

    public var body: some View {
        let F = model.frame(at: time)
        Canvas { ctx, size in
            let k = size.width / SailCardLayout.size
            ctx.scaleBy(x: k, y: k)
            draw(&ctx, F)
        } symbols: {
            BrandMark(size: 44).tag("icon")
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    var accessibilityText: String {
        let s = model.sail
        let who = [s.user, s.boat].compactMap { $0 }.joined(separator: ", ")
        return "Sail Replay: \(who). \(model.header). \(fmt1(s.stats.dist)) nautical miles, top speed \(fmt1(s.stats.top)) knots, \(s.stats.mins) minutes"
            + (s.stats.tacks.map { ", \($0) tacks, \(s.stats.gybes ?? 0) gybes" } ?? "")
    }

    // MARK: drawing

    func text(_ s: String, size: CGFloat, weight: Font.Weight, rounded: Bool = false, color: Color, tracking: CGFloat = 0) -> Text {
        Text(s).font(.system(size: size, weight: weight, design: rounded ? .rounded : .default))
            .foregroundStyle(color).tracking(tracking)
    }

    enum Align { case leading, center, trailing }

    /// Draw text with its first baseline at `y` (SVG `<text>` semantics), anchored left/centre/right at `x`.
    func put(_ ctx: inout GraphicsContext, _ t: Text, x: CGFloat, y: CGFloat, _ align: Align = .leading) {
        let r = ctx.resolve(t)
        let big = CGSize(width: 4000, height: 400)
        let size = r.measure(in: big)
        let base = r.firstBaseline(in: big)
        let dx: CGFloat = align == .leading ? 0 : (align == .center ? size.width / 2 : size.width)
        ctx.draw(r, in: CGRect(x: x - dx, y: y - base, width: size.width, height: size.height))
    }

    func line(_ a: CGPoint, _ b: CGPoint) -> Path { var p = Path(); p.move(to: a); p.addLine(to: b); return p }

    /// Land behind the track (web `shoreSVG`): rings filled nonzero plus a 1.5 px same-colour stroke to
    /// hide chart-cell seams, then the 2 px coastline; clipped to the shore band and faded over its top
    /// and bottom 14 %. The whole layer follows the furniture fade.
    func drawShore(_ ctx: inout GraphicsContext, opacity: Double) {
        guard !model.land.isEmpty || !model.coast.isEmpty else { return }
        let band = SailCardLayout.shoreBand, f = SailCardLayout.shoreFade
        func path(_ ls: [[CGPoint]], close: Bool) -> Path {
            var p = Path()
            for l in ls where !l.isEmpty {
                p.move(to: l[0])
                for q in l.dropFirst() { p.addLine(to: q) }
                if close { p.closeSubpath() }
            }
            return p
        }
        ctx.drawLayer { l in
            l.opacity = opacity
            l.clip(to: Path(band))
            l.clipToLayer { m in
                let fade = Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white, location: f),
                                            .init(color: .white, location: 1 - f), .init(color: .white.opacity(0), location: 1)])
                m.fill(Path(band), with: .linearGradient(fade, startPoint: CGPoint(x: 0, y: band.minY), endPoint: CGPoint(x: 0, y: band.maxY)))
            }
            if !model.land.isEmpty {
                let p = path(model.land, close: true)
                l.fill(p, with: .color(Self.land), style: FillStyle(eoFill: false))
                l.stroke(p, with: .color(Self.land), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
            if !model.coast.isEmpty {
                l.stroke(path(model.coast, close: false), with: .color(Self.coastline), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    // swiftlint:disable:next function_body_length
    func draw(_ ctx: inout GraphicsContext, _ F: SailFrame) {
        let L = SailCardLayout.self, s = model.sail, P = model.xy, pts = s.pts
        let W = L.size, pad = L.pad
        ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: W)), with: .color(Self.ground))
        drawShore(&ctx, opacity: F.furniture)

        // Header: date · time · venue, lockup right. Text baselines sit at the SVG y values.
        put(&ctx, text(model.header, size: 26, weight: .semibold, color: Self.sec), x: pad, y: pad + 26, .leading)
        let lockX = W - pad - 44 - 14 - 182
        ctx.drawLayer { l in
            l.translateBy(x: lockX, y: pad - 6)
            if let icon = l.resolveSymbol(id: "icon") { l.draw(icon, in: CGRect(x: 0, y: 0, width: 44, height: 44)) }
        }
        let word = text("Wind", size: 32, weight: .heavy, rounded: true, color: Self.ink, tracking: -0.96)
            + text(" Watch", size: 32, weight: .medium, rounded: true, color: Self.sec, tracking: -0.96)
        put(&ctx, word, x: lockX + 58, y: pad - 6 + 33, .leading)

        // Identity: username · class · number (number only when set).
        var ident = Text("")
        if let u = s.user { ident = ident + text(u, size: 48, weight: .heavy, rounded: true, color: Self.ink, tracking: -1.44) }
        if let b = s.boat { ident = ident + text((s.user == nil ? "" : "  ") + b, size: 30, weight: .semibold, color: Self.sec) }
        if let no = s.no, s.user != nil || s.boat != nil { ident = ident + text("  · \(no)", size: 30, weight: .medium, color: Self.dis) }
        put(&ctx, ident, x: pad - 2, y: L.idY + 46, .leading)
        if let live = F.live {
            put(&ctx, text(live, size: 30, weight: .semibold, color: Self.body).monospacedDigit(), x: W - pad, y: L.idY + 46, .trailing)
        }

        // Furniture: 500 m scale, N, wind TO-arrow + station range. Fades in over 0.5 s.
        ctx.drawLayer { l in
            l.opacity = F.furniture
            let bar = 500 * model.scale, nx = pad + 10, ny = L.trackBot - 10
            let st = StrokeStyle(lineWidth: 2)
            l.stroke(line(CGPoint(x: nx, y: ny), CGPoint(x: nx + bar, y: ny)), with: .color(Self.sec), style: st)
            l.stroke(line(CGPoint(x: nx, y: ny - 6), CGPoint(x: nx, y: ny + 6)), with: .color(Self.sec), style: st)
            l.stroke(line(CGPoint(x: nx + bar, y: ny - 6), CGPoint(x: nx + bar, y: ny + 6)), with: .color(Self.sec), style: st)
            put(&l, text("500 m", size: 18, weight: .semibold, color: Self.sec), x: nx + bar / 2, y: ny - 10, .center)
            var north = Path()
            north.move(to: CGPoint(x: 0, y: -16)); north.addLine(to: CGPoint(x: 8, y: 10)); north.addLine(to: CGPoint(x: 0, y: 5)); north.addLine(to: CGPoint(x: -8, y: 10)); north.closeSubpath()
            l.fill(north.offsetBy(dx: W - pad - 22, dy: L.trackTop + 16), with: .color(Self.sec))
            put(&l, text("N", size: 16, weight: .bold, color: Self.sec), x: W - pad - 22, y: L.trackTop + 16 + 30, .center)
            if let w = s.wind, let label = model.windLine {
                var arrow = Path()
                arrow.move(to: CGPoint(x: 0, y: -18)); arrow.addLine(to: CGPoint(x: 11, y: 18)); arrow.addLine(to: CGPoint(x: 0, y: 10)); arrow.addLine(to: CGPoint(x: -11, y: 18)); arrow.closeSubpath()
                let rot = CGAffineTransform(rotationAngle: (w.dir + 180) * .pi / 180)
                    .concatenating(CGAffineTransform(translationX: W - pad - 22, y: L.trackTop + 96))
                l.fill(arrow.applying(rot), with: .color(Self.ink))
                put(&l, text(label, size: 22, weight: .semibold, color: Self.body), x: W - pad - 44, y: L.trackTop + 102, .trailing)
            }
        }

        // Track: 13 px ground halo pass, then 7 px speed-coloured segments, in order.
        let n = F.drawn
        if n > 0 {
            for i in 0..<n {
                ctx.stroke(line(P[i], P[i + 1]), with: .color(Self.ground), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            }
            for i in 0..<n {
                ctx.stroke(line(P[i], P[i + 1]), with: .color(Self.speed(model.segmentKt[i])), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
        }
        for (d, on) in zip(model.dots, F.dotsShown) where on {
            let c = P[d.index]
            let r = CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16)
            ctx.fill(Path(ellipseIn: r), with: .color(d.gybe ? Self.gybe : Self.ink))
            ctx.stroke(Path(ellipseIn: r), with: .color(Self.ground), lineWidth: 3)
        }
        if F.showTop {
            let m = P[model.topIndex]
            let r = CGRect(x: m.x - 9, y: m.y - 9, width: 18, height: 18)
            ctx.fill(Path(ellipseIn: r), with: .color(Self.ground))
            ctx.stroke(Path(ellipseIn: r), with: .color(Self.ink), lineWidth: 3)
            ctx.stroke(line(CGPoint(x: m.x - 7, y: m.y - 7), CGPoint(x: m.x - 116, y: m.y - 86)), with: .color(Self.ink.opacity(0.7)), lineWidth: 2)
            let label = text(fmt1(s.max.kt), size: 30, weight: .heavy, rounded: true, color: Self.ink)
                + text(" kt top", size: 20, weight: .semibold, color: Self.sec)
            put(&ctx, label, x: m.x - 120, y: m.y - 96, .trailing)
        }
        if let b = F.boat {
            ctx.drawLayer { l in
                l.translateBy(x: P[b].x, y: P[b].y)
                let r = CGRect(x: -11, y: -11, width: 22, height: 22)
                l.fill(Path(ellipseIn: r), with: .color(Self.ink))
                l.stroke(Path(ellipseIn: r), with: .color(Self.ground), lineWidth: 3)
                l.rotate(by: .degrees(F.heading))
                var h = Path(); h.move(to: CGPoint(x: 0, y: -20)); h.addLine(to: CGPoint(x: 5, y: -9)); h.addLine(to: CGPoint(x: -5, y: -9)); h.closeSubpath()
                l.fill(h, with: .color(Self.ink))
            }
        }

        // Speed trace: hairline, SPEED + range, 3 px segments, maneuver ticks, playhead.
        ctx.stroke(line(CGPoint(x: pad, y: L.traceBot), CGPoint(x: W - pad, y: L.traceBot)), with: .color(Self.hair), lineWidth: 1.5)
        put(&ctx, text("SPEED", size: 16, weight: .bold, color: Self.sec, tracking: 1.28), x: pad, y: L.traceTop - 6, .leading)
        put(&ctx, text(model.traceRange, size: 16, weight: .semibold, color: Self.dis), x: W - pad, y: L.traceTop - 6, .trailing)
        if n > 0 {
            for i in 0..<n {
                ctx.stroke(line(CGPoint(x: model.traceX(i), y: model.traceY(pts[i][2])), CGPoint(x: model.traceX(i + 1), y: model.traceY(pts[i + 1][2]))),
                           with: .color(Self.speed(model.segmentKt[i])), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
        for (d, on) in zip(model.dots, F.dotsShown) where on {
            let x = model.traceX(d.index)
            ctx.stroke(line(CGPoint(x: x, y: L.traceTop - 2), CGPoint(x: x, y: L.traceTop + 8)), with: .color(d.gybe ? Self.gybe : Self.ink), lineWidth: 2)
        }
        if let x = F.playhead {
            ctx.stroke(line(CGPoint(x: x, y: L.traceTop), CGPoint(x: x, y: L.traceBot)), with: .color(Self.ink), lineWidth: 2)
        }

        // Stats: hairline, five-tile grid (three for sails without maneuvers), counters step.
        ctx.stroke(line(CGPoint(x: pad, y: L.statsY - 22), CGPoint(x: W - pad, y: L.statsY - 22)), with: .color(Self.hair), lineWidth: 1.5)
        let cw = (W - 2 * pad) / 5
        for (k, tile) in model.tiles.enumerated() {
            let x = (pad + Double(k) * cw).rounded()
            put(&ctx, text(tile.label, size: 18, weight: .bold, color: Self.sec, tracking: 1.44), x: x, y: L.statsY + 18, .leading)
            var v = text(F.values[tile.id] ?? "", size: 52, weight: .heavy, rounded: true, color: Self.ink, tracking: -1.04).monospacedDigit()
            if !tile.unit.isEmpty { v = v + text(" " + tile.unit, size: 22, weight: .semibold, color: Self.sec) }
            put(&ctx, v, x: x, y: L.statsY + 72, .leading)
        }
    }
}

#if DEBUG
#Preview("SailCard · still · 1080") {
    if let t = try? SailTrack.load(fixture: "sail-7Q2K") {
        SailCard(model: SailCardModel(t)).frame(width: 1080, height: 1080)
    }
}

#Preview("SailCard · still · 360") {
    if let t = try? SailTrack.load(fixture: "sail-7Q2K") {
        SailCard(model: SailCardModel(t)).frame(width: 360, height: 360)
    }
}

#Preview("SailCard · replay · 6 s") {
    if let t = try? SailTrack.load(fixture: "sail-7Q2K") {
        SailCard(model: SailCardModel(t), time: 6).frame(width: 360, height: 360)
    }
}
#endif
