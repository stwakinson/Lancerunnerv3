extends Node3D
## Local X crosses the river, Y is up, and +Z follows outbound traffic.
const HALF_WIDTH := 48.0
const HALF_HEIGHT := 18.0

var batches: Dictionary = {}


func _ready() -> void:
	for sign_y: float in [-1.0, 1.0]:
		_span(sign_y)
	var colours := {"iron": Color("#48505b"), "slate": Color("#30394b"), "brass": Color("#bc9051"), "lamp": Color("#ffd185")}
	for finish: String in batches:
		var material := StandardMaterial3D.new()
		material.albedo_color = colours[finish]
		material.metallic = 0.45
		material.roughness = 0.72
		if finish == "lamp":
			material.emission_enabled = true
			material.emission = colours[finish]
			material.emission_energy_multiplier = 2.4
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE
		cube.material = material
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = cube
		batch.instance_count = batches[finish].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, batches[finish][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch
		add_child(node)
	batches.clear()


func _block(finish: String, pos: Vector3, size: Vector3, frame := Basis.IDENTITY) -> void:
	if not batches.has(finish):
		batches[finish] = []
	batches[finish].append(Transform3D(frame * Basis.from_scale(size), pos))


func _bar(a: Vector3, b: Vector3, width: float) -> void:
	var frame := Basis.looking_at((b - a).normalized(), Vector3.FORWARD)
	_block("brass", (a + b) * 0.5, Vector3(width, width, a.distance_to(b)), frame)


func _span(s: float) -> void:
	var deck := HALF_HEIGHT + 2.5
	_block("iron", Vector3.UP * deck * s, Vector3(106, 5, 7))
	_block("lamp", Vector3.UP * (HALF_HEIGHT + 0.05) * s, Vector3(96, 0.16, 6.7))
	for x in range(-48, 49, 8):
		_block("slate", Vector3(x, (deck + 2.8) * s, 0), Vector3(7.5, 0.7, 7.4))
		for z: float in [-3.55, 3.55]:
			_block("brass", Vector3(x, deck * s, z), Vector3(0.46, 4.9, 0.32))
			if x < 48:
				var peak := Vector3(x + 4, (deck + 1.9) * s, z)
				for foot: float in [x + 0.5, x + 7.5]:
					var knee := Vector3(lerpf(foot, peak.x, 0.25), deck * s, z)
					_bar(Vector3(foot, (deck - 1.8) * s, z), knee, 0.28)
					_bar(knee, peak, 0.28)
	# Twin pitched roofs and a central spire give each gatehouse a distinct silhouette.
	var base := deck + 3.0
	_block("iron", Vector3.UP * (base + 2) * s, Vector3(13, 4, 6))
	for side: float in [-1.0, 1.0]:
		_block("slate", Vector3(0, (base + 5.55) * s, side * 1.65),
			Vector3(14, 0.45, 4.55), Basis(Vector3.RIGHT, side * s * 0.72))
		for x in range(-5, 6, 2):
			_block("lamp", Vector3(x, (base + 2.15) * s, side * 3.04), Vector3(0.55, 1.6, 0.14))
	_block("brass", Vector3.UP * (base + 8.1) * s, Vector3(0.22, 4.2, 0.22))
