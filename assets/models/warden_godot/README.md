# Warden — native Godot pixel model

Run `scenes/ships/warden_pixel_preview.tscn` with F6, or choose **WARDEN / PIXEL MODEL** in the main menu.

The model is generated directly in GDScript. `warden_pixel_ship.gd` builds its broad prow, castle keep, pointed cockpit, buttresses, weapon sponsons and recessed engine nozzles through `warden_mesh_builder.gd`. `warden_pixel_atlas.gd` paints the 256×256 atlas through Godot Image operations. The baked resource is produced from this generator, not an imported Blender mesh.

- **2,763 triangles**, **one mesh surface**, **one material**.
- One **256×256 RGBA atlas** shared by all painted regions.
- 81 silhouette/structural pieces; 187 completely buried faces removed before joining.
- -Z forward, +Y up; 17.05 × 9.375 × 21.05 units.
- Four gun markers and two engine markers. All instances share their mesh/material resources.

Pixel texture features include heraldry, panels, masonry, rivets, timber, vents and glass tracery. Those details are painted rather than made from extra cubes. The material uses stepped lighting and selective amber/cyan emission from regions of the same atlas. The viewer renders at **480×270**, with **320×180** as a chunkier option, then enlarges with nearest sampling. MSAA, screen-space AA, TAA and debanding are disabled in this viewport. Texture minification uses nearest mipmaps for distance stability.

## Files and controls

- `scenes/ships/warden_pixel_ship.tscn`: live procedural model.
- `scenes/ships/warden_pixel_baked.tscn`: prebuilt game asset, with the same geometry and anchors.
- `assets/models/warden_godot/warden_mesh.res`: combined native ArrayMesh with shared material/atlas.
- `warden_atlas.png`: native-painted atlas export for inspection/editing; the live model paints its Image at build time.
- Drag left mouse / wheel: orbit / zoom. Buttons: front, side, rear, three-quarter. **P** changes pixel resolution, **C** toggles clay, **Esc** returns to the menu.

The current flight-model selection and balance are unchanged. This model is available to inspect and instantiate as a Godot asset. Add weapon/exhaust effects to its named markers when integrating it into a ship controller.

## Rebuild and verification

```sh
godot --headless --path . --script res://tools/assets/export_warden_godot.gd
godot --headless --path . --script res://tests/warden_godot_smoke.gd
```

The smoke check covers triangle budget, outward normals/clockwise winding, nondegenerate triangles, UV bounds, resource sharing, atlas dimensions, anchors, baked/procedural parity, view controls, render resolution, clay restoration and menu navigation. The rendered run captures all four views from the actual Godot SubViewport. Native atlas checks also verify deterministic pixels and extruded tile gutters. Original Pilgrim viewer and benchmark-navigation checks pass.
