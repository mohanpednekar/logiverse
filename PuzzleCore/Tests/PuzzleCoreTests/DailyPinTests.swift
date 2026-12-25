import XCTest
@testable import PuzzleCore

/// Past dailies and pack levels are rebuilt from their seeds, never stored, so a generator
/// change must not alter a puzzle anyone may already have played. These fingerprints pin them.
///
/// If this fails after a generator change, don't update the numbers: keep the old generator
/// reachable under its version (see `DailyChallenge.generatorHistory`) and start the new one
/// on a day nobody has played yet. Only add new pins, never edit existing ones.
final class DailyPinTests: XCTestCase {
    /// Launch day (Easy) and a weekend day's Hard tier, for every kind, plus the first level of each pack.
    static let pinned: [String: UInt64] = [
        "daily 2026-12-21 sudoku": 4287466572474040214,
        "daily 2026-12-21 futoshiki": 2131413852125105470,
        "daily 2026-12-21 takuzu": 16558561102121490819,
        "daily 2026-12-21 nonogram": 5349217480061917659,
        "daily 2026-12-21 latinSquare": 8112051860415045789,
        "daily 2026-12-21 magicSquare": 5262092461851303274,
        "daily 2026-12-21 maze": 11253463340134537561,
        "daily 2026-12-21 pegSolitaire": 14093635200093326421,
        "daily 2026-12-21 shapeFit": 5040033364886473575,
        "daily 2026-12-21 sowing": 8574850445758146436,
        "daily 2026-12-26 sudoku": 10178890669751754331,
        "daily 2026-12-26 futoshiki": 16221785817171941344,
        "daily 2026-12-26 takuzu": 12147640729083012995,
        "daily 2026-12-26 nonogram": 5041483146904085742,
        "daily 2026-12-26 latinSquare": 4922520958857377497,
        "daily 2026-12-26 magicSquare": 17471955954548265922,
        "daily 2026-12-26 maze": 11275327379386307429,
        "daily 2026-12-26 pegSolitaire": 16108878036680724099,
        "daily 2026-12-26 shapeFit": 17680417684242436330,
        "daily 2026-12-26 sowing": 18279196479939917094,
        "pack grand-tour 1": 11848131225453460702,
        "pack lo-shu 1": 8916222148744365810,
        "pack choi-squares 1": 738041973203426116,
        "pack pictures-in-windows 1": 2398945348212355792,
        "pack unequal-grid 1": 10591079460164837913,
        "pack seven-boards 1": 14283131878908017215,
        "pack khajuraho 1": 6985816566116381917,
        "pack baghdad-squares 1": 10153010674530663608,
        "pack sowing-seeds 1": 1408418756765799696,
        "pack euler-officers 1": 9124988660978441511,
        "pack durer-engraving 1": 6804551761060902524,
        "pack cretan-labyrinth 1": 11247637730820132130,
        "pack court-solitaire 1": 7962454775778004045,
        "pack binary-lowlands 1": 1327366062671673955,
        "pack indiana-to-tokyo 1": 16767313873169249000,
        "daily 2026-12-21 queens": 1915664348061933741,
        "daily 2026-12-26 queens": 9151792989909499721,
        "pack eight-queens 1": 5490213586154112861,
        "daily 2026-12-21 mapColouring": 17285680598716862493,
        "daily 2026-12-21 knightsTour": 6672347757515586198,
        "daily 2026-12-21 storehouseSowing": 16294496321299105788,
        "daily 2026-12-21 towerOfHanoi": 2433406440947120337,
        "daily 2026-12-21 waterJugs": 14689467891542791424,
        "daily 2026-12-21 skyscrapers": 6750169990397027129,
        "daily 2026-12-21 kropki": 554368588217443230,
        "daily 2026-12-21 jigsawSudoku": 4839720503653337098,
        "daily 2026-12-21 sumCages": 9973433129000499057,
        "daily 2026-12-21 cageMath": 5508580120306087085,
        "daily 2026-12-21 lightUp": 9355363739305726234,
        "daily 2026-12-21 loneNumbers": 12314903585910765906,
        "daily 2026-12-26 mapColouring": 16880642636180682252,
        "daily 2026-12-26 knightsTour": 15620502176602040594,
        "daily 2026-12-26 storehouseSowing": 9181088361403115132,
        "daily 2026-12-26 towerOfHanoi": 5406867538493567732,
        "daily 2026-12-26 waterJugs": 11112735714217063438,
        "daily 2026-12-26 skyscrapers": 10559320042185292089,
        "daily 2026-12-26 kropki": 17782205377969441689,
        "daily 2026-12-26 jigsawSudoku": 6123677421959445209,
        "daily 2026-12-26 sumCages": 13420685352316181694,
        "daily 2026-12-26 cageMath": 6932352492507140032,
        "daily 2026-12-26 lightUp": 9037415339289342146,
        "daily 2026-12-26 loneNumbers": 13905330479696488395,
        "pack cages-and-jigsaws 1": 9532151191896280491,
        "pack arithmetic-cages 1": 13518560870369789805,
        "pack lanterns-and-lone-numbers 1": 17361831655610987387,
        "pack knights-journey 1": 14291353494478992220,
        "pack storehouse-seeds 1": 2235634270708880445,
        "pack four-colours 1": 18100784235918962097,
        "pack towers-and-jugs 1": 16606225683173172182,
        "pack towers-and-dots 1": 482241177348336676,
        "expedition sudoku 1": 12088976921519789968,
        "expedition latinSquare 1": 1387277578485000893,
        "expedition futoshiki 1": 11549538546631114235,
        "expedition magicSquare 1": 15702067710509255815,
        "expedition kropki 1": 9505453032982901617,
        "expedition takuzu 1": 8332961516438255792,
        "expedition nonogram 1": 9423358696399495678,
        "expedition lightUp 1": 267198093299797816,
        "expedition loneNumbers 1": 16098234951936468429,
        "expedition queens 1": 2378246541904756269,
        "expedition jigsawSudoku 1": 16233009381761975034,
        "expedition sumCages 1": 8701901938313993983,
        "expedition cageMath 1": 17821262484559717389,
        "expedition skyscrapers 1": 5802773341357632347,
        "expedition mapColouring 1": 16857706314831963592,
        "expedition maze 1": 4050513399755327412,
        "expedition knightsTour 1": 10428662046720073461,
        "expedition shapeFit 1": 12933603787659586103,
        "expedition pegSolitaire 1": 12052138587676698429,
        "expedition sowing 1": 18007516065524489751,
        "expedition storehouseSowing 1": 8417680502482683871,
        "expedition towerOfHanoi 1": 12266610890662089201,
        "expedition waterJugs 1": 3993194324873104420,
    ]

