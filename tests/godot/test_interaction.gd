extends SceneTree
## Real scene/physics checks without pretending to supply hardware tracking.
var failed := false


func require(value: bool, message: String) -> void:
	if not value:
		printerr(message)
		failed = true


func _initialize() -> void:
	call_deferred("check_scene")


func check_scene() -> void:
	var scene = load("res://scenes/bootstrap.tscn").instantiate()
	root.add_child(scene)
	await physics_frame
	await physics_frame
	var panel = scene.get_node("Panel")
	var high_button = panel.get_node("PreviewHigh/Body")
	for name in ["PreviewLow", "PreviewHigh", "Run", "Exit", "Meters"]:
		var body: StaticBody3D = panel.get_node(name + "/Body")
		var origin := Vector3(0, 1.6, 0)
		require(scene.target_at(origin, body.global_position - origin) == body, "Reachable control " + name)
	require(scene.target_at(Vector3(0, 1.25, 4), Vector3.FORWARD) == null, "Ray bounded to five metres")
	require(scene.target_at(Vector3.ZERO, Vector3.UP) == null, "Empty ray misses")
	var controller = scene.get_node("Origin/Right")
	controller.visible = true
	controller.global_position = Vector3(high_button.global_position.x, high_button.global_position.y, 0)
	scene.armed[controller] = true
	scene._on_button_pressed("select", controller)
	require(not scene.clearing.detailed, "Stale ray cannot select without tracking and focus")
	var map: OpenXRActionMap = load("res://input/quest_touch.tres")
	var profile = map.interaction_profiles[0]
	require(profile.interaction_profile_path == "/interaction_profiles/oculus/touch_controller", "Touch profile required")
	require(profile.bindings.size() == 6, "Both hands need aim, trigger and exit bindings")
	require(ClassDB.class_has_method("OpenXRInterface", "get_session_state"), "XR focus API exists")
	require(ClassDB.class_has_method("XRController3D", "get_has_tracking_data"), "Tracking API exists")
	# Each fallback has the same aim and select action for both hands.
	for index in [1, 2]:
		var hand_profile = map.interaction_profiles[index]
		var suffix := "pinch_ext/value" if index == 1 else "select/click"
		var expected_profile := "ext/hand_interaction_ext" if index == 1 else "khr/simple_controller"
		require(hand_profile.interaction_profile_path == "/interaction_profiles/" + expected_profile, "Hand profile path")
		var paths := {}
		for binding in hand_profile.bindings:
			paths[binding.binding_path] = binding.action.resource_name
		for side in ["left", "right"]:
			require(paths.get("/user/hand/%s/input/aim/pose" % side) == "aim_pose", "Hand aim binding")
			require(paths.get("/user/hand/%s/input/%s" % [side, suffix]) == "select", "Hand select binding")

	check_hand(scene.get_node("Origin/LeftModel"))
	check_hand(scene.get_node("Origin/RightModel"))
	var clearing = scene.clearing
	var rocks: MultiMesh = clearing.boulders
	var trees: MultiMesh = clearing.near_pines
	var coarse_rock := rocks.mesh
	var coarse_pine := trees.mesh
	var pose := rocks.get_instance_transform(1)
	require(rocks.instance_count == 5 and trees.instance_count == 6, "Fixed foreground batches")
	scene.select_target(high_button)
	require(scene.window == null and clearing.detailed and scene.result.is_empty(), "Preview never starts sampling")
	require(rocks.mesh != coarse_rock and trees.mesh != coarse_pine and rocks.get_instance_transform(1) == pose, "Only geometry switches")
	require(rocks.mesh.get_faces().size() > coarse_rock.get_faces().size() and trees.mesh.get_faces().size() > coarse_pine.get_faces().size(), "High adds geometry to both families")
	require(rocks.mesh.surface_get_material(0) == coarse_rock.surface_get_material(0), "Rock material shared between levels")
	scene.select_target(panel.get_node("Run/Body"))
	require(scene.window != null and not clearing.detailed, "One action from High preview begins at Low")
	var first: int = scene.window.start_us
	scene.update_pair(first)
	scene.update_pair(first + 14_999_999)
	require(not clearing.detailed and scene.result.is_empty(), "Low records a full window")
	scene.update_pair(first + 15_000_000)
	require(clearing.detailed and scene.window.start_us == first + 18_000_000 and scene.result.is_empty(), "Automatic High phase has its own settle")
	scene.select_target(panel.get_node("PreviewLow/Body"))
	require(clearing.detailed, "Preview cannot change a running pair")
	first = scene.window.start_us
	scene.update_pair(first)
	scene.update_pair(first + 15_000_000)
	require(scene.window == null and rocks.mesh == coarse_rock and trees.mesh == coarse_pine, "Complete pair restores baseline")
	var windows: Array = scene.result.windows
	require(scene.result.schema == 3 and windows.size() == 2 and windows[0].level == "Low" and windows[1].level == "High", "One ordered pair record")
	require(windows[0].metrics.max_us == 14_999_999 and windows[1].duration_us == 15_000_000, "Long gap retained")
	require(panel.get_node("Save/Body").collision_layer == 1 and "High − Low" in panel.get_node("Delta").text, "Complete pair offers results and save")
	for phase in [0, 1]:
		scene.start_pair(0)
		if phase == 1:
			scene.update_pair(3_000_000)
			scene.update_pair(18_000_000)
		scene.select_target(panel.get_node("Run/Body"))
		require(scene.result.is_empty() and scene.low_window == null and scene.window == null and not clearing.detailed, "Stop discards both halves")
		require(panel.get_node("Save/Body").collision_layer == 0, "Partial pair cannot save")
	scene.start_pair(0)
	scene.update_pair(3_000_000)
	scene.update_pair(18_000_000)
	scene.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	require(scene.window == null and scene.result.is_empty() and not clearing.detailed, "Pause interrupts High")
	scene.start_pair(0)
	scene.update_pair(scene.deadline_us)
	require(scene.window == null and scene.result.is_empty(), "Timeout cannot complete a partial pair")
	scene.select_target(panel.get_node("Meters/Body"))
	scene.start_pair(0)
	scene.update_pair(18_000_000)
	scene.update_pair(36_000_000)
	require(scene.window == null and not clearing.detailed and scene.result.is_empty(), "Unmetered rehearsal restores Low")
	var sample = scene.SampleWindow.new(0)
	sample.add_callback(0)
	require(sample.first_us == -1, "Settling excluded")
	var t: int = sample.start_us
	sample.add_callback(t)
	for i in range(1, 101):
		t += i * 1000
		sample.add_callback(t)
	sample.observe_buffers(t, 100)
	sample.observe_buffers(t + 500_000, 80)
	var metrics: Dictionary = sample.metrics()
	require(metrics.p95_us == 95_000 and metrics.p99_us == 99_000 and metrics.max_us == 100_000 and metrics.over_20ms == 80, "Nearest rank and strict gap threshold")
	require(metrics.buffer_peak_bytes == 100, "Peak buffer usage")
	sample.observe_buffers(t + 1_000_000, 0)
	require(sample.metrics().buffer_peak_bytes == null, "Unavailable buffer reading invalidates peak")
	scene.queue_free()
	await process_frame
	print("P2 scene/calibration checks passed" if not failed else "P2 scene/calibration checks failed")
	quit(1 if failed else 0)

