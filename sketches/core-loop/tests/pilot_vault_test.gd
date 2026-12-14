extends SceneTree

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const Vault := preload("res://src/presentation/pilot_vault.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("pilot_vault_test")
var _vault: Vault
var _events := GameEvents.new()
var _state := BallState.new()
var _face := Reactions.new()
var _skel: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hero := HeroAssets.previewing()
	root.add_child(hero)
	var pod := Node3D.new()
	root.add_child(pod)
	var seat: Dictionary = hero.fit_pilot_into(pod, "pylon_engineer", Color.WHITE)
	_skel = seat.pilot.find_children("*", "Skeleton3D", true, false)[0]
	_face.bind(seat.pilot, "pylon_engineer")
	_vault = Vault.new(_skel, _state, _events, _face)
	for hz in [60, 90, 120]:
		_trace(hz)
	pod.free()
	_t.check("unseating the pilot drops both movement listeners",
		_events.jumped.get_connections().is_empty() and _events.landed.get_connections().is_empty())
	_events.free()
	hero.free()
	quit(_t.verdict())


func _skin(bone: StringName) -> Transform3D:
	var i := _skel.find_bone(bone)
	return _skel.get_bone_global_pose(i) * _skel.get_bone_global_rest(i).affine_inverse()


func _pose() -> Dictionary:
	_skel.reset_bone_poses()
	var grips := _vault.pose(_skel, 1.0, false)
	return {
		"grips": grips,
		"head": _skel.get_bone_global_pose(_skel.find_bone("head")).origin,
		"gaze": _skin(&"head").basis * Vector3.FORWARD,
		"left": _skel.get_bone_global_pose(_skel.find_bone("hand.L")).origin,
		"right": _skel.get_bone_global_pose(_skel.find_bone("hand.R")).origin,
		"ear_l": _skin(&"ear.L").basis.y,
		"ear_r": _skin(&"ear.R").basis.y,
		"brush": _skin(&"tail.02") * Vector3(-0.542, 0.286, 0.328),
	}


func _advance(hz: int, seconds: float, grounded: bool, velocity: Vector3, driving := true) -> Dictionary:
	_state.grounded = grounded
	_state.velocity = velocity
	for tick in roundi(seconds * hz):
		_vault.step(1.0 / hz, driving)
		_face.step(1.0 / hz)
	return _pose()


func _trace(hz: int) -> void:
	_vault.reset()
	_face.reset()
	var neutral := _pose()
	var roll := _advance(hz, 0.6, true, Vector3(0, 0, -14))
	_events.jumped.emit(false)
	var coil := _advance(hz, 0.1, false, Vector3(0, 10, -14))
	var air := _advance(hz, 0.4, false, Vector3(0, 0, -14))
	_t.check("Sable leans into speed and coils further on launch at %d Hz" % hz,
		roll.head.z < neutral.head.z - 0.035 and coil.head.z < roll.head.z - 0.08)
	_t.check("the seat supports her while both hands release at %d Hz" % hz,
		air.head.y > neutral.head.y + 0.025 and air.grips.length() < 0.02 and roll.grips == Vector2.ONE)
	_t.check("both paws rise clear of the yoke and spread in the air at %d Hz" % hz,
		air.left.y > roll.left.y + 0.16 and air.right.y > roll.right.y + 0.16 and air.right.x - air.left.x > 0.85)
	_t.check("the tail curls up and away from the rim by the apex at %d Hz" % hz,
		air.brush.x > coil.brush.x + 0.065 and air.brush.y > coil.brush.y + 0.08)
	_advance(hz, 0.4, false, Vector3(0, -11, -14))
	# The support flag can lead the impact event by one tick.
	_advance(hz, 1.0 / hz, true, Vector3(0, -13, -14))
	_events.landed.emit(13.0)
	var hit := _advance(hz, 0.1, true, Vector3.ZERO)
	var spring := _advance(hz, 0.1, true, Vector3.ZERO)
	var rise := _advance(hz, 0.1, true, Vector3.ZERO)
	var look := _advance(hz, 0.3, true, Vector3.ZERO)
	_t.check("the wrench hand stays free as she looks over her shoulder at %d Hz" % hz,
		look.grips.x > 0.99 and look.grips.y < 0.01)
	_t.check("the chest folds and both ears pin out at %d Hz" % hz,
		hit.head.y < air.head.y - 0.05 and hit.head.z < -0.16 and hit.ear_l.x < -0.72 and hit.ear_r.x > 0.72)
	_t.check("one ear leads, then the chest springs up at %d Hz" % hz,
		spring.ear_l.y > spring.ear_r.y + 0.23 and rise.head.y > hit.head.y + 0.05)
	_t.check("the tail follows the impact and clears the chamber at %d Hz" % hz,
		spring.brush.y < hit.brush.y - 0.055 and spring.brush.length() < 0.94)
	_t.check("a hard jump earns a held grin facing the chase view at %d Hz" % hz,
		look.gaze.z > 0.8 and _face.current_weights().cheer_grin > 0.95)
	_events.landed.emit(6.0)
	_t.check("a secondary bounce leaves the look intact at %d Hz" % hz,
		_advance(hz, 0.2, true, Vector3.ZERO).gaze.z > 0.8)
	var rest := _advance(hz, 1.0, true, Vector3.ZERO)
	_t.check("she returns to the controls and settles her tail at %d Hz" % hz,
		rest.gaze.z < -0.99 and rest.brush.distance_to(neutral.brush) < 0.01 and _face.active_event() == "")
	_events.jumped.emit(true)
	_advance(hz, 0.4, false, Vector3(0, -10, -8))
	_events.landed.emit(12.0)
	var repeat := _advance(hz, 0.6, true, Vector3.ZERO)
	_t.check("quick repeat jumps still land without a second grin at %d Hz" % hz,
		repeat.gaze.z < -0.9 and _face.active_event() == "")
	_vault.reset()
	_events.jumped.emit(false)
	_advance(hz, 0.4, false, Vector3(0, -6, -4))
	_events.landed.emit(6.0)
	_t.check("a soft hop stays focused ahead at %d Hz" % hz,
		_advance(hz, 0.6, true, Vector3.ZERO).gaze.z < -0.9 and _face.active_event() == "")
	_events.landed.emit(25.0)
	var drop := _advance(hz, 0.6, true, Vector3.ZERO)
	_t.check("a fall alone never earns the jump celebration at %d Hz" % hz,
		drop.gaze.z < -0.9 and _face.active_event() == "")
	_events.jumped.emit(false)
	_advance(hz, 0.4, false, Vector3(0, -12, 0))
	_events.landed.emit(12.0)
	_advance(hz, 0.3, true, Vector3.ZERO, false)
	_t.check("a competing gesture cancels the look at %d Hz" % hz,
		_advance(hz, 0.3, true, Vector3.ZERO).gaze.z < -0.9 and _face.active_event() == "")
