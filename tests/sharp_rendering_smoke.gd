extends SceneTree
## Native targets must follow the physical window even when logical UI size stays fixed.

const Quality = preload("res://scripts/core/render_quality.gd")
const WardenPreview = preload("res://scripts/ships/warden_pixel_preview.gd")
const ArtLayer = preload("res://scripts/benchmark/landing_art_layer.gd")
const Patron = preload("res://scripts/artois/artois_tavern_patron.gd")

var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func check_sharp_3d(view: SubViewport, dimensions: Vector2i, context: String) -> void:
	check(view.size == dimensions, context + " must render at the physical window size")
	check(view.msaa_3d == Viewport.MSAA_2X, context + " uses geometry MSAA only")
	check(not view.use_taa and view.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED,
		context + " must avoid temporal and fullscreen image smoothing")
	check(is_equal_approx(view.scaling_3d_scale, 1.0), context + " must not upscale a smaller render")


func check_landing(view: SubViewport, dimensions: Vector2i, context: String) -> void:
	check(view.size == dimensions, context + " must retain a full native-resolution landing target")
	check(view.disable_3d, context + " landing is a 2D target")
	check(view.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST,
		context + " must preserve painted pixels with nearest sampling")
	var transform: Transform2D = view.canvas_transform
	var centre: Vector2 = Vector2(dimensions) * 0.5
	check((transform * Vector2(320, 180)).is_equal_approx(centre),
		context + " keeps the authored 640x360 world centred")
	var covered: Rect2 = Rect2(transform * Vector2.ZERO, Vector2(640, 360) * transform.x.x)
	check(covered.position.x <= 0.001 and covered.position.y <= 0.001
		and covered.end.x >= float(dimensions.x) - 0.001 and covered.end.y >= float(dimensions.y) - 0.001,
		context + " must cover the window without letterbox gaps")
	check(is_equal_approx(transform.x.x, transform.y.y) and is_zero_approx(transform.x.y)
		and is_zero_approx(transform.y.x), context + " must preserve the art's aspect ratio")
	# A 4:3 target must crop the sides, rather than distort the 16:9 world.
	if dimensions == Vector2i(800, 600):
		check(transform.origin.is_equal_approx(Vector2(-400.0 / 3.0, 0.0)),
			context + " centres the covered 4:3 crop")


func run() -> void:
	check(ProjectSettings.has_setting("display/window/vsync/vsync_mode")
		and int(ProjectSettings.get_setting("display/window/vsync/vsync_mode", -1)) == DisplayServer.VSYNC_ENABLED,
		"Project must explicitly request enabled VSync")
	check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1)) == 0,
		"Project canvas sampling must explicitly default to nearest")
	check(Quality.native_resolution(null) == Vector2i(640, 360), "Missing windows have a usable fallback")
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	await process_frame
	check(Quality.native_resolution(root) == Vector2i(1280, 720), "Helper must read the real root window size")
	Quality.enforce_vsync(root) # Must also be safe when there is no display server.
	var logical_size: Vector2 = root.get_visible_rect().size
	var preview_scene: PackedScene = load("res://scenes/ships/warden_pixel_preview.tscn") as PackedScene
	var preview: WardenPreview = preview_scene.instantiate() as WardenPreview
	root.add_child(preview)
	preview.set_process(false)
	await process_frame
	check(preview.sharp_mode and preview.pixel_size == Vector2i(1280, 720), "Warden defaults to SHARP")
	check_sharp_3d(preview.ship_viewport, Vector2i(1280, 720), "Warden")
	check(preview._pixel_button.text.contains("SHARP") and preview._stats.text.contains("SHARP"),
		"Warden controls and stats must identify the SHARP default")
	check(preview._image.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"Warden must not blur its atlas through a linear fullscreen filter")
	preview.toggle_pixel_resolution()
	check(not preview.sharp_mode and preview.ship_viewport.size == Vector2i(480, 270),
		"Warden's first optional pixel study uses 480x270")
	preview.toggle_pixel_resolution()
	check(not preview.sharp_mode and preview.ship_viewport.size == Vector2i(320, 180),
		"Warden's second optional pixel study uses 320x180")
	preview.toggle_pixel_resolution()
	check(preview.sharp_mode, "Warden's study cycle must return to SHARP")
	check_sharp_3d(preview.ship_viewport, Vector2i(1280, 720), "Restored Warden")
	root.size = Vector2i(1600, 900)
	await process_frame
	check(root.get_visible_rect().size.is_equal_approx(logical_size),
		"This resize must exercise fixed logical UI size with a larger physical window")
	check_sharp_3d(preview.ship_viewport, Vector2i(1600, 900), "Resized Warden")
	preview.set_pixel_resolution(Vector2i(320, 180))
	preview.set_native_resolution()
	check(preview.sharp_mode and preview.pixel_size == Vector2i(1600, 900),
		"Warden's public restore API must use the current physical size")
	preview.free()

	# Exercise both scene resources: the isolated study and the actual game inherit
	# the same target contract, while constructing different landing / space worlds.
	for path: String in ["res://scenes/benchmark/artois_visual.tscn", "res://scenes/artois.tscn"]:
		root.size = Vector2i(1600, 900)
		await process_frame
		var packed: PackedScene = load(path) as PackedScene
		var scene: Control = packed.instantiate() as Control
		root.add_child(scene)
		scene.set_process(false)
		await process_frame
		check(not scene.pixel_mode, path + " must default to SHARP")
		check_sharp_3d(scene.space_view, Vector2i(1600, 900), path)
		check_landing(scene.landing_view, Vector2i(1600, 900), path)
		check(scene._space_image.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
			and scene._landing_image.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			path + " must use nearest display sampling in both views")
		check(scene._landing_image.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED,
			path + " landing display must match its covered canvas framing")
		check(scene._pixel_button.text.contains("SHARP"), path + " must label the default SHARP")
		for child: Node in scene.landing_world.find_children("*", "Node2D", true, false):
			if child is ArtLayer:
				check((child as CanvasItem).texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
					path + " painted landing art must retain nearest sampling")
		scene.toggle_pixels()
		check(scene.pixel_mode and scene.space_view.size == Vector2i(640, 360),
			path + " keeps the explicit 640x360 space study")
		check_landing(scene.landing_view, Vector2i(1600, 900), path + " during pixel study")
		check(scene._space_image.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			path + " optional pixel study must also use nearest sampling")
		scene.toggle_pixels()
		check(not scene.pixel_mode, path + " study toggle must restore SHARP")
		root.size = Vector2i(800, 600)
		await process_frame
		check_sharp_3d(scene.space_view, Vector2i(800, 600), path + " resized")
		check_landing(scene.landing_view, Vector2i(800, 600), path + " resized")
		scene.free()

	var patron: Node2D = Patron.new()
	root.add_child(patron)
	check(patron.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"Painted tavern actors must retain nearest sampling")
	patron.free()
	print("SHARP RENDERING: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
