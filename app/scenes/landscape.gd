extends MeshInstance3D
## One static vertex-colored mesh for the meadow, winding trail and alpine ridges.
var surface := SurfaceTool.new()


func height_at(x: float, z: float) -> float:
	var distance := Vector2(x, z).length()
	var hills := 2.2 + 1.4 * sin(x * 0.082 + z * 0.056) + 1.2 * cos(z * 0.11 - x * 0.044)
	return smoothstep(5.5, 39.0, distance) * hills


func trail_x(z: float) -> float:
	return 1.0 + 2.5 * sin(-z * 0.115) + 0.045 * z


func build() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(-32, 23):
		for col in range(-28, 28):
			var x := col * 2.5
			var z := row * 2.5
			var sw := _ground(x, z)
			var se := _ground(x + 2.5, z)
			var nw := _ground(x, z + 2.5)
			var ne := _ground(x + 2.5, z + 2.5)
			var green := Color("#91ad62").lerp(Color("#819e5d"), 0.5 + 0.5 * sin(x * 0.17 + z * 0.31))
			_triangle(sw, se, ne, green)
			_triangle(sw, ne, nw, green)
	for i in range(-36, 8):
		var z := float(i)
		var width := 0.80 + 0.09 * sin(z)
		var next_width := 0.80 + 0.09 * sin(z + 1)
		var a := _trail_edge(z, -width)
		var b := _trail_edge(z, width)
		var c := _trail_edge(z + 1, next_width)
		var d := _trail_edge(z + 1, -next_width)
		_triangle(a, b, c, Color("#ceb583"))
		_triangle(a, c, d, Color("#ceb583"))
	_foothills(-61, 9.0, Color("#668e7d"), 3)
	_foothills(-48, 6.5, Color("#799b76"), 5)
	_peak(Vector3(-13, -2, -85), Vector3(28, 27, 20), 17, true)
	_peak(Vector3(-46, -2, -78), Vector3(39, 23, 24), 13, false)
	_peak(Vector3(38, -2, -82), Vector3(45, 29, 28), 8, true)
	_peak(Vector3(5, -2, -78), Vector3(36, 34, 22), 21, true)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	surface.set_material(material)
	mesh = surface.commit()
	surface = null


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


func _trail_edge(z: float, width: float) -> Vector3:
	return _ground(trail_x(z) + width, z) + Vector3.UP * 0.06


func _triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for point in [a, b, c]:
		surface.set_color(tint)
		surface.set_normal(normal)
		surface.add_vertex(point)


# Two long, undulating ridges give the distant granite a distinct foreground.
func _foothills(z: float, amplitude: float, tint: Color, phase: float) -> void:
	var previous := Vector3.ZERO
	var foot := Vector3.ZERO
	for i in range(-18, 19):
		var x := i * 5.0
		var top := Vector3(x, amplitude * (0.88 + 0.36 * sin(x * 0.09 + phase)) + sin(x * 0.23), z + 2.1 * cos(x * 0.12))
		var next_foot := Vector3(x, -1.0, top.z + 13.0 + 2.0 * sin(x * 0.12))
		if i > -18:
			_triangle(previous, top, next_foot, tint)
			_triangle(previous, next_foot, foot, tint)
		previous = top
		foot = next_foot


func _peak(center: Vector3, size: Vector3, seed_value: int, snow: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	const SIDES := 14
	var base := PackedVector3Array()
	var ledge := PackedVector3Array()
	var snowline := PackedVector3Array()
	var summit := center + Vector3(-size.x * 0.12, size.y, -1)
	for i in range(SIDES):
		var angle := TAU * i / SIDES
		var reach := rng.randf_range(0.82, 1.12)
		var ray := Vector3(cos(angle) * size.x, 0, sin(angle) * size.z)
		base.append(center + ray * reach)
		ledge.append(center + ray * reach * 0.57 + Vector3.UP * size.y * rng.randf_range(0.27, 0.46))
		snowline.append(summit + ray * 0.34 - Vector3.UP * size.y * rng.randf_range(0.18, 0.40))
	for i in range(SIDES):
		var j := (i + 1) % SIDES
		var lower := Color("#608b82").lerp(Color("#537c79"), rng.randf())
		var granite := Color("#718796").lerp(Color("#8998a2"), rng.randf())
		_triangle(base[i], base[j], ledge[j], lower)
		_triangle(base[i], ledge[j], ledge[i], lower)
		_triangle(ledge[i], ledge[j], snowline[j], granite)
		_triangle(ledge[i], snowline[j], snowline[i], granite)
		_triangle(snowline[i], snowline[j], summit, Color("#eef4ec") if snow else granite)
