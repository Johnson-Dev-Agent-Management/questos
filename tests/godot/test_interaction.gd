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
	var cube = scene.get_node("Cube/Body")
	var target = scene.target_at(Vector3(0, 1.25, 0), Vector3.FORWARD)
	require(target == cube, "Ray must hit the actual cube collider")
	scene.select_target(target)
	require(scene.selected and scene.cube_material.albedo_color == scene.SELECTED_COLOR, "Selection changes color")
	scene.select_target(target)
	require(not scene.selected and scene.cube_material.albedo_color == scene.BASE_COLOR, "Second selection restores baseline")
	require(scene.target_at(Vector3(0, 1.25, 4), Vector3.FORWARD) == null, "Ray is bounded to five metres")
	require(scene.target_at(Vector3.ZERO, Vector3.UP) == null, "Miss must not select")
	require(scene.target_at(Vector3(0, 0.8, 0), Vector3.FORWARD) == scene.get_node("Exit/Body"), "Exit has a selectable collider")
	var controller = scene.get_node("Origin/Right")
	scene._on_button_pressed("select", controller)
	require(not scene.selected, "Inactive/untracked input must be ignored")
	# Visibility may lag tracking/focus by one physics frame. It is not authority.
	controller.visible = true
	controller.position = Vector3(0, 1.25, 0)
	scene._on_button_pressed("select", controller)
	require(not scene.selected, "Stale visibility must not permit input without a current focused/tracked session")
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
	var preset_body = scene.get_node("SampleB/Body")
	require(scene.target_at(Vector3(0.72, 0.8, 0), Vector3.FORWARD) == preset_body, "Preset is reachable")
	var batch: MultiMesh = scene.get_node("Gallery/Vessels").multimesh
	var low: SphereMesh = batch.mesh
	require(batch.instance_count == 8 and Vector2i(low.radial_segments, low.rings) == Vector2i(16, 8), "Coarse gallery at launch")
	scene.select_target(preset_body)
	var high: SphereMesh = batch.mesh
	var window = scene.window
	require(scene.get_node("Gallery/Vessels").multimesh == batch and high != low and high.material == low.material, "Same gallery batch and material in B")
	require(Vector2i(high.radial_segments, high.rings) == Vector2i(96, 64), "Fine mesh in B")
	scene.start_sample(true, 0)
	require(scene.window == window and batch.mesh == high, "Re-entry preserves workload and clock")
	scene.update_sample(scene.deadline_us)
	require(scene.window == null and batch.mesh == low and "incomplete" in scene.last_result, "Deadline restores baseline")

	scene.select_target(preset_body)
	scene.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	require(scene.window == null and batch.mesh == low and "Interrupted" in scene.last_result, "Pause cancels sample")
	scene.select_target(preset_body)
	scene.select_target(scene.get_node("SampleA/Body"))
	require(scene.window == null and batch.mesh == low, "Baseline/stop during active B")
	scene.select_target(scene.get_node("SampleA/Body"))
	require(scene.window != null and batch.mesh == low, "A samples the baseline")
	var first: int = scene.window.start_us
	scene.update_sample(first)
	scene.update_sample(first + 14_999_999)
	require(scene.window != null, "The full 15 seconds are required")
	scene.update_sample(first + 15_000_000)
	require(scene.window == null and "15000.00 ms" in scene.last_result and scene.completed_preset == "A", "Long callback gap retained through completion")
	scene.select_target(scene.get_node("Meters/Body"))
	scene.start_sample(true, 0)
	scene.update_sample(18_000_000)
	require(scene.window == null and batch.mesh == low and "no samples" in scene.last_result, "Meters-off run releases B on time")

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
	var result: String = sample.summary()
	require("p95 95.00" in result and "p99 99.00" in result and "max 100.00" in result and "80 over 20 ms" in result, "Nearest rank, strict threshold and maximum")
	require("80–100 B  (n=2)" in result, "Renderer range uses valid measurements")
	sample.observe_buffers(t + 1_000_000, 0)
	require("unavailable" in sample.summary(), "Unavailable reading must not become measured zero")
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
