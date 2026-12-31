extends RefCounted

const POSES := {
	"e01_brace_back": {"wind": [16.0, 0.0, 0.0, 0.86], "release": [-14.0, 0.0, 0.0, 1.10]},
	"e02_tube_raise": {"wind": [22.0, 0.0, 0.0, 1.04], "release": [30.0, 0.0, 0.0, 0.90]},
	"e03_leap_spread": {"wind": [-6.0, 0.0, 0.0, 0.80], "release": [8.0, 0.0, 0.0, 1.18]},
	"e04_charge_close": {"wind": [-12.0, 0.0, 0.0, 0.90], "release": [-20.0, 0.0, 0.0, 1.06]},
	"e05_stack_hoist": {"wind": [6.0, 0.0, 0.0, 1.14], "release": [-8.0, 0.0, 0.0, 0.84]},
	"e06_harpoon_draw": {"wind": [8.0, 0.0, 18.0, 1.0], "release": [-6.0, 0.0, -12.0, 1.04]},
	"e07_net_umbrella": {"wind": [14.0, 0.0, 0.0, 1.10], "release": [-10.0, 0.0, 0.0, 0.92]},
	"e08_loop_raise": {"wind": [10.0, 12.0, 0.0, 1.04], "release": [-6.0, -10.0, -16.0, 1.0]},
	"e09_pads_raise": {"wind": [20.0, 0.0, 0.0, 1.10], "release": [-22.0, 0.0, 0.0, 0.80]},
	"e10_dish_wall": {"wind": [-6.0, 0.0, 0.0, 0.90], "release": [-10.0, 0.0, 0.0, 1.04]},
	"e11_cable_guide": {"wind": [12.0, 0.0, 0.0, 1.0], "release": [-8.0, 0.0, 0.0, 1.0]},
	"e12_hoops_planes": {"wind": [0.0, 14.0, 0.0, 1.06], "release": [0.0, -8.0, 0.0, 0.92]},
	"e13_paddle_side": {"wind": [0.0, 4.0, 32.0, 1.0], "release": [0.0, -4.0, -28.0, 1.0]},
	"e14_lip_raise": {"wind": [18.0, 0.0, 0.0, 0.94], "release": [-14.0, 0.0, 0.0, 1.06]},
	"e15_cup_splay": {"wind": [0.0, 0.0, 0.0, 0.84], "release": [0.0, 0.0, 0.0, 1.12]},
	"e16_vents_open": {"wind": [0.0, 0.0, 0.0, 1.10], "release": [0.0, 0.0, 0.0, 0.88]},
	"e17_rack_bow": {"wind": [-14.0, 0.0, 0.0, 0.88], "release": [18.0, 0.0, 0.0, 1.14]},
	"e18_elbow_telescope": {"wind": [8.0, 0.0, 0.0, 1.12], "release": [-10.0, 0.0, 0.0, 0.94]},
	"e19_mound_rise": {"wind": [14.0, 0.0, 0.0, 0.78], "release": [-16.0, 0.0, 0.0, 1.24]},
	"e20_bit_lower": {"wind": [18.0, 0.0, -8.0, 0.86], "release": [-16.0, 0.0, 10.0, 1.14]},
	"e21_lamps_open": {"wind": [12.0, 8.0, 0.0, 1.14], "release": [-10.0, -8.0, 0.0, 0.88]},
	"e22_disc_cock": {"wind": [12.0, 10.0, 34.0, 0.92], "release": [-10.0, -10.0, -32.0, 1.08]},
	"e23_hook_swing": {"wind": [18.0, -8.0, 16.0, 0.86], "release": [-14.0, 8.0, -18.0, 1.12]},
	"e24_wings_fold": {"wind": [24.0, 0.0, 0.0, 1.16], "release": [-28.0, 0.0, 0.0, 0.84]},
	"e25_pod_glow": {"wind": [0.0, 0.0, 0.0, 1.22], "release": [0.0, 0.0, 0.0, 0.78]},
	"e26_tube_suck": {"wind": [16.0, 0.0, 0.0, 0.86], "release": [-18.0, 0.0, 0.0, 1.16]},
	"e27_coil_swell": {"wind": [8.0, 0.0, 0.0, 1.16], "release": [-12.0, 0.0, 0.0, 0.86]},
	"e30_jaw_part": {"wind": [-10.0, 0.0, 0.0, 0.80], "release": [14.0, 0.0, 0.0, 1.22]},
	"e31_prop_kicked": {"wind": [16.0, -6.0, 0.0, 0.86], "release": [-16.0, 6.0, 0.0, 1.12]},
	"e32_claws_brace": {"wind": [22.0, 0.0, 0.0, 1.18], "release": [-24.0, 0.0, 0.0, 0.78]},
	"e33_net_crackle": {"wind": [10.0, 6.0, 0.0, 1.12], "release": [-10.0, -6.0, 0.0, 0.90]},
	"e34_hook_swing_out": {"wind": [8.0, 8.0, 26.0, 1.06], "release": [-8.0, -8.0, -24.0, 0.94]},
	"e35_leaf_hoist": {"wind": [16.0, 0.0, 0.0, 1.16], "release": [-18.0, 0.0, 0.0, 0.84]},
	"e36_skip_route_brace": {"wind": [-14.0, 0.0, 0.0, 0.88], "release": [10.0, 0.0, 0.0, 1.12]},
	"e37_bucket_tip": {"wind": [20.0, 0.0, 0.0, 1.12], "release": [-22.0, 0.0, 0.0, 0.88]},
	"e38_harpoon_run_out": {"wind": [10.0, 0.0, 20.0, 0.94], "release": [-12.0, 0.0, -18.0, 1.08]},
	"e39_spool_wind": {"wind": [12.0, 10.0, -18.0, 1.08], "release": [-10.0, -10.0, 20.0, 0.92]},
	"e40_reel_ratchet": {"wind": [12.0, 6.0, 22.0, 1.06], "release": [-12.0, -6.0, -22.0, 0.94]},
	"e44_handle_up": {"wind": [6.0, 0.0, 0.0, 1.05], "release": [-6.0, 0.0, 0.0, 0.94]},
	"e41_tail_rise": {"wind": [16.0, 0.0, 0.0, 1.12], "release": [-18.0, 0.0, 0.0, 0.90]},
	"e46_drum_up": {"wind": [-3.0, 0.0, 0.0, 1.03], "release": [4.0, 0.0, 0.0, 0.97]},
	"e47_stamps_up": {"wind": [-1.5, 0.0, 0.0, 1.02], "release": [1.5, 0.0, 0.0, 0.98]},
	"e43_pot_tips": {"wind": [-8.0, 0.0, 0.0, 1.05], "release": [10.0, 0.0, 0.0, 0.95]},
	"e42_stay_cracks": {"wind": [0.0, 0.0, 4.0, 1.04], "release": [0.0, 0.0, -4.0, 0.97]},
}
const SHIVER_FROM := 0.75
const SHIVER_DEGREES := 2.5
const SHIVER_HZ := 12.0
const RELEASE_SNAP := 0.04
const RELEASE_SECONDS := 0.28

