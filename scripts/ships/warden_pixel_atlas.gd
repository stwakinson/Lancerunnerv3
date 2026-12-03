extends RefCounted
## Original pixel painting, built entirely by Godot Image operations at runtime.
## The 4 x 4 cells are 64 px; every 60 px painting has 2 px extruded gutters.
## Keep nearest filtering on the ImageTexture. No source PNG, noise, or mipmaps.

const ATLAS_SIZE: int = 256
const TILE_SIZE: int = 64
const GUTTER: int = 2
const CONTENT_SIZE: int = 60
const TILE_NAMES: Array[String] = [
	"ivory_panels", "ivory_brick", "slate_roof", "iron_ribs",
	"brass_panel", "dark_timber", "red_cross_shield", "amber_pointed_cockpit",
	"cyan_nozzle", "red_panels", "vent_grille", "ivory_edging",
	"dark_underside", "amber_windows", "gun_bore", "bronze_rivets",
]

# Five-tone ramps shift from cool / earthy shadows to warm painted highlights.
const IVORY: Array[Color] = [Color("444c50"), Color("818575"), Color("b9b7a0"), Color("ded8b8"), Color("fff0ce")]
const SLATE: Array[Color] = [Color("101c2a"), Color("1c2d41"), Color("2b4359"), Color("466076"), Color("79828b")]
const IRON: Array[Color] = [Color("0d1821"), Color("23323e"), Color("3a4b56"), Color("61717a"), Color("97a19b")]
const BRASS: Array[Color] = [Color("403126"), Color("765431"), Color("ab7e42"), Color("d6ac60"), Color("ffe0a0")]
const WOOD: Array[Color] = [Color("201e25"), Color("372b2c"), Color("574030"), Color("7b5739"), Color("ad7b48")]
const RED: Array[Color] = [Color("371e2b"), Color("612c37"), Color("963b40"), Color("bf584c"), Color("e68b68")]
const AMBER: Array[Color] = [Color("502d24"), Color("8e4b29"), Color("c77c32"), Color("edb94f"), Color("fff1a1")]
const CYAN: Array[Color] = [Color("11262e"), Color("1c4751"), Color("34767c"), Color("69b8b2"), Color("b1e3cd")]


static func build() -> Image:
	var atlas: Image = Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	atlas.fill(IRON[0])
	for index: int in range(16):
		var tile: Image = _paint_tile(index)
		var origin: Vector2i = Vector2i((index % 4) * TILE_SIZE, (index >> 2) * TILE_SIZE)
		atlas.blit_rect(tile, Rect2i(0, 0, CONTENT_SIZE, CONTENT_SIZE), origin + Vector2i(GUTTER, GUTTER))
		# Copy the edge pixels, including corners, rather than leave empty padding.
		for offset: int in range(TILE_SIZE):
			var source: int = clampi(offset - GUTTER, 0, CONTENT_SIZE - 1)
			for gutter: int in range(GUTTER):
				atlas.set_pixel(origin.x + offset, origin.y + gutter, tile.get_pixel(source, 0))
				atlas.set_pixel(origin.x + offset, origin.y + TILE_SIZE - 1 - gutter, tile.get_pixel(source, CONTENT_SIZE - 1))
				atlas.set_pixel(origin.x + gutter, origin.y + offset, tile.get_pixel(0, source))
				atlas.set_pixel(origin.x + TILE_SIZE - 1 - gutter, origin.y + offset, tile.get_pixel(CONTENT_SIZE - 1, source))
	return atlas


static func _paint_tile(index: int) -> Image:
	var tile: Image = Image.create(CONTENT_SIZE, CONTENT_SIZE, false, Image.FORMAT_RGBA8)
	tile.fill(IRON[0])
	match index:
		0: _ivory_panels(tile)
		1: _ivory_brick(tile)
		2: _slate_roof(tile)
		3: _iron_ribs(tile)
		4: _brass_panel(tile)
		5: _dark_timber(tile)
		6: _shield(tile)
		7: _cockpit(tile)
		8: _nozzle(tile)
		9: _red_panels(tile)
		10: _grille(tile)
		11: _ivory_edge(tile)
		12: _underside(tile)
		13: _windows(tile)
		14: _gun_bore(tile)
		15: _bronze_rivets(tile)
	return tile


