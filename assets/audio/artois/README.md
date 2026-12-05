# Artois combat sound bank

Original procedural sound effects authored for Lancerunner. All sound content
comes from the accompanying Python synthesis code: filtered noise, transients,
resonances and oscillators. No third-party samples, recordings or soundfonts are
used. The files are game assets, with the generator retained for later tuning.

The bank contains 20 one-shot combat/flight cues and three two-second engine
loops. All files are mono, 44.1 kHz, PCM16. The tracked Godot import settings keep
PCM data and disable extra normalization or trimming. The audio manager enables
loop regions for the three engine streams during configuration.

Rebuild from the repository root with Python's standard library:

```sh
python3 tools/audio/build_artois_sfx.py
```

Optional `--output`, `--audition` and `--report` arguments write a separate bank,
concatenated audition and signal measurements. The generator preserves existing
Godot import UIDs and pins existing WAV metadata to uncompressed PCM.

See `docs/combat-sound-and-feedback.md` for game integration and validation.
