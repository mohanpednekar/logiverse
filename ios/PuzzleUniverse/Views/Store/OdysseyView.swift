import PuzzleCore
import SwiftUI

/// Odyssey's colour, shared with Expedition.
let odysseyTint = Color(red: 0.62, green: 0.50, blue: 1.0)

/// Logiverse Eternity: the star systems it opens, its one-time price, restore, and the terms.
/// Logiverse Infinity includes it. What's free and what's in Odyssey comes from `StoreRules`.
///
/// Opening this page is navigation (no haptic); buying plays `reward`, in `Purchases.buy`.
struct OdysseyView: View {
    /// Why the screen opened, shown as its first line.
    var reason: String?
    @Environment(Purchases.self) private var purchases
    @State private var showPlus = false
    @State private var busy = false
    @State private var message: String?

    private var paid: [Expedition.StarSystem] { Expedition.systems.filter { purchases.rules.needsOdyssey($0) } }
    private var free: [Expedition.StarSystem] { Expedition.systems.filter { !purchases.rules.needsOdyssey($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Logiverse Eternity", systemImage: "location.north.circle.fill")
                        .font(.system(.title, design: .rounded, weight: .heavy))
                        .foregroundStyle(odysseyTint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(reason ?? "One-time unlock")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 24)
                .padding(.trailing, 36)

                if purchases.ownsOdyssey {
                    owned("You own Logiverse Eternity. Thank you for your support.")
                } else if purchases.hasPlus {
                    owned("Logiverse Eternity access is included while your Infinity subscription is active.")
                }

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(paid) { system in
                        Benefit(symbol: "sun.max.fill", title: system.name, detail: system.blurb, tint: odysseyTint)
                    }
                    Benefit(symbol: "calendar", title: "Every daily", detail: "All archived daily puzzles and extras.", tint: odysseyTint)
                    Benefit(symbol: "sparkle.magnifyingglass", title: "Every new system", detail: "Any star system we add later is included.",
                            tint: odysseyTint)
                }
                .padding(16)
                .cosmicCard(odysseyTint, radius: 18)

                Text(notes)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)

                if !purchases.ownsOdyssey { offers }

                if purchases.isTestStore {
                    Label(purchases.testStoreDescription, systemImage: "testtube.2")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.orange)
                }

                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                        .accessibilityIdentifier("odyssey-message")
                }

                Button("Restore purchases") { restore() }
                    .font(.subheadline.weight(.semibold))
                    .disabled(busy)
                    .accessibilityIdentifier("odyssey-restore")

                if !purchases.isCanonicalMock { FinePrint() }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .task { await purchases.loadItems() }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Logiverse Infinity includes Logiverse Eternity, with every star system in Expedition.")
                .presentationBackground(.ultraThinMaterial)
        }
    }

    /// What a buyer should know first: what stays free, that the route still has to be flown, and
    /// that the hardest site on each planet is a Galactic one like any other.
    private var notes: String {
        let names = free.map(\.name).formatted(.list(type: .and))
        let route = "You still chart your way from system to system: \(Expedition.sitesToChartNextSystem) sites in one open the route to the next."
        let hard = "Lunar attempts are free; other difficulties, Hint and Check each cost one photon."
        return (names.isEmpty ? "" : "\(names) stays free for everyone. ") + route + " " + hard
    }

    private func owned(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.seal.fill")
            .font(.headline)
            .foregroundStyle(odysseyTint)
            .accessibilityIdentifier("odyssey-active")
    }

    @ViewBuilder private var offers: some View {
        if let item = purchases.odyssey {
            Button { buy(item) } label: {
                VStack(spacing: 2) {
                    Text("Buy once · \(item.displayPrice)")
                        .font(.headline)
                    Text("No subscription")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(odysseyTint.opacity(0.75), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .disabled(busy || !purchases.mockActionsAvailable)
            .accessibilityLabel("Buy Logiverse Eternity once, \(item.displayPrice)")
            .accessibilityIdentifier("odyssey-buy")
        } else {
            Text(purchases.hasLoadedItems ? "Logiverse Eternity isn't available to buy right now. Please try again later." : "Loading price…")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
        }
        Button { showPlus = true } label: {
            Label("Included in Logiverse Infinity", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("odyssey-get-plus")
    }

    private func buy(_ item: StoreItem) {
        busy = true
        Task {
            let outcome = await purchases.buy(item)
            busy = false
            switch outcome {
            case .purchased, .cancelled: message = nil
            case .pending: message = purchases.isCanonicalMock ? "Mock purchase awaiting online confirmation. Reconnect to recover." : "Your purchase is waiting for approval. The star systems open as soon as it's approved."
            case .failed(let text): message = text
            }
        }
    }

    private func restore() {
        busy = true
        Task {
            message = await purchases.restoreAndDescribe()
            busy = false
        }
    }
}
