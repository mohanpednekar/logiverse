import PuzzleCore
import SwiftUI

/// Expedition: the puzzle planets as one cosmos to cross. Five star systems sit on a map that
/// pans and pinches; the ship travels to any planet in a charted system, and each planet has a
/// short run of landing sites (seeded puzzles that open in order). Landing on enough sites in
/// a system charts the jump to the next. The route rules live in `Expedition` (PuzzleCore).
///
/// Haptics: panning, zooming, choosing a planet and travelling to it are navigation and play
/// nothing. Landing on a site starts a game (`confirm`, through `playGame`), and a solve that
/// charts a new system is an `unlock` (in `GameModel.commit`).
struct ExpeditionView: View {
    let onClose: () -> Void

    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: PuzzleKind?
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1

    private static let zoomRange: ClosedRange<CGFloat> = 0.5...1.6

    private var scale: CGFloat { Self.clamp(zoom * pinch) }

    private static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, zoomRange.lowerBound), zoomRange.upperBound)
    }

    var body: some View {
        let location = store.expeditionLocation
        ScrollViewReader { proxy in
            ScrollView([.horizontal, .vertical]) {
                CosmosMap(scale: scale, ship: location, selected: selected,
                          openSystems: store.expeditionOpenSystems,
                          progress: { store.solvedLevels(in: Expedition.packID(for: $0)).count },
                          isOpen: { store.isExpeditionOpen($0) }) { kind in
                    choose(kind, proxy: proxy)
                }
            }
            .scrollIndicators(.hidden)
            .simultaneousGesture(
                MagnifyGesture()
                    .updating($pinch) { value, state, _ in state = value.magnification }
                    .onEnded { value in zoom = Self.clamp(zoom * value.magnification) }
            )
            .onAppear {
                if selected == nil { selected = location }
                // Let the map lay out before scrolling to the ship.
                DispatchQueue.main.async { proxy.scrollTo(location, anchor: .center) }
            }
        }
        .background { CosmosBackdropColor() }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let selected {
                panel(for: selected)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: selected)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 12) {
            // Leaving the map is navigation: no haptic.
            Button(action: onClose) {
                Label("Planets", systemImage: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(Theme.panel, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.panelStroke))
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("expedition-close")
            VStack(alignment: .leading, spacing: 0) {
                Text("Expedition")
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Text("\(store.expeditionSitesSolved) of \(Expedition.totalSites) sites explored")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            // Zooming is navigation: no haptic.
            HStack(spacing: 0) {
                zoomButton("minus.magnifyingglass", label: "Zoom out", by: 1 / 1.25)
                zoomButton("plus.magnifyingglass", label: "Zoom in", by: 1.25)
            }
            .background(Theme.panel, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.panelStroke))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.85))
    }

    private func zoomButton(_ symbol: String, label: String, by factor: CGFloat) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { zoom = Self.clamp(zoom * factor) }
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(width: 40, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    private func panel(for kind: PuzzleKind) -> some View {
        let packID = Expedition.packID(for: kind)
        let policy = purchases.policy(for: store)
        return PlanetPanel(
            kind: kind,
            isOpen: store.isExpeditionOpen(kind),
            solved: store.solvedLevels(in: packID),
            sitesNeeded: sitesNeeded(to: kind),
            siteOpen: { store.isExpeditionSiteOpen(PackLevelRef(packID: packID, index: $0)) },
            needsUnlock: { !policy.access(to: Expedition.siteDifficulties[$0]).isPlayable },
            onLand: { index in play(.expedition(PackLevelRef(packID: packID, index: index))) },
            onClose: { selected = nil }
        )
    }

    /// For a planet in an uncharted system: how many more sites the system before it needs.
    private func sitesNeeded(to kind: PuzzleKind) -> (count: Int, system: Expedition.StarSystem)? {
        guard let index = Expedition.systemIndex(of: kind), index > 0, !store.isExpeditionOpen(kind) else { return nil }
        let previous = index - 1
        let solved = Expedition.sitesSolved(inSystem: previous) { store.solvedLevels(in: $0) }
        return (max(1, Expedition.sitesToChartNextSystem - solved), Expedition.systems[previous])
    }

    /// Choosing a planet shows its sites; a charted one is also where the ship travels.
    /// Both are navigation: no haptic.
    private func choose(_ kind: PuzzleKind, proxy: ScrollViewProxy) {
        selected = kind
        store.travel(to: kind)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6)) { proxy.scrollTo(kind, anchor: .center) }
    }
}