static func _rect(image: Image, x: int, y: int, width: int, height: int, color: Color) -> void:
	var area: Rect2i = Rect2i(x, y, width, height).intersection(Rect2i(0, 0, CONTENT_SIZE, CONTENT_SIZE))
	if area.has_area():
		image.fill_rect(area, color)


static func _plate(image: Image, area: Rect2i, color: Color, light: Color, shadow: Color) -> void:
	_rect(image, area.position.x, area.position.y, area.size.x, area.size.y, color)
	_rect(image, area.position.x, area.position.y, area.size.x, 2, light)
	_rect(image, area.position.x, area.position.y, 2, area.size.y, light)
	_rect(image, area.end.x - 2, area.position.y + 2, 2, area.size.y - 2, shadow)
	_rect(image, area.position.x + 2, area.end.y - 2, area.size.x - 2, 2, shadow)


static func _line(image: Image, start: Vector2i, finish: Vector2i, color: Color, width: int = 2) -> void:
	# Integer Bresenham. Thick square stamps preserve hard, unfiltered pixels.
	var x: int = start.x
	var y: int = start.y
	var dx: int = absi(finish.x - x)
	var dy: int = -absi(finish.y - y)
	var sx: int = 1 if x < finish.x else -1
	var sy: int = 1 if y < finish.y else -1
	var error: int = dx + dy
	var half: int = width >> 1
	while true:
		_rect(image, x - half, y - half, width, width, color)
		if x == finish.x and y == finish.y:
			break
		var doubled: int = 2 * error
		if doubled >= dy:
			error += dy
			x += sx
		if doubled <= dx:
			error += dx
			y += sy


static func _polygon(image: Image, points: Array[Vector2i], color: Color) -> void:
	var polygon: PackedVector2Array = PackedVector2Array()
	for point: Vector2i in points:
		polygon.append(Vector2(point))
	for y: int in range(CONTENT_SIZE):
		for x: int in range(CONTENT_SIZE):
			if Geometry2D.is_point_in_polygon(Vector2(float(x) + 0.5, float(y) + 0.5), polygon):
				image.set_pixel(x, y, color)


static func _octagon(image: Image, radius: int, color: Color) -> void:
	var corner: int = roundi(float(radius) * 0.42)
	_polygon(image, [Vector2i(30 - corner, 30 - radius), Vector2i(30 + corner, 30 - radius),
		Vector2i(30 + radius, 30 - corner), Vector2i(30 + radius, 30 + corner),
		Vector2i(30 + corner, 30 + radius), Vector2i(30 - corner, 30 + radius),
		Vector2i(30 - radius, 30 + corner), Vector2i(30 - radius, 30 - corner)], color)


static func _rivet(image: Image, x: int, y: int, dark: Color, light: Color) -> void:
	_rect(image, x, y, 4, 4, dark)
	_rect(image, x, y, 2, 2, light)


static func _chip(image: Image, x: int, y: int, width: int, dark: Color, light: Color) -> void:
	_rect(image, x, y, width, 2, dark)
	_rect(image, x, y + 2, maxi(2, width - 2), 1, light)


static func _ivory_panels(image: Image) -> void:
	image.fill(IVORY[0])
	var panels: Array[Rect2i] = [Rect2i(0, 0, 29, 29), Rect2i(31, 0, 29, 29),
		Rect2i(0, 31, 19, 29), Rect2i(21, 31, 39, 29)]
	for area: Rect2i in panels:
		_plate(image, area, IVORY[2], IVORY[3], IVORY[1])
		_rivet(image, area.position.x + 4, area.position.y + 5, IVORY[1], IVORY[4])
		_rivet(image, area.end.x - 8, area.end.y - 8, IVORY[1], IVORY[3])
	_rect(image, 35, 14, 17, 2, IVORY[3])
	_rect(image, 27, 44, 22, 2, IVORY[1])
	_chip(image, 12, 0, 6, IVORY[1], IVORY[4])
	_chip(image, 42, 31, 7, IVORY[0], IVORY[3])
	_chip(image, 0, 44, 4, IVORY[1], IVORY[4])


