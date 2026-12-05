extends Node3D
## Fixed alpine overlook. Only the near pine and boulder batches change mesh.
const ART := "res://art/nature/"
const LOW_PINE := "tree_pineTallA"
const HIGH_PINE := "tree_pineTallA_detailed"
const LOW_ROCK := "rock_largeA"
const HIGH_ROCK := "rock_largeA_smooth"
const PALETTE := {"woodBarkDark": "#80583e", "leafsDark": "#39725b", "dirt": "#8a9290",
	"grass": "#83a551", "colorYellow": "#ffc54d", "colorPurple": "#ac79ce"}
var materials := {}
var coarse_pine: Mesh
var coarse_rock: Mesh
var near_pines: MultiMesh
var boulders: MultiMesh
var detailed := false


func _ready() -> void:
	for key: String in PALETTE:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(PALETTE[key])
		materials[key] = material
	$Landscape.build()
	coarse_pine = _model(LOW_PINE)
	coarse_rock = _model(LOW_ROCK)
	near_pines = _plant(coarse_pine, [Vector3(-3.6, 3.2, -5.4), Vector3(4.6, 3.7, -6.8),
		Vector3(-7.5, 4, -10), Vector3(6.2, 3, -4), Vector3(-4, 3, 3), Vector3(4.8, 3.7, 4)])
	boulders = _plant(coarse_rock, [Vector3(-2.2, 2.1, -3.9), Vector3(2.7, 2.6, -4.7),
		Vector3(3.8, 1.4, -4), Vector3(-4.1, 1.5, 1), Vector3(2.4, 1.3, 3.1)])
	var rng := RandomNumberGenerator.new()
	rng.seed = 241
	var forest: Array[Vector3] = []
	for i in range(110):
		var angle := rng.randf_range(-PI, PI)
		var radius := rng.randf_range(10, 47)
		var x := sin(angle) * radius
		var z := cos(angle) * radius
		if z < 0 and absf(x) < -z * 0.21:
			continue
		forest.append(Vector3(x, rng.randf_range(2.0, 4.7), z))
	_plant(_model("tree_pineDefaultA"), forest)
	for species in ["grass_large", "flower_yellowA", "flower_purpleA"]:
		var patch: Array[Vector3] = []
		for i in range(38 if species == "grass_large" else 12):
			var center := Vector2(rng.randf_range(-9, 9), rng.randf_range(-10, 6))
			if absf(center.x - $Landscape.trail_x(center.y)) < 1.35:
				continue
			for j in range(4):
				patch.append(Vector3(center.x + rng.randf_range(-0.5, 0.5),
					rng.randf_range(0.55, 1.3), center.y + rng.randf_range(-0.5, 0.5)))
		_plant(_model(species), patch)


func _model(asset: String) -> Mesh:
	var scene: PackedScene = load(ART + asset + ".glb")
	var root := scene.instantiate()
	var instance := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := instance.mesh
	for surface in range(mesh.get_surface_count()):
		var original := mesh.surface_get_material(surface)
		if materials.has(original.resource_name):
			mesh.surface_set_material(surface, materials[original.resource_name])
	root.free()
	return mesh


# Placements use (x, uniform scale, z). Terrain height and rotation are deterministic.
func _plant(mesh: Mesh, places: Array) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = places.size()
	for i in range(places.size()):
		var p: Vector3 = places[i]
		var basis := Basis(Vector3.UP, i * 2.4).scaled(Vector3.ONE * p.y)
		batch.set_instance_transform(i, Transform3D(basis, Vector3(p.x, $Landscape.height_at(p.x, p.z) - 0.035, p.z)))
	var renderer := MultiMeshInstance3D.new()
	renderer.multimesh = batch
	add_child(renderer)
	return batch


func set_detail(high: bool) -> void:
	if high == detailed:
		return
	near_pines.mesh = _model(HIGH_PINE) if high else coarse_pine
	boulders.mesh = _model(HIGH_ROCK) if high else coarse_rock
	detailed = high
