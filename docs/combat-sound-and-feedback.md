# Combat sound and feedback

Artois now gives confirmed combat actions distinct sounds and readable HUD cues.
The first sound palette uses heavy mechanical transients, metallic resonances,
ward tones and layered engines to suit the medieval space setting. These are
original procedurally authored WAV assets, retained with a deterministic Python
generator so individual sounds can be tuned or replaced later.

## Playing and controls

Lance and Longbow guns have different reports. A directional knight-shield block,
passive ward absorption, armour strike, exposed hull impact and ward break each
have their own cue. Explosions, missile release/impact, lock acquisition/confirmation,
recovery supplies, dry energy and physical dodges also produce appropriate sounds.
Sound triggers follow successful gameplay actions; rejected fire or missile
launches do not invent shot or hit cues. Holding an energy-starved weapon produces
a rate-limited dry cue.

Engine layers follow actual speed, afterburner, cruise and spool state. Cancelling
or completing cruise charge stops the charging sound. Critical hull gives a
restrained periodic warning. The incoming missile alert watches real approaching
hostile seekers; this pass does not grant NPCs new missiles or change combat
balance.

**Escape → Sound Effects** adjusts volume or mute. These preferences persist in
`user://lancerunner_audio.cfg`, independently of cargo/mission market saves.
Pause, map and character screens stop combat audio; docking stops the engines and
rejects new outside cues while allowing a short explosion tail to finish. Scene
exit releases all voices.

Hit confirmation appears at the actual projected impact point. Ordinary hits
last 0.16 seconds; gold destruction confirmation lasts 0.5 seconds. Incoming arcs
indicate the attack bearing, including an explicit rear cue, and briefly highlight
the defence layer that took the largest part of the hit. A weak partial block or
one depleted ward point does not mask larger hull damage. Ward-break sound can
play alongside a different dominant hit layer. Critical hull uses a thin red edge
and legible label, without camera shake or fullscreen flash. All feedback remains
input-transparent and follows gameplay time, including pause/map freezes.

## Implementation and cost

- `scripts/audio/artois_audio.gd` preloads 23 WAV assets (about 1.94 MB), creates
  12 positional voices, six player/warning voices and three engine layers, and
  reuses that fixed pool. Positional sounds beyond 800 m are rejected. Priorities,
  per-event cooldowns and concurrency limits keep gunfire from taking every voice.
- The dedicated `ArtoisSFX` bus uses a compressor and limiter. Player reports and
  warning cues remain separate from the limited spatial voice pool. Subtle pitch
  variation reduces repetition.
- `scripts/artois/artois_combat_presentation.gd` routes confirmed events and owns
  flight/lock/warning timing. Damage, inventory, reputation and mission rules
  remain in their existing gameplay components.
- `scripts/artois/artois_combat_feedback.gd` stores short-lived state with at most
  four incoming events. `artois_target_hud.gd` draws it at native resolution and
  retains correct projection/cropping in optional pixel and 4:3 views.
- Clearing an encounter now returns a selected removed enemy to the planet port,
  preventing the chart from retaining an invalid combat target.

## Validation

The sound-bank smoke validates PCM format, distinct clip content, headroom, fades,
loop seams, the 3 MiB budget, fixed voice identities over 512 events, priority
pressure, cooldowns, distance culling, mute, engines, transition tails and saved
preferences. The integrated combat-audio smoke exercises actual firing, damage
layers, weak blocks, ward depletion, missile locks/launch rejection, supply use,
seekers, dodge, cruise cancellation, pause controls, map and docking paths.

The feedback smoke covers confirmed-hit and NPC false-positive filtering, expiry,
bounded incoming cues, camera/rear bearings, native/pixel/4:3 projection, pause
behaviour and actual GUI clicks through the HUD. It also runs rendered OpenGL
captures. Existing combat, ordnance, mouse, cargo, tactical AI and explosion-pool
smokes check the surrounding gameplay.

A real Godot effects-bus capture of overlapping weapon, impact, warning, missile,
engine and destruction playback measured a peak of -5.34 dBFS with zero clipped
samples over 4.92 seconds. This checks actual mixer output, rather than only the
source WAVs; it does not replace a listening pass on the player's audio hardware.
The [captured mix report](performance/combat-audio-mix.json) records the scenario.

![Combat feedback in Artois](combat-feedback-previews/artois-combat-feedback.png)

![Pause-menu sound controls](combat-feedback-previews/artois-sound-options.png)