static func _ivory_brick(image: Image) -> void:
	image.fill(IVORY[0])
	for row: int in range(4):
		var offset: int = -15 if row % 2 == 1 else 0
		for column: int in range(3):
			var x: int = offset + column * 30
			var tone: Color = IVORY[2] if (row + column) % 3 == 0 else IVORY[3]
			_plate(image, Rect2i(x, row * 15, 28, 13), tone, IVORY[4], IVORY[1])
	_chip(image, 8, 15, 6, IVORY[1], IVORY[3])
	_chip(image, 35, 30, 5, IVORY[0], IVORY[3])
	_chip(image, 9, 45, 4, IVORY[1], IVORY[4])


static func _slate_roof(image: Image) -> void:
	image.fill(SLATE[0])
	for row: int in range(4):
		var offset: int = -15 if row % 2 == 1 else 0
		for column: int in range(3):
			var x: int = offset + column * 30
			var y: int = row * 15
			_polygon(image, [Vector2i(x, y), Vector2i(x + 28, y), Vector2i(x + 28, y + 10),
				Vector2i(x + 24, y + 13), Vector2i(x + 4, y + 13), Vector2i(x, y + 10)], SLATE[2])
			_rect(image, x + 2, y + 1, 24, 2, SLATE[3])
			_rect(image, x + 2, y + 3, 2, 6, SLATE[3])
			_rect(image, x + 5, y + 11, 18, 2, SLATE[1])
			_rivet(image, x + 6, y + 5, SLATE[0], SLATE[4])
	_chip(image, 41, 15, 5, SLATE[0], SLATE[3])
	_chip(image, 14, 45, 6, SLATE[0], SLATE[3])


static func _iron_ribs(image: Image) -> void:
	image.fill(IRON[0])
	for x: int in [0, 20, 40]:
		_plate(image, Rect2i(x, 0, 18, 60), IRON[1], IRON[2], IRON[0])
		_plate(image, Rect2i(x + 5, 0, 7, 60), IRON[2], IRON[3], IRON[0])
		for y: int in [7, 28, 49]:
			_rivet(image, x + 6, y, IRON[0], IRON[4])
	for y: int in [19, 40]:
		_rect(image, 0, y, 60, 2, IRON[0])
		_rect(image, 0, y + 2, 60, 2, IRON[2])


static func _brass_panel(image: Image) -> void:
	image.fill(BRASS[0])
	_plate(image, Rect2i(2, 2, 56, 56), BRASS[2], BRASS[4], BRASS[1])
	_plate(image, Rect2i(7, 7, 46, 46), BRASS[2], BRASS[3], BRASS[0])
	_rect(image, 9, 29, 42, 3, BRASS[1])
	_rect(image, 9, 32, 42, 2, BRASS[3])
	_polygon(image, [Vector2i(30, 13), Vector2i(38, 21), Vector2i(30, 29), Vector2i(22, 21)], BRASS[1])
	_line(image, Vector2i(23, 21), Vector2i(30, 14), BRASS[4])
	for point: Vector2i in [Vector2i(4, 4), Vector2i(52, 4), Vector2i(4, 52), Vector2i(52, 52)]:
		_rivet(image, point.x, point.y, BRASS[0], BRASS[4])
	_chip(image, 15, 7, 7, BRASS[1], BRASS[4])
	_chip(image, 36, 51, 6, BRASS[0], BRASS[3])
	_rect(image, 15, 39, 2, 7, BRASS[3])
	_rect(image, 39, 37, 5, 2, BRASS[1])


static func _dark_timber(image: Image) -> void:
	image.fill(WOOD[0])
	for x: int in [0, 20, 40]:
		_plate(image, Rect2i(x, 0, 18, 60), WOOD[2], WOOD[3], WOOD[0])
		_line(image, Vector2i(x + 6, 2), Vector2i(x + 6, 21), WOOD[1])
		_line(image, Vector2i(x + 6, 21), Vector2i(x + 10, 27), WOOD[1])
		_line(image, Vector2i(x + 13, 35), Vector2i(x + 13, 57), WOOD[3])
		_rect(image, x + 5, 40, 2, 14, WOOD[1])
		_rivet(image, x + 3, 6, WOOD[0], IRON[3])
		_rivet(image, x + 3, 51, WOOD[0], IRON[3])
	_polygon(image, [Vector2i(27, 18), Vector2i(31, 18), Vector2i(34, 24),
		Vector2i(31, 30), Vector2i(27, 30), Vector2i(24, 24)], WOOD[0])
	_line(image, Vector2i(27, 19), Vector2i(25, 24), WOOD[3])
	_rect(image, 28, 22, 2, 5, WOOD[1])


