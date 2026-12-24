# smoke: fixed-fps=60 (a peak lasts a few frames; a busy machine would step over it)
extends SceneTree

# No pilot's head tips over backwards, whatever adds up in the cockpit: the gun's kick, the racing tuck, a cable torn off,
# a look at something high above. From the play camera the ears stay above the snout, while the pilot goes on leaning and looking.
# First every clip on every figure with the gun's kick at its limit, then a ride in the real game.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Augments := preload("res://src/movement/augments.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Glance := preload("res://src/presentation/pilot_glance.gd")
const Live := preload("res://src/presentation/pilot_liveliness.gd")
const Mood := preload("res://src/presentation/craft_mood.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const Crests := preload("res://src/presentation/pilot_crests.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector3(0.0, 401.5, 0.0)
const HIGH := Vector3(0.0, 430.0, 0.0)
# The play camera looks down on the ball by this much.
const CAMERA_DOWN := deg_to_rad(17.0)
# The furthest a chin may rise, with a finger's breadth of rounding.
const CHIN_LIMIT := 23.0
# With less motion a clip stays as it was made, up to just before the ears would sink below the snout.
const CHIN_LIMIT_STILL := 28.0
const FULL_SPEED := 24.0


class Probe extends SkeletonModifier3D:
	var worst := {}
	var lean := 0.0
	var yaw := 0.0
	var chin := -90.0

	func start() -> void:
		worst = {"margin": INF, "chin": -90.0}
		lean = 0.0
		yaw = 0.0
		chin = -90.0

	func _process_modification() -> void:
		var now := read(get_skeleton())
		if now.margin < worst.margin:
			worst = now
		chin = maxf(chin, now.chin)
		lean = maxf(lean, now.lean)
		yaw = maxf(yaw, absf(now.yaw))

	# How the head stands against its rest: the chin over the level, and by how much the ears are above the snout on the screen.
	static func read(skel: Skeleton3D) -> Dictionary:
		var head := turned(skel, &"head")
		var up := head * Vector3.UP
		var snout := head * Vector3.FORWARD
		var screen_up := Vector3(0.0, cos(CAMERA_DOWN), -sin(CAMERA_DOWN))
		var rise := asin(clampf(snout.y, -1.0, 1.0))
		return {"chin": rad_to_deg(rise if up.y >= 0.0 else PI - rise), "margin": (up - snout).dot(screen_up),
			"lean": rad_to_deg((turned(skel, &"spine_02") * Vector3.UP).angle_to(Vector3.UP)), "yaw": atan2(-snout.x, -snout.z)}

	static func turned(skel: Skeleton3D, bone: StringName) -> Basis:
		var i := skel.find_bone(bone)
		return Basis(skel.get_bone_global_pose(i).basis.get_rotation_quaternion() * skel.get_bone_global_rest(i).basis.get_rotation_quaternion().inverse())


class Rider extends RefCounted:
	var state := BallState.new()

	func drive_heading() -> Vector3:
		return Vector3.FORWARD

	func shown_position() -> Vector3:
		return Vector3.ZERO


class Lookout extends Node:
	var enemy: Node3D

	func nearest_enemy(_at: Vector3, _reach: float) -> Node3D:
		return enemy


var _t := T.new("pilot_head_test")
var _game
var _player
var _source := Intent.Scripted.new()
var _probe: Probe
var _rider := Rider.new()
var _way := Vector3.FORWARD


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_clips()
	await _rides()
	quit(_t.verdict())


func _clips() -> void:
	var hero := HeroAssets.previewing()
	root.add_child(hero)
	for def in ClassDef.all():
		for made in ([false, true] if CraftBall.KITS.has(def.id) else [false]):
			var pod := Node3D.new()
			root.add_child(pod)
			var pilot: Node3D
			if made:
				pilot = CraftBall.seat_pilot(def.id)
				pod.add_child(pilot)
			else:
				pilot = hero.fit_pilot_into(pod, def.id, Color.WHITE).pilot
			_clip_sweep("%s%s" % [def.display_name, ", hand-built" if made else ""], pilot, def.id)
			RenderingServer.force_draw(false)
			pod.free()
	hero.free()


func _clip_sweep(who: String, pilot: Node3D, id: String) -> void:
	var skel: Skeleton3D = pilot.find_children("*", "Skeleton3D", true, false)[0]
	var live: Live = Live.attach(pilot, id)
	var anim: AnimationPlayer = pilot.find_child("AnimationPlayer", true, false)
	var events := GameEvents.new()
	var kick := 0.0
	live.bind_travel(_rider, events, null)
	live.set_process(false)
	for reduced in 2:
		live.reduced_motion_override = reduced
		var worst := {"margin": INF, "chin": 0.0, "at": ""}
		for clip in anim.get_animation_list():
			anim.play(clip, 0.0)
			for step in 21:
				skel.reset_bone_poses()
				anim.seek(anim.current_animation_length * step / 20.0, true)
				# A cable to one side, then to the other, a look up and the gun firing without a break.
				events.harpoon_bit.emit(null, Vector3.RIGHT * (6.0 if step % 2 == 0 else -6.0))
				live.trigger_recoil(2.0)
				live.step_motion(1.0 / 30.0, Vector3(0.0, 12.0, -24.0), 0.0, Vector3(0.0, 1.0, -0.2))
				kick = maxf(kick, live.snapshot().recoil)
				live.step_now()
				var now := Probe.read(skel)
				if now.margin < worst.margin:
					worst = now
					worst.at = "%s %.2f" % [clip, step / 20.0]
		if reduced == 0:
			_t.check("%s gets the full kick of the gun" % who, kick > 0.9 * Live.MAX_RECOIL_RAD, "%.2f rad" % kick)
		_head_holds("%s in every clip%s" % [who, ", less motion" if reduced == 1 else ""], worst, CHIN_LIMIT_STILL if reduced == 1 else CHIN_LIMIT)
	events.free()


func _head_holds(label: String, worst: Dictionary, limit := CHIN_LIMIT) -> void:
	_t.check(label + ": the ears stay above the snout and the chin below %d degrees" % limit, worst.margin > 0.0 and worst.chin < limit,
		"chin %.0f, ears over snout %.2f, %s" % [worst.chin, worst.margin, worst.get("at", "")])


func _rides() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.tuning.set_option(Tuning.BALL_LOOK_KEY, CraftBall.LOOK)
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 1.0, 4000.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	_wear("runner_gunner")
	await _wait(0.6)
	for def in ClassDef.all():
		_wear(def.id)
		await _wait(0.8)
		await _ride(def)
	_game.free()


func _wear(pilot: String) -> void:
	var def: Resource = ClassDef.by_id(pilot)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(pilot)


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()


func _ride(def: Resource) -> void:
	var pilot: Node3D = _game.presentation.hero_assets.shell_of(_player).pilot
	var skel: Skeleton3D = pilot.find_children("*", "Skeleton3D", true, false)[0]
	# Only some of the figures look at danger.
	var mood: Mood = skel.get_node_or_null(Mood.NODE_NAME)
	_probe = Probe.new()
	skel.add_child(_probe)
	_t.eq("%s sits as the hand-built figure where there is one" % def.display_name, pilot.has_meta(Crests.HAND_BUILT_META), CraftBall.KITS.has(def.id))
	await _moment(def, "full speed, gun firing", 0.9, {"move": Vector2(0, 1), "fire_held": true}, {}, START, FULL_SPEED)
	_t.check("%s leans at full speed" % def.display_name, _probe.lean > 6.0, "%.0f degrees" % _probe.lean)
	await _moment(def, "jet, gun firing", 0.9, {"move": Vector2(0, 1), "fire_held": true}, {"boost_pressed": true})
	await _moment(def, "braking", 0.7, {"brake_held": true})
	await _moment(def, "jump and landing", 1.2, {"move": Vector2(0, 1), "jump_held": true}, {"jump_pressed": true}, START, 14.0)
	_player.kit.set_on(Augments.GLIDE, true)
	await _moment(def, "glide", 1.0, {"move": Vector2(0, 1), "jump_held": true}, {}, HIGH, 16.0)
	_t.check("%s was gliding" % def.display_name, _player.kit.gliding)
	_player.kit.set_on(Augments.GLIDE, false)
	var lookout := Lookout.new()
	lookout.enemy = Node3D.new()
	lookout.add_child(lookout.enemy)
	root.add_child(lookout)
	lookout.enemy.global_position = START + Vector3(-7.0, 30.0, -7.0)
	if mood != null:
		mood.lookout = lookout
	_game.camera.snap(_way, 0.9)
	await _moment(def, "a target high above", 0.9, {"fire_held": true}, {}, START, 0.5)
	if mood != null:
		_t.check("%s turns the head to it" % def.display_name, _probe.yaw > 0.4, "%.2f rad" % _probe.yaw)
		mood.lookout = null
	_game.camera.snap(_way, -0.3)
	lookout.free()
	# The cable comes off at speed: the strongest pull there is.
	_game.ctx.events.harpoon_bit.emit(null, START + Vector3(5.0, 1.0, -5.0))
	await _wait(0.2)
	_game.presentation.hero_assets.shell_of(_player).merge({"priority": -1, "cooldowns": {}}, true)
	_t.check("%s heaves" % def.display_name, _game.presentation.hero_assets.react(_player, "harpoon_smashed"))
	await _moment(def, "cable torn off at speed", 0.7, {"move": Vector2(0, 1), "fire_held": true}, {}, START, FULL_SPEED)
	_t.check("%s still lifts the chin" % def.display_name, _probe.chin > 8.0, "%.0f degrees" % _probe.chin)
	_source.hold = {}
	_probe.free()


func _moment(def: Resource, what: String, seconds: float, hold: Dictionary, press := {}, from := Vector3.INF, speed := 0.0) -> void:
	if from.is_finite():
		_player.reset_to(from, _way * speed)
	if what == "glide":
		# The sail opens once the jumps in the air are spent.
		_player.state.air_actions = 0
	_source.hold = hold
	_source.press = press
	_probe.start()
	await _wait(seconds)
	_head_holds("%s, %s" % [def.display_name, what], _probe.worst)
