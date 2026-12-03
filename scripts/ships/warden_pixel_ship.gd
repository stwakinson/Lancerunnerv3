@tool
extends Node3D
## Warden built entirely in Godot: procedural mesh, painted Image atlas, one surface.
const Builder = preload("res://scripts/ships/warden_mesh_builder.gd")
const Atlas = preload("res://scripts/ships/warden_pixel_atlas.gd")
static var _shared_mesh: ArrayMesh
static var _shared_material: ShaderMaterial
static var _shared_parts := 0
static var _shared_removed := 0
var triangle_count := 0
var material_count := 1
var removed_faces := 0
var part_count := 0
var atlas_image: Image
var hull: MeshInstance3D

func _ready() -> void:
	build()

func build() -> void:
	if hull != null: return
	if _shared_mesh == null:
		var builder := Builder.new()
		_geometry(builder)
		_shared_mesh = builder.commit()
		_shared_parts = builder.part_count
		_shared_removed = builder.removed_faces
		var image: Image = Atlas.build()
		image.generate_mipmaps()
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = preload("res://shaders/ships/warden_pixel.gdshader")
		_shared_material.set_shader_parameter("atlas", ImageTexture.create_from_image(image))
		_shared_mesh.surface_set_material(0, _shared_material)
	triangle_count = int(_shared_mesh.surface_get_array_index_len(0) / 3.0)
	removed_faces = _shared_removed
	part_count = _shared_parts
	atlas_image = (_shared_material.get_shader_parameter("atlas") as Texture2D).get_image()
	hull = MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = _shared_mesh
	add_child(hull)
	for pair in [["Gun_Port_Outer", Vector3(-7.0, 0.5, -10.1)], ["Gun_Port_Inner", Vector3(-5.9, 0.5, -10.1)], ["Gun_Starboard_Inner", Vector3(5.9, 0.5, -10.1)], ["Gun_Starboard_Outer", Vector3(7.0, 0.5, -10.1)], ["Engine_Port", Vector3(-3.8, 0.1, 10.1)], ["Engine_Starboard", Vector3(3.8, 0.1, 10.1)]]:
		var anchor := Marker3D.new()
		anchor.name = pair[0]
		anchor.position = pair[1]
		add_child(anchor)

