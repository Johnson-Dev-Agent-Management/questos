extends MultiMeshInstance3D
## A palm and rounded finger segments, driven only by the runtime's joint data.
@export var hand_tracker: StringName = &"/user/hand_tracker/left"

# Godot's HandJoint enum lists the joints of each finger consecutively.
const FINGER_STARTS := [XRHandTracker.HAND_JOINT_THUMB_METACARPAL,
	XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
	XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL,
	XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_PROXIMAL,
	XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL]
const PIECES := 16 # one palm and three segments per finger
const VALID := XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID
var xr: OpenXRInterface
var controller_name: StringName


func _ready() -> void:
	xr = XRServer.find_interface("OpenXR")
	controller_name = &"left_hand" if hand_tracker == &"/user/hand_tracker/left" else &"right_hand"
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#ffd1a3") if controller_name == &"left_hand" else Color("#ade2fa")
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1.0
	shape.radial_segments = 10
	shape.rings = 5
	shape.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = shape
	multimesh.instance_count = PIECES
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func _process(_delta: float) -> void:
	if not xr or not xr.is_initialized() or xr.get_session_state() != OpenXRInterface.SESSION_STATE_FOCUSED:
		visible = false
		return
	var tracker := XRServer.get_tracker(hand_tracker) as XRHandTracker
	var controller := XRServer.get_tracker(controller_name) as XRPositionalTracker
	var touch_active := controller != null and controller.profile == "/interaction_profiles/oculus/touch_controller"
	update_joints(tracker, touch_active)


func update_joints(tracker: XRHandTracker, touch_active: bool) -> void:
	visible = false
	if not tracker or not tracker.has_tracking_data or touch_active:
		return
	if tracker.hand_tracking_source in [XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER, XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED]:
		return
	var wrist := XRHandTracker.HAND_JOINT_WRIST
	var index := XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL
	var pinky := XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL
	for joint in [wrist, index, pinky]:
		if not (tracker.get_hand_joint_flags(joint) & VALID):
			return

	var base := tracker.get_hand_joint_transform(wrist).origin
	var outer := tracker.get_hand_joint_transform(pinky).origin
	var inner := tracker.get_hand_joint_transform(index).origin
	var knuckles := (inner + outer) * 0.5
	var forward := knuckles - base
	var across := inner - outer
	var normal := across.cross(forward)
	if not normal.is_finite() or normal.length_squared() < 0.00000001:
		return
	var y := forward.normalized()
	var z := normal.normalized()
	var palm_basis := Basis(y.cross(z), y, z)
	multimesh.set_instance_transform(0, Transform3D(palm_basis.scaled_local(
		Vector3(across.length() + 0.023, forward.length() * 1.20, 0.025)), (knuckles + base) * 0.5))
	var count := 1
	for start: int in FINGER_STARTS:
		for joint in range(start, start + 3):
			if not (tracker.get_hand_joint_flags(joint) & tracker.get_hand_joint_flags(joint + 1) & VALID):
				continue
			var a := tracker.get_hand_joint_transform(joint).origin
			var b := tracker.get_hand_joint_transform(joint + 1).origin
			var delta := b - a
			if not delta.is_finite() or delta.length_squared() < 0.000001:
				continue
			var diameter := clampf(tracker.get_hand_joint_radius(joint) * 2.0, 0.012, 0.025)
			var rotation := Basis(Quaternion(Vector3.UP, delta.normalized()))
			multimesh.set_instance_transform(count, Transform3D(rotation.scaled_local(
				Vector3(diameter, delta.length() + diameter * 0.65, diameter)), (a + b) * 0.5))
			count += 1
	multimesh.visible_instance_count = count
	# Apply the same world scale and recenter transform as Godot XR poses.
	transform = XRServer.get_reference_frame().scaled_local(Vector3.ONE * XRServer.world_scale)
	visible = true
