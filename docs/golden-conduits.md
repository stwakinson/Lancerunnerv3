# Golden conduits

Artois's paired highways and main-menu routes now use a shared native Godot
effect: broad, braided gold ribbons, translucent flowing veils, travelling
glitter and light gathering at the gates. There are no external modules or
generated picture assets in this effect.

Entrance rings also have a shallow, curved gold lens. Moving arcs and sparse
glints make the threshold visible from an angle; its centre remains translucent.
Entering triggers a short ripple and a branching thread of light to the ship.
Exit rings remain open. The existing nine routes, 80 m opposing-lane separation,
magnetic capture, acceleration, braking and boost/dodge escape are preserved.

## Compare the styles

Open **Main Menu → Model & Visual Studies → Golden Conduit / Light Study**.
Choose **Braid**, **Cathedral** or **Hybrid**, then switch between Overview,
Approach, Ride and Breakout. Hybrid is the default in gameplay and the main menu.
The study uses a 650 m paired route and real traffic. Space pauses, R resets and
Escape returns to the menu. It renders at the window's native resolution using
the existing SHARP settings.

![Golden braid and entrance shimmer](golden-conduit-previews/approach.png)
![Alongside the paired routes](golden-conduit-previews/overview.png)

## Components and bounds

- `scripts/effects/golden_conduit.gd` builds route geometry once. Five materials
  control the crossed fine core, braid, veils, glitter and gate fans. All layers
  receive an explicit simulation clock, so gameplay pause and chart pause freeze
  them together.
- Ribbons use approximately 4 m sampling on the current longest 13.5 km route,
  with a hard cap of 4,096 segments per component. Expanded bounds include the
  animated weave and ribbon width. Distant braid/veil chunks, glitter and gate
  fans are culled independently; the fine core retains the distant route line.
- Glitter uses at most 512 fixed GPU instances per lane. On long routes the shader
  concentrates them in a 620 m window around the camera's route projection,
  preserving their world-space flow speed. Frame updates do not rewrite instance
  transforms or create meshes, materials or nodes.
- `golden_gate_aperture.gd` shares a bowed mesh across entrance rings, with a
  separate clock/pulse material for each entrance. Rewinding time clears old
  entry ripples.
- `golden_conduit_capture.gd` shares prepared ribbon geometry. Gameplay reserves
  16 joining effects, reuses them on entry and hides them on expiry. The menu
  reserves four. No joining mesh is built when a ship enters a lane.

The menu uses the same components at a smaller width, with the existing straight
traffic paths and fixed camera. No fullscreen pixelation or temporal blur was
added.

## Validation

Godot 4.7 headless checks cover route-centre agreement, resource reuse, static
glitter buffers, finite expanded bounds, pause/reset, aperture pulses, both
travel directions, swept entry, acceleration/braking, boost/dodge escape, NPC
routes and menu navigation. Actual OpenGL Compatibility renders cover the three
styles, all four study views, the longest gameplay route, the orbital main menu
and real mouse navigation to/from the study.

Reviewed captures in this folder are actual engine output. The cloud renderer
uses software OpenGL and cannot provide representative player-hardware frame
rates. Forward+/Windows D3D12 glow and performance still need local verification.
