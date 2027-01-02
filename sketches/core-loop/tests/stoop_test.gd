# smoke: fixed-fps=90
extends SceneTree
# guards: src/movement/stoop.gd step leaves mark spent
# guards: src/movement/player_ball.gd _read_stoop _step_dive

# Kest hangs in the air and dives on a machine. The ball keeps the speed it brought, the hand keeps the ball.
# PLANT --plant-dial-on -> [with the dial off nothing of it runs]
# PLANT --plant-dial-on -> [with the dial off the sail opens and carries]
# PLANT --plant-dial-on -> [with the dial off the hook takes, whatever the button dial says]
# PLANT --plant-hang-brakes -> [hanging costs no speed]
# PLANT --plant-forgets-speed -> [a dive that misses leaves no slower than the ball came]
# PLANT --plant-forgets-speed -> [a dive straight down keeps its speed]
# PLANT --plant-forgets-speed -> [a dive that hits leaves no slower than the ball came]
# PLANT --plant-forgets-speed -> [nor does a machine that stands take the speed]
# PLANT --plant-forgets-speed -> [nor a wide one, touched before its middle is near]
# PLANT --plant-tilted-dive -> [and its heading]
# PLANT --plant-sticky-key -> [letting go ends the hang at once and the ball falls]
# PLANT --plant-endless -> [the hang ends by itself while the key is held]
# PLANT --plant-slow-hand -> [a quick hit gives the whole hang back]
# PLANT --plant-slow-hand -> [also when the touch itself beat the machine]
# PLANT --plant-slow-hand -> [or the ball crushed it in passing]
# PLANT --plant-quick-hand -> [a slow hit gives some of it back]
# PLANT --plant-miss-forgiven -> [a miss gives none until the ball has been down a while]
# PLANT --plant-miss-forgotten -> [then the hang is back]
# PLANT --plant-shared-button -> [the hook never fires from the button of the hang]
# PLANT --plant-own-button -> [with the hang on Space the hook still takes]
# PLANT --plant-stays-at-wall -> [a dive into a wall is given up at once]
# PLANT --plant-no-sky -> [over open sky the sail still carries once the hang is spent]
# PLANT --plant-sail-in-hang -> [and is never open in the hang]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Augments := preload("res://src/movement/augments.gd")
const Stoop := preload("res://src/movement/stoop.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES: Array[int] = [60, 90, 120]
const SPEEDS := [2, 14, 25, 40]
const KEST := "demolitions_caster"
const PLAY_S := 3.4
const SPACING := 400.0
const ROW := 8
const HIGH := 11.0
const AHEAD := Vector3(0.0, -0.6, -1.0)
const NEVER := 99.0
const QUICK := 0.3
const SLOW := 1.2
const UP := 0.5
# One step of the air's drag at 40 m/s is 0.03 m/s, the first touch of the floor 0.02.
const SLACK := 0.3
# What half a second of the air's drag takes at 40 m/s, and a little more.
const AFTER_S := 0.3
const WALL_STEPS := 3
# In this time a ball without a sail falls to -10 m/s.
const SAIL_S := 0.4
const AFTER_SHARE := 0.95

var t := T.new("stoop_test")
var _told := false
var _rate := -1
var _tick := 0
var _plays := {}


# A machine without a hull is one that the blow beats: the ball flies on through where it stood.
class Machine:
	extends CharacterBody3D
	var weight := 99.0
	var mortal := false
	var dead := false

	func knock(_way: Vector3, _force: float) -> void:
		# As in the game, one that is beaten is gone in the next step.
		if mortal:
			dead = true
			queue_free()

	func flash() -> void:
		pass

	func is_dead() -> bool:
		return dead


# For the planted fault: this one never gives a dive up.
class Stubborn:
	extends Stoop

	func spent() -> bool:
		return false


class Play:
	var player: PlayerBall
	var world: Node3D
	var plan := {}
	var machine: Machine
	# What it rolled or flew at in the tick before the hang.
	var came := 0.0
	var least := INF
	var ran := false
	var hung_from := NEVER
	var hung_to := NEVER
	var again := NEVER
	var out_at := NEVER
	var out := Vector3.ZERO
	var after := INF
	var left_before := 0.0
	var left := -1.0
	var sailed := false
	var threw := false
	var fall := 0.0
	var flew := 0.0
	var wall_z := -INF
	var met_wall := NEVER
	var both := false
	var sails_on := false
	var sinks := -INF
	var was_hanging := false
	var was_diving := false


func _initialize() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	shape.shape = box
	box.size = Vector3(SPACING * ROW * 3.0, 2.0, SPACING * ROW * 3.0)
	ground.add_child(shape)
	root.add_child(ground)
	ground.position.y = -1.0


func _play(name: String, speed: float, plan: Dictionary) -> void:
	var play := Play.new()
	play.plan = plan
	play.flew = speed
	play.world = Node3D.new()
	root.add_child(play.world)
	var events := GameEvents.new()
	play.world.add_child(events)
	var player := PlayerBall.new()
	play.player = player
	play.world.add_child(player)
	var tuning := Tuning.new()
	tuning.set_value("stoop", plan.get("dial", 1.0))
	tuning.set_value("stoop_button", plan.get("button", 1.0))
	var place := _plays.size()
	var from := Vector3(SPACING * (place % ROW), Tuning.RADIUS + HIGH, SPACING * floori(float(place) / ROW))
	player.setup(tuning, events, from)
	player.fit_class(ClassDef.by_id(KEST))
	if T.plant_active("--plant-stays-at-wall"):
		player.kit.stoop = Stubborn.new()
	player.source = Intent.Scripted.new()
	var aimed: Vector3 = plan.get("look", AHEAD)
	var look := aimed.normalized()
	player.seen_basis = Basis.looking_at(look, Vector3.UP if absf(look.y) < 0.99 else Vector3.FORWARD)
	player.look_for_aim = func() -> void: player.kit.stoop.see(player.ball_position() - look, look)
	player.reset_to(from, Vector3(0.0, 0.0, -speed))
	if plan.has("sail"):
		player.state.air_actions = 0
	player.kit.open_sky = plan.has("sky") and not T.plant_active("--plant-no-sky")
	if plan.has("wall"):
		play.wall_z = from.z - plan["wall"]
		_wall(play.world, Vector3(from.x, 30.0, play.wall_z - 1.0))
	if plan.has("machine"):
		play.machine = _machine(play.world, from + plan["machine"], plan.get("hull", 0.0), plan.has("mortal"))
	if plan.has("crush"):
		player.crush_check = func(_body: Node3D, _kind: String, _speed: float) -> bool: return true
		var _heard := player.struck.connect(func(body: Node3D, _kind: String, _force: float) -> void: (body as Machine).knock(Vector3.ZERO, 0.0))
	_plays[name] = play


func _wall(world: Node3D, at: Vector3) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	shape.shape = box
	box.size = Vector3(80.0, 60.0, 2.0)
	wall.add_child(shape)
	wall.position = at
	world.add_child(wall)


func _machine(world: Node3D, at: Vector3, hull: float, mortal: bool) -> Machine:
	var machine := Machine.new()
	machine.mortal = mortal
	machine.collision_layer = Augments.ENEMY_MASK if hull > 0.0 else 0
	machine.collision_mask = 0
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	shape.shape = ball
	ball.radius = maxf(hull, 0.5)
	machine.add_child(shape)
	machine.add_to_group("enemy")
	machine.position = at
	world.add_child(machine)
	return machine


func _plan_all() -> void:
	var off := 1.0 if T.plant_active("--plant-dial-on") else 0.0
	var quick := SLOW if T.plant_active("--plant-slow-hand") else QUICK
	var slow := QUICK if T.plant_active("--plant-quick-hand") else SLOW
	for speed: int in SPEEDS:
		var there := Vector3(0.0, 1.0 - HIGH, -17.0 - QUICK * speed)
		_play("hang %d" % speed, speed, {})
		_play("space hang %d" % speed, speed, {"button": 0.0})
		_play("miss %d" % speed, speed, {"fire": QUICK})
		_play("down %d" % speed, speed, {"fire": QUICK, "look": Vector3.DOWN})
		_play("hit %d" % speed, speed, {"fire": QUICK, "machine": there})
		_play("stands %d" % speed, speed, {"fire": QUICK, "machine": there, "hull": 1.5, "up": QUICK + 0.1})
		_play("wide %d" % speed, speed, {"fire": QUICK, "machine": there + Vector3.UP, "hull": 2.2, "up": QUICK + 0.1})
		_play("wall %d" % speed, speed, {"fire": QUICK, "wall": 10.0 + QUICK * speed, "look": Vector3(0.0, -0.4, -1.0), "up": QUICK + 0.1})
	var near := Vector3(0.0, 1.0 - HIGH, -17.0)
	_play("quick", 2, {"fire": quick, "machine": near})
	_play("touch", 2, {"fire": quick, "machine": near + Vector3.UP, "hull": 2.0, "mortal": true})
	_play("crush", 2, {"fire": quick, "machine": near + Vector3.UP, "hull": 2.0, "mortal": true, "crush": true})
	_play("slow", 2, {"fire": slow, "machine": near})
	for button: int in [0, 1]:
		_play("let go %d" % button, 14, {"button": button, "up": UP})
		_play("sky %d" % button, 14, {"button": button, "sky": true, "sail": true, "with": "jump_held"})
		_play("off %d" % button, 14, {"dial": off, "button": button, "fire": QUICK})
		_play("off sail %d" % button, 14, {"dial": off, "button": button, "sail": true, "key": "jump_held"})
		_play("off hook %d" % button, 14, {"dial": off, "button": button, "hook": true, "machine": AHEAD * 15.0})
	_play("own hook", 14, {"button": 0.0 if T.plant_active("--plant-shared-button") else 1.0, "hook": true, "machine": AHEAD * 15.0})
	_play("space hook", 14, {"button": 1.0 if T.plant_active("--plant-own-button") else 0.0, "hook": true, "machine": AHEAD * 15.0})


func _physics_process(_delta: float) -> bool:
	if t.refused:
		return true
	if _plays.is_empty():
		_rate += 1
		if _rate >= RATES.size():
			quit(t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		_plan_all()
		return false
	_tick += 1
	var now := float(_tick) / RATES[_rate]
	for name: String in _plays:
		_watch(_plays[name], now)
		_plant(_plays[name])
		_hand(_plays[name], now)
	if now < PLAY_S:
		return false
	_judge("%d Hz: " % RATES[_rate])
	for name: String in _plays:
		var over: Play = _plays[name]
		over.world.queue_free()
	_plays.clear()
	return false


func _hand(play: Play, now: float) -> void:
	var source: Intent.Scripted = play.player.source
	var step := 1.0 / RATES[_rate]
	var held: bool = now < play.plan.get("up", NEVER) or T.plant_active("--plant-sticky-key")
	if T.plant_active("--plant-miss-forgotten") and play.player.kit.stoop.misses > 0:
		held = false
	source.hold = {}
	if play.plan.has("hook"):
		play.player.kit.aim = {"state": Augments.AIM_BODY, "point": play.machine.global_position, "normal": Vector3.BACK, "body": play.machine}
		source.hold["harpoon_held"] = true
		# Pressed before the hang, in it and after it.
		if _tick % roundi(0.35 / step) == 1:
			source.press["harpoon_pressed"] = true
	elif held:
		source.hold[play.plan.get("key", "harpoon_held" if play.plan.get("button", 1.0) > 0.5 else "jump_held")] = true
		if play.plan.has("with"):
			source.hold[play.plan["with"]] = true
	if absf(now - play.plan.get("fire", -1.0)) < step * 0.5:
		source.press["fire_pressed"] = true


func _plant(play: Play) -> void:
	var stoop: Stoop = play.player.kit.stoop
	if T.plant_active("--plant-hang-brakes") and stoop.hanging:
		stoop.brought = 0.0
		play.player.add_external_accel(play.player.planar_velocity() * -0.05 * RATES[_rate])
	if T.plant_active("--plant-forgets-speed") and stoop.diving:
		stoop.brought = 0.0
	if T.plant_active("--plant-tilted-dive") and stoop.diving and play.plan.get("look") == Vector3.DOWN:
		stoop.way = Vector3(0.0, -1.0, 0.5).normalized()
	if T.plant_active("--plant-endless") and stoop.hanging:
		stoop.left = Stoop.HANG_S
	if T.plant_active("--plant-miss-forgiven") and stoop.misses > 0 and stoop.left <= 0.0:
		stoop.reset()


func _watch(play: Play, now: float) -> void:
	var player := play.player
	var stoop: Stoop = player.kit.stoop
	var flat := player.planar_velocity()
	if T.plant_active("--plant-sail-in-hang") and stoop.hanging:
		player.kit.gliding = true
	play.both = play.both or (player.kit.gliding and stoop.hanging)
	if play.hung_to != NEVER and not stoop.hanging:
		play.sails_on = play.sails_on or player.kit.gliding
		if absf(now - play.hung_to - SAIL_S) < 0.5 / RATES[_rate]:
			play.sinks = player.state.velocity.y
	if play.met_wall == NEVER and player.ball_position().z <= play.wall_z + Tuning.RADIUS + 0.05:
		play.met_wall = now
	play.ran = play.ran or stoop.on or stoop.hanging or stoop.diving
	play.sailed = play.sailed or player.kit.gliding
	play.threw = play.threw or player.kit.hooked or player.kit.empty_age >= 0.0
	if stoop.hanging:
		if play.hung_from == NEVER:
			play.hung_from = now
			play.came = play.flew
		if play.hung_to == NEVER:
			play.least = minf(play.least, flat.length())
		if play.out_at != NEVER and play.again == NEVER:
			play.again = now
	elif play.was_hanging and play.hung_to == NEVER:
		play.hung_to = now
	if play.was_diving and not stoop.diving:
		play.out_at = now
		play.out = flat
		play.left = stoop.left
	elif stoop.hanging and play.out_at == NEVER:
		play.left_before = stoop.left
	if play.out_at != NEVER and now <= play.out_at + AFTER_S:
		play.after = minf(play.after, flat.length())
	if absf(now - 0.75) < 0.5 / RATES[_rate]:
		play.fall = player.state.velocity.y
	play.flew = flat.length()
	play.was_hanging = stoop.hanging
	play.was_diving = stoop.diving


func _judge(at: String) -> void:
	var step := 1.0 / RATES[_rate]
	for speed: int in SPEEDS:
		var with := at + "%d m/s, " % speed
		for way: String in ["hang", "space hang"]:
			var hang: Play = _plays["%s %d" % [way, speed]]
			_told = t.check("hanging costs no speed", hang.least >= hang.came - SLACK and hang.least < INF, with + "%s: came at %.2f, least %.2f" % [way, hang.came, hang.least])
			_told = t.check("the hang ends by itself while the key is held", hang.hung_to - hang.hung_from <= Stoop.HANG_S + 2.5 * step,
				with + "%s: from %.2f s to %.2f s" % [way, hang.hung_from, hang.hung_to])
		var miss: Play = _plays["miss %d" % speed]
		_told = t.check("a dive that misses leaves no slower than the ball came", miss.player.kit.stoop.misses == 1 and miss.out.length() >= speed - SLACK,
			with + "left at %.2f" % miss.out.length())
		var down: Play = _plays["down %d" % speed]
		_told = t.check("a dive straight down keeps its speed", down.out_at != NEVER and down.out.length() >= speed - SLACK, with + "left at %.2f" % down.out.length())
		_told = t.check("and its heading", down.out.normalized().dot(Vector3.FORWARD) > 0.99, with + "left along %s" % down.out)
		var hit: Play = _plays["hit %d" % speed]
		_told = t.check("a dive that hits leaves no slower than the ball came", hit.player.kit.stoop.hits >= 1 and hit.out.length() >= speed - SLACK,
			with + "%d hits, left at %.2f" % [hit.player.kit.stoop.hits, hit.out.length()])
		var stands: Play = _plays["stands %d" % speed]
		_told = t.check("nor does a machine that stands take the speed", stands.player.kit.stoop.hits >= 1 and stands.after >= speed * AFTER_SHARE - SLACK,
			with + "left at %.2f, least in the %.1f s after %.2f" % [stands.out.length(), AFTER_S, stands.after])
		var wide: Play = _plays["wide %d" % speed]
		_told = t.check("nor a wide one, touched before its middle is near", wide.player.kit.stoop.hits >= 1 and wide.after >= speed * AFTER_SHARE - SLACK,
			with + "left at %.2f, least in the %.1f s after %.2f" % [wide.out.length(), AFTER_S, wide.after])
		var wall: Play = _plays["wall %d" % speed]
		_told = t.check("a dive into a wall is given up at once", wall.met_wall != NEVER and wall.out_at - wall.met_wall <= (WALL_STEPS + 0.5) * step,
			with + "at the wall at %.3f s, given up %.3f s later" % [wall.met_wall, wall.out_at - wall.met_wall])
	_judge_hang_back(at, step)
	_judge_keys(at, step)


func _judge_hang_back(at: String, step: float) -> void:
	var quick: Play = _plays["quick"]
	_told = t.check("a quick hit gives the whole hang back", quick.left >= Stoop.HANG_S - 1.5 * step and quick.again <= quick.out_at + 2.5 * step,
		at + "%.2f s of %.2f, hangs again after %.2f s" % [quick.left, Stoop.HANG_S, quick.again - quick.out_at])
	for way: String in ["touch", "crush"]:
		var touch: Play = _plays[way]
		var beaten := not is_instance_valid(touch.machine)
		_told = t.check("also when the touch itself beat the machine" if way == "touch" else "or the ball crushed it in passing",
			beaten and touch.left >= Stoop.HANG_S - 1.5 * step,
			at + "beaten %s, %d hits, %d misses, %.2f s back" % [beaten, touch.player.kit.stoop.hits, touch.player.kit.stoop.misses, touch.left])
	var slow: Play = _plays["slow"]
	_told = t.check("a slow hit gives some of it back", slow.left > slow.left_before + 0.1 and slow.left < Stoop.HANG_S - 0.1,
		at + "%.2f s before, %.2f s after" % [slow.left_before, slow.left])
	var miss: Play = _plays["miss 2"]
	_told = t.check("a miss gives none until the ball has been down a while", miss.left <= 0.0 and miss.again - miss.out_at >= Stoop.MISS_S - 1.5 * step,
		at + "%.2f s left, hangs again after %.2f s" % [miss.left, miss.again - miss.out_at])
	_told = t.check("then the hang is back", miss.again != NEVER, at + "hangs again at %.2f s" % miss.again)


func _judge_keys(at: String, step: float) -> void:
	for button: int in [0, 1]:
		var with := at + "button dial %d, " % button
		var gone: Play = _plays["let go %d" % button]
		_told = t.check("letting go ends the hang at once and the ball falls", gone.hung_from < UP and gone.hung_to <= UP + 2.5 * step and gone.fall < -3.0,
			with + "let go at %.2f s, hung to %.3f s, then %.1f m/s up" % [UP, gone.hung_to, gone.fall])
		var sky: Play = _plays["sky %d" % button]
		_told = t.check("over open sky the sail still carries once the hang is spent", sky.hung_to != NEVER and sky.sails_on and sky.sinks > -6.0,
			with + "hang spent at %.2f s, sailed %s, %.1f m/s up %.1f s later" % [sky.hung_to, sky.sails_on, sky.sinks, SAIL_S])
		_told = t.check("and is never open in the hang", sky.hung_from != NEVER and not sky.both, with + "both at once %s" % sky.both)
		var off: Play = _plays["off %d" % button]
		var sail: Play = _plays["off sail %d" % button]
		_told = t.check("with the dial off nothing of it runs", not off.ran and not sail.ran and off.player.kit.stoop.left == Stoop.HANG_S, with + "ran %s" % off.ran)
		_told = t.check("with the dial off the sail opens and carries", sail.sailed and sail.fall > off.fall + 3.0,
			with + "sailed %s, %.1f m/s up, without a sail %.1f" % [sail.sailed, sail.fall, off.fall])
		var hook: Play = _plays["off hook %d" % button]
		_told = t.check("with the dial off the hook takes, whatever the button dial says", hook.threw, with + "hooked %s" % hook.threw)
	var own: Play = _plays["own hook"]
	_told = t.check("the hook never fires from the button of the hang", own.ran and own.hung_from != NEVER and not own.threw, at + "hung from %.2f s, threw %s" % [own.hung_from, own.threw])
	var space: Play = _plays["space hook"]
	_told = t.check("with the hang on Space the hook still takes", space.ran and space.threw, at + "threw %s" % space.threw)
