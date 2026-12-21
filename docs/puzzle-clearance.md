# Puzzle clearance

**This is research, not legal advice.** It records what was checked in public trademark registers and other sources, and the decision taken for each puzzle. Items marked *Lawyer before App Store* should be reviewed by an IP lawyer before a public App Store release. TestFlight builds go only to invited testers.

Last reviewed: 2026-12-21. Markets considered: India, United States, European Union, United Kingdom, Japan.

## Ground rules used

- **Mechanics and rules are free to use.** Copyright does not protect the idea of a game, its name or its method of play; it protects only the expression, such as rules text and artwork ([US Copyright Office, *Games*](https://www.copyright.gov/register/tx-games.html)). The TRIPS agreement (Article 9.2) applies the same idea/expression split in India, the UK, the EU and Japan. Patents were not searched; every form here was published long ago (the newest, the binary puzzle, in 2009), so its bare mechanics are prior art.
- **Names are where the risk is.** A puzzle's name can be a registered trademark even when the puzzle itself is free. Player-facing names must be generic or original.
- **Content is ours.** Every level is generated on device from a seed (no puzzle data is copied), the rules text and pack histories are written in our own words, and the app icon is drawn by `tools/make_icon.py`. Pack histories may name people and other puzzle names as facts (for example "they called it Binairo"); that factual mention is not use of the name as our product's name.

## Puzzles

| Puzzle (player-facing name) | Name status | Mechanics | Content origin | Sources checked | Decision |
| --- | --- | --- | --- | --- | --- |
| **Sudoku** (*Number Place* in Japan) | Generic in the US, EU, UK and India. In **Japan**, 数独／SUDOKU is a registered trademark of Nikoli, which publicly objects to unlicensed apps using the name; other Japanese apps say ナンプレ (Number Place). A US SUDOKU word application was abandoned in 2006; a later US registration is a stylised logo, not the word. | Free (published 1979 by Dell as Number Place). | Generated; rules and blurb original. | [Nikoli statement (Automaton, JP)](https://automaton-media.com/articles/newsjp/20230829-262055/), [English report](https://automaton-media.com/en/news/20230830-21220/), [US 78653266 (abandoned)](https://trademarks.justia.com/786/53/sudoku-78653266.html), [US 6333043 (logo)](https://trademarks.justia.com/901/39/sudoku-90139864.html) | **Keep outside Japan. Shown as *Number Place* on devices set to the Japan region** (owner's decision, 2026-12-21; `PuzzleKind.displayName(regionCode:)`, tested in `NamingTests`). The Japanese App Store listing must not say Sudoku or 数独 either. *Lawyer before App Store* if the app is offered in Japan. |
| **Futoshiki** | No registration found in the US; described as the plain Japanese word for "inequality" and used by many publishers. Not found among Nikoli's marks. | Free (Tamaki Seto, 2001). | Generated; rules and blurb original. | [Wikipedia](https://en.wikipedia.org/wiki/Futoshiki), [Nikoli's US marks](https://trademark.justia.com/owners/nikoli-co-ltd-1565195) | Keep. Low risk. EU and Japanese registers not searched directly (their search sites were out of reach). |
| **Binary Puzzle** (was *Takuzu*; code name `takuzu`) | **Takuzu** is a registered trademark in France and the EU (owner reported as Réalisations-Conceptions-Idées-Jeux; INPI lists record FR3406790, whose page could not be read). **Binairo** is a live US registration covering online games (Reg. 3968801), and its makers mark it ®. Binero (France) and Tic-Tac-Logic (Conceptis) are also brand names. "Binary puzzle" is the plain descriptive name. | Free. | Generated; rules and blurb original. Blurb names Binairo as a historical fact. | [fr.wikipedia](https://fr.wikipedia.org/wiki/Takuzu), [INPI TAKUZU](https://data.inpi.fr/marques/FR3406790), [US BINAIRO](https://trademark.justia.com/790/83/binairo-79083752.html), [Conceptis history](https://www.conceptispuzzles.com/index.aspx?uri=puzzle%2Ftic-tac-logic%2Fhistory) | **Renamed** the player-facing name to *Binary Puzzle* (2026-12-21). The raw value `takuzu` stays, since it is in save data and never shown. Never show Takuzu, Binairo, Binero or Tic-Tac-Logic as the puzzle's name. |
| **Nonogram** | Generic. A 1995 US application for NONOGRAM was abandoned in 1997. Avoid **Picross** (Nintendo, registered) and **Griddlers**/**Hanjie** as product names. | Free (Ishida and Nishio, 1987). | Generated pictures; rules and blurb original. | [US 74736626 (abandoned)](https://trademarks.justia.com/747/36/nonogram-74736626.html), [US PICROSS](https://trademarks.justia.com/792/78/picross-79278074.html), [Wikipedia](https://en.wikipedia.org/wiki/Nonogram) | Keep. |
| **Latin Square** | Mathematical term, generic. | Free (Euler, 1782; Choi Seok-jeong, c. 1700). | Generated; rules and blurbs original. | Common usage | Keep. |
| **Magic Square** (3×3, 4×4) | Mathematical term, generic. | Free (Lo Shu, Khajuraho, Dürer: all centuries out of copyright). | Generated; the historic squares are only described, not reproduced. | Common usage, [Lo Shu (Wikipedia)](https://en.wikipedia.org/wiki/Lo_Shu_Square) | Keep. |
| **Magic Square** 5×5, *Squares of Baghdad* pack | Generic. "Squares of Baghdad" is a descriptive phrase with a place name. | Free (10th-century Arabic mathematics). | Generated from orthogonal Latin squares on device; no historic square is reproduced; blurb original. | Common usage | Keep. |
| **Maze**, *The Labyrinth of Crete* pack | Generic word; the Cretan labyrinth is ancient myth. Avoid branded maze names as the puzzle's name. | Free (mazes and labyrinths are ancient). | Generated on device (growing-tree carving); blurb original. | Common usage | Keep. |

## Packs, planets and the app

| Item | Status | Decision |
| --- | --- | --- |
| Pack names (The Grand Tour, The Lo Shu Turtle, Choi Seok-jeong's Squares, Pictures in the Windows, The Unequal Grid, Temple Numbers of Khajuraho, Squares of Baghdad, Euler's Thirty-Six Officers, Dürer's Engraving, The Labyrinth of Crete, Binary Lowlands, From Indiana to Tokyo) | Original phrases or names of historical people and places. Not searched one by one in registers. | Keep. |
| Pack histories | Written in our own words; checked against the closest public sources (Wikipedia's Nonogram and Lo Shu pages) and not copied. Each states facts and credits the inventors. | Keep. |
| Planet names (Planet Nine, The Inequal Moons, Binary Star, Pixel Nebula, The Officers' Ring, Turtle Shell Cluster, The Labyrinth Belt) | Original, descriptive. | Keep. |
| App icon | Drawn by `tools/make_icon.py`; no third-party art. | Keep. |
| App name **Logiverse** (was *Puzzle Universe*) | *Puzzle Universe* clashed with a live US registration, PUZZLE UNIVERSE (Reg. 6092210, 2020, Universal Screen Arts, Inc., class 28 puzzles; [US 88435591](https://trademarks.justia.com/884/35/puzzle-88435591.html)), and with *Jigsaw Puzzle Universe* and *Crossword Puzzle Universe* on the App Store. Web searches on 2026-12-21 found no trademark, App Store app or game named *Logiverse*. Rejected because already in use: Puzzleverse, Puzzlenaut, Gridverse, Gridnova, Puzzle Atlas. | **Renamed** to *Logiverse* (owner's pick, 2026-12-21). The display name, GitHub repository (mohanpednekar/logiverse), bundle ID (com.mohanpednekar.logiverse) and TestFlight group names changed with it; only internal Xcode target names keep the old name. *Lawyer before App Store:* run a full register search (USPTO, EUIPO/TMview, UK IPO, J-PlatPat, India) on *Logiverse* in classes 9, 28 and 41, and consider filing it. |

## Open decisions for the owner

1. **Sudoku in Japan.** Decided 2026-12-21: the app shows *Number Place* on devices set to the Japan region and *Sudoku* elsewhere. Still open: whether to offer the app in the Japan storefront at the first App Store release, and keeping Sudoku and 数独 out of that storefront's listing.
2. **The app's name.** Decided 2026-12-21: renamed to *Logiverse*. Still open: a full register search on Logiverse before the first App Store release, and the app's name in App Store Connect, which is changed there by hand.

## Planned puzzles not yet in the game

Peg solitaire, tangram-style shapes and mancala counting use generic names and centuries-old forms, but each needs its own row here before merge. Use the generic name only (for example avoid branded variants such as *Mankala*, which has had US registrations).

## How to clear a new puzzle or pack

1. Search the name in [USPTO](https://tmsearch.uspto.gov/), [EUIPO/TMview](https://www.tmdn.org/tmview/), [WIPO Global Brand Database](https://branddb.wipo.int/), [J-PlatPat](https://www.j-platpat.inpit.go.jp/) and [India's IP office](https://ipindiaonline.gov.in/eregister/), for classes 9, 28 and 41.
2. If any market has a live registration on the name for games or puzzles, use a generic or original player-facing name instead. Internal identifiers can keep the old name.
3. Write all rules, histories and art ourselves. Generate levels rather than copying them from books, sites or apps.
4. Add a row to the table above with sources and the decision.
