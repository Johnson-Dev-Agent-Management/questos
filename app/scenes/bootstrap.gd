extends Node3D
## The active window owns one phase. Only two completed windows form a result.
const SampleWindow = preload("res://scenes/sample_window.gd")
const Clearing = preload("res://scenes/clearing.gd")
const RAY_LENGTH := 5.0
const LIMIT_US := SampleWindow.SETTLE_US + SampleWindow.SAMPLE_US + 2_000_000

var xr: OpenXRInterface
var armed := {}
var meters := true
var window: SampleWindow
var low_window: SampleWindow
var result := {}
var deadline_us := 0
var next_panel_us := 0
@onready var clearing: Clearing = $Clearing
@onready var panel := $Panel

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
	if target == panel.get_node("Exit/Body"):
		get_tree().quit()
	elif target == panel.get_node("Run/Body"):
		if window == null:
			start_pair(Time.get_ticks_usec())
		else:
			cancel_pair("Stopped")
	elif window == null:
		if target == panel.get_node("PreviewLow/Body") or target == panel.get_node("PreviewHigh/Body"):
			clearing.set_detail(target == panel.get_node("PreviewHigh/Body"))
			panel.get_node("Status").text = "High preview" if clearing.detailed else "Low preview"
		elif target == panel.get_node("Save/Body") and panel.get_node("Save/Body").collision_layer != 0 and not result.is_empty():
			save_completed()
		elif target == panel.get_node("Meters/Body"):
			meters = not meters
			panel.get_node("Meters/Label").text = "Meters on" if meters else "Meters off"

func _on_button_pressed(action: String, controller: XRController3D) -> void:
	if not _can_interact(controller):
		return
	if action == "exit":
		get_tree().quit()
	elif action == "select" and armed.get(controller, false):
		armed.erase(controller)
		select_target(target_at(controller.global_position, -controller.global_basis.z))


func start_pair(now: int) -> void:
	if window != null:
		return
	result = {}
	low_window = null
	for column in ["Metric", "Low", "High", "Delta"]:
		panel.get_node(column).text = ""
	_show_save(false)
	_set_controls_running(true)
	_begin_phase(false, now)


func _begin_phase(high: bool, now: int) -> void:
	clearing.set_detail(high)
	window = SampleWindow.new(now)
	deadline_us = now + LIMIT_US
	next_panel_us = 0
	panel.get_node("Status").text = "High   2 / 2" if high else "Low   1 / 2"
	_progress(now)


func _set_controls_running(active: bool) -> void:
	panel.get_node("Run/Label").text = "Stop" if active else "Run comparison"
	for button in ["PreviewLow", "PreviewHigh", "Meters"]:
		panel.get_node(button).visible = not active
		panel.get_node(button + "/Body").collision_layer = 0 if active else 1


func _return_to_low() -> void:
	window = null
	low_window = null
	clearing.set_detail(false)
	_set_controls_running(false)
	panel.get_node("Status").text = "Low preview"


func cancel_pair(reason: String) -> void:
	_return_to_low()
	panel.get_node("Prompt").text = reason + " · returned to Low"


func _interrupt() -> void:
	armed.clear()
	if window != null:
		cancel_pair("Interrupted")
	elif is_instance_valid(clearing) and clearing.detailed:
		clearing.set_detail(false)
		panel.get_node("Status").text = "Low preview"


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_interrupt()


func _process(_delta: float) -> void:
	if get_viewport().use_xr and xr.get_session_state() != OpenXRInterface.SESSION_STATE_FOCUSED:
		_interrupt()
		return
	update_pair(Time.get_ticks_usec())


func _progress(now: int) -> void:
	if now < next_panel_us:
		return
	next_panel_us = now + 500_000
	var end := window.start_us
	var action := "Settling"
	if now >= window.start_us:
		end = maxi(window.first_us, window.start_us) + SampleWindow.SAMPLE_US
		action = "Recording" if meters else "Meters off"
	panel.get_node("Prompt").text = "%s  ·  %d s" % [action, ceili(maxi(0, end - now) / 1e6)]