static func _shield(image: Image) -> void:
	image.fill(SLATE[0])
	# Broad stepped heater shield, 3 px brass rim, and a bold Latin cross.
	_polygon(image, [Vector2i(4, 3), Vector2i(56, 3), Vector2i(56, 32), Vector2i(51, 42),
		Vector2i(41, 51), Vector2i(30, 59), Vector2i(19, 51), Vector2i(9, 42), Vector2i(4, 32)], BRASS[0])
	_polygon(image, [Vector2i(6, 5), Vector2i(54, 5), Vector2i(54, 31), Vector2i(49, 40),
		Vector2i(39, 49), Vector2i(30, 56), Vector2i(21, 49), Vector2i(11, 40), Vector2i(6, 31)], BRASS[2])
	_line(image, Vector2i(7, 30), Vector2i(7, 6), BRASS[4])
	_rect(image, 7, 5, 46, 2, BRASS[4])
	_polygon(image, [Vector2i(10, 9), Vector2i(50, 9), Vector2i(50, 30), Vector2i(45, 38),
		Vector2i(37, 46), Vector2i(30, 51), Vector2i(23, 46), Vector2i(15, 38), Vector2i(10, 30)], RED[2])
	_rect(image, 11, 10, 37, 2, RED[3])
	_rect(image, 11, 12, 2, 17, RED[3])
	_line(image, Vector2i(48, 29), Vector2i(43, 37), RED[1], 3)
	_line(image, Vector2i(43, 37), Vector2i(30, 48), RED[1], 3)
	_rect(image, 26, 14, 9, 29, IVORY[3])
	_rect(image, 17, 23, 26, 9, IVORY[3])
	_rect(image, 26, 14, 7, 2, IVORY[4])
	_rect(image, 17, 23, 9, 2, IVORY[4])
	_rect(image, 33, 32, 2, 11, IVORY[1])
	_rect(image, 35, 30, 8, 2, IVORY[1])
	_rivet(image, 7, 7, BRASS[0], BRASS[4])
	_rivet(image, 50, 7, BRASS[0], BRASS[4])
	_chip(image, 17, 15, 4, RED[1], RED[3])


static func _cockpit(image: Image) -> void:
	image.fill(IRON[0])
	_polygon(image, [Vector2i(4, 60), Vector2i(4, 24), Vector2i(10, 14), Vector2i(20, 6),
		Vector2i(30, 0), Vector2i(40, 6), Vector2i(50, 14), Vector2i(56, 24), Vector2i(56, 60)], IRON[2])
	_line(image, Vector2i(5, 56), Vector2i(5, 24), BRASS[3], 3)
	_line(image, Vector2i(5, 24), Vector2i(11, 15), BRASS[3], 3)
	_line(image, Vector2i(11, 15), Vector2i(30, 2), BRASS[4], 3)
	_line(image, Vector2i(30, 2), Vector2i(49, 15), IRON[3], 3)
	_polygon(image, [Vector2i(10, 55), Vector2i(10, 25), Vector2i(15, 18), Vector2i(23, 12),
		Vector2i(30, 8), Vector2i(38, 13), Vector2i(45, 19), Vector2i(50, 26), Vector2i(50, 55)], AMBER[2])
	_polygon(image, [Vector2i(11, 26), Vector2i(16, 19), Vector2i(23, 13), Vector2i(30, 9),
		Vector2i(38, 14), Vector2i(45, 20), Vector2i(49, 27), Vector2i(49, 34), Vector2i(11, 34)], AMBER[3])
	_rect(image, 11, 45, 38, 10, AMBER[1])
	_polygon(image, [Vector2i(14, 26), Vector2i(22, 18), Vector2i(26, 18),
		Vector2i(19, 27), Vector2i(19, 33), Vector2i(14, 33)], AMBER[4])
	# Leaded Y-tracery, central mullion and 3 px horizontal transom.
	_line(image, Vector2i(30, 9), Vector2i(30, 55), IRON[0], 3)
	_line(image, Vector2i(12, 24), Vector2i(30, 32), IRON[0], 3)
	_line(image, Vector2i(30, 32), Vector2i(48, 24), IRON[0], 3)
	_rect(image, 10, 36, 40, 3, IRON[0])
	_rect(image, 11, 35, 38, 1, BRASS[3])
	_plate(image, Rect2i(6, 55, 48, 5), IRON[2], BRASS[3], IRON[0])
	_rivet(image, 5, 27, IRON[0], BRASS[3])
	_rivet(image, 51, 27, IRON[0], BRASS[3])


