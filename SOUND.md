# Sound effects

Logiverse's original effects are synthesized from short oscillator/glide envelopes in `PuzzleCore/Sources/PuzzleCore/SoundEffects.swift`. They use no sampled recordings, third-party assets or music. Ordinary board actions are quiet and brief; warnings descend, valid moves/chimes rise, and rare cosmic rewards have longer, distinct cues. Puzzle families use glass-like number tones, softer paint strokes, tactile move tones and water glides. Packs vary the timbre by region ID without imitating folk melodies or suggesting a particular tradition; Expedition, League and cosmic progression keep a cosmic palette. iOS synthesizes WAVs on demand and caches up to 64; no assets download.

Settings → Gameplay → Sound effects controls playback independently from Haptic feedback. Both use the same semantic event vocabulary ([HAPTICS.md](HAPTICS.md)) but separate priority gates. Navigation that was silent remains silent. Effects use iOS's ambient audio session, respecting Silent mode and mixing with the player's audio. When the app goes inactive, an audio interruption starts, headphones disconnect or effects are turned off, the current effect ends; effects do not resume automatically. No background audio, forced volume, speaker routing or music. This PR adds iOS playback, not Apple Watch audio.

Linux tests verify deterministic, bounded valid WAVs for every event, distinct themes and cosmic overrides. Native tests check independent settings/gates, actual board input, interruptions and the visible toggle. Before public use, listen on a physical device in normal and Silent modes with another audio app playing; check rapid moves, warnings, celebrations and interruption. Simulator tests cannot prove sound quality or Silent-switch behavior. Music is separate.


## Optional original soundtrack

Music is an original eight-bar 72 BPM score built from oscillators, extended diatonic chords, sparse melody and overlapping pad tails on a circular waveform. Themes use distinct tonal and timbral profiles for puzzles, regions and cosmic areas; no borrowed melodies, recordings, imitation of traditional folk music, assets or paid services. Music and sound effects have separate settings. Music defaults off, volume at a quarter of a quiet maximum. The 0.6-second fade between themes uses at most two owned loop players and does not follow the puzzle clock or input. Rendering is cancellable off the main actor with a three-loop cache.

Like sound effects, music respects Silent mode and other audio through the shared ambient session. It stops during app inactivity, interruptions, ad sheets and headphone loss; it never restarts a stale render. It may resume only on an eligible interruption end/route or explicit enable. Native and physical verification is needed for actual seamless mixing, theme changes, volume, and Silent mode.


Progression anticipation applies only to existing ambient playback: a short
volume envelope begins quietly and swells as the flight approaches, while
rare completions use their matching bounded gain. The chosen theme and loop
are not changed, restarted or newly generated for intensity. The user volume
remains a hard ceiling; stale presentation tokens cannot affect a new flight.
End, skip or cancellation restores normal volume; ad suppression, disabling
music, backgrounding, route loss and interruption discard the envelope.
No change to the soundtrack generator, effect material, puzzle timing or
competitive play. Verify actual fades and silent-mode behavior on hardware.