func update_pair(now: int) -> void:
	if window == null:
		return
	if now >= deadline_us:
		cancel_pair("Timed out")
		return
	_progress(now)
	if meters:
		if now >= window.next_buffer_us:
			window.observe_buffers(now, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED))
		if not window.add_callback(now):
			return
		if window.overflow or window.gaps.is_empty():
			cancel_pair("Incomplete window")
			return
	elif now < window.start_us + SampleWindow.SAMPLE_US:
		return
	if not clearing.detailed:
		low_window = window
		_begin_phase(true, now)
		return
	if meters:
		result = {"schema": 3, "version": ProjectSettings.get_setting("application/config/version"),
			"workload": "alpine_clearing_mesh_detail", "settle_us": SampleWindow.SETTLE_US,
			"target_duration_us": SampleWindow.SAMPLE_US, "renderer": RenderingServer.get_current_rendering_method(),
			"windows": [low_window.record("Low"), window.record("High")]}
		_show_results()
		_show_save(true)
	else:
		panel.get_node("Prompt").text = "Meters off · rehearsal complete"
	_return_to_low()


func _show_results() -> void:
	panel.get_node("Prompt").text = ""
	panel.get_node("Metric").text = "Metric\nPeak buffers · KiB\nApp p95 · ms\nWorst gap · ms\nGaps over 20 ms"
	var low: Dictionary = result.windows[0].metrics
	var high: Dictionary = result.windows[1].metrics
	var low_text := "Low"
	var high_text := "High"
	var difference := "High − Low"
	for metric in ["buffer_peak_bytes", "p95_us", "max_us", "over_20ms"]:
		var unit := 1024.0 if metric == "buffer_peak_bytes" else 1000.0
		if metric == "over_20ms":
			unit = 1.0
		var fmt := "%.1f" if metric != "over_20ms" else "%.0f"
		low_text += "\n" + (fmt % (low[metric] / unit) if low[metric] != null else "n/a")
		high_text += "\n" + (fmt % (high[metric] / unit) if high[metric] != null else "n/a")
		var change := "n/a"
		if low[metric] != null and high[metric] != null:
			change = ("+" if high[metric] > low[metric] else "") + fmt % ((high[metric] - low[metric]) / unit)
		difference += "\n" + change
	panel.get_node("Low").text = low_text
	panel.get_node("High").text = high_text
	panel.get_node("Delta").text = difference


func _show_save(enabled: bool) -> void:
	panel.get_node("Save").visible = enabled
	panel.get_node("Save/Body").collision_layer = 1 if enabled else 0
	panel.get_node("Save/Label").text = "Save comparison"


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
	elif not get_viewport().use_xr and event is InputEventKey and event.pressed and not event.echo:
		var buttons := {KEY_A: "PreviewLow", KEY_B: "PreviewHigh", KEY_SPACE: "Run", KEY_S: "Save", KEY_M: "Meters"}
		if buttons.has(event.keycode):
			var button: Node3D = panel.get_node(buttons[event.keycode])
			if button.visible and button.get_node("Body").collision_layer:
				select_target(button.get_node("Body"))


func save_completed() -> void:
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS, false) if OS.get_name() == "Android" else "user://"
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		panel.get_node("Save/Label").text = "Folder unavailable"
		return
	for slot in range(1, 33):
		var name := "questos-pair-%02d.json" % slot
		var path := folder.path_join(name)
		if FileAccess.file_exists(path):
			continue
		var pending := path + ".tmp"
		var file := FileAccess.open(pending, FileAccess.WRITE)
		if file == null or not file.store_string(JSON.stringify(result)):
			panel.get_node("Save/Label").text = "Save failed"
			return
		file.close()
		if DirAccess.rename_absolute(pending, path) != OK:
			panel.get_node("Save/Label").text = "Save failed"
			return
		panel.get_node("Save/Label").text = "Saved #%02d" % slot
		panel.get_node("Save/Body").collision_layer = 0
		return
	panel.get_node("Save/Label").text = "32 slots full"