/// The deep space behind the map, filling the screen beyond the map's edges.
private struct CosmosBackdropColor: View {
    var body: some View {
        LinearGradient(colors: [Theme.spaceTop.opacity(0.7), Theme.space], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

// MARK: - The map

extension Expedition.StarSystem {
    /// A system takes the colour of its first planet.
    var color: Color { kinds.first?.color ?? .purple }
}

private struct CosmosMap: View {
    let scale: CGFloat
    let ship: PuzzleKind
    let selected: PuzzleKind?
    let openSystems: Int
    let progress: (PuzzleKind) -> Int
    let isOpen: (PuzzleKind) -> Bool
    let onTap: (PuzzleKind) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func point(_ p: Expedition.MapPoint) -> CGPoint {
        CGPoint(x: p.x * scale, y: p.y * scale)
    }

    private var planetSize: CGFloat { min(max(48 * scale, 30), 72) }

    var body: some View {
        ZStack {
            CosmosCanvas(scale: scale, openSystems: openSystems)
                .accessibilityHidden(true)
            ForEach(Array(Expedition.systems.enumerated()), id: \.element.id) { index, system in
                StarLabel(system: system, isOpen: index < openSystems)
                    .position(x: system.center.x * scale, y: system.center.y * scale + 34 * max(scale, 0.7))
            }
            ForEach(Expedition.kinds) { kind in
                PlanetMarker(kind: kind, solved: progress(kind), isOpen: isOpen(kind),
                             isSelected: selected == kind, size: planetSize) { onTap(kind) }
                    .id(kind)
                    .position(point(Expedition.position(of: kind)))
            }
            ShipMarker(size: planetSize * 0.5)
                .position(shipPoint)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: ship)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(width: Expedition.mapWidth * scale, height: Expedition.mapHeight * scale)
    }

    /// The ship hovers just above and to the side of the planet it's at.
    private var shipPoint: CGPoint {
        let p = point(Expedition.position(of: ship))
        return CGPoint(x: p.x + planetSize * 0.62, y: p.y - planetSize * 0.62)
    }
}

/// The painted layer of the map: nebulae, stars, the route and the orbits. Drawn once per
/// zoom level, with no animation, so it stays cheap on any iPhone.
private struct CosmosCanvas: View {
    let scale: CGFloat
    let openSystems: Int

    private struct Star {
        let x: Double, y: Double, r: Double, alpha: Double
    }

    private static let stars: [Star] = {
        var rng = SeededRandom(seed: 0x45_58_50_44)  // "EXPD"
        return (0..<420).map { _ in
            Star(x: rng.unit(), y: rng.unit(), r: 0.4 + rng.unit() * 1.3, alpha: 0.25 + rng.unit() * 0.65)
        }
    }()

    var body: some View {
        Canvas { ctx, size in
            let systems = Expedition.systems
            func at(_ p: Expedition.MapPoint) -> CGPoint { CGPoint(x: p.x * scale, y: p.y * scale) }

            // Nebulae: a soft glow of each system's colour, dimmer until it is charted.
            for (index, system) in systems.enumerated() {
                let c = at(system.center)
                let radius = 340 * scale
                let strength = index < openSystems ? 0.30 : 0.12
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)),
                         with: .radialGradient(Gradient(colors: [system.color.opacity(strength), .clear]),
                                               center: c, startRadius: 0, endRadius: radius))
            }

            // Background stars.
            for star in Self.stars {
                let rect = CGRect(x: star.x * size.width, y: star.y * size.height, width: star.r * 2, height: star.r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(star.alpha)))
            }

            // The route between systems: lit once charted, a faint dashed line ahead.
            for index in systems.indices.dropLast() {
                var path = Path()
                let a = at(systems[index].center), b = at(systems[index + 1].center)
                let mid = CGPoint(x: (a.x + b.x) / 2 + (index.isMultiple(of: 2) ? -60 : 60) * scale, y: (a.y + b.y) / 2)
                path.move(to: a)
                path.addQuadCurve(to: b, control: mid)
                if index + 1 < openSystems {
                    ctx.stroke(path, with: .color(Theme.hint.opacity(0.25)), style: StrokeStyle(lineWidth: 8 * scale, lineCap: .round))
                    ctx.stroke(path, with: .color(Theme.hint.opacity(0.85)), style: StrokeStyle(lineWidth: 2.2 * scale, lineCap: .round))
                } else {
                    ctx.stroke(path, with: .color(.white.opacity(0.22)),
                               style: StrokeStyle(lineWidth: 1.6 * scale, lineCap: .round, dash: [6 * scale, 8 * scale]))
                }
            }

            // Orbits and suns.
            for (index, system) in systems.enumerated() {
                let c = at(system.center)
                let open = index < openSystems
                for ring in [Expedition.orbitRadius, Expedition.orbitRadius + 28] {
                    let r = ring * scale
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                               with: .color(.white.opacity(open ? 0.10 : 0.05)), lineWidth: 1)
                }
                let glow = 46 * scale
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - glow, y: c.y - glow, width: glow * 2, height: glow * 2)),
                         with: .radialGradient(Gradient(colors: [Color.white.opacity(open ? 0.9 : 0.35),
                                                                 system.color.opacity(open ? 0.55 : 0.2), .clear]),
                                               center: c, startRadius: 0, endRadius: glow))
                let core = 9 * scale
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - core, y: c.y - core, width: core * 2, height: core * 2)),
                         with: .color(.white.opacity(open ? 1 : 0.5)))
            }
        }
    }
}

