extends Node3D
## Eight ceramic studies on fixed plinths. Both presets share placements and pigments.
const COUNT := 8
const LOW := Vector2i(16, 8) # radial segments, rings
const HIGH := Vector2i(96, 64)
const GLAZES := ["#ff8866", "#66c6b3", "#e4ac4b", "#9992db"]
var simple := SphereMesh.new()
var detailed := false
var glaze := StandardMaterial3D.new()


func _ready() -> void:
	glaze.vertex_color_use_as_albedo = true
	glaze.roughness = 0.48
	_build_mesh(simple, LOW)
	var stands := CylinderMesh.new()
	stands.radial_segments = 12
	stands.rings = 0
	stands.top_radius = 0.24
	stands.bottom_radius = 0.29
	stands.height = 1.0
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color("#957560")
	stands.material = clay
	$Plinths.multimesh = _batch(stands, false)
	$Vessels.multimesh = _batch(simple, true)


func _build_mesh(shape: SphereMesh, detail: Vector2i) -> void:
	shape.radial_segments = detail.x
	shape.rings = detail.y
	shape.radius = 0.27
	shape.height = 0.58
	shape.material = glaze


func _batch(mesh: Mesh, vessels: bool) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = vessels
	batch.mesh = mesh
	batch.instance_count = COUNT
	for i in range(COUNT):
		var side := -1.0 if i < 4 else 1.0
		var k := i % 4
		var pos := Vector3(side * (1.05 + k * 0.51), 0, -2.8 - k * 0.24)
		var height := 0.85 + 0.15 * (k % 3)
		var scale_y := (0.70 + k * 0.19) if vessels else height
		pos.y = height + 0.29 * scale_y if vessels else height * 0.5
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1, scale_y, 1)), pos))
		if vessels:
			batch.set_instance_color(i, Color(GLAZES[(k + (1 if i >= 4 else 0)) % 4]))
	return batch


func set_detail(high: bool) -> void:
	if high == detailed:
		return
	if high:
		var dense := SphereMesh.new()
		_build_mesh(dense, HIGH)
		$Vessels.multimesh.mesh = dense
	else:
		$Vessels.multimesh.mesh = simple
	detailed = high
