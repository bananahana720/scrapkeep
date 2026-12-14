extends RefCounted

const Motion := preload("res://src/presentation/pilot_motion.gd")


# Read the clip that actually won the reaction queue. Its playhead owns
# the whole gesture, including interruptions and the handoff back to idle.
static func pose(skel: Skeleton3D, animator: AnimationPlayer, seat: Dictionary, weight: float, cable_side: float) -> void:
	if not animator.is_playing() or animator.current_animation_length <= 0.0:
		return
	var t := animator.current_animation_position / animator.current_animation_length
	match animator.current_animation:
		"phew":
			_dodge(skel, seat, t, weight)
		"wince":
			_hit(skel, seat, t, weight)
		"brace", "heave":
			_tow(skel, seat, t, weight, cable_side, animator.current_animation == "heave")
		"big_cheer":
			_cheer(skel, seat, t, weight)


static func _look(skel: Skeleton3D, angles: Vector3) -> void:
	Motion.rotate(skel, &"spine_02", Vector3(0.0, angles.y * 0.18, 0.0))
	Motion.rotate(skel, &"neck", Vector3(angles.x * 0.40, angles.y * 0.35, 0.0))
	Motion.rotate(skel, &"head", Vector3(angles.x * 0.60, angles.y * 0.47, angles.z))


static func _dodge(skel: Skeleton3D, seat: Dictionary, t: float, w: float) -> void:
	# Slip the shoulder first. The head follows the passing threat only
	# after the ears have cleared it.
	var flinch := Motion.beat(t, 0.0, 0.11, 0.20, 0.41) * w
	var peek := Motion.beat(t, 0.15, 0.43, 0.61, 0.94) * w
	var side := signf(seat.dodge.y)
	Motion.rotate(skel, &"spine_01", Vector3(-0.43 * flinch * seat.crouch, 0.0, side * (0.43 * flinch - 0.18 * peek)))
	Motion.rise(skel, &"spine_01", peek * 0.045 * seat.rise)
	_look(skel, seat.dodge * peek + Vector3(-0.26 * flinch, 0.0, 0.18 * side * flinch))
	Motion.rotate(skel, &"upper_arm.L", seat.air_l * flinch * (0.55 if side < 0.0 else 0.16))
	Motion.rotate(skel, &"upper_arm.R", seat.air_r * flinch * (0.55 if side > 0.0 else 0.16))
	_flex(skel, seat, flinch, peek)


static func _hit(skel: Skeleton3D, seat: Dictionary, t: float, w: float) -> void:
	var recoil := Motion.beat(t, 0.0, 0.10, 0.23, 0.55) * w
	var recover := Motion.beat(t, 0.30, 0.57, 0.64, 0.98) * w
	var side := signf(seat.dodge.y)
	Motion.rotate(skel, &"spine_01", Vector3(0.33 * recoil - 0.28 * recover, 0.0, side * (0.42 * recoil - 0.17 * recover)))
	Motion.rotate(skel, &"head", Vector3(0.30 * recoil, 0.24 * recoil, -0.26 * side * recover))
	Motion.rotate(skel, &"upper_arm.L", seat.air_l * recoil * 0.56)
	Motion.rotate(skel, &"upper_arm.R", seat.air_r * recoil * 0.43)
	_flex(skel, seat, recoil, recover)


static func _tow(skel: Skeleton3D, seat: Dictionary, t: float, w: float, cable_side: float, heave: bool) -> void:
	var strain := Motion.beat(t, 0.0, 0.21, 0.48, 0.96) * w
	var pull := Motion.beat(t, 0.04, 0.28, 0.40, 0.73) * w if heave else 0.0
	var lean: float = seat.tow.x * (strain - 1.65 * pull) * cable_side
	# Plant the outside shoulder against the tension, then drive it through.
	Motion.rotate(skel, &"spine_01", Vector3(0.32 * pull, 0.0, lean))
	Motion.rotate(skel, &"spine_02", Vector3(0.0, -0.52 * lean, 0.32 * lean))
	_look(skel, Vector3(seat.tow.y * strain, -0.76 * cable_side * strain, -0.98 * lean))
	Motion.rotate(skel, &"shoulder.L", Vector3(0.0, 0.15 * strain, -0.31 * strain - lean))
	Motion.rotate(skel, &"shoulder.R", Vector3(0.0, -0.15 * strain, 0.31 * strain - lean))
	Motion.rotate(skel, &"upper_arm.L", seat.air_l * 0.34 * pull)
	Motion.rotate(skel, &"upper_arm.R", seat.air_r * 0.34 * pull)
	_flex(skel, seat, 0.65 * strain, pull)


static func _cheer(skel: Skeleton3D, seat: Dictionary, t: float, w: float) -> void:
	# Share the win with the chase camera. Hold the face through the
	# second fist pump and return the hands before looking down the road.
	var look := Motion.beat(t, 0.10, 0.32, 0.64, 0.92) * w
	var pump := (Motion.beat(t, 0.12, 0.29, 0.37, 0.48) + 0.72 * Motion.beat(t, 0.47, 0.56, 0.62, 0.77)) * w
	Motion.rise(skel, &"spine_01", 0.070 * pump * seat.rise)
	Motion.rotate(skel, &"spine_01", Vector3(0.0, 0.0, signf(seat.victory.y) * 0.18 * pump))
	_look(skel, seat.victory * look)
	var arm := &"upper_arm.L" if seat.get("left_paw", false) else &"upper_arm.R"
	Motion.rotate(skel, arm, seat.wave * (0.32 * pump))
	# Open the raised elbow to keep the palm outside the cheek silhouette.
	var shoulder := &"shoulder.L" if seat.get("left_paw", false) else &"shoulder.R"
	Motion.rotate(skel, shoulder, Vector3.FORWARD * signf(seat.victory.y) * 0.50 * look)
	if seat.has("roar"):
		Motion.rotate(skel, &"jaw", Vector3.LEFT * float(seat.roar) * look)
	_flex(skel, seat, 0.0, pump)


static func _flex(skel: Skeleton3D, seat: Dictionary, brace: float, release: float) -> void:
	var pin: float = seat.ear_pin * (brace - 0.15 * release)
	if absf(pin) > 0.001:
		Motion.pin_ear(skel, &"ear.L", pin)
		Motion.pin_ear(skel, &"ear.R", -0.77 * pin)
	if seat.has("scope_lift"):
		Motion.rise(skel, &"neck", seat.scope_lift * (release + 0.42 * brace))
	if seat.has("fan"):
		Motion.rotate(skel, &"crest", Vector3.RIGHT * seat.fan * (release - 1.35 * brace))
	if seat.has("claws"):
		var rake: float = seat.claws * (release - 1.4 * brace)
		Motion.rotate(skel, &"curl.L", Vector3(rake, 0.0, -0.45 * rake))
		Motion.rotate(skel, &"curl.R", Vector3(rake, 0.0, 0.45 * rake))
	if seat.has("tail"):
		Motion.rotate(skel, &"tail.01", seat.tail * (0.45 * brace - 0.30 * release))
		if seat.has("tip"):
			Motion.rotate(skel, &"tail.02", seat.tip * (0.25 * brace - 0.18 * release))
