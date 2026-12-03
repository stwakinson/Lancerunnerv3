extends SceneTree
const Ship = preload("res://scripts/ships/warden_pixel_ship.gd")
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var ship := Ship.new()
	root.add_child(ship)
	var target := "res://assets/models/warden_godot/"
	var mesh_error := ResourceSaver.save(ship.hull.mesh, target + "warden_mesh.res")
	var image: Image = ship.atlas_image.duplicate()
	image.clear_mipmaps()
	var atlas_error := image.save_png(target + "warden_atlas.png")
	var baked := Node3D.new()
	baked.name = "WardenGodotPixel"
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = load(target + "warden_mesh.res")
	baked.add_child(hull)
	hull.owner = baked
	for child in ship.get_children():
		if not child is Marker3D: continue
		var anchor := Marker3D.new()
		anchor.name = child.name
		anchor.position = child.position
		baked.add_child(anchor)
		anchor.owner = baked
	var scene := PackedScene.new()
	var pack_error := scene.pack(baked)
	var scene_error := ResourceSaver.save(scene, "res://scenes/ships/warden_pixel_baked.tscn")
	var bounds := ship.hull.mesh.get_aabb()
	var manifest := {"name": "Warden Godot Pixel Fighter", "generator": "scripts/ships/warden_pixel_ship.gd", "engine": Engine.get_version_info().string, "triangles": ship.triangle_count, "materials": ship.material_count, "surface_count": ship.hull.mesh.get_surface_count(), "atlas": [image.get_width(), image.get_height()], "silhouette_parts": ship.part_count, "buried_faces_removed": ship.removed_faces, "dimensions": [bounds.size.x, bounds.size.y, bounds.size.z], "front": "-Z", "anchors": 6, "preview_resolution": [480, 270], "export_errors": [mesh_error, atlas_error, pack_error, scene_error]}
	var file := FileAccess.open(target + "manifest.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest, "  "))
	print(JSON.stringify(manifest))
	baked.free()
	ship.free()
	quit(0 if mesh_error == OK and atlas_error == OK and pack_error == OK and scene_error == OK and int(manifest.triangles) <= 5000 else 1)
