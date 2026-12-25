extends RefCounted

# Angles are in cockpit axes, in radians. The look is pitch, reach and
# head tilt. Arm poses are rotations from the seated grip. A tail bends
# around the axis that lifts its particular curl.
# Rush is the racing tuck, shoulder twist and head cant. Balance poses
# the free arm on a rail (positive yaw for the left). Dodge and victory
# are look offsets from the authored clips. Tow is side lean and chin lift.
const SEATS := {
	"pylon_engineer": {
		"rush": Vector3(0.30, -0.19, 0.19), "balance": Vector3(0.20, 1.29, -0.21),
		"dodge": Vector3(0.12, -1.63, 0.24), "victory": Vector3(-0.13, 2.15, 0.21), "tow": Vector2(0.32, 0.41),
		"breath_hz": 0.42, "ear_gain": 1.35, "crest_gain": 0.35, "goggles_gain": 0.45, "tail_gain": 1.25, "head_snap": 1.10,
		"tempo": 1.0,
		"peek": Vector3(0.07, 2.31, 0.14), "bank": 1.0, "crouch": 1.0, "rise": 1.0, "ear_pin": 1.05,
		"tail": Vector3(0.0, 0.14, 0.53), "tip": Vector3(0.0, 0.0, 0.85), "tail_lift": 0.13,
		"yaw_limit": Vector2(-PI, deg_to_rad(8.0)),
		"air_l": Vector3(0.43, 0.92, 0.0), "air_r": Vector3(0.61, -0.98, 0.0),
		"salute": Vector3(0.60, -0.74, 0.04), "elbow": Vector3(-0.19, -0.47, -0.27), "wave": Vector3(0.65, 0.0, 0.0),
		"faces": {
			"rush": {"wince_squint": 0.42, "cheer_grin": 0.50, "species_quirk": 0.84},
			"phew": {"cheer_grin": 0.78, "shout_open": 0.46, "species_quirk": 0.82},
			"wince": {"wince_squint": 1.0, "brace_grimace": 0.74, "species_quirk": 0.25},
			"brace": {"brace_grimace": 0.91, "wince_squint": 0.37, "species_quirk": 0.73},
			"heave": {"shout_open": 0.86, "brace_grimace": 0.70},
			"big_cheer": {"cheer_grin": 1.0, "shout_open": 0.73, "species_quirk": 0.72},
			"peek": {"cheer_grin": 0.64, "species_quirk": 0.70},
		},
	},
	"runner_gunner": {
		"rush": Vector3(0.39, 0.15, -0.08), "balance": Vector3(0.56, -1.32, -0.18),
		"dodge": Vector3(0.30, 1.73, -0.18), "victory": Vector3(-0.03, 2.24, -0.15), "tow": Vector2(0.28, 0.48),
		"breath_hz": 0.36, "ear_gain": 0.40, "crest_gain": 0.25, "goggles_gain": 0.25, "tail_gain": 0.45, "head_snap": 0.90,
		"tempo": 0.91, "backlight": Color(1.0, 0.88, 0.75),
		# The listening rod from the seat rail to his ear thins to a wire when the head turns further than this.
		"peek": Vector3(0.21, 1.65, -0.10), "bank": 0.86, "crouch": 1.14, "rise": 0.84, "ear_pin": 0.54,
		"sniff": 0.17, "claws": 0.32,
		"air_l": Vector3(0.72, 0.38, -0.18), "air_r": Vector3(0.72, -0.38, 0.18),
		"salute": Vector3(0.90, -0.30, 0.12), "elbow": Vector3(0.16, -0.18, -0.56), "wave": Vector3(0.9, 0.16, 0.85),
		"faces": {
			"rush": {"brace_grimace": 0.74, "species_quirk": 1.0},
			"phew": {"shout_open": 0.73, "species_quirk": 1.0, "cheer_grin": 0.34},
			"wince": {"wince_squint": 0.9, "shout_open": 0.48, "species_quirk": 0.88},
			"brace": {"brace_grimace": 1.0, "species_quirk": 0.97, "wince_squint": 0.57},
			"heave": {"shout_open": 0.96, "species_quirk": 0.97},
			"big_cheer": {"cheer_grin": 0.91, "shout_open": 0.52, "species_quirk": 1.0},
			"peek": {"species_quirk": 1.0, "shout_open": 0.32},
			"launch": {"brace_grimace": 0.66, "species_quirk": 0.91},
			"touchdown": {"blink": 0.96, "wince_squint": 0.4, "brace_grimace": 0.55},
			"salvage": {"cheer_grin": 0.86, "species_quirk": 1.0, "shout_open": 0.16},
			"vault_grin": {"cheer_grin": 0.95, "blink": 0.18, "species_quirk": 1.0, "shout_open": 0.48},
		},
	},
	"demolitions_caster": {
		"rush": Vector3(0.21, 0.24, -0.32), "balance": Vector3(0.02, -1.26, 0.31),
		"dodge": Vector3(-0.12, 1.82, 0.44), "victory": Vector3(-0.24, 2.35, -0.33), "tow": Vector2(0.42, 0.33),
		"breath_hz": 0.48, "ear_gain": 0.35, "crest_gain": 1.45, "goggles_gain": 1.05, "tail_gain": 1.10, "head_snap": 1.35,
		"tempo": 1.14, "backlight": Color(0.78, 0.87, 0.91),
		"peek": Vector3(-0.09, 2.53, 0.43), "bank": 1.12, "crouch": 0.87, "rise": 1.40, "ear_pin": 0.0,
		"fan": 0.55, "tail": Vector3(0.88, 0.0, 0.0),
		"air_l": Vector3(0.22, 1.28, -0.08), "air_r": Vector3(0.22, -1.28, 0.08),
		"salute": Vector3(0.44, -1.06, 0.21), "elbow": Vector3(0.33, -0.22, -0.18), "wave": Vector3(0.0, -0.36, 0.71),
		"faces": {
			"rush": {"species_quirk": 1.0, "shout_open": 0.42},
			"phew": {"shout_open": 0.99, "species_quirk": 0.92, "wince_squint": 0.12},
			"wince": {"wince_squint": 1.0, "shout_open": 0.75, "species_quirk": 0.14},
			"brace": {"brace_grimace": 0.85, "species_quirk": 0.83},
			"heave": {"shout_open": 1.0, "brace_grimace": 0.55, "species_quirk": 0.86},
			"big_cheer": {"cheer_grin": 0.77, "shout_open": 1.0, "species_quirk": 0.97},
			"peek": {"species_quirk": 0.92, "cheer_grin": 0.61},
			"launch": {"shout_open": 0.78, "species_quirk": 1.0},
			"touchdown": {"blink": 0.94, "brace_grimace": 0.71, "species_quirk": 0.16},
			"salvage": {"shout_open": 0.91, "cheer_grin": 0.70, "species_quirk": 0.86},
			"vault_grin": {"shout_open": 1.0, "blink": 0.06, "species_quirk": 1.0, "cheer_grin": 0.72},
		},
	},
	"tarn": {
		"rush": Vector3(0.34, -0.24, 0.10), "balance": Vector3(0.42, 1.36, -0.13),
		"dodge": Vector3(-0.09, -1.69, -0.16), "victory": Vector3(0.02, -2.67, -0.12), "tow": Vector2(0.26, 0.26),
		"breath_hz": 0.32, "ear_gain": 0.85, "crest_gain": 0.40, "goggles_gain": 0.65, "tail_gain": 0.80, "head_snap": 0.85,
		"left_paw": true, "roar": 0.26, "tempo": 0.84, "backlight": Color(0.95, 0.85, 0.77),
		"peek": Vector3(-0.13, 2.31, -0.17), "bank": 0.83, "crouch": 1.16, "rise": 0.71, "ear_pin": 0.92,
		"claws": 0.54, "tail": Vector3(0.43, -0.37, 0.0), "tip": Vector3(0.33, -0.79, 0.0),
		"air_l": Vector3(0.43, 0.54, -0.30), "air_r": Vector3(0.46, -0.74, 0.21),
		"salute": Vector3(0.46, -0.66, 0.07), "elbow": Vector3(0.41, -0.22, -0.83), "wave": Vector3(0.61, -0.09, -0.55),
		"faces": {
			"rush": {"brace_grimace": 0.95, "wince_squint": 0.48, "species_quirk": 0.90},
			"phew": {"cheer_grin": 0.55, "wince_squint": 0.36, "species_quirk": 0.89},
			"wince": {"wince_squint": 0.83, "brace_grimace": 1.0, "species_quirk": 0.94},
			"brace": {"brace_grimace": 1.0, "species_quirk": 0.95, "wince_squint": 0.26},
			"heave": {"shout_open": 0.91, "brace_grimace": 0.86, "species_quirk": 1.0},
			"big_cheer": {"cheer_grin": 0.67, "shout_open": 0.98, "species_quirk": 0.93},
			"peek": {"wince_squint": 0.32, "species_quirk": 0.74},
			"launch": {"shout_open": 0.55, "brace_grimace": 0.39, "species_quirk": 0.76},
			"touchdown": {"blink": 0.94, "brace_grimace": 0.91, "species_quirk": 0.70},
			"salvage": {"cheer_grin": 0.76, "species_quirk": 0.65, "wince_squint": 0.27},
			"vault_grin": {"shout_open": 1.0, "cheer_grin": 0.52, "species_quirk": 0.96, "brace_grimace": 0.51},
		},
	},
	"tally": {
		"rush": Vector3(0.23, -0.11, -0.28), "balance": Vector3(0.65, 1.50, 0.44),
		"dodge": Vector3(0.16, -2.05, -0.30), "victory": Vector3(0.08, -2.96, 0.33), "tow": Vector2(0.44, 0.34),
		"breath_hz": 0.40, "ear_gain": 1.10, "crest_gain": 0.50, "goggles_gain": 0.85, "tail_gain": 0.95, "head_snap": 1.15,
		"left_paw": true, "tempo": 1.2, "backlight": Color(0.96, 0.87, 0.81),
		"peek": Vector3(0.16, 2.68, -0.32), "bank": 1.03, "crouch": 0.93, "rise": 1.28, "ear_pin": 0.70,
		"sniff": 0.11, "tail": Vector3(0.16, -0.12, -0.31), "tip": Vector3(0.0, 0.0, -0.65),
		"yaw_limit": Vector2(-deg_to_rad(9.0), PI),
		"air_l": Vector3(0.84, 0.69, -0.28), "air_r": Vector3(0.45, -0.61, 0.16),
		"salute": Vector3(0.98, -0.67, 0.05), "elbow": Vector3(-0.22, -0.38, -0.61), "wave": Vector3(0.91, -0.29, -0.67),
		"faces": {
			"rush": {"cheer_grin": 0.80, "species_quirk": 0.74},
			"phew": {"cheer_grin": 0.74, "shout_open": 0.90, "species_quirk": 0.65},
			"wince": {"wince_squint": 1.0, "species_quirk": 0.64, "shout_open": 0.55},
			"brace": {"wince_squint": 0.61, "brace_grimace": 0.72, "species_quirk": 0.71},
			"heave": {"shout_open": 0.88, "wince_squint": 0.46, "species_quirk": 0.58},
			"big_cheer": {"cheer_grin": 1.0, "shout_open": 0.48, "species_quirk": 0.77},
			"peek": {"species_quirk": 0.86, "cheer_grin": 0.49},
			"launch": {"cheer_grin": 0.70, "species_quirk": 0.84, "shout_open": 0.27},
			"touchdown": {"blink": 0.96, "wince_squint": 0.5, "brace_grimace": 0.4},
			"salvage": {"cheer_grin": 1.0, "species_quirk": 0.90, "shout_open": 0.32},
			"vault_grin": {"cheer_grin": 1.0, "shout_open": 0.43, "blink": 0.81, "species_quirk": 0.73},
		},
	},
	"remembered_cannon": {
		"rush": Vector3(0.17, 0.22, 0.0), "balance": Vector3(0.60, -1.47, -0.40),
		"dodge": Vector3(0.05, -1.97, 0.04), "victory": Vector3(-0.32, 2.79, 0.06), "tow": Vector2(0.22, 0.14),
		"breath_hz": 0.34, "ear_gain": 0.95, "crest_gain": 0.45, "goggles_gain": 0.70, "tail_gain": 0.75, "head_snap": 0.95,
		"scope_lift": 0.074, "strut_kick": Vector3(0.45, 1.02, -0.12), "look_window": Vector2(0.11, 0.34),
		"tempo": 0.82, "backlight": Color(0.70, 0.93, 0.91),
		"peek": Vector3(0.05, 2.75, 0.0), "bank": 0.67, "crouch": 0.78, "rise": 0.62, "ear_pin": 0.0,
		"air_l": Vector3(0.48, 0.59, -0.09), "air_r": Vector3(0.48, -0.59, 0.09),
		"salute": Vector3(0.65, -0.54, 0.21), "elbow": Vector3(0.26, 0.12, -0.86), "wave": Vector3(0.53, 0.15, 0.65),
		"faces": {
			"rush": {"aperture_iris": 0.71, "species_quirk": 0.91},
			"phew": {"aperture_iris": 0.14, "species_quirk": 1.0, "cheer_grin": 0.43},
			"wince": {"wince_squint": 0.99, "aperture_iris": 0.96, "species_quirk": 0.95},
			"brace": {"aperture_iris": 0.81, "brace_grimace": 0.77, "species_quirk": 0.51},
			"heave": {"aperture_iris": 0.32, "shout_open": 0.77, "species_quirk": 1.0},
			"big_cheer": {"cheer_grin": 0.91, "aperture_iris": 0.21, "species_quirk": 1.0},
			"peek": {"aperture_iris": 0.53, "species_quirk": 0.81},
			"launch": {"aperture_iris": 0.44, "species_quirk": 0.94},
			"touchdown": {"blink": 0.91, "aperture_iris": 0.93, "species_quirk": 1.0},
			"salvage": {"aperture_iris": 0.63, "cheer_grin": 0.81, "species_quirk": 0.91},
			"vault_grin": {"aperture_iris": 0.34, "cheer_grin": 1.0, "species_quirk": 1.0},
		},
	},
	"line_splicer": {
		"rush": Vector3(0.27, 0.26, 0.27), "balance": Vector3(0.04, 1.45, -0.23),
		"dodge": Vector3(0.26, -2.30, 0.36), "victory": Vector3(-0.30, 2.78, 0.26), "tow": Vector2(0.48, 0.38),
		"breath_hz": 0.45, "ear_gain": 1.40, "crest_gain": 0.55, "goggles_gain": 0.90, "tail_gain": 1.45, "head_snap": 1.25,
		"tempo": 1.09, "cheer_s": 1.29, "backlight": Color(0.95, 0.87, 0.91),
		"peek": Vector3(0.10, 2.48, 0.34), "bank": 1.10, "crouch": 1.02, "rise": 1.20, "ear_pin": 0.93,
		"tail": Vector3(0.33, 0.23, 0.62), "tip": Vector3(-0.12, 0.12, 0.93),
		"yaw_limit": Vector2(-PI, deg_to_rad(10.0)),
		"air_l": Vector3(0.27, 1.07, -0.17), "air_r": Vector3(0.84, -0.46, 0.12),
		"salute": Vector3(0.79, -0.60, 0.02), "elbow": Vector3(-0.33, -0.64, -0.36), "wave": Vector3(0.6, -0.13, 0.42),
		"faces": {
			"rush": {"shout_open": 0.46, "cheer_grin": 0.67, "species_quirk": 0.97},
			"phew": {"wince_squint": 0.27, "cheer_grin": 0.94, "species_quirk": 1.0},
			"wince": {"wince_squint": 0.91, "brace_grimace": 0.64, "species_quirk": 0.82},
			"brace": {"brace_grimace": 0.83, "species_quirk": 1.0, "cheer_grin": 0.32},
			"heave": {"shout_open": 0.73, "brace_grimace": 0.66, "species_quirk": 0.93},
			"big_cheer": {"cheer_grin": 0.98, "shout_open": 0.91, "species_quirk": 1.0},
			"peek": {"cheer_grin": 0.36, "species_quirk": 0.98, "shout_open": 0.25},
			"launch": {"shout_open": 0.92, "species_quirk": 0.6},
			"touchdown": {"blink": 0.95, "brace_grimace": 0.58, "wince_squint": 0.3},
			"salvage": {"cheer_grin": 0.90, "species_quirk": 0.82, "shout_open": 0.59},
			"vault_grin": {"cheer_grin": 0.82, "shout_open": 0.87, "blink": 0.23, "species_quirk": 0.95},
		},
	},
}