const LOADS := {
	"mag_trapper": {"base": "cart", "lean": Vector3(-8, 0, 5),
		"tool": "stack", "turn": Vector3(17, -8, -5), "travel": Vector3(0, 0.36, -0.15)},
	"jolt_layer": {"base": "body", "lean": Vector3(4, -12, 4),
		"tool": "coil", "turn": Vector3(0, 42, -9), "travel": Vector3(0, -0.44, 0)},
	"hooker": {"base": "body", "lean": Vector3(-6, -13, -5),
		"tool": "harpoon", "turn": Vector3(11, 13, 5), "travel": Vector3(0, 0.12, -0.42)},
	"ramp_flipper": {"base": "body", "lean": Vector3(-12, 0, 4)},
	"boom_tender": {"base": "hull", "lean": Vector3(6, 0, -5), "tool": "reel", "turn": Vector3(-50, 0, 0)},
	"foreman": {"base": "body", "lean": Vector3(-5, 0, 7), "tool": "hand", "turn": Vector3(0, 0, -21)},
	"dispatcher": {"base": "body", "lean": Vector3(-3, 7, -2), "tool": "radar", "turn": Vector3(0, -32, 0)},
}


class LoadJoint:
	var bone: int
	var axis: Vector3
	var angle: float
	var travel: Vector3
	var lag: float

	func _init(index: int, degrees: Vector3, offset: Vector3, delay: float) -> void:
		bone = index
		axis = degrees.normalized()
		angle = deg_to_rad(degrees.length())
		travel = offset
		lag = delay

	func apply(clip: String, phase: float, motion: float, positions: PackedVector3Array, rotations: Array[Quaternion]) -> void:
		var amount: float
		match clip:
			"windup":
				amount = smoothstep(lag, 0.73 + lag, phase) * motion
			"attack":
				var beat := phase - lag
				amount = (1.0 - 1.78 * smoothstep(0.0, 0.14, beat) + 0.96 * smoothstep(0.26, 0.58, beat)
					- 0.18 * smoothstep(0.58, 0.84, beat)) * motion
			"move":
				amount = 0.32 * sin(TAU * (phase - lag))
			"idle":
				amount = 0.24 * sin(TAU * (phase - lag))
			_:
				return
		rotations[bone] *= Quaternion(axis, angle * amount)
		positions[bone] += travel * amount


