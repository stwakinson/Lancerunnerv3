# Destruction-frame preparation

A reported brief hitch when a ship explodes prompted inspection of the combined
impact, destruction and cargo-drop path. Cargo survival rolls are small and its
mesh was already shared. The effect path, however, created fresh primitive
meshes, materials, MultiMeshes and scene nodes for both the impact and explosion
in the same frame. At the burst limit, queued deletions also allowed many more
than 32 roots to exist until the frame ended.

Artois now prepares 32 reusable effect slots and 128 reusable cargo canisters
while the system loads. Effect slots share three primitive meshes and retain
independent fading materials and fragment buffers. Overflow immediately reuses
the oldest slot. Cargo pickup and expiry return their instances to the hidden
pool. Hidden idle slots neither draw nor run individual processing callbacks.

A tiny, undisplayed viewport also draws representative real effect/canister
formats once during loading. It uses private state so it cannot expose loot,
consume a burst slot or change an active effect. This moves an initial rendering
submission away from the destruction frame. Headless runs skip that step.

The core and ring stop drawing when their fades finish at 0.28 and 0.65 seconds.
Previously they continued growing at zero alpha until the full 2.8-second debris
lifetime ended. Drift and the appearance of visible phases are unchanged.

Cargo remains randomized at death from the actual current manifest. NPC cargo
changes with trade routes, so precomputing a ship's final loot at system entry
would be unnecessary and could become stale. Inventory saves, faction penalties,
mission kills and salvage quantities retain their existing rules.

## Measurements

Godot 4.7, Linux cloud environment. These are CPU call times and held resource
counts, not end-to-end frame times or measurements of the player's GPU.

| Effect benchmark | Before | After |
| --- | ---: | ---: |
| Initial pool setup | 20 µs | 2,505 µs |
| First destruction emission | 1,241 µs | 91 µs |
| Median emission over 128 calls | 256 µs | 22 µs |
| New rendering resources over 128 calls | 896 | 0 |
| Roots before the frame's deletion flush | 128 | 32 |
| Median update of 32 late bursts | 619 µs | 342 µs |
| Visible instances after the flash/ring fade | 96 | 32 |

Raw [before](performance/destruction-before.json) and
[after](performance/destruction-after.json) reports are included. Reproduce a
current report with the project's Godot executable:

```sh
godot --headless --path . --script res://tests/artois_effects_benchmark.gd -- --report=/tmp/destruction.json
```

An isolated worst-case cargo check with all 128 canisters reduced update CPU
cost from roughly 0.34–0.52 ms to 0.18–0.23 ms per step. Preparing its instances
added about 2 ms to loading; a normal ship drops far fewer canisters.

Rendered OpenGL checks measured 96 → 32 draws for 32 late explosions. Seeded,
same-camera single-burst captures at 0.12, 0.4 and 0.8 seconds were pixel-identical.
With 32 overlapping additive bursts, 1,304 of 921,600 pixels differed by at most
one RGB level because draw order changed. Raw [render counts before](performance/destruction-render-before.json),
[after](performance/destruction-render-after.json) and [pixel comparison](performance/destruction-pixel-comparison.json)
are included.

The loading viewport also passed an actual draw test on the cloud OpenGL
renderer: four representative sources submitted five visible draw calls and
the temporary world was freed after one frame, without changing the pools.
That does not establish Windows D3D12 pipeline-cache behaviour or prove the
reported PC hitch has disappeared. The CPU/resource savings and removal of
zero-alpha geometry are directly checked; hardware presentation remains a local
verification.

## Checks

The effect pool test checks stable node/resource identities across 128 emissions,
oldest-first overflow, independent fade state, effect kinds/counts/lifetimes,
visible fade curves, drift and reuse after expiry. Cargo smoke checks real NPC
and quest deaths, persistence, pickup, selection, expiry and clean instance reuse.
The render warmup smoke checks an actual offscreen draw without mutating sources
or creating real cargo/effects. Existing combat, ordnance, law and traffic smoke
checks cover the surrounding death flow.
