import PuzzleCore
import SwiftUI

/// A zoomed-out view of the real saved hierarchy. Selecting a galaxy returns to its
/// existing interactive system/planet map; an uncharted destination is never preselected.
struct JourneyAtlasView: View {
    let history: ExpeditionCosmosHistory
    let selected: ExpeditionCosmos.ID
    let solved: (String) -> Set<Int>
    let open: (ExpeditionCosmos.ID) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var starts: [Int64] {
        Set(history.activated.compactMap { id -> Int64? in
            if case .journeyV3(let started, _) = id { return started }
            return nil
        }).sorted()
    }

    private var archived: [ExpeditionCosmos.ID] {
        [.curated] + history.activated.filter { id in
            if case .journeyV3 = id { return false }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if history.chapter(solved: solved) < .voyage {
                        ForEach(history.activated.reversed(), id: \.self) { id in
                            if case .journeyV3(let started, let galaxy) = id,
                               let region = JourneyTopology(started: started).galaxy(galaxy) {
                                mapButton(id, title: region.name)
                            }
                        }
                    } else {
                    ForEach(starts, id: \.self) { started in
                        let cosmos = JourneyTopology(started: started)
                        NavigationLink {
                            clusterMap(cosmos)
                        } label: {
                            atlasCard("Cosmos \((starts.firstIndex(of: started) ?? 0) + 1)",
                                      subtitle: "\(cosmos.clusters.count) clusters · \(cosmos.galaxies.count) galaxies",
                                      symbol: "sparkles", index: Int(truncatingIfNeeded: started),
                                      complete: cosmos.isComplete(solved: solved))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("journey-cosmos-\(started)")
                    }
                    }
                    ForEach(archived, id: \.self) { id in
                        mapButton(id, title: archiveName(id))
                    }
                }
                .padding(20)
            }
            .background { atlasBackground }
            .navigationTitle(history.chapter(solved: solved) == .odyssey ? "Multiverse" : "Journey")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }

    private func clusterMap(_ cosmos: JourneyTopology) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                ForEach(cosmos.clusters) { cluster in
                    NavigationLink {
                        galaxyMap(cosmos, cluster: cluster)
                    } label: {
                        atlasCard(cluster.name, subtitle: "\(cluster.galaxies.count) galaxies",
                                  symbol: "circles.hexagongrid.fill", index: cluster.index,
                                  complete: cluster.galaxies.allSatisfy { galaxy in
                            cosmos.mapID(galaxy.index).map(isCompleted) ?? false
                        })
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("journey-cluster-\(cluster.index)")
                }
            }
            .padding(20)
        }
        .background { atlasBackground }
        .navigationTitle("Cosmos")
    }

    private func galaxyMap(_ cosmos: JourneyTopology, cluster: JourneyTopology.Cluster) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                ForEach(cluster.galaxies) { galaxy in
                    if let id = cosmos.mapID(galaxy.index) {
                        mapButton(id, title: galaxy.name)
                    }
                }
            }
            .padding(20)
        }
        .background { atlasBackground }
        .navigationTitle(cluster.name)
    }

    private func isCompleted(_ id: ExpeditionCosmos.ID) -> Bool {
        ExpeditionCosmos(id: id).isComplete(solved: solved)
    }

    private func mapButton(_ id: ExpeditionCosmos.ID, title: String) -> some View {
        let available = id == .curated || history.activated.contains(id)
        let map = ExpeditionCosmos(id: id)
        return Button {
            open(id)
        } label: {
            atlasCard(title, subtitle: available ? "\(map.sitesSolved(solved: solved))/\(map.totalSites) sites" : "Uncharted",
                      symbol: available ? "globe.americas.fill" : "lock.fill", index: map.totalSites,
                      complete: available && isCompleted(id))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(id == selected ? Color.cyan : .clear, lineWidth: 2))
                .opacity(available ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .accessibilityIdentifier("journey-map-\(id.packID(for: .sudoku))")
    }

    private func archiveName(_ id: ExpeditionCosmos.ID) -> String {
        if let start = id.startedAt { return "Voyage · \(start.formatted(date: .abbreviated, time: .omitted))" }
        if let monday = id.monday { return "Cosmos · \(monday.description)" }
        return "Original Cosmos"
    }

    private var atlasBackground: some View {
        StarfieldBackground(accent: Color(red: 0.42, green: 0.18, blue: 0.76))
    }

    private func atlasCard(_ title: String, subtitle: String, symbol: String, index: Int, complete: Bool) -> some View {
        let hue = Double(abs(index % 9)) / 9
        let tint = Color(hue: hue, saturation: 0.55, brightness: 0.92)
        return HStack(spacing: 20) {
            ZStack {
                Circle().fill(tint.opacity(0.22)).frame(width: 108, height: 108).blur(radius: 14)
                ForEach(0..<3, id: \.self) { orbit in
                    Ellipse().strokeBorder(tint.opacity(0.36 - Double(orbit) * 0.07), lineWidth: 1)
                        .frame(width: CGFloat(102 - orbit * 12), height: CGFloat(48 - orbit * 6))
                        .rotationEffect(.degrees(-30 + Double(orbit) * 24))
                }
                Circle().fill(RadialGradient(colors: [tint, .indigo, .black], center: .topLeading, startRadius: 0, endRadius: 68))
                    .frame(width: 72, height: 72)
                    .overlay(Circle().strokeBorder(tint.opacity(0.75), lineWidth: 1))
                    .overlay(Image(systemName: symbol).font(.title2.weight(.medium)).foregroundStyle(.white))
                    .shadow(color: tint.opacity(0.7), radius: 12)
                Circle().fill(.white.opacity(0.9)).frame(width: 5, height: 5).shadow(color: tint, radius: 7)
                    .offset(x: 43, y: -22)
                Circle().fill(tint).frame(width: 7, height: 7).shadow(color: tint, radius: 5)
                    .offset(x: -35, y: 29)
            }
            .frame(width: 114, height: 114)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title3.weight(.heavy))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: complete ? "checkmark.seal.fill" : "chevron.right").foregroundStyle(complete ? Color.mint : .secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}
