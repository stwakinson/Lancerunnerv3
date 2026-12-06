@tool
extends Node3D
## Reusable imported hull with one shared opaque, nearest-sampled pixel material.

const GLB_PATH := "res://assets/models/warden_blender/warden_patrol_fighter.glb"
const PIXEL_MATERIAL = preload("res://assets/models/warden_blender/warden_material.tres")

var mesh_instances: Array[MeshInstance3D] = []
var triangle_count: int = 0


func _ready() -> void:
	var packed := load(GLB_PATH) as PackedScene
	if packed == null:
		push_error("Warden GLB could not load: " + GLB_PATH)
		return
	var hull := packed.instantiate()
	hull.name = "ImportedWarden"
	add_child(hull)
	_apply_pixel_material(hull)


func _apply_pixel_material(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			mesh_node.material_override = PIXEL_MATERIAL
			mesh_instances.append(mesh_node)
			for surface: int in range(mesh_node.mesh.get_surface_count()):
				var count: int = mesh_node.mesh.surface_get_array_index_len(surface)
				if count == 0: count = mesh_node.mesh.surface_get_array_len(surface)
				triangle_count += count / 3
	for child: Node in node.get_children(): _apply_pixel_material(child)
