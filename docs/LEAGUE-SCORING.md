# Scored League V3

The internal Dev save can preview scored League from the Dev panel. V1/V2 real competition and all historic records remain unchanged; V3 will not publish to any existing lower-is-better time board.

* Daily challenge slots: 5 in leagues 1–9, 6 in Singularity. Best 1/2/2/3/3/4/4/5/5/6 scores count each day. Weekly scores sum the seven UTC days, including zeros for unsolved puzzles. Equal scores share rank, with no time tiebreaker.
* All players see the same five challenge types/difficulty, but boards use a deterministic per-player key and are hidden until Start. The sixth type remains secret until all five are solved. Each slot has one ranked Start; resume continues wall time, abandon is zero.
* Reference time is a deterministic logical-work estimate (not CPU execution time). Time efficiency is 100 points at reference pace; variable-move puzzles use 80% time and 20% move efficiency. Fixed-input puzzles use time alone. Undo penalties are already included in time. Reference moves aren't displayed until solve. Scores are integer hundredths capped at 1000 points per puzzle.
* League entry is free; no Hint or Check, no paid advantage. Dev preview ranks and payouts are simulated and isolated from the real save. No user or provider score is fabricated.
* Production activation requires separate V3 high-is-better recurring provider boards, actual occurrence/identity/population/tie verification and a deliberate UTC week cutover. Existing time boards must not be repurposed. No backend means modified-client cheating, alternate accounts and calibration variance cannot be eliminated merely by deterministic seeds.
