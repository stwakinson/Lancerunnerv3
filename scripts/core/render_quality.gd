extends RefCounted
## Native-resolution rendering preserves the source pixel art without a second
## pixel grid or a soft fullscreen upscale. MSAA affects polygon edges only.

const FALLBACK_SIZE: Vector2i = Vector2i(640, 360)


static func native_resolution(node: Node) -> Vector2i:
	if is_instance_valid(node):
		var window: Window = node.get_window()
		if window != null:
			# Control sizes can remain logical pixels under canvas_items stretch.
			# The platform window size is the actual render target in that case.
			var window_id: int = window.get_window_id()
			if DisplayServer.get_name() != "headless" and window_id >= 0:
				var physical: Vector2i = DisplayServer.window_get_size(window_id)
				if physical.x > 0 and physical.y > 0:
					return physical
			if window.size.x > 0 and window.size.y > 0:
				return window.size
		var viewport: Viewport = node.get_viewport()
		if viewport != null:
			var visible: Vector2 = viewport.get_visible_rect().size
			if visible.x > 0.0 and visible.y > 0.0:
				return Vector2i(roundi(visible.x), roundi(visible.y))
	return FALLBACK_SIZE


static func apply_3d(view: SubViewport, dimensions: Vector2i) -> void:
	view.size = Vector2i(maxi(1, dimensions.x), maxi(1, dimensions.y))
	view.msaa_3d = Viewport.MSAA_2X
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	view.use_taa = false
	view.use_debanding = false
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 1.0


static func apply_2d(view: SubViewport, dimensions: Vector2i, logical_size: Vector2i = FALLBACK_SIZE) -> void:
	view.size = Vector2i(maxi(1, dimensions.x), maxi(1, dimensions.y))
	view.disable_3d = true
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	# Keep authored positions, parallax and hotspots in the 640 x 360 world.
	# This is the same covered, centred framing used by the display TextureRect.
	var logical: Vector2 = Vector2(maxi(1, logical_size.x), maxi(1, logical_size.y))
	var scale_factor: float = maxf(float(view.size.x) / logical.x, float(view.size.y) / logical.y)
	var offset: Vector2 = (Vector2(view.size) - logical * scale_factor) * 0.5
	view.canvas_transform = Transform2D(Vector2(scale_factor, 0.0), Vector2(0.0, scale_factor), offset)


static func enforce_vsync(window: Window) -> void:
	if window == null or DisplayServer.get_name() == "headless":
		return
	var window_id: int = window.get_window_id()
	if window_id < 0:
		return
	if DisplayServer.window_get_vsync_mode(window_id) != DisplayServer.VSYNC_ENABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED, window_id)
