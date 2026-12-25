import PuzzleCore
import SwiftUI

/// What a locked game route needs, shown instead of the game.
struct UnlockSheet: View {
    let lock: Lock
    /// Plays the locked Galactic or Cosmic attempt once an ad has unlocked it. Nil where an ad
    /// can't unlock the route.
    var adUnlock: (() -> Void)? = nil
    /// The level of the locked attempt, which sets its price in streak tokens.
    var attemptDifficulty: Difficulty = .hard
    @Environment(ProgressStore.self) private var store

    var body: some View {
        switch lock {
        case .pack:
            Text("World collections are now free to explore.").padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        case .archive:
            OdysseyView(reason: "Daily challenges older than a week come with Eternity or Infinity. The last 7 days are free.")
        case .difficulty:
            Text("This attempt needs photons.").padding(40)
        case .prerequisite(let previous):
            Text("Clear \(previous.displayName) for this puzzle first.")
                .padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        case .feature(.dailyExtras):
            OdysseyView(reason: "Unlock every extra daily puzzle with Eternity or Infinity.")
        case .feature:
            PlusView(reason: "Logiverse Infinity adds skies, deeper stats and extra daily challenges for fun. Competitive play is equal for everyone.")
        case .odyssey:
            OdysseyView(reason: "This star system is in Logiverse Eternity. Your route and everything you've explored are kept.")
        case .unavailable:
            Text("There's no puzzle for that day.")
                .padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        case .ladder(let previous):
            Text("Solve all \(DailyChallenge.setSize) \(previous.displayName) puzzles of that day to open the next level.")
                .padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        }
    }
}

/// A Galactic or Cosmic attempt for a free player. In order: a streak attempt if they have one
/// today, then tokens from the hourly bank (two for Galactic, three for Cosmic). When too few
/// are left, an ad brings five more and pays from them.
/// Plus players never see this.
enum AttemptPayment { case tokens, streakAttempt, streakKey }

