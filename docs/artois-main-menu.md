# Artois orbital main menu

Starting the game now opens a branded Lancerunner menu above Artois. `project.godot` still targets `scenes/menu.tscn`, whose root now builds the new interface and an isolated orbital backdrop rendered at the physical window resolution. Every existing return-to-menu route therefore reaches the same new screen without changing gameplay scenes or saved games.

The composition places the controls on the left, Montjoie as a large transparent pixel-art billboard above the planet to the right, a warm sun visible to its right, and eight golden highway gates forming two vertically separated travel lanes. The existing nebula, planet and atmosphere materials keep continuity with the visual demo. Twenty-six merchant, local and patrol-shaped ships follow deterministic looping routes through the actual gate centres. Each direction has its own four-gate lane; ships approach at normal speed, ease into capture and 10× highway speed, brake smoothly, and depart. Feeder wisps converge at the entrances, and animated golden filaments link the gates. Counts stay fixed, no physics or combat is run, and the menu does not open or alter the economy, reputation or mission save. The camera and battleship stay fixed to avoid texture crawl; planetary rotation, traffic and filament shimmer animate the scene. The battleship sits farther back than in the initial composition.

## Navigation

- **Artois System / Explore** is the primary action; Enter launches it when no menu panel has focus.
- **Skirmish Modes** retains Infinite and Classic through the existing loading scene.
- **Model & Visual Studies** contains the original visual benchmark and Pilgrim/Warden model viewers.
- Escape closes the current panel; Quit is explicit. All transitions use the existing SceneFader.

The scene and interface are split between `scripts/menu/artois_menu_backdrop.gd` and `scripts/ui/artois_main_menu.gd`. A small canvas shader fades scenery behind the menu for readable text. The menu, Artois flight/landing scenes, visual benchmark and Warden viewer start in SHARP mode at native window resolution. Texture sampling preserves the source pixel art; no fullscreen pixelation or temporal blur is added. Optional low-resolution study modes remain available through P. Landing scenes retain their authored 640×360 coordinates and centred cover framing so their parallax and clickable hotspots stay aligned. The flagship is a billboard with authentic transparent alpha; the fixed camera preserves its perspective. See `assets/artois/menu/README.md` for asset details.

## Validation

`tests/artois_menu_smoke.gd` checks startup configuration, loaded transparent art, the native-resolution viewport, sun placement, fixed camera/billboard, bounded gate/traffic counts, independent movement over long simulated durations, responsive primary-control bounds, panel/keyboard behaviour, real multi-frame GUI clicks and launch into Artois. Its rendered version captures the actual startup screen and unobstructed vista.

`tests/artois_menu_modes_smoke.gd` launches both Infinite and Classic from the new menu through loading into the actual game. Existing benchmark navigation, Pilgrim viewer, Warden viewer, mouse/pause navigation and Artois navigation smoke tests also pass.

The full legacy-loading route test triggers a Godot 4.7 shutdown warning for one zero-reference RefCounted instance after both modes finish. The new menu-only headless/rendered runs are clean; this warning was isolated to the legacy loading integration run and is not a script diagnostic.

`tests/artois_menu_lanes_smoke.gd` checks exact gate crossings, separated directions, smooth acceleration/braking, 10× cruise and deterministic long-running motion. `tests/sharp_rendering_smoke.gd` checks native rendering, window resize handling, source filtering, the landing canvas transform and the optional study modes.

VSync is explicitly enabled in project settings and enforced by the startup autoload. Godot already defaults to VSync, so this is not proof of the reported Windows tearing cause. Hardware/display presentation must be checked on the affected PC; the cloud renderer cannot reproduce its Windows D3D12 driver path.
