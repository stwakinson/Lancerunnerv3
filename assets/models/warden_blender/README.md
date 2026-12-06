# Warden patrol fighter — Blender asset

Recreation of the original top-middle Warden study: broad armoured prow, recessed
pointed amber cockpit, gun-bearing shoulders, attached buttresses, low castle
keep and two heavy engine pods. Surface details are painted pixels: seams,
masonry, rivets, vents, leading, heraldry and wear are not individual cubes.

- **4,416 triangles**, one exported mesh, **one material**.
- One **256×256 pixel atlas** with nearest sampling.
- 17.15 m wide × 9.14 m high × 21.32 m long; **−Z forward, +Y up** in Godot.
- Four named gun hardpoints and two engine hardpoints.
- Separately named editable assemblies in the Blender source; combined mesh in
  the GLB. Fully buried assembly faces are removed before export.
- Metric planar UVs at eight texels per metre for ordinary surfaces; dedicated
  cockpit, engine, heraldic and window artwork uses separate atlas islands.
- Baked vertex contact occlusion, flat normals, no texture filtering blur or
  fullscreen pixelation effect.

## Inspect and use

In Lancerunner, open **Main Menu → Model & Visual Studies → Warden / Blender
Model**. Drag to orbit, wheel to zoom, choose an orthographic view, press **C**
for clay, **A** for the atlas, **R** to reset, or **Escape** to return.

Instantiate `res://scenes/ships/warden_blender_ship.tscn` to use the asset. Multiple
instances share the imported mesh and material. The current player ship and NPC
models are unaffected by this asset study.

Open `source/warden_source.blend` in Blender to edit individual assemblies. It
includes the packed texture, studio lights, review camera and named hardpoints.
The `.gdignore` prevents Godot from importing the Blender studio as a second ship.

`warden_patrol_fighter.glb` is the portable opaque PBR export, with its texture
embedded. The atlas **alpha channel stores an emission mask**, not transparency.
The Blender source and supplied Godot shader use it for amber glass and cyan
engine light. A generic GLB viewer shows the painted colours without that custom
emission. Use the supplied Godot scene/material to retain the selective glow.

Keep the atlas import lossless, disable alpha-border correction/premultiplication,
and leave the material opaque. The checked-in `.import` file preserves RGB beneath
zero-alpha mask pixels. Enabling transparency would make most of the hull vanish.

## Rebuild

From the repository root:

```sh
python3 tools/assets/warden_blender/make_atlas.py
blender --background --threads 4 --factory-startup --python tools/assets/warden_blender/build_warden.py -- --stage blockout
blender --background --threads 4 --factory-startup --python tools/assets/warden_blender/build_warden.py -- --stage final --skip-render
```

Omit `--skip-render` to create six real Blender review renders. Use `--renders`
to choose their output folder (the default is a temporary review folder);
`--samples` controls Cycles samples. The build
does not require Blender add-ons. The atlas generator uses Pillow. The cloud
Blender build lacks Draco compression, so export is intentionally uncompressed.

The source validator and Godot smoke check verify actual geometry, UVs, atlas
pixels, shared resources and viewer/menu controls. Blender 4.3.2 and Godot 4.7
were used. Target-hardware performance is not inferred from the cloud renderer.

```sh
blender --background assets/models/warden_blender/source/warden_source.blend --python-exit-code 1 --python tools/assets/warden_blender/validate_warden.py
godot --headless --path . --script res://tests/warden_blender_smoke.gd
```
