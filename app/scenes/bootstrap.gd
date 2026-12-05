extends Node3D
## Stationary Quest playground. Switching a preset always cancels its active window.
const SampleWindow = preload("res://scenes/sample_window.gd")
const RAY_LENGTH := 5.0
const BASE_COLOR := Color(0.22, 0.8, 0.67)
const SELECTED_COLOR := Color(1.0, 0.55, 0.15)
const LIMIT_US := 65_000_000

var selected := false
var xr: OpenXRInterface
var window: SampleWindow
var group: MultiMesh
var deadline_us := 0
var next_panel_us := 0
var meters := true
var last_tick_us := -1
var last_result := "Choose a 60 s sample"
var armed := {}
var completed: SampleWindow
var completed_preset: String
@onready var cube_material: StandardMaterial3D = $Cube.mesh.material


func _ready() -> void:
	xr = XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr.session_visible.connect(_interrupt)
		xr.session_stopping.connect(_interrupt)
	for controller: XRController3D in [$Origin/Left, $Origin/Right]:
		controller.tracking_changed.connect(func(_tracked: bool): armed.erase(controller))
		controller.profile_changed.connect(func(_profile: String): armed.erase(controller))
		controller.button_pressed.connect(_on_button_pressed.bind(controller))
		controller.visible = false


func _physics_process(_delta: float) -> void:
	for controller: XRController3D in [$Origin/Left, $Origin/Right]:
		controller.visible = _can_interact(controller)
		if not controller.visible:
			armed.erase(controller)
		elif not controller.is_button_pressed("select"):
			armed[controller] = true


func _can_interact(controller: XRController3D) -> bool:
	return xr != null and xr.is_initialized() and xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED and controller.get_has_tracking_data()


func target_at(from: Vector3, direction: Vector3) -> Object:
	var query := PhysicsRayQueryParameters3D.create(from, from + direction.normalized() * RAY_LENGTH, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider")


func select_target(target: Object) -> void:
	if target == $Cube/Body:
		selected = not selected
		cube_material.albedo_color = SELECTED_COLOR if selected else BASE_COLOR
	elif target == $Exit/Body:
		get_tree().quit()
	elif target == $Save/Body:
		if completed != null and window == null:
			save_completed()
	elif target == $Meters/Body:
		if window == null:
			meters = not meters
			$Meters.text = "[ Meters on ]" if meters else "[ Meters off ]"
			$Readout.visible = meters
	elif target == $SampleA/Body or target == $SampleB/Body:
		if window != null:
			_interrupt()
		else:
			start_sample(target == $SampleB/Body, Time.get_ticks_usec())


func _on_button_pressed(action: String, controller: XRController3D) -> void:
	if not _can_interact(controller):
		return
	if action == "exit":
		get_tree().quit()
	elif action == "select" and armed.get(controller, false):
		armed.erase(controller)
		select_target(target_at(controller.global_position, -controller.global_basis.z))


func start_sample(with_group: bool, now_us: int) -> void:
	if window != null:
		return
	completed = null
	$Save.visible = false
	$Save/Body.collision_layer = 0
	if with_group:
		# Allocate the group's mesh and instance buffers only during preset B.
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.16
		box.material = cube_material
		box.subdivide_width = 4
		box.subdivide_height = 4
		box.subdivide_depth = 4
		group = MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.mesh = box
		group.instance_count = 16
		for i in range(group.instance_count):
			var x := ((i % 8) - 3.5) * 0.24
			var y := 1.25 + (-0.20 if i < 8 else 0.20)
			group.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, y, -2.8)))
		$Group.multimesh = group
	window = SampleWindow.new(now_us)
	deadline_us = now_us + LIMIT_US
	next_panel_us = 0
	$SampleA.text = "[ Stop ]"
	$SampleB.text = "[ Baseline ]"


func finish_sample(result: String) -> void:
	last_result = ("%s\n" % ("B · 17 cubes" if group else "A · 1 cube")) + result
	window = null
	$Group.multimesh = null
	group = null
	next_panel_us = 0
	$SampleA.text = "[ Sample A ]"
	$SampleB.text = "[ Sample B ]"


func _interrupt() -> void:
	if window != null:
		finish_sample("Interrupted · returned to baseline")
	last_tick_us = -1
	armed.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_interrupt()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if get_viewport().use_xr and xr.get_session_state() != OpenXRInterface.SESSION_STATE_FOCUSED:
		_interrupt()
		return
	update_sample(now)
	if not meters:
		last_tick_us = -1
		return
	if now >= next_panel_us:
		next_panel_us = now + 500_000
		var count := 17 if group else 1
		var status := "%d %s" % [count, "cubes" if count > 1 else "cube"]
		if last_tick_us >= 0:
			status += "  ·  App callback %.2f ms" % ((now - last_tick_us) / 1000.0)
		var detail := last_result
		if window != null:
			var left := ceili((maxi(window.first_us, window.start_us) + SampleWindow.SAMPLE_US - now) / 1e6)
			detail = "Settling…" if now < window.start_us else "Sampling · %d s remaining" % left
		$Readout.text = status + "\n" + detail
	last_tick_us = now


func update_sample(now: int) -> void:
	if window == null:
		return
	# Real elapsed time bounds the preset even if rendering stalls or the app sleeps.
	if now >= deadline_us:
		finish_sample("Timed out · incomplete window")
		return
	if not meters:
		if now >= window.start_us + SampleWindow.SAMPLE_US:
			finish_sample("Meters off · no samples")
		return
	if now >= window.next_buffer_us:
		window.observe_buffers(now, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED))
	if window.add_callback(now):
		if not window.overflow and not window.gaps.is_empty():
			completed = window
			completed_preset = "B" if group else "A"
			$Save.visible = true
			$Save/Body.collision_layer = 1
			$Save.text = "[ Save sample ]"
		finish_sample(window.summary())


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
	elif not get_viewport().use_xr and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_A:
			select_target($SampleA/Body)
		elif event.keycode == KEY_B:
			select_target($SampleB/Body)


# Explicit owner action, after timing stops. No per-frame I/O or automatic export.
func save_completed() -> void:
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS, false) if OS.get_name() == "Android" else "user://"
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		$Save.text = "Folder unavailable"
		return
	var record := {
		"schema": 1, "version": ProjectSettings.get_setting("application/config/version"),
		"preset": completed_preset, "cubes": 17 if completed_preset == "B" else 1,
		"renderer": RenderingServer.get_current_rendering_method(),
		"settle_us": SampleWindow.SETTLE_US, "duration_us": completed.previous_us - completed.first_us,
		"first_callback_offset_us": completed.first_us - completed.start_us,
		"callback_gaps_us": Array(completed.gaps),
		"buffer_samples_offset_us_bytes": completed.buffer_samples
	}
	# Fixed slots bound disk usage and preserve previous records.
	for slot in range(1, 33):
		var filename := "questos-p2-%02d.json" % slot
		var path := folder.path_join(filename)
		if FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null or not file.store_string(JSON.stringify(record)):
			$Save.text = "Save failed"
			return
		file.close()
		$Save.text = "Saved #%02d" % slot
		completed = null
		$Save/Body.collision_layer = 0
		return
	$Save.text = "32 slots full"
