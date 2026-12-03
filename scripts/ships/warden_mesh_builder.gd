extends RefCounted
## Native Godot polygon builder. One surface; clockwise winding and flat normals.
var faces: Array[Dictionary] = []
var solids: Array[Dictionary] = []
var removed_faces := 0
var part_count := 0

func bevel_box(at: Vector3, dimensions: Vector3, tile: int, bevel := 0.1, top_tile := -1) -> void:
	part_count += 1
	var half := dimensions * 0.5
	var cut := minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.7)
	solids.append({"at": at, "half": half, "cut": cut, "part": part_count})
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for direction in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = direction
			var points := PackedVector3Array()
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var point := Vector3.ZERO
				point[axis] = half[axis] * direction
				point[u] = (half[u] - cut) * corner.x
				point[v] = (half[v] - cut) * corner.y
				points.append(at + point)
			var face_tile := top_tile if axis == 1 and direction > 0 and top_tile >= 0 else tile
			face(points, n, face_tile, tile in [6, 7, 8, 13, 14] and axis != 1)
	if cut <= 0: return
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for a in [-1.0, 1.0]:
			for b in [-1.0, 1.0]:
				var points := PackedVector3Array()
				for corner in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
					var point := Vector3.ZERO
					point[axis] = (half[axis] - cut) * corner.x
					point[u] = (half[u] - cut * corner.y) * a
					point[v] = (half[v] - cut * (1.0 - corner.y)) * b
					points.append(at + point)
				var n := Vector3.ZERO
				n[u] = a
				n[v] = b
				face(points, n.normalized(), tile)
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var signs := Vector3(x, y, z)
				var points := PackedVector3Array()
				for axis in 3:
					var point := (half - Vector3.ONE * cut) * signs
					point[axis] = half[axis] * signs[axis]
					points.append(at + point)
				face(points, signs.normalized(), tile)

func prism(profile: PackedVector2Array, front: float, back: float, tile: int, cap_tile := -1) -> void:
	part_count += 1
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for point in profile:
		a.append(Vector3(point.x, point.y, front))
		b.append(Vector3(point.x, point.y, back))
	face(a, Vector3.FORWARD, cap_tile if cap_tile >= 0 else tile, cap_tile >= 0)
	face(b, Vector3.BACK, tile)
	for i in profile.size():
		var j := (i + 1) % profile.size()
		var edge := profile[j] - profile[i]
		face(PackedVector3Array([a[i], a[j], b[j], b[i]]), Vector3(edge.y, -edge.x, 0).normalized(), tile)

func cylinder(at: Vector2, front: float, back: float, radius: float, tile: int, sides := 12, cap_tile := -1) -> void:
	var profile := PackedVector2Array()
	for i in sides:
		var angle := TAU * float(i) / sides
		profile.append(at + Vector2(cos(angle), sin(angle)) * radius)
	prism(profile, front, back, tile, cap_tile)

func nozzle(at: Vector2, front: float, back: float, outer: float, inner: float) -> void:
	part_count += 1
	for i in 12:
		var a := TAU * float(i) / 12.0
		var b := TAU * float(i + 1) / 12.0
		var ra := Vector2(cos(a), sin(a))
		var rb := Vector2(cos(b), sin(b))
		var oa := at + ra * outer
		var ob := at + rb * outer
		var ia := at + ra * inner
		var ib := at + rb * inner
		face(PackedVector3Array([Vector3(oa.x, oa.y, front), Vector3(ob.x, ob.y, front), Vector3(ob.x, ob.y, back), Vector3(oa.x, oa.y, back)]), Vector3(ra.x + rb.x, ra.y + rb.y, 0).normalized(), 3)
		face(PackedVector3Array([Vector3(oa.x, oa.y, back), Vector3(ob.x, ob.y, back), Vector3(ib.x, ib.y, back), Vector3(ia.x, ia.y, back)]), Vector3.BACK, 4)
		face(PackedVector3Array([Vector3(ia.x, ia.y, front), Vector3(ib.x, ib.y, front), Vector3(ib.x, ib.y, back), Vector3(ia.x, ia.y, back)]), -Vector3(ra.x + rb.x, ra.y + rb.y, 0).normalized(), 3)
	var glow := PackedVector3Array()
	for i in 12:
		var angle := TAU * float(i) / 12.0
		glow.append(Vector3(at.x + cos(angle) * inner, at.y + sin(angle) * inner, front + 0.03))
	face(glow, Vector3.BACK, 8, true)

func face(points: PackedVector3Array, normal: Vector3, tile: int, hero := false) -> void:
	if points.size() < 3: return
	faces.append({"points": points, "normal": normal, "tile": tile, "hero": hero, "part": part_count})

func _inside(point: Vector3, solid: Dictionary) -> bool:
	var d: Vector3 = (point - solid.at).abs()
	var h: Vector3 = solid.half
	var cut: float = solid.cut
	if d.x >= h.x - 0.002 or d.y >= h.y - 0.002 or d.z >= h.z - 0.002: return false
	return d.x + d.y < h.x + h.y - cut - 0.002 and d.y + d.z < h.y + h.z - cut - 0.002 and d.x + d.z < h.x + h.z - cut - 0.002 and d.x + d.y + d.z < h.x + h.y + h.z - cut * 2.0 - 0.002

func commit() -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	removed_faces = 0
	for entry in faces:
		var points: PackedVector3Array = entry.points
		var centre := Vector3.ZERO
		for point in points: centre += point
		centre /= float(points.size())
		var buried := false
		for solid in solids:
			if solid.part == entry.part or not _inside(centre, solid): continue
			var all_inside := true
			for point in points:
				if not _inside(point.lerp(centre, 0.02), solid):
					all_inside = false
					break
			if all_inside:
				buried = true
				break
		if buried:
			removed_faces += 1
			continue
		var n: Vector3 = entry.normal
		var axis := n.abs().max_axis_index()
		var u := 2 if axis == 0 else 0
		var v := 2 if axis == 1 else 1
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for point in points:
			lo = lo.min(Vector2(point[u], point[v]))
			hi = hi.max(Vector2(point[u], point[v]))
		var span := (hi - lo).max(Vector2.ONE * 0.001)
		var density := minf(4.0, 58.0 / maxf(span.x, span.y))
		var base := positions.size()
		for point in points:
			positions.append(point)
			normals.append(n)
			var pixel := Vector2(point[u] - lo.x, hi.y - point[v])
			pixel = pixel / span * 58.0 if entry.hero else pixel * density
			var tile_at := Vector2(int(entry.tile) % 4, floori(float(entry.tile) / 4.0)) * 64.0
			uvs.append((tile_at + Vector2(3, 3) + pixel) / 256.0)
		var reverse := (points[1] - points[0]).cross(points[2] - points[0]).dot(n) > 0
		for i in range(1, points.size() - 1):
			indices.append(base)
			indices.append(base + i + 1 if reverse else base + i)
			indices.append(base + i if reverse else base + i + 1)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
