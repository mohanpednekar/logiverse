import PuzzleCore
import SwiftUI

/// Links shown beside anything the player can buy.
enum LegalLinks {
    /// Apple's standard licence agreement, which covers Logiverse until it has its own terms.
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// Logiverse's privacy policy. Not published yet; the link appears once this is set.
    static let privacyPolicy: URL? = nil
}

private let plusTint = Color(red: 1.0, green: 0.80, blue: 0.36)

/// Logiverse Infinity (`plus` in code and product ids): what it adds, the two plans with App Store prices, restore, and the terms.
/// It buys more of the universe, never an edge, and the screen says so.
struct PlusView: View {
    /// Why the screen opened, shown as its first line, e.g. "Older daily challenges come with Logiverse Infinity."
    var reason: String?
    @Environment(Purchases.self) private var purchases
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Logiverse Infinity", systemImage: "sparkles")
                        .font(.system(.title, design: .rounded, weight: .heavy))
                        .foregroundStyle(plusTint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(reason ?? "Subscription")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                }
                .padding(.top, 24)
                .padding(.trailing, 36)

                if purchases.hasPlus {
                    Label("You have Logiverse Infinity. Thank you for your support.", systemImage: "checkmark.seal.fill")
                        .font(.headline)
                        .foregroundStyle(plusTint)
                        .accessibilityIdentifier("plus-active")
                }

                VStack(alignment: .leading, spacing: 12) {
                    Benefit(symbol: "location.north.circle.fill", title: "Every expedition", detail: "Logiverse Eternity is included: every star system, and every new one.")
                    Benefit(symbol: "calendar", title: "The whole daily archive", detail: "Every daily challenge since launch, on Profile. The last 7 days stay free for everyone.")
                    Benefit(symbol: "lightbulb.fill", title: "30 photons, no ads", detail: "One photon returns every 20 minutes; Hint and Check cost one.")
                    Benefit(symbol: "flame.fill", title: "Galactic and Cosmic", detail: "Galactic and Cosmic cost one photon. Lunar, Solar and Stellar attempts are free.")
                    Benefit(symbol: "chart.bar.xaxis", title: "Deeper stats", detail: "Solves, average times and hint-free solves for each difficulty.")
                    Benefit(symbol: "paintpalette.fill", title: "Three more skies", detail: "Deep Ocean, Ember and Eclipse. Streak skies stay free to earn.")
                }
                .padding(16)
                .cosmicCard(plusTint, radius: 18)

                Label("League play stays free and unaided for everyone.",
                      systemImage: "scalemass.fill")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)

                if !purchases.hasPlus {
                    plans
                }

                if purchases.isTestStore {
                    Label(purchases.testStoreDescription, systemImage: "testtube.2")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("test-store-note")
                }

                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                        .accessibilityIdentifier("store-message")
                }

                Button("Restore purchases") { restore() }
                    .font(.subheadline.weight(.semibold))
                    .disabled(busy)
                    .accessibilityIdentifier("restore-purchases")

                if purchases.canRefundCanonicalAnnual {
                    Button("Refund mock annual") {
                        busy = true
                        Task {
                            message = await purchases.refundCanonicalAnnual() ? "Mock annual refunded." : "Could not confirm mock refund."
                            busy = false
                        }
                    }.disabled(busy || !purchases.mockActionsAvailable)
                        .accessibilityIdentifier("canonical-mock-refund-annual")
                }
                if !purchases.isCanonicalMock { FinePrint() }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .task { await purchases.loadItems() }
    }

    private struct Plan: Identifiable {
        let item: StoreItem
        let name: String
        let period: String
        let badge: String?
        var id: String { item.id }
    }

    @ViewBuilder private var plans: some View {
        let options: [Plan] = [
            purchases.plusYearly.map { Plan(item: $0, name: "Yearly", period: "per year", badge: "Includes Eternity permanently") },
            purchases.plusMonthly.map { Plan(item: $0, name: "Monthly", period: "per month", badge: nil) },
        ].compactMap { $0 }
        if options.isEmpty {
            Text(purchases.hasLoadedItems ? "Logiverse Infinity isn't available to buy right now. Please try again later." : "Loading prices…")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
        } else {
            VStack(spacing: 10) {
                ForEach(options) { plan in
                    let featured = plan.badge != nil
                    Button { buy(plan.item) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plan.name).font(.headline)
                                if let badge = plan.badge {
                                    Text(badge).font(.caption.weight(.semibold)).foregroundStyle(plusTint)
                                }
                            }
                            Spacer()
                            Text("\(plan.item.displayPrice) \(plan.period)")
                                .font(.headline.monospacedDigit())
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(plusTint.opacity(featured ? 0.28 : 0.12),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(plusTint.opacity(0.5)))
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(busy || !purchases.mockActionsAvailable)
                    .accessibilityLabel("Logiverse Infinity, \(plan.name), \(plan.item.displayPrice) \(plan.period)")
                    .accessibilityIdentifier("plus-\(plan.name.lowercased())")
                }
            }
        }
    }

    private func buy(_ item: StoreItem) {
        busy = true
        Task {
            let outcome = await purchases.buy(item)
            busy = false
            switch outcome {
            case .purchased: message = nil
            case .pending: message = purchases.isCanonicalMock ? "Mock purchase awaiting online confirmation. Reconnect to recover." : "Your purchase is waiting for approval. Logiverse Infinity starts as soon as it's approved."
            case .cancelled: message = nil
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

/// One line of what a purchase adds.
struct Benefit: View {
    let symbol: String
    let title: String
    let detail: String
    var tint = plusTint
    var soon = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.subheadline.weight(.semibold))
                    if soon {
                        Text("Soon")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(tint.opacity(0.2), in: Capsule())
                    }
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The subscription terms Apple requires beside a purchase button.
struct FinePrint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Logiverse Infinity renews automatically at the price shown until you cancel. Payment is charged to your Apple Account. Cancel at least 24 hours before the end of a period in your Apple Account's subscription settings. Logiverse Eternity is a one-time purchase and stays yours.")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Link("Terms of Use", destination: LegalLinks.terms)
                if let privacy = LegalLinks.privacyPolicy {
                    Link("Privacy Policy", destination: privacy)
                }
            }
            .font(.caption.weight(.semibold))
        }
    }
}
