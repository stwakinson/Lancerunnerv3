# Artois main-menu battleship

`valois_battleship.png` is a generated transparent pixel-art cutout of the dark Valois Montjoie cathedral battleship. It has real RGBA alpha and no sheet labels, border, background or game UI. The three-quarter view faces left and uses the established sealed ram, forward batteries, recessed amber windows and blue-black cathedral structure.

The title-screen backdrop uses it as an unshaded, nearest-filtered Sprite3D billboard, depth-tested among the planet, gates and traffic. The fixed menu camera moves less than a pixel; this single-view sprite is an intentional scenic billboard, not a fully orbitable model or a gameplay collision object. Source art is 1774×887; the whole backdrop renders at 640×360.

The backdrop is authored in `scripts/menu/artois_menu_backdrop.gd`. The generated asset was reviewed for clean alpha and silhouette before use. Native rendered menu/vista captures are in `docs/artois-menu-previews/`.
