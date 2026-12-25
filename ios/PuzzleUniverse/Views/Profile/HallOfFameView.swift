import PuzzleCore
import SwiftUI

/// A personal cabinet, never a mock global leaderboard. Only stored/derived
/// earned discoveries, actual achievements, and verified League results appear.
struct HallOfFameView: View {
    @Environment(ProgressStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var detail: JourneyHonor?

    private let orders: [JourneyHonor.Kind] = [
        .exclusiveSet, .prestigeHonor, .cosmosTrophy, .cosmicTitle, .animatedTheme,
        .galaxyTheme, .hiddenDestination, .badge, .chartFragment, .boardSkin, .relic, .relicFragment
    ]

    private func rarity(_ honor: JourneyHonor) -> Int { orders.firstIndex(of: honor.kind) ?? orders.count }

    var body: some View {
        let honors = store.journeyHonors.sorted {
            rarity($0) == rarity($1) ? $0.id < $1.id : rarity($0) < rarity($1)
        }
        let earnedAchievements = Achievements.all.filter { store.achievements.isEarned($0.id) }
        let trophies = store.league.results.filter {
            $0.version != .weeklyScored && $0.rank > 0 && $0.rank <= 3 && ($0.rankedPopulation ?? 0) >= $0.rank && $0.leftLeague != true
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let title = honors.first(where: { $0.id == store.settings.journeyTitle && $0.kind == .cosmicTitle }) {
                    Text(title.name).font(.title3.weight(.heavy)).foregroundStyle(.mint)
                }
                if let centerpiece = honors.first {
                    Button { detail = centerpiece } label: {
                        VStack(spacing: 10) {
                            HonorEmblem(honor: centerpiece, size: 128)
                            Text(centerpiece.name).font(.title2.weight(.heavy))
                            Text(centerpiece.origin).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 26))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hall-centerpiece")
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(.purple)
                        Text("Your first discovery awaits").font(.headline)
                    }
                    .frame(maxWidth: .infinity).padding(30)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 24))
                }
                if let weekly = store.league.weeklyHonors, !weekly.trophies.isEmpty {
                    SectionTitle(text: "Singularity")
                    HStack {
                        Label("\(weekly.crowns) Crowns", systemImage: "crown.fill")
                        Spacer()
                        Label("\(weekly.halos) Halos", systemImage: "circle.dotted")
                        Spacer()
                        Label("\(weekly.orbits) Orbits", systemImage: "orbit")
                    }.font(.caption.weight(.medium)).accessibilityIdentifier("hall-singularity-counts")
                }
                ForEach(orders, id: \.self) { kind in
                    let items = honors.filter { $0.kind == kind }
                    if !items.isEmpty {
                        SectionTitle(text: kind.displayTitle)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 170 : 104), spacing: 12)], spacing: 12) {
                            ForEach(items) { honor in
                                Button { detail = honor } label: {
                                    VStack(spacing: 7) {
                                        HonorEmblem(honor: honor, size: 54)
                                        Text(honor.name).font(.caption.weight(.semibold))
                                            .multilineTextAlignment(.center).lineLimit(2)
                                        if honor.id.hasPrefix("honor.v1.league.trophy.") {
                                            Text(honor.origin).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                        }
                                        if isEquipped(honor) {
                                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.mint)
                                                .accessibilityLabel("Equipped")
                                        }
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 104)
                                    .padding(6)
                                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("honor-\(honor.id)")
                            }
                        }
                    }
                }
                if !trophies.isEmpty {
                    SectionTitle(text: "League trophies")
                    ForEach(Array(trophies.reversed()), id: \.week) { result in
                        HStack {
                            Image(systemName: "trophy.fill").foregroundStyle(.yellow)
                            Text(result.league.displayName)
                            Spacer()
                            Text("#\(result.rank)").monospacedDigit().fontWeight(.bold)
                        }
                        .padding(12).background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                if !earnedAchievements.isEmpty {
                    SectionTitle(text: "Achievements")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112))], spacing: 12) {
                        ForEach(earnedAchievements) { achievement in
                            VStack {
                                Image(systemName: achievement.symbol).font(.title2).foregroundStyle(.yellow)
                                Text(achievement.title).font(.caption).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, minHeight: 72)
                            .padding(8).background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background { StarfieldBackground(accent: .purple) }
        .navigationTitle("Hall of Fame")
        .navigationBarTitleDisplayMode(.inline)
        .clearsTabBar()
        .sheet(item: $detail) { honor in honorDetail(honor) }
    }

    private func isEquipped(_ honor: JourneyHonor) -> Bool {
        [store.settings.sky, store.settings.journeyBoardSkin, store.settings.journeyTitle].contains(honor.id)
    }

    @ViewBuilder
    private func honorDetail(_ honor: JourneyHonor) -> some View {
        VStack(spacing: 20) {
            HonorEmblem(honor: honor, size: 140)
            Text(honor.name).font(.title2.weight(.heavy))
            Text(honor.origin).foregroundStyle(.secondary)
            switch honor.kind {
            case .galaxyTheme, .animatedTheme:
                equipButton("Sky", chosen: store.settings.sky == honor.id) { store.settings.sky = store.settings.sky == honor.id ? nil : honor.id }
            case .boardSkin:
                equipButton("Board skin", chosen: store.settings.journeyBoardSkin == honor.id) {
                    store.settings.journeyBoardSkin = store.settings.journeyBoardSkin == honor.id ? nil : honor.id
                }
            case .cosmicTitle:
                equipButton("Title", chosen: store.settings.journeyTitle == honor.id) {
                    store.settings.journeyTitle = store.settings.journeyTitle == honor.id ? nil : honor.id
                }
            case .exclusiveSet:
                equipButton("Regalia", chosen: store.settings.sky == honor.id && store.settings.journeyBoardSkin == honor.id) {
                    let already = store.settings.sky == honor.id && store.settings.journeyBoardSkin == honor.id
                    store.settings.sky = already ? nil : honor.id
                    store.settings.journeyBoardSkin = already ? nil : honor.id
                }
            default:
                Label("Earned", systemImage: "checkmark.seal.fill").foregroundStyle(.mint)
            }
            Button("Done") { detail = nil }.buttonStyle(.bordered)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationDetents([.medium, .large])
        .presentationBackground(.ultraThinMaterial)
    }

    private func equipButton(_ label: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(chosen ? "Remove \(label)" : "Equip \(label)", systemImage: chosen ? "checkmark.circle.fill" : "sparkles") }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("honor-equip")
    }
}