static func load_joints(kind: String, bones: Dictionary) -> Array[LoadJoint]:
	var joints: Array[LoadJoint] = []
	var row: Dictionary = LOADS.get(kind, {})
	if row.is_empty():
		return joints
	joints.append(LoadJoint.new(bones[row.base], row.lean, Vector3.ZERO, 0.0))
	if row.has("tool"):
		joints.append(LoadJoint.new(bones[row.tool], row.turn, row.get("travel", Vector3.ZERO), 0.11))
	return joints


static func has_pose(pose: String) -> bool:
	return POSES.has(pose)


static func _basis(v: Array, amount: float) -> Basis:
	var h := lerpf(1.0, float(v[3]), amount)
	var w := 1.0 / sqrt(h)
	var turn := Basis(Vector3.UP, deg_to_rad(float(v[2]) * amount)) \
		* Basis(Vector3.BACK, deg_to_rad(float(v[1]) * amount)) \
		* Basis(Vector3.RIGHT, deg_to_rad(float(v[0]) * amount))
	return turn * Basis.from_scale(Vector3(w, h, w))


static func windup(pose: String, progress: float, age: float, motion := 1.0) -> Basis:
	if not POSES.has(pose) or motion <= 0.0:
		return Basis.IDENTITY
	var p := clampf(progress, 0.0, 1.0)
	var lean := 1.0 - (1.0 - p) * (1.0 - p)
	var out := _basis(POSES[pose]["wind"], lean * motion)
	if p > SHIVER_FROM:
		var shiver := SHIVER_DEGREES * (p - SHIVER_FROM) / (1.0 - SHIVER_FROM) * sin(TAU * SHIVER_HZ * age)
		out = Basis(Vector3.RIGHT, deg_to_rad(shiver * motion)) * out
	return out


static func release(pose: String, age: float, motion := 1.0) -> Basis:
	if not POSES.has(pose) or motion <= 0.0 or age < 0.0 or age >= RELEASE_SECONDS:
		return Basis.IDENTITY
	if age < RELEASE_SNAP:
		var k := age / RELEASE_SNAP
		var wind: Array = POSES[pose]["wind"]
		var hit: Array = POSES[pose]["release"]
		return _basis([lerpf(wind[0], hit[0], k), lerpf(wind[1], hit[1], k), lerpf(wind[2], hit[2], k), lerpf(wind[3], hit[3], k)], motion)
	var e := (age - RELEASE_SNAP) / (RELEASE_SECONDS - RELEASE_SNAP)
	var settle := (1.0 - e * e * (3.0 - 2.0 * e)) - 0.14 * sin(PI * e) * (1.0 - e)
	return _basis(POSES[pose]["release"], settle * motion)