static func _nozzle(image: Image) -> void:
	image.fill(IRON[0])
	_octagon(image, 28, IRON[2])
	_octagon(image, 25, IRON[0])
	_octagon(image, 22, IRON[3])
	_octagon(image, 20, IRON[1])
	_octagon(image, 17, CYAN[1])
	_octagon(image, 14, CYAN[3])
	_octagon(image, 11, CYAN[2])
	_octagon(image, 8, IRON[0])
	_rect(image, 24, 16, 9, 2, CYAN[4])
	_rect(image, 16, 24, 2, 9, CYAN[4])
	for area: Rect2i in [Rect2i(27, 6, 6, 11), Rect2i(27, 43, 6, 11), Rect2i(6, 27, 11, 6), Rect2i(43, 27, 11, 6)]:
		_plate(image, area, IRON[1], IRON[3], IRON[0])
	for point: Vector2i in [Vector2i(9, 9), Vector2i(47, 9), Vector2i(9, 47), Vector2i(47, 47)]:
		_rivet(image, point.x, point.y, IRON[0], BRASS[2])


static func _red_panels(image: Image) -> void:
	image.fill(RED[0])
	for area: Rect2i in [Rect2i(0, 0, 29, 29), Rect2i(31, 0, 29, 29), Rect2i(0, 31, 39, 29), Rect2i(41, 31, 19, 29)]:
		_plate(image, area, RED[2], RED[3], RED[1])
		_rivet(image, area.position.x + 4, area.position.y + 5, RED[0], RED[4])
		_rivet(image, area.end.x - 7, area.end.y - 7, RED[0], RED[3])
	_chip(image, 10, 0, 7, IRON[1], IVORY[2])
	_chip(image, 39, 0, 5, IRON[1], IVORY[2])
	_chip(image, 17, 31, 8, IRON[1], IVORY[2])
	_rect(image, 9, 44, 13, 2, RED[1])


static func _grille(image: Image) -> void:
	image.fill(IRON[0])
	_plate(image, Rect2i(1, 1, 58, 58), IRON[2], IRON[3], IRON[0])
	_rect(image, 6, 6, 48, 48, IRON[0])
	for y: int in range(10, 51, 8):
		_rect(image, 9, y, 42, 4, IRON[1])
		_rect(image, 9, y, 42, 2, IRON[3])
	_rect(image, 28, 7, 4, 46, IRON[0])
	_rect(image, 28, 7, 2, 46, IRON[2])
	for point: Vector2i in [Vector2i(2, 2), Vector2i(54, 2), Vector2i(2, 54), Vector2i(54, 54)]:
		_rivet(image, point.x, point.y, IRON[0], IRON[4])


static func _ivory_edge(image: Image) -> void:
	image.fill(IVORY[0])
	_polygon(image, [Vector2i(0, 0), Vector2i(60, 0), Vector2i(52, 8),
		Vector2i(8, 8), Vector2i(8, 52), Vector2i(0, 60)], IVORY[4])
	_polygon(image, [Vector2i(60, 0), Vector2i(60, 60), Vector2i(0, 60),
		Vector2i(8, 52), Vector2i(52, 52), Vector2i(52, 8)], IVORY[1])
	_plate(image, Rect2i(8, 8, 44, 44), IVORY[2], IVORY[3], IVORY[0])
	_rect(image, 2, 3, 51, 2, IVORY[3])
	_rect(image, 3, 5, 2, 48, IVORY[3])
	for point: Vector2i in [Vector2i(13, 13), Vector2i(43, 13), Vector2i(13, 43), Vector2i(43, 43)]:
		_rivet(image, point.x, point.y, IVORY[1], IVORY[4])
	_chip(image, 22, 8, 6, IVORY[1], IVORY[4])
	_chip(image, 8, 31, 4, IVORY[0], IVORY[3])


