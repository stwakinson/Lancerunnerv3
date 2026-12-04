# Artois orbital main menu

Starting the game now opens a branded Lancerunner menu above Artois. `project.godot` still targets `scenes/menu.tscn`, whose root now builds the new interface and an isolated 640×360 orbital backdrop. Every existing return-to-menu route therefore reaches the same new screen without changing gameplay scenes or saved games.

The composition places the controls on the left, Montjoie as a large transparent pixel-art billboard above the planet to the right, and four golden highway gates with animated filament receding through the foreground. The existing nebula, planet and atmosphere materials keep continuity with the visual demo. Twenty-six merchant, local and patrol-shaped ships move on deterministic looping lane, transit and holding routes. Counts stay fixed, no physics or combat is run, and the menu does not open or alter the economy, reputation or mission save. Slight camera and battleship drift, planetary rotation and filament shimmer animate the scene.

## Navigation

- **Artois System / Explore** is the primary action; Enter launches it when no menu panel has focus.
- **Skirmish Modes** retains Infinite and Classic through the existing loading scene.
- **Model & Visual Studies** contains the original visual benchmark and Pilgrim/Warden model viewers.
- Escape closes the current panel; Quit is explicit. All transitions use the existing SceneFader.

The scene and interface are split between `scripts/menu/artois_menu_backdrop.gd` and `scripts/ui/artois_main_menu.gd`. A small canvas shader fades scenery behind the menu for readable text. The low-resolution background is enlarged with nearest sampling. The flagship is a billboard with authentic transparent alpha; the fixed camera preserves its perspective. See `assets/artois/menu/README.md` for asset details.

## Validation

`tests/artois_menu_smoke.gd` checks startup configuration, loaded transparent art, the 640×360 viewport, bounded gate/traffic counts, independent movement over long simulated durations, responsive primary-control bounds, panel/keyboard behaviour, real multi-frame GUI clicks and launch into Artois. Its rendered version captures the actual startup screen and unobstructed vista.

`tests/artois_menu_modes_smoke.gd` launches both Infinite and Classic from the new menu through loading into the actual game. Existing benchmark navigation, Pilgrim viewer, Warden viewer, mouse/pause navigation and Artois navigation smoke tests also pass.

The full legacy-loading route test triggers a Godot 4.7 shutdown warning for one zero-reference RefCounted instance after both modes finish. The new menu-only headless/rendered runs are clean; this warning was isolated to the legacy loading integration run and is not a script diagnostic.