# Synthetic positions exercise joint geometry and loss handling without hardware.
func check_hand(model: MultiMeshInstance3D) -> void:
	var tracker := XRHandTracker.new()
	tracker.has_tracking_data = true
	tracker.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	var wrist := XRHandTracker.HAND_JOINT_WRIST
	tracker.set_hand_joint_flags(wrist, XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID)
	tracker.set_hand_joint_transform(wrist, Transform3D.IDENTITY)
	for finger in range(5):
		for offset in range(4):
			var joint: int = model.FINGER_STARTS[finger] + offset
			var pos := Vector3((finger - 2) * 0.02, 0.07 + 0.024 * offset, 0)
			tracker.set_hand_joint_flags(joint, XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID)
			tracker.set_hand_joint_transform(joint, Transform3D(Basis.IDENTITY, pos))
	model.update_joints(tracker, false)
	require(model.visible and model.multimesh.visible_instance_count == 16, "Palm and 15 finger segments")
	tracker.set_hand_joint_flags(XRHandTracker.HAND_JOINT_THUMB_TIP, 0)
	model.update_joints(tracker, false)
	require(model.visible and model.multimesh.visible_instance_count == 15, "Drop stale finger segment")
	model.update_joints(tracker, true)
	require(not model.visible, "Touch hides the hand")
	tracker.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
	model.update_joints(tracker, false)
	require(not model.visible, "Drop controller-derived skeleton")
	tracker.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNKNOWN
	model.update_joints(tracker, false)
	require(model.visible, "Valid joints work without source extension")
	tracker.set_hand_joint_flags(wrist, 0)
	model.update_joints(tracker, false)
	require(not model.visible, "An invalid palm hides the model")
	tracker.has_tracking_data = false
	model.update_joints(tracker, false)
	require(not model.visible, "Tracking loss hides the hand")