private struct StarLabel: View {
    let system: Expedition.StarSystem
    let isOpen: Bool

    var body: some View {
        HStack(spacing: 4) {
            if !isOpen { Image(systemName: "lock.fill").font(.caption2) }
            Text(system.name.uppercased())
                .font(.caption2.weight(.heavy))
                .tracking(1.5)
        }
        .foregroundStyle(.white.opacity(isOpen ? 0.85 : 0.45))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.black.opacity(0.35), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(system.name) system\(isOpen ? "" : ", not charted yet")")
    }
}

private struct PlanetMarker: View {
    let kind: PuzzleKind
    let solved: Int
    let isOpen: Bool
    let isSelected: Bool
    let size: CGFloat
    let action: () -> Void

    private var total: Int { Expedition.siteDifficulties.count }

    var body: some View {
        Button(action: action) {
            ZStack {
                // Progress around the planet: one arc per site landed on.
                Circle()
                    .stroke(.white.opacity(0.12), lineWidth: 3)
                    .frame(width: size + 12, height: size + 12)
                Circle()
                    .trim(from: 0, to: CGFloat(solved) / CGFloat(max(total, 1)))
                    .stroke(kind.color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: size + 12, height: size + 12)
                if isSelected {
                    Circle()
                        .strokeBorder(.white.opacity(0.9), lineWidth: 2)
                        .frame(width: size + 22, height: size + 22)
                }
                PlanetDot(kind: kind, size: size)
                    .saturation(isOpen ? 1 : 0.25)
                    .opacity(isOpen ? 1 : 0.55)
                if !isOpen {
                    Image(systemName: "lock.fill")
                        .font(.system(size: size * 0.28, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .offset(x: size * 0.36, y: size * 0.36)
                }
            }
            .frame(width: size + 24, height: size + 24)
            .overlay(alignment: .top) {
                Text(kind.planetName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isOpen ? kind.color : .white.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(width: 120)
                    .shadow(color: .black.opacity(0.8), radius: 2)
                    .offset(y: size + 22)
                    .allowsHitTesting(false)
            }
            .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(kind.planetName), \(kind.displayName)")
        .accessibilityValue(isOpen ? "\(solved) of \(total) sites explored" : "Not charted yet")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("expedition-planet-\(kind.rawValue)")
    }
}

private struct ShipMarker: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "location.north.fill")
            .font(.system(size: size, weight: .black))
            .foregroundStyle(.white)
            .rotationEffect(.degrees(35))
            .shadow(color: Theme.hint.opacity(0.9), radius: size * 0.4)
    }
}

// MARK: - A planet's sites

private struct PlanetPanel: View {
    let kind: PuzzleKind
    let isOpen: Bool
    let solved: Set<Int>
    let sitesNeeded: (count: Int, system: Expedition.StarSystem)?
    let siteOpen: (Int) -> Bool
    /// Whether a site's difficulty needs Plus (landing then shows what unlocks it).
    let needsUnlock: (Int) -> Bool
    let onLand: (Int) -> Void
    let onClose: () -> Void