static func beat(t: float, start: float, peak: float, hold: float, end: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(hold, end, t))


static func pin_ear(skel: Skeleton3D, name: StringName, amount: float) -> void:
	var index := skel.find_bone(name)
	if index < 0:
		return
	# The ear hinge stays local to the head through the chin tuck.
	var pin := Quaternion(Vector3.UP, -amount)
	skel.set_bone_pose_rotation(index, pin * skel.get_bone_pose_rotation(index))


# Pose in cockpit axes. All the bones in the imported rig point down -Z.
static func rotate(skel: Skeleton3D, bone: StringName, angles: Vector3) -> void:
	if angles.length_squared() < 0.000001:
		return
	var index := skel.find_bone(bone)
	if index < 0:
		return
	var parent := skel.get_bone_global_pose(skel.get_bone_parent(index)).basis.get_rotation_quaternion()
	var q := parent.inverse() * Quaternion.from_euler(angles) * parent
	skel.set_bone_pose_rotation(index, q * skel.get_bone_pose_rotation(index))


# Back and neck may lean as far as they like. The head follows freely up to the first angle, gives way beyond it and never
# passes the second. At 28 degrees of chin the ears of a level-headed fox would hang below the snout for the play camera,
# which looks down by 17; a head tilted far to one shoulder and turned aside gets there too.
const CHIN := Vector2(deg_to_rad(14.0), deg_to_rad(22.0))
const SHOULDER := Vector2(deg_to_rad(20.0), deg_to_rad(30.0))
# A clip without any motion added to it stays as it was made, short of that point.
const CHIN_AS_MADE := Vector2(deg_to_rad(25.0), deg_to_rad(27.0))