struct AdUnlockView: View {
    @Environment(CanonicalSoloAuthority.self) private var authority: CanonicalSoloAuthority?
    let difficulty: Difficulty
    let tokenCost: Int
    let allowVoucher: Bool
    let allowKey: Bool
    let onUnlock: (AttemptPayment) -> Void
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showAd = false
    @State private var showPlus = false
    @State private var showPhotons = false
    @State private var generation: Int?
    @State private var mockAdID: UUID?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let bank = store.tokensNow
            let tokens = bank.stored
            let cost = tokenCost
            VStack(alignment: .leading, spacing: 16) {
                Text("Start \(difficulty.displayName)")
                    .font(.title2.bold()).padding(.trailing, 36)
                if allowVoucher {
                    unlockButton("Use a streak attempt", tint: .orange, id: "ad-unlock-free") { onUnlock(.streakAttempt) }
                }
                if allowKey {
                    unlockButton("Use a streak key", tint: .orange, id: "ad-unlock-key") { onUnlock(.streakKey) }
                }
                unlockButton(tokens >= cost ? "Play for \(cost) photon\(cost == 1 ? "" : "s")" : "Need \(cost) photon\(cost == 1 ? "" : "s")",
                             tint: Theme.difficultyTint, enabled: tokens >= cost && store.walletReady, id: "ad-unlock-tokens") { onUnlock(.tokens) }
                Label("\(tokens) / \(bank.capacity) Core", systemImage: "sun.max.fill")
                    .font(.headline.monospacedDigit()).accessibilityIdentifier("ad-unlock-charges")
                if !store.walletReady {
                    Text("Settling this week’s League result…").font(.caption).foregroundStyle(.white.opacity(0.7))
                } else if let next = bank.nextRefill(at: store.now()) {
                    Text("One more comes back \(next.formatted(.relative(presentation: .named))).")
                        .font(.caption).foregroundStyle(.white.opacity(0.6)).accessibilityIdentifier("ad-unlock-next")
                }
                if bank.reserve > 0 {
                    Text("\(bank.reserve) Photons in Vault")
                        .font(.caption).foregroundStyle(.white.opacity(0.75))
                    let refill = min(bank.reserve, max(0, bank.capacity - tokens))
                    if refill > 0 && store.walletReady {
                        unlockButton("Refill \(refill) from Vault", tint: .cyan, id: "photon-refill") {
                            if let authority {
                                Task { if await authority.perform(.refillVault, in: store) { Haptics.shared.play(.confirm) } }
                            } else if store.refillFromReserve() { Haptics.shared.play(.confirm) }
                        }
                    }
                }
                if tokens < cost && !purchases.hasPlus && store.walletReady, (authority == nil || authority?.mayMockCommerce == true), bank.canOfferAd(for: cost, at: store.now()) {
                    Button {
                        guard !purchases.hasPlus, store.walletReady, store.tokensNow.canOfferAd(for: cost, at: store.now()) else { return }
                        if let authority {
                            let id = UUID()
                            Task {
                                guard await authority.perform(.mockAdStart(id: id, cost: cost), in: store) else { return }
                                mockAdID = id
                                showAd = true
                            }
                        } else {
                            generation = store.saveGeneration
                            showAd = true
                        }
                    } label: {
                        Label("Watch an ad for \(TokenBank.perAd) photons and play", systemImage: "play.rectangle.fill")
                            .font(.footnote.weight(.semibold))
                    }.accessibilityIdentifier("ad-unlock-watch")
                }
                if purchases.sellsPhotons {
                    Button { showPhotons = true } label: {
                        Label("Get Photons", systemImage: "sun.max.fill").font(.footnote.weight(.semibold))
                    }.accessibilityIdentifier("ad-unlock-shop")
                }
                if !purchases.hasPlus {
                    Button { showPlus = true } label: {
                        Label("More photons and no ads with Logiverse Infinity", systemImage: "sparkles")
                            .font(.footnote.weight(.semibold))
                    }.accessibilityIdentifier("ad-unlock-plus")
                }
            }.padding(24)
        }
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .fullScreenCover(isPresented: $showAd) {
            HintAdView(message: "\(TokenBank.perAd) photons are on their way.", waiting: "Play in", reward: "Play now") { earned in
                showAd = false
                if let authority {
                    let id = mockAdID
                    mockAdID = nil
                    if earned, let id {
                        Task {
                            if await authority.perform(.mockAdFinish(id: id), in: store) {
                                Haptics.shared.play(.reward)
                                onUnlock(.tokens)
                            }
                        }
                    }
                } else if earned, let previous = generation, previous == store.saveGeneration && !purchases.hasPlus {
                    generation = nil
                    Task {
                        guard await store.creditCompletedAd(generation: previous), previous == store.saveGeneration else { return }
                        onUnlock(.tokens)
                    }
                }
            }
        }
        .sheet(isPresented: $showPlus) { PlusView() }
        .sheet(isPresented: $showPhotons) { PhotonShopView() }
    }

    private func unlockButton(_ title: String, tint: Color, enabled: Bool = true, id: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(tint.opacity(enabled ? 0.9 : 0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(enabled ? .black : .white)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier(id)
    }
}


/// Active balance and manually refillable reserve are deliberately separate.
struct PhotonShopView: View {
    @Environment(CanonicalSoloAuthority.self) private var authority: CanonicalSoloAuthority?
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var message: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let bank = store.tokensNow
            let refill = min(bank.reserve, max(0, bank.capacity - bank.stored))
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Photons", systemImage: "sun.max.fill")
                        .font(.system(.title, design: .rounded, weight: .heavy))
                        .foregroundStyle(Theme.hint)
                        .padding(.trailing, 36)
                    HStack(spacing: 12) {
                        balance("Core", "\(bank.stored)/\(bank.capacity)", id: "photons-active")
                        balance("Vault", "\(bank.reserve.formatted())", id: "photons-reserve")
                    }
                    if bank.leagueBonus > 0 {
                        Text("+\(bank.leagueBonus) Core capacity from League")
                            .font(.caption).foregroundStyle(.white.opacity(0.7))
                            .accessibilityIdentifier("league-reserve-cap")
                    }
                    if bank.stored > bank.capacity {
                        Text("Extra Photons retained. Refill resumes below capacity.")
                            .font(.caption).foregroundStyle(.white.opacity(0.7))
                    }
                    if let next = bank.nextRefill(at: store.now()) {
                        Text("Next Photon \(next.formatted(.relative(presentation: .named)))")
                            .font(.caption).foregroundStyle(.white.opacity(0.7))
                    }
                    Text("Puzzles and help use only Core Photons. Manually refill from your Vault whenever you need to; it never expires.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        if let authority {
                            Task { if await authority.perform(.refillVault, in: store) { Haptics.shared.play(.confirm) } }
                        } else if store.refillFromReserve() { Haptics.shared.play(.confirm) }
                    } label: {
                        Label(refill > 0 ? "Refill \(refill) from Vault" : (bank.stored >= bank.capacity ? "Core full" : "Vault empty"),
                              systemImage: "arrow.down.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(refill == 0 || !purchases.hasLoaded || !store.walletReady || (authority.map { !$0.mayMutate } ?? false))
                    .accessibilityIdentifier("photons-refill")

                    if purchases.sellsPhotons {
                        SectionTitle(text: "Get Photons")
                        ForEach(PhotonPack.allCases, id: \.self) { pack in
                            if let item = purchases.items[pack.productID] {
                                Button { buy(pack) } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: pack.symbol).font(.title2).foregroundStyle(Theme.hint)
                                            .frame(width: 32)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(pack.name).font(.headline)
                                            Text("\(pack.amount.formatted()) Photons").font(.caption)
                                        }
                                        Spacer()
                                        Text(item.displayPrice).font(.headline.monospacedDigit())
                                    }
                                    .padding(14)
                                    .cosmicCard(Theme.hint)
                                }
                                .buttonStyle(PressableStyle())
                                .disabled(purchases.buyingPhotons || !store.walletReady || !purchases.mockActionsAvailable)
                                .accessibilityLabel("\(pack.name), \(pack.amount) Photons, \(item.displayPrice)")
                                .accessibilityIdentifier("photons-buy-\(pack.rawValue)")
                            }
                        }
                        if purchases.isTestStore {
                            Label(purchases.testStoreDescription, systemImage: "testtube.2")
                                .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                        }
                    }
                    if let message {
                        Text(message).font(.footnote).accessibilityIdentifier("photons-store-message")
                    }
                }
                .padding(24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .presentationBackground(.ultraThinMaterial)
        .task { await purchases.loadItems() }
    }

    private func balance(_ title: String, _ value: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            Text(value).font(.title2.bold()).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .cosmicCard(Theme.hint)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private func buy(_ pack: PhotonPack) {
        Task {
            switch await purchases.buyPhotons(pack, store: store) {
            case .purchased: message = "\(pack.amount.formatted()) Photons added to Vault."
            case .pending: message = purchases.isCanonicalMock ? "Mock purchase awaiting confirmation. Reconnect to recover." : "Your purchase is waiting for approval."
            case .cancelled: message = nil
            case .failed(let text): message = text
            }
        }
    }
}