    private var sites: Range<Int> { Expedition.siteDifficulties.indices }

    /// The first open site not landed on yet: the one the big button lands on.
    private var nextSite: Int? { sites.first { !solved.contains($0) && siteOpen($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PlanetDot(kind: kind, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(kind.planetName)
                        .font(.headline)
                        .foregroundStyle(kind.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(kind.displayName) · \(Expedition.system(of: kind)?.name ?? "") system")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                // Closing the panel is navigation: no haptic.
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 30, height: 30)
                        .background(Theme.panel, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Close")
            }

            if isOpen {
                Text(kind.tagline)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    ForEach(sites, id: \.self) { index in site(index) }
                }
                if let next = nextSite {
                    Button { onLand(next) } label: {
                        Label("Land on site \(next + 1)", systemImage: "arrow.down.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(kind.color.opacity(0.9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("expedition-land")
                } else if solved.count >= sites.count {
                    Label("Every site explored", systemImage: "rosette")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(kind.color)
                }
            } else if let needed = sitesNeeded {
                Label("Land on \(needed.count) more \(needed.count == 1 ? "site" : "sites") in the \(needed.system.name) system to chart a route here.",
                      systemImage: "location.north.line")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let credit = kind.credit {
                Text(credit)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: 560)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(kind.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.panelStroke))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .accessibilityIdentifier("expedition-panel")
    }

    private func site(_ index: Int) -> some View {
        let difficulty = Expedition.siteDifficulties[index]
        let done = solved.contains(index)
        let open = siteOpen(index)
        let plus = open && !done && needsUnlock(index)
        return Button { onLand(index) } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(done ? kind.color : Theme.panel)
                        .overlay(Circle().strokeBorder(open ? kind.color.opacity(0.8) : Theme.panelStroke))
                    if done {
                        Image(systemName: "checkmark").font(.caption.weight(.heavy))
                    } else if !open {
                        Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.white.opacity(0.5))
                    } else if plus {
                        Image(systemName: "sparkles").font(.caption.weight(.bold))
                    } else {
                        Text("\(index + 1)").font(.subheadline.weight(.bold))
                    }
                }
                .frame(width: 36, height: 36)
                Text(plus ? "Infinity" : difficulty.displayName)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(open ? 0.8 : 0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressableStyle())
        // A site later on the route can't be pressed yet; one behind Plus opens what unlocks it.
        .disabled(!open)
        .accessibilityLabel("Site \(index + 1), \(difficulty.displayName)")
        .accessibilityValue(done ? "Explored" : !open ? "Locked" : plus ? "Needs Infinity" : "Open")
        .accessibilityIdentifier("expedition-site-\(index + 1)")
    }
}