    static func cases() -> [(String, Puzzle)] {
        var result: [(String, Puzzle)] = []
        // Launch day was all Easy; the Saturday pins hold its Hard tier (dailies were one
        // difficulty a day before the Easy, Medium, Hard ladder, and the seeds didn't change).
        for (day, tier) in [(DayKey(year: 2026, month: 12, day: 21), Difficulty.easy),
                            (DayKey(year: 2026, month: 12, day: 26), Difficulty.hard)] {
            for kind in PuzzleKind.releasedKindsV1 {
                result.append(("daily \(day) \(kind.rawValue)", DailyChallenge.puzzle(for: kind, day: day, tier: tier)))
            }
        }
        for pack in PackCatalog.bundled.packs {
            if let level = pack.level(0) { result.append(("pack \(pack.id) 1", level.puzzle())) }
        }
        // Expedition sites are rebuilt from seeds like pack levels: pin each planet's first site.
        for kind in Expedition.kinds {
            if let level = Expedition.pack(for: kind)?.level(0) { result.append(("expedition \(kind.rawValue) 1", level.puzzle())) }
        }
        return result
    }

    func testPastPuzzlesNeverChange() {
        var computed: [(String, UInt64)] = []
        var mismatches: [String] = []
        for (name, puzzle) in Self.cases() {
            let value = Self.fingerprint(puzzle)
            computed.append((name, value))
            if let pinned = Self.pinned[name], pinned != value { mismatches.append(name) }
        }
        let missing = computed.filter { Self.pinned[$0.0] == nil }
        if !missing.isEmpty {
            // New cases: print the literal to paste into `pinned`.
            let lines = missing.map { "        \"\($0.0)\": \($0.1)," }.joined(separator: "\n")
            XCTFail("Unpinned puzzles. Add these to DailyPinTests.pinned:\nPINS-BEGIN\n\(lines)\nPINS-END")
        }
        XCTAssertEqual(mismatches, [], "Puzzles changed: version the generator instead of editing pins")
    }

    /// A stable 64-bit summary of everything a player sees, the same on every platform.
    static func fingerprint(_ p: Puzzle) -> UInt64 {
        var text = "\(p.kind.rawValue)|\(p.difficulty.rawValue)|\(p.size)|"
        text += p.givens.map { $0.map(String.init) ?? "." }.joined(separator: ",") + "|"
        text += p.solution.map(String.init).joined(separator: ",") + "|"
        text += p.inequalities.map { "\($0.less)<\($0.greater)" }.joined(separator: ",") + "|"
        text += p.rowClues.map { $0.map(String.init).joined(separator: " ") }.joined(separator: ",") + "|"
        text += p.columnClues.map { $0.map(String.init).joined(separator: " ") }.joined(separator: ",") + "|"
        text += (p.layout ?? []).map(String.init).joined(separator: ",")
        return Seeds.code(for: text)
    }
}