func _geometry(b: RefCounted) -> void:
	# Broad low bow, double thickness shoulder, and tapering belly.
	var sections := [[-11.0, 1.9, -1.0, 0.2], [-7.5, 3.5, -2.1, 1.8], [-3.8, 4.3, -2.1, 2.0], [4.6, 4.3, -1.8, 1.8], [7.0, 3.5, -1.5, 1.2]]
	b.part_count += 1
	for i in range(sections.size() - 1):
		var a: Array = sections[i]
		var c: Array = sections[i + 1]
		var av := [Vector3(-a[1] * 0.8, a[2], a[0]), Vector3(a[1] * 0.8, a[2], a[0]), Vector3(a[1], a[3], a[0]), Vector3(-a[1], a[3], a[0])]
		var cv := [Vector3(-c[1] * 0.8, c[2], c[0]), Vector3(c[1] * 0.8, c[2], c[0]), Vector3(c[1], c[3], c[0]), Vector3(-c[1], c[3], c[0])]
		for j in 4:
			var k := (j + 1) % 4
			var points := PackedVector3Array([av[j], av[k], cv[k], cv[j]])
			b.face(points, (av[k] - av[j]).cross(cv[k] - av[j]).normalized(), 12 if j == 0 else 0)
		if i == 0: b.face(PackedVector3Array(av), Vector3.FORWARD, 0)
		if i == sections.size() - 2: b.face(PackedVector3Array(cv), Vector3.BACK, 3)
	b.bevel_box(Vector3(0, 2.6, 0.8), Vector3(6.2, 3.9, 7.3), 1, 0.18, 2)
	# Pointed cockpit frame with an actual recessed pane.
	b.prism(PackedVector2Array([Vector2(-2.35, 1.7), Vector2(2.35, 1.7), Vector2(2.35, 3.9), Vector2(1.6, 4.8), Vector2(0, 5.85), Vector2(-1.6, 4.8), Vector2(-2.35, 3.9)]), -5.8, -2.4, 11)
	b.prism(PackedVector2Array([Vector2(-1.8, 2.0), Vector2(1.8, 2.0), Vector2(1.8, 3.65), Vector2(1.15, 4.4), Vector2(0, 5.2), Vector2(-1.15, 4.4), Vector2(-1.8, 3.65)]), -5.84, -5.81, 3, 7)
	# Escutcheon follows the sloping bow surface, just above it as an armour plate.
	b.part_count += 1
	b.face(PackedVector3Array([Vector3(-2.8, 1.81, -7.51), Vector3(2.8, 1.81, -7.51), Vector3(1.6, 0.43, -10.5), Vector3(0, 0.21, -10.95), Vector3(-1.6, 0.43, -10.5)]), Vector3(0, 1, -0.46).normalized(), 6, true)
	for side in [-1.0, 1.0]:
		# Layered gun sponsons and chunky independent engine nacelles.
		b.bevel_box(Vector3(side * 6.0, 0.7, 0.7), Vector3(4.0, 2.4, 9.1), 0, 0.16, 2)
		b.bevel_box(Vector3(side * 6.1, 2.05, 0.8), Vector3(4.85, 0.6, 9.0), 11, 0.1, 2)
		b.bevel_box(Vector3(side * 6.45, 0.5, -4.6), Vector3(2.7, 1.7, 2.4), 3, 0.15)
		for barrel in [-0.55, 0.55]:
			b.cylinder(Vector2(side * 6.45 + barrel, 0.5), -9.7, -4.0, 0.39, 3, 12)
			b.cylinder(Vector2(side * 6.45 + barrel, 0.5), -10.05, -9.65, 0.49, 4, 12, 14)
			b.cylinder(Vector2(side * 6.45 + barrel, 0.5), -7.1, -6.75, 0.48, 4, 12)
		b.cylinder(Vector2(side * 3.8, 0.1), 4.0, 8.9, 1.85, 3, 12)
		b.cylinder(Vector2(side * 3.8, 0.1), 8.7, 9.2, 2.03, 4, 12)
		b.nozzle(Vector2(side * 3.8, 0.1), 9.18, 10.05, 1.63, 1.17)
		b.bevel_box(Vector3(side * 3.8, 2.02, 6.7), Vector3(2.5, 0.45, 3.8), 2, 0.09)
		b.bevel_box(Vector3(side * 4.0, -1.25, 0.3), Vector3(0.65, 0.65, 9.8), 5, 0.06)
		b.bevel_box(Vector3(side * 3.12, 3.05, 0.55), Vector3(0.14, 1.15, 3.3), 13, 0)
		b.bevel_box(Vector3(side * 8.03, 0.8, 1.65), Vector3(0.15, 1.2, 3.6), 10, 0)
		# Crenellations, not separate cubes for individual bricks.
		for z in [-2.0, 0.9, 3.7]:
			b.bevel_box(Vector3(side * 3.0, 4.75, z), Vector3(1.1, 1.35, 1.15), 1, 0.09)
			b.bevel_box(Vector3(side * 6.1, 2.49, z), Vector3(4.65, 0.28, 0.5), 11, 0.04)
			b.bevel_box(Vector3(side * 6.1, 2.35, z + 0.6), Vector3(4.4, 0.09, 0.95), 9, 0)
		for z in [-1.7, 1.55]:
			var profile := PackedVector2Array([Vector2(side * 3.0, 1.45), Vector2(side * 6.05, 1.45), Vector2(side * 6.05, 2.45), Vector2(side * 4.0, 3.8), Vector2(side * 3.0, 3.8)])
			if side < 0: profile.reverse()
			b.prism(profile, z - 0.3, z + 0.3, 11)
		for z in [5.05, 7.35]:
			b.bevel_box(Vector3(side * 3.8, 0.1, z), Vector3(3.75, 3.75, 0.35), 4, 0.075)
		b.bevel_box(Vector3(side * 1.8, 3.15, 4.3), Vector3(1.8, 1.15, 2.7), 1, 0.1, 2)
	b.bevel_box(Vector3(0, 4.5, 0.75), Vector3(5.65, 0.5, 6.8), 11, 0.1, 2)
	b.bevel_box(Vector3(0, 5.5, 2.5), Vector3(2.5, 1.7, 2.4), 1, 0.11)
	b.bevel_box(Vector3(0, 6.4, 2.5), Vector3(2.9, 0.4, 2.8), 11, 0.06, 2)
	for x in [-0.95, 0.95]: b.bevel_box(Vector3(x, 6.85, 2.5), Vector3(0.75, 0.65, 2.35), 1, 0.05)
	for x in [-1.9, 0, 1.9]: b.bevel_box(Vector3(x, 4.95, 3.75), Vector3(1.0, 0.9, 1.0), 1, 0.06)
	for z in [-2.0, 0.4, 2.4]: b.bevel_box(Vector3(0, 4.85, z), Vector3(5.3, 0.23, 0.3), 4, 0.035)
	b.bevel_box(Vector3(0, 4.9, -0.3), Vector3(1.9, 0.24, 2.45), 2, 0.05)
	b.bevel_box(Vector3(0, 1.0, 6.9), Vector3(3.1, 1.3, 0.2), 10, 0)
	for z in [-6.0, -1.5, 3.5]: b.bevel_box(Vector3(0, -2.0, z), Vector3(6.0, 0.4, 0.55), 12, 0.06)
