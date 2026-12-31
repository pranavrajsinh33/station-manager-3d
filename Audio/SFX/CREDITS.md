The departure-ready bell in `departure_ready.wav` is an original synthesized two-pulse notification, mono 44.1 kHz 16-bit PCM.

# Station PA Announcement Chimes

`change.wav`, `express.wav`, and `delay.wav` are original synthesized Indian Railways–style PA chimes (mono 44.1 kHz 16-bit PCM WAV with soft harmonic partials and station-hall echo), wired directly to `Audio/manifest.json`'s `OptionalVoice` slots.

# Station PA Voice Announcements (`../PA/`)

Generated with `en-IN-NeerjaNeural` (via `edge-tts`) with station-speaker bandpass EQ (`240 Hz–4.8 kHz`) and gentle hall echo (`120 ms`), stored as compact mono Ogg Vorbis (`1.4 MB` total for all 16 train services × 8 platforms × stopping and non-stop announcements).

# Rolling stock effects

`rail_joint.wav` and `door_warning.wav` are original synthesized effects, mono 44.1 kHz 16-bit PCM. The wheel impact uses a noise transient and damped resonances. The door warning uses two short electronic pulses.

# Train Horn SFX Credits

Downloaded from Wikimedia Commons and converted to mono 44.1 kHz 16-bit PCM WAV (trimmed to 2.8s with fade-out):

- `horn_local.wav` — [Makrofon DB Baureihe 628.ogg](https://commons.wikimedia.org/wiki/File:Makrofon_DB_Baureihe_628.ogg) (CC BY-SA 3.0)
- `horn_express.wav` — [Nathan P5.ogg](https://commons.wikimedia.org/wiki/File:Nathan_P5.ogg) (CC0)
- `horn_vande.wav` — [AirChime K5LA.ogg](https://commons.wikimedia.org/wiki/File:AirChime_K5LA.ogg) (CC0)
- `horn_goods.wav` — [Leslie A200-156.ogg](https://commons.wikimedia.org/wiki/File:Leslie_A200-156.ogg) (CC0)

## Track Running Ambience Loop

- `../Ambience/rumble.ogg` — [Train sounds from Rome 02.ogg](https://commons.wikimedia.org/wiki/File:Train_sounds_from_Rome_02.ogg) (CC BY-SA 3.0), trimmed and crossfade-looped to 12.0s mono Ogg Vorbis.