private struct HonorEmblem: View {
    let honor: JourneyHonor
    let size: CGFloat
    var body: some View {
        let tint = Color(hue: honor.cosmeticHue, saturation: 0.66, brightness: 0.96)
        ZStack {
            Circle().fill(tint.opacity(0.3)).frame(width: size, height: size).blur(radius: size * 0.19)
            Circle().strokeBorder(tint.opacity(0.7), lineWidth: 1.5)
            Circle().inset(by: size * 0.08).fill(RadialGradient(colors: [tint.opacity(0.85), .indigo.opacity(0.6), .black],
                center: .topLeading, startRadius: 0, endRadius: size))
            Image(systemName: honor.kind.symbol).font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(.white).shadow(color: tint, radius: 5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private extension JourneyHonor.Kind {
    var displayTitle: String {
        switch self {
        case .relicFragment: "Relic fragments"
        case .relic: "Relics"
        case .boardSkin: "Board skins"
        case .chartFragment: "Charts"
        case .badge: "Badges of Honor"
        case .galaxyTheme: "Galaxy themes"
        case .hiddenDestination: "Anomalies"
        case .animatedTheme: "Animated skies"
        case .cosmicTitle: "Cosmic titles"
        case .cosmosTrophy: "Cosmos trophies"
        case .prestigeHonor: "Prestige honors"
        case .exclusiveSet: "Regalia"
        }
    }

    var symbol: String {
        switch self {
        case .relicFragment: "diamond.fill"
        case .relic: "seal.fill"
        case .boardSkin: "square.grid.3x3.fill"
        case .chartFragment: "map.fill"
        case .badge: "rosette"
        case .galaxyTheme: "sparkles"
        case .hiddenDestination: "location.north.circle.fill"
        case .animatedTheme: "moon.stars.fill"
        case .cosmicTitle: "crown.fill"
        case .cosmosTrophy: "trophy.fill"
        case .prestigeHonor: "medal.fill"
        case .exclusiveSet: "sparkle"
        }
    }
}
