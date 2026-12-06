# Warden patrol fighter — Blender recreation

The original top-middle Warden concept is now an editable Blender model and a
reusable Godot asset. The broad armoured prow, recessed amber cockpit, forward
gun sponsons, attached buttresses, compact battlements and twin engine pods carry
the silhouette. Panel seams, rivets, masonry, vents, heraldry and wear are pixels
in one atlas.

**4,416 triangles · one mesh · one material · one 256×256 atlas.**

Open **Main Menu → Model & Visual Studies → Warden / Blender Model**. The native
SHARP viewer has front, side, rear, top and three-quarter views, drag orbit, wheel
zoom, clay and atlas modes. The old procedural Warden remains available as its
own study. The flight-model selection is unchanged.

![Actual Godot render](blender-warden-previews/three-quarter.png)
![Actual Godot rear view](blender-warden-previews/rear.png)

## Files

- [Editable Blender source](../assets/models/warden_blender/source/warden_source.blend)
- [Portable GLB](../assets/models/warden_blender/warden_patrol_fighter.glb)
- [Atlas and UV/palette layout](../assets/models/warden_blender/atlas_layout.json)
- [Reusable Godot ship scene](../scenes/ships/warden_blender_ship.tscn)
- [Asset notes and rebuild commands](../assets/models/warden_blender/README.md)

The source includes separately named assemblies, a packed texture, review camera,
studio lights and six hardpoints. The GLB combines the hull into one mesh, uses
−Z forward/+Y up and keeps four gun and two engine markers. The single atlas's
alpha channel packs selective amber/cyan emission; the material is opaque. The
supplied Godot scene restores that glow. Generic GLB viewers show the painted
opaque PBR fallback.

## Review and validation

The model was inspected as a clay blockout from front, side, rear, top and both
quarter views, then refined and textured. The rear tower was shortened, the
window strip UVs were cropped to prevent squashing, and the export orientation
was corrected against the real engine view. Fully buried assembly faces are
removed before export; flat normals and vertex contact occlusion are preserved.

The Blender source validator reports valid geometry, normals, UVs and AO, one
material/atlas and one connected assembly contact graph within a 0.035 m
tolerance. This is a conservative attachment check, not a watertight boolean
union. Ordinary surfaces map at approximately eight texels/metre without
anisotropic stretching; the cockpit, windows, engines and heraldic art have
dedicated islands.

Godot checks validate the imported GLB's triangle/material counts, winding,
nondegenerate geometry, UVs, AO, hardpoint orientation, shared resource reuse and
both raw and custom-material atlas pixels. The actual UI was exercised for all
angles, clay/atlas modes, orbit/zoom, resizing and the main-menu roundtrip.
Existing main-menu and conduit-navigation regressions pass.

Validation used Blender 4.3.2 and Godot 4.7 headless/OpenGL Compatibility. The
renders here are actual engine output, with no generated backdrop or image-based
model substitute. Windows D3D12 appearance and target-hardware performance remain
for local verification.
