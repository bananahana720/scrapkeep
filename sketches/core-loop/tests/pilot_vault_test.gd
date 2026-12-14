extends SceneTree

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Glance := preload("res://src/presentation/pilot_glance.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const Live := preload("res://src/presentation/pilot_liveliness.gd")
const Vault := preload("res://src/presentation/pilot_vault.gd")
const T := preload("res://tests/support/t.gd")

class Rider extends RefCounted:
	var state := BallState.new()

	func drive_heading() -> Vector3:
		return Vector3.FORWARD

	func shown_position() -> Vector3:
		return Vector3.ZERO


var _t := T.new("pilot_vault_test")
var _vault: Vault
var _events := GameEvents.new()
var _state := BallState.new()
var _face := Reactions.new()
var _skel: Skeleton3D
var _wish := Vector3.ZERO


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
	_vault = Vault.new(_skel, _state, _events, _face, func(): return _wish, Live.SPECIES_PROFILES.pylon_engineer)
	for hz in [60, 90, 120]:
		_trace(hz)
		_drive_trace(hz)
		_salvage_trace(hz)
	var live := Live.attach(seat.pilot, "pylon_engineer")
	live.set("reduced_motion_override", 0)
	for hz in [60, 90, 120]:
		_turn_clearance(live, hz)
	pod.free()
	_t.check("unseating the pilot drops her movement and pickup listeners",
		_events.jumped.get_connections().is_empty() and _events.landed.get_connections().is_empty()
		and _events.scrap_collected.get_connections().is_empty())
	_roster(hero)
	_events.free()
	hero.free()
	quit(_t.verdict())


func _skin(bone: StringName) -> Transform3D:
	var i := _skel.find_bone(bone)
	return _skel.get_bone_global_pose(i) * _skel.get_bone_global_rest(i).affine_inverse()


func _pose() -> Dictionary:
	_skel.reset_bone_poses()
	var grips := _vault.pose(_skel, 1.0, false)
	var shoulder_l := _skel.get_bone_global_pose(_skel.find_bone("upper_arm.L")).origin
	var shoulder_r := _skel.get_bone_global_pose(_skel.find_bone("upper_arm.R")).origin
	return {
		"grips": grips,
		"head": _skel.get_bone_global_pose(_skel.find_bone("head")).origin,
		"gaze": _skin(&"head").basis * Vector3.FORWARD,
		"shoulders": shoulder_l.y - shoulder_r.y,
		"tool": _skin(&"tool.R") * Vector3(0.32, 0.295, -0.402),
		"jaws": _skin(&"tool.R").basis.x,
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


func _drive_trace(hz: int) -> void:
	_vault.reset()
	_face.reset()
	var speed := Vector3.FORWARD * 14.0
	var coast := _advance(hz, 0.5, true, speed)
	_wish = Vector3(0.4, 0.0, -0.92).normalized()
	var lead := _advance(hz, 0.067, true, speed)
	var right := _advance(hz, 0.4, true, speed)
	_t.check("the face leads the chest into a turn at %d Hz" % hz,
		lead.gaze.x > 0.5 and lead.head.x < right.head.x * 0.45)
	_t.check("the inside shoulder drops over a turning yoke at %d Hz" % hz,
		right.head.x > coast.head.x + 0.14 and right.shoulders > 0.22
		and _vault.yoke_roll() < -0.25 and right.grips == Vector2.ONE)
	_wish.x = -_wish.x
	var left := _advance(hz, 0.65, true, speed)
	_t.check("a countersteer moves both shoulders and the gaze across at %d Hz" % hz,
		left.gaze.x < -0.6 and left.head.x < coast.head.x - 0.14 and left.shoulders < -0.22 and _vault.yoke_roll() > 0.25)
	_wish = Vector3.FORWARD
	var tuck := _advance(hz, 0.85, true, speed)
	_t.check("driving straight lowers her chest and splays the ears at %d Hz" % hz,
		tuck.head.z < coast.head.z - 0.035 and tuck.ear_l.x < coast.ear_l.x - 0.10 and absf(_vault.yoke_roll()) < 0.02)
	_wish = Vector3.ZERO
	var settle := _advance(hz, 0.85, true, speed)
	_t.check("coasting relaxes the shoulders without changing travel at %d Hz" % hz,
		settle.head.distance_to(coast.head) < 0.01 and _state.velocity == speed and _state.grounded)
	_wish = Vector3.RIGHT
	var crawl := _advance(hz, 0.65, true, Vector3.FORWARD * 0.8)
	_t.check("a slow pivot keeps the yoke steady at %d Hz" % hz,
		absf(_vault.yoke_roll()) < 0.02 and absf(crawl.gaze.x) < 0.05)
	_wish = Vector3.ZERO


func _salvage_trace(hz: int) -> void:
	_vault.reset()
	_face.reset()
	var speed := Vector3.FORWARD * 11.0
	_advance(hz, 0.5, true, speed)
	_events.scrap_collected.emit(1, Vector3.ZERO, 1)
	_advance(hz, 0.4, true, speed)
	_events.scrap_collected.emit(1, Vector3.ZERO, 2)
	var pair := _advance(hz, 0.8, true, speed)
	_t.check("individual pieces leave the paws on the yoke at %d Hz" % hz,
		pair.grips == Vector2.ONE and _face.active_event() == "")
	_events.scrap_collected.emit(1, Vector3.ZERO, 3)
	var salute := _advance(hz, 0.32, true, speed)
	_t.check("a scrap streak lifts the wrench over her head with one paw still steering at %d Hz" % hz,
		salute.grips == Vector2(1, 0) and salute.tool.y > salute.head.y + 0.30 and salute.tool.length() < 0.94
		and salute.gaze.x > 0.7 and _face.active_event() == "salvage")
	_t.check("the raised wrench shows both jaws clear of the face at %d Hz" % hz,
		salute.tool.x > salute.head.x + 0.40 and absf(salute.jaws.x) > 0.68)
	_advance(hz, 1.2, true, speed)
	for i in 3:
		_events.scrap_collected.emit(1, Vector3.ZERO, 4 + i)
		_advance(hz, 0.15, true, speed)
	var repeat := _advance(hz, 0.12, true, speed)
	_t.check("a fresh streak during the cooldown stays quiet at %d Hz" % hz,
		repeat.grips == Vector2.ONE and _face.active_event() == "")
	_advance(hz, 5.5, true, speed)
	for i in 3:
		_events.scrap_collected.emit(1, Vector3.ZERO, 7 + i)
	var again := _advance(hz, 0.28, true, speed)
	_events.jumped.emit(false)
	var launch := _advance(hz, 0.15, false, Vector3(0.0, 9.0, -11.0))
	_t.check("the next jump takes priority over a renewed salute at %d Hz" % hz,
		again.grips.y < 0.01 and launch.grips.y > 0.85 and launch.gaze.z < -0.65)


# Follow the fur at the outside of the curl through a full-speed turn.
func _turn_clearance(live: SkeletonModifier3D, hz: int) -> void:
	_vault.reset()
	live.reset_state()
	_state.velocity = Vector3.FORWARD * 18.0
	_state.grounded = true
	_wish = Vector3(-0.72, 0.0, -0.69)
	var worst := 0.0
	var dt := 1.0 / hz
	for tick in hz:
		_vault.step(dt, true)
		live.step_motion(dt, _state.velocity, -2.0)
		_skel.reset_bone_poses()
		_vault.pose(_skel, 1.0, false)
		live.step_now()
		var tip := _skin(&"tail.02") * Vector3(-0.627, 0.062, 0.314)
		worst = maxf(worst, tip.length())
	_t.check("the tail clears the glass on a hard turn at %d Hz" % hz, worst < Live.DOME_CLEARANCE_RADIUS_M)


func _roster(hero: Node) -> void:
	var poses := {}
	var faces := {}
	for pilot in ClassDef.all():
		var id: String = pilot.id
		var pod := Node3D.new()
		root.add_child(pod)
		var seat: Dictionary = hero.fit_pilot_into(pod, id, pilot.color)
		var glance: Glance = Glance.seat(seat.pilot, id)
		_face = Reactions.driver_for(seat.pilot, id)
		var live := glance.liveliness()
		live.set("reduced_motion_override", 0)
		_skel = glance.get_skeleton()
		var rider := Rider.new()
		# Bind the live pilot twice to catch both a missing seat and duplicate listeners.
		var bus := GameEvents.new()
		live.bind_travel(rider, bus, _face)
		live.bind_travel(rider, bus, _face)
		var signals := [bus.jumped, bus.landed, bus.scrap_collected, bus.vault_kicked, bus.rocket_jumped,
			bus.shield_vaulted, bus.boosted, bus.dashed, bus.world_fact, bus.harpoon_bit]
		_t.check(id + " has one listener per travel event", signals.all(func(sig): return sig.get_connections().size() == 1))
		_vault = Vault.new(_skel, _state, _events, _face, func(): return _wish, live.profile())
		for hz in [60, 90, 120]:
			_cast_trace(id, hz, poses, faces)
			_speed_trace(id, hz)
		_resting_glance(id, glance, live)
		Reactions.reset_driver(seat.pilot)
		_face = Reactions.driver_for(seat.pilot, id)
		live.set("reduced_motion_override", 0)
		_resting_glance(id + " after restoring motion", glance, live)
		pod.free()
		_t.check(id + " leaves no travel listeners", signals.all(func(sig): return sig.get_connections().is_empty()))
		bus.free()
	_t.eq("each pilot has a distinct airborne silhouette", poses.size(), ClassDef.all().size())
	_t.eq("each pilot has a distinct landing expression", faces.size(), ClassDef.all().size())


func _speed_trace(id: String, hz: int) -> void:
	var label := "%s at %d Hz " % [id, hz]
	_face.reset()
	_vault.reset()
	_wish = Vector3.FORWARD
	var speed := Vector3.FORWARD * 24.0
	_advance(hz, 0.7, true, speed)
	_events.boosted.emit(_wish)
	var shove := _advance(hz, 0.11, true, speed)
	var tuck := _advance(hz, 0.22, true, speed)
	_t.check(label + "rocks back and drops low even when boosting at full speed",
		shove.head.z > tuck.head.z + 0.08 and shove.head.y > tuck.head.y + 0.04
		and tuck.grips == Vector2.ONE and _face.active_event() == "rush" and _state.velocity == speed)
	_events.world_fact.emit("enter_camp", Vector3.ZERO)
	var ground := _advance(hz, 0.68, true, speed)
	_t.check(label + "keeps driving through unrelated events", ground.grips == Vector2.ONE and _face.active_event() == "")
	_events.world_fact.emit("ride_grapple_line", Vector3.ZERO)
	var rail := _advance(hz, 0.33, false, speed)
	var palm: Vector3 = rail.left if rail.grips.x < 0.5 else rail.right
	_t.check(label + "reaches out to balance while holding the yoke with one hand",
		is_equal_approx(rail.grips.length(), 1.0) and absf(palm.x - rail.head.x) > 0.43
		and absf(_vault.yoke_roll()) > 0.15 and rail.head.y > tuck.head.y + 0.06)
	_events.jumped.emit(false)
	var air := _advance(hz, 0.45, false, Vector3(0, 10, -24))
	_t.check(label + "lets go of the rail on a jump", air.grips.length() < 0.03 and is_zero_approx(_vault.yoke_roll()))
	_vault.reset()
	_face.reset()
	_state.carving = true
	var carve := _advance(hz, 0.24, false, speed)
	_state.carving = false
	var release := _advance(hz, 0.34, true, speed)
	_t.check(label + "recovers both grips after carving", carve.grips == rail.grips and release.grips == Vector2.ONE)
	_events.dashed.emit(_wish)
	_advance(hz, 0.12, true, speed)
	_t.eq(label + "reacts to a dash", _face.active_event(), "rush")
	_face.trigger("player_hit")
	_events.world_fact.emit("ride_grapple_line", Vector3.ZERO)
	_advance(hz, 0.10, false, speed)
	_t.eq(label + "a rail mount cannot replace a hit expression", _face.active_event(), "player_hit")
	_wish = Vector3.ZERO


func _cast_trace(id: String, hz: int, poses: Dictionary, faces: Dictionary) -> void:
	var label := "%s at %d Hz " % [id, hz]
	_face.reset()
	_vault.reset()
	_wish = Vector3.ZERO
	var speed := Vector3.FORWARD * 16.0
	var coast := _advance(hz, 0.45, true, speed)
	_wish = Vector3(0.5, 0.0, -0.86)
	var lead := _advance(hz, 0.067, true, speed)
	var bank := _advance(hz, 0.4, true, speed)
	_t.check(label + "looks before dropping the inside shoulder",
		lead.gaze.x > 0.42 and lead.head.x < 0.45 * bank.head.x and bank.shoulders > 0.14 and _vault.yoke_roll() < -0.20)
	_wish = Vector3.FORWARD
	var run := _advance(hz, 0.80, true, speed)
	_t.check(label + "tucks at speed without changing travel", run.head.z < coast.head.z - 0.03 and _state.velocity == speed)
	for count in [1, 2, 3]:
		_events.scrap_collected.emit(1, Vector3.ZERO, count)
	var salute := _advance(hz, 0.27, true, speed)
	_t.check(label + "keeps a hand on the yoke for the pickup", salute.grips == Vector2(1, 0) and _face.active_event() == "salvage")
	var up := Vector3(0.0, 8.0, -13.0)
	for vault in [_events.rocket_jumped, _events.shield_vaulted, _events.vault_kicked]:
		vault.emit(Vector3.ZERO, 15.0)
		var push := _advance(hz, 0.10, false, up)
		_t.check(label + "pushes off with one hand for " + String(vault.get_name()),
			push.grips.x < 0.02 and push.grips.y > 0.98 and _face.active_event() == "launch")
	_events.vault_kicked.emit(Vector3.ZERO, 15.0)
	_events.jumped.emit(true)
	var kick := _advance(hz, 0.10, false, up)
	_t.check(label + "keeps the wall kick when a jump arrives in the same tick", kick.grips == Vector2(0, 1))
	var air := _advance(hz, 0.38, false, up)
	_t.check(label + "opens both arms aloft", air.grips.length() < 0.02 and air.left.y > run.left.y + 0.12 and air.right.y > run.right.y + 0.12)
	_advance(hz, 0.24, false, Vector3(0.0, -12.0, -13.0))
	_events.landed.emit(14.0)
	var hit := _advance(hz, 0.1, true, Vector3.ZERO)
	_t.check(label + "catches the impact and blinks", hit.head.z < air.head.z - 0.10 and _face.current_weights().blink > 0.75)
	var spring := _advance(hz, 0.24, true, Vector3.ZERO)
	if id == "remembered_cannon":
		var iris := _skin(&"snout") * Vector3(0.0, 0.25, -0.29)
		_t.check(label + "kicks both struts out from behind the round seat",
			hit.right.x - hit.left.x > 1.03 and hit.grips.length() < 0.02)
		_t.check(label + "shows the iris over the seat on the first rebound",
			iris.y > 0.34 and spring.gaze.z > 0.62 and _face.current_weights().blink < 0.20)
	var turn := _advance(hz, 0.33, true, Vector3.ZERO)
	var smile := _face.current_weights()
	_t.check(label + "shares a reaction over one shoulder",
		turn.gaze.z > 0.70 and is_equal_approx(turn.grips.length(), 1.0) and smile.cheer_grin > 0.48)
	# Seen from behind, leave the eye line and half a glove between the
	# centre of the face in the bind pose and the raised wrist.
	var face := _skin(&"head") * Vector3(0, 0.20, -0.21)
	var wrist: Vector3 = turn.left if turn.grips.x < 0.5 else turn.right
	_t.check(label + "keeps the raised hand beside the face", absf(wrist.x - face.x) > 0.25)
	if hz == 60:
		poses[[air.left.snapped(Vector3.ONE * 0.04), air.right.snapped(Vector3.ONE * 0.04)]] = id
		faces[Vector3(smile.cheer_grin, smile.shout_open, smile.species_quirk).snapped(Vector3.ONE * 0.05)] = id
	if id == "remembered_cannon":
		_t.check(label + "refocuses the iris", smile.aperture_iris > 0.25 and smile.aperture_iris < 0.5)
	var calm := _advance(hz, 1.18, true, Vector3.ZERO)
	_t.check(label + "settles back in the seat", calm.grips == Vector2.ONE and calm.gaze.z < -0.99 and _face.active_event() == "")
	_face.trigger("player_hit")
	_events.jumped.emit(false)
	_advance(hz, 0.09, false, up)
	_t.eq(label + "keeps the hit expression through takeoff", _face.active_event(), "player_hit")


func _resting_glance(id: String, glance: Glance, live: SkeletonModifier3D) -> void:
	_face.reset()
	var behind := _skel.global_transform * Vector3(-2, 0, 6)
	for i in 216:
		glance.observe(true, behind, 1.0 / 60.0)
	_t.check(id + " acknowledges a camera on the left", glance.turn < -0.85 and _face.active_event() == "peek")
	live.set("reduced_motion_override", 1)
	_face.set_reduced_motion(true)
	glance.observe(true, behind, 1.0 / 60.0)
	_t.check(id + " rests immediately with reduced motion",
		is_zero_approx(glance.turn) and _face.active_event() == "" and not _face.trigger("salvage") and _face.trigger("player_hit"))