static func hold_head(skel: Skeleton3D, chin := CHIN) -> void:
	var index := skel.find_bone(&"head")
	if index < 0:
		return
	var rest := skel.get_bone_global_rest(index).basis.get_rotation_quaternion()
	var side := _side_look(skel, index, rest)
	var lean := _lean(skel, index, rest, side)
	if lean.x <= chin.x and absf(lean.z) <= SHOULDER.x:
		return
	var want := Vector3(_give_way(lean.x, chin), 0.0, signf(lean.z) * _give_way(absf(lean.z), SHOULDER))
	lean = want
	# A clip that squashes the body skews every turn below it, so the head is read again and set right.
	for i in 3:
		var parent := skel.get_bone_global_pose(skel.get_bone_parent(index)).basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(index, parent.inverse() * side * Quaternion(lean.normalized(), lean.length()) * rest)
		var over := _lean(skel, index, rest, side) - want
		over.y = 0.0
		if over.length() < 0.01:
			return
		lean -= over


static func _give_way(angle: float, room: Vector2) -> float:
	var give := room.y - room.x
	return angle if angle <= room.x else room.x + give * (1.0 - exp((room.x - angle) / give))


# The turn to the side alone. It comes off before the chin is measured, so the chin counts the same wherever the pilot looks.
static func _side_look(skel: Skeleton3D, head: int, rest: Quaternion) -> Quaternion:
	var turned := skel.get_bone_global_pose(head).basis.get_rotation_quaternion() * rest.inverse()
	var side := Quaternion(0.0, turned.y, 0.0, turned.w)
	return side.normalized() if side.length_squared() > 0.000001 else Quaternion.IDENTITY


# What is left of the head's turn: x lifts the chin, z tilts it to a shoulder.
static func _lean(skel: Skeleton3D, head: int, rest: Quaternion, side: Quaternion) -> Vector3:
	var tilt := side.inverse() * skel.get_bone_global_pose(head).basis.get_rotation_quaternion() * rest.inverse()
	if tilt.w < 0.0:
		tilt = -tilt
	return tilt.get_axis() * tilt.get_angle()


static func rise(skel: Skeleton3D, bone: StringName, height: float) -> void:
	if absf(height) < 0.001:
		return
	var index := skel.find_bone(bone)
	if index < 0:
		return
	var up := skel.get_bone_global_pose(skel.get_bone_parent(index)).basis.inverse().y
	skel.set_bone_pose_position(index, skel.get_bone_pose_position(index) + up * height)