static func _underside(image: Image) -> void:
	image.fill(IRON[0])
	_plate(image, Rect2i(1, 1, 58, 58), IRON[1], IRON[2], IRON[0])
	for y: int in [19, 40]:
		_rect(image, 1, y, 58, 3, IRON[0])
		_rect(image, 1, y + 3, 58, 2, IRON[2])
	for x: int in [12, 44]:
		_plate(image, Rect2i(x, 1, 5, 58), IRON[2], IRON[3], IRON[0])
	_rect(image, 21, 26, 18, 12, IRON[0])
	for x: int in [23, 28, 33]:
		_rect(image, x, 28, 2, 7, IRON[2])
	for point: Vector2i in [Vector2i(5, 6), Vector2i(51, 6), Vector2i(5, 50), Vector2i(51, 50)]:
		_rivet(image, point.x, point.y, IRON[0], IRON[3])
	_rect(image, 24, 8, 12, 2, IRON[2])


static func _windows(image: Image) -> void:
	image.fill(IVORY[2])
	_plate(image, Rect2i(0, 0, 60, 60), IVORY[2], IVORY[4], IVORY[1])
	_rect(image, 0, 9, 60, 2, IVORY[1])
	_rect(image, 0, 49, 60, 2, IVORY[3])
	for x: int in [3, 23, 43]:
		_plate(image, Rect2i(x, 15, 14, 31), IRON[0], BRASS[3], IVORY[1])
		_rect(image, x + 3, 18, 8, 24, AMBER[2])
		_rect(image, x + 3, 18, 8, 10, AMBER[3])
		_rect(image, x + 4, 20, 2, 7, AMBER[4])
		_rect(image, x + 3, 32, 8, 3, IRON[0])
		_rect(image, x + 3, 39, 8, 3, AMBER[1])
	for x: int in [4, 25, 46]:
		_rivet(image, x, 3, IVORY[1], IVORY[4])
		_rivet(image, x, 53, IVORY[1], IVORY[3])


static func _gun_bore(image: Image) -> void:
	image.fill(IRON[0])
	_octagon(image, 28, IRON[3])
	_octagon(image, 25, IRON[1])
	_octagon(image, 20, IRON[3])
	_octagon(image, 17, IRON[2])
	_octagon(image, 13, IRON[0])
	_rect(image, 26, 18, 4, 6, IRON[1])
	_rect(image, 36, 26, 6, 4, IRON[1])
	_rect(image, 30, 36, 4, 6, IRON[1])
	_rect(image, 18, 30, 6, 4, IRON[1])
	_octagon(image, 7, Color("070e16"))
	_rect(image, 21, 11, 18, 2, IRON[4])
	for point: Vector2i in [Vector2i(9, 9), Vector2i(47, 9), Vector2i(9, 47), Vector2i(47, 47)]:
		_rivet(image, point.x, point.y, IRON[0], IRON[3])


static func _bronze_rivets(image: Image) -> void:
	image.fill(BRASS[0])
	for x: int in [1, 32]:
		_plate(image, Rect2i(x, 0, 27, 60), BRASS[2], BRASS[4], BRASS[0])
		_rect(image, x + 4, 0, 2, 60, BRASS[3])
		_rect(image, x + 21, 0, 2, 60, BRASS[1])
		for y: int in [6, 21, 36, 51]:
			_rivet(image, x + 11, y, BRASS[0], BRASS[4])
	_chip(image, 6, 15, 6, BRASS[1], BRASS[4])
	_chip(image, 42, 29, 7, BRASS[0], BRASS[3])
	_chip(image, 15, 45, 5, BRASS[1], BRASS[4])
