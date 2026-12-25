# smoke: solo timeout=900s fixed-fps=60
extends SceneTree

# Can a player get away from every blow of the common machines of the first two parks? One machine at a time in the
# real park, against a ball that stands and one that rolls at 10 and at 20 m/s, at 60, 90 and 120 physics ticks a second.
#   warned   a blow is told by a mark that covers the ball for WARN_S before it lands
#   way out  of the answers a player has 0.3 s after that mark appears, at least one is never hit
#   told     the mark or the machine is on screen, and a warning sound begins, before the last moment to answer
# By itself it plays the machines of EVERYDAY at 90 ticks, --all plays every machine and group at every rate.
# BLOW lines are single blows, WAY lines are the answers. --kind=hooker, --park=2, --hz=90 and --speed=10 narrow the run, --react=0.5 makes the player slower.
# Planted fault, which must turn it red: --plant-late hides every mark until 0.2 s before its end.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := {
	1: ["chaser", "lobber", "mag_trapper", "boom_tender", "hooker", "ramp_flipper", "plated_brute", "winch_drone"],
	2: ["foreman", "dispatcher", "boom_tender", "mag_trapper"],
}
# The groups the park really sends, by name in --kind=: run_down, flap_run, elite and so on.
const PACKS := {1: AlphaDefs.PACKS_DAM, 2: AlphaDefs.PACKS_FLUME}
# The foreman only blows for overtime when one of its crew is badly hurt: "hurt" stands still with little left.
# Its blast is a ring round itself, so it begins "near" to a ball that waits.
# The first two parks are one world: these are its three kinds of elite, each on the machine a newcomer meets first.
const SPECIAL := {
	1: {"chasers": ["chaser", "chaser", "chaser"], "slag_wake": ["chaser slag_wake"], "arc_fence": ["chaser arc_fence"], "pressure_surge": ["chaser pressure_surge"]},
	2: {"overtime": ["foreman near", "plated_brute hurt"]},
}
const EVERYDAY := ["chaser", "hooker", "plated_brute", "mag_trapper"]
const RATES := [60, 90, 120]
const SPEEDS := [0.0, 10.0, 20.0]
# "aside" is plain steering off the mark by its nearer edge, whichever side of the ball that is.
const ANSWERS := ["aside", "left", "right", "on", "back", "jump", "boost", "boost_side"]
const WARN_S := 0.6
const REACT_S := 0.3
# A mark that lies across the way of a rolling ball is a warning to it as soon as the ball will be on it this soon.
const AHEAD_S := 1.0
# A ball that rolls goes straight across a place of this size, close by the machine, and then from the other side.
const REACH_M := 28.0
const BESIDE_M := 3.0
# The machine begins this far from a ball that stands.
const FROM_M := 12.0
const WATCH_S := 16.0
const WAIT_S := 10.0
const AFTER_S := 2.5
const TRIALS := 2

var _t := T.new("common_blows_test")
var game
var _source := Intent.Scripted.new()
var _hz := 90
var _clock := 0
var _spot := Vector3.ZERO
var _turn := 0.0
var _marks := {}
var _blows: Array = []
var _heard: Array = []
var _heard_total := 0
var _crew := []
var _unit
# For a machine that never strikes: its marks, and whether each ever lay on the ball. And how long it did what.
var _marked := {}
var _states := {}


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, other: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--%s=" % key):
			return word.get_slice("=", 1)
	return other


func _run() -> void:
	node_added.connect(func(node: Node) -> void:
		if node.get_script() == Telegraph:
			_marks[node.get_instance_id()] = {"node": node, "from": _clock, "moved": _clock, "gap": INF, "last": _clock, "at": null, "seen": -1, "hostile": false, "hidden": false})
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = _source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	game.presentation.audio.bake_now()
	game.events.player_blow.connect(_on_blow)
	# Speeds that are not in the list may be asked for by name.
	var speeds: Array = SPEEDS if _arg("speed", "") == "" else Array(_arg("speed", "").split_floats(","))
	var wide := "--all" in OS.get_cmdline_user_args() or _arg("kind", "") != "" or _arg("hz", "") != ""
	for park in KINDS:
		if _arg("park", str(park)) != str(park):
			continue
		await _enter(park)
		var crews: Dictionary = {"elite": AlphaDefs.ELITE_SPILLWAY.kinds}.merged(SPECIAL[park])
		for pack: Dictionary in PACKS[park]:
			crews[pack.id] = pack.kinds
		for kind: String in KINDS[park] + crews.keys():
			if _arg("kind", kind) != kind:
				continue
			_crew = crews.get(kind, [kind])
			if not wide and not kind in EVERYDAY:
				continue
			for hz in RATES:
				for speed: float in speeds:
					if _arg("hz", str(hz)) == str(hz) and (wide or hz == 90):
						await _judge(kind, hz, speed)
	game.free()
	quit(_t.verdict())


func _enter(park: int) -> void:
	game.flow.enter_stage(park, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	for i in 6000:
		if terrain.rows_ready(park) and terrain.is_ready(park) and game.flow.state_name() == "stage":
			break
		await process_frame
	await _frames(5)
	game.world.process_mode = Node.PROCESS_MODE_DISABLED
	game.run.set_max_hp(1.0e6)
	_spot = _flat_ground()
	print("PLACE park %d %s" % [park, _spot])


# The flattest open circle near the way in: no step of the ground and nothing solid where the ball will roll.
func _flat_ground() -> Vector3:
	var terrain = game.ctx.terrain
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	var from: Vector3 = terrain.spawn_point(game.ctx.flow.stage())
	var best := from
	var least := INF
	for ring in range(0, 34):
		for step in 16:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * step / 16.0)
			var middle := from + way * ring * 12.0
			middle.y = terrain.height(middle.x, middle.z)
			if not terrain.map().play_rect.has_point(Vector2(middle.x, middle.z)):
				continue
			var rough := 0.0
			for i in 24:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * (REACH_M * 0.6 if i % 2 else REACH_M)
				rough = maxf(rough, absf(terrain.height(middle.x + out.x, middle.z + out.z) - middle.y))
				if rough < least:
					var ray := PhysicsRayQueryParameters3D.create(middle + Vector3.UP * 1.6, middle + out + Vector3.UP * 1.6)
					ray.exclude = [game.player.body().get_rid()]
					rough = maxf(rough, 50.0 if not space.intersect_ray(ray).is_empty() else 0.0)
			if rough < least:
				least = rough
				best = middle
	print("ROUGH %.2f m" % least)
	return best


func _on_blow(blow: Dictionary) -> void:
	# The ball's own heat and the park's boiling mud are no machine's blows.
	if float(blow.amount) <= 0.0 or String(blow.source) in ["heat_cook_off", "silt_boil"]:
		return
	var warned := 0.0
	var fixed := 0.0
	var seen := false
	var sound := INF
	var began := _clock
	for id in _marks:
		var mark: Dictionary = _marks[id]
		# A lunge or a shell may land a moment after its mark has gone.
		if mark.hostile and _clock - mark.last <= 0.6 * _hz and mark.gap <= 1.2:
			var age := float(_clock - mark.from) / _hz
			if age > warned:
				warned = age
				fixed = float(_clock - mark.moved) / _hz
				began = mark.from
				seen = mark.seen >= 0 and float(_clock - mark.seen) / _hz >= REACT_S
	for tick in _heard:
		if tick >= began - 2 and tick <= _clock:
			sound = minf(sound, float(tick - began) / _hz)
	_blows.append({"tick": _clock, "warned": warned, "fixed": fixed, "seen": seen, "sound": sound, "hull": float(blow.hull), "attack": String(blow.attack),
		"source": String(blow.source), "state": _state(), "gap": _nearest_gap(), "shown": _shown(blow.by)})


# Whether the machine itself is in the picture as its blow lands.
func _shown(by) -> bool:
	var camera := root.get_camera_3d()
	return by is Node3D and is_instance_valid(by) and camera != null and camera.is_position_in_frustum(by.global_position)


func _state() -> String:
	return _unit.state_name() if is_instance_valid(_unit) and _unit.has_method("state_name") else "gone"


func _nearest_gap() -> float:
	var least := INF
	for id in _marks:
		if _marks[id].hostile and _clock - _marks[id].last <= 0.6 * _hz:
			least = minf(least, _marks[id].gap)
	return least


# One physics step with everything that is watched.
func _tick() -> void:
	await physics_frame
	_clock += 1
	_states[_state()] = snappedf(_states.get(_state(), 0.0) + 1.0 / _hz, 0.001)
	var ball: Vector3 = game.player.shown_position()
	var camera := root.get_camera_3d()
	for id in _marks.keys():
		var mark: Dictionary = _marks[id]
		if not is_instance_valid(mark.node) or not mark.node.is_inside_tree() or mark.node.is_queued_for_deletion():
			if _clock - mark.last > 3 * _hz:
				_marks.erase(id)
			continue
		var node = mark.node
		mark.hostile = node.is_hostile()
		mark.hidden = T.plant_active("--plant-late") and (node.remaining_warn() > 0.2 if node.warn_seconds > 0.0 else node.progress < 0.8)
		if mark.hidden:
			mark.from = _clock
			mark.moved = _clock
		mark.last = _clock
		mark.gap = node.gap_to(ball)
		if mark.hostile:
			_marked[id] = _marked.get(id, false) or mark.gap <= 0.0
		var place := [node.center.snappedf(0.05), node.dir.snappedf(0.02)]
		if mark.at != place:
			mark.at = place
			mark.moved = _clock
		if mark.seen < 0 and camera != null and (camera.is_position_in_frustum(node.center) or camera.is_position_in_frustum(node.end_point())
				or (is_instance_valid(_unit) and camera.is_position_in_frustum(_unit.global_position))):
			mark.seen = _clock
	var audio = game.presentation.audio
	for cue in audio.cue_log.slice(maxi(0, audio.cue_log.size() - (audio.cue_log_total - _heard_total))):
		if String(cue[0]).begins_with("threat_") and not cue[2] in ["room", "duck", "restore", "stop"]:
			_heard.append(_clock)
	_heard_total = audio.cue_log_total
	game.run.hp = game.run.max_hp


func _frames(count: int) -> void:
	for i in count:
		await _tick()


func _begin(speed: float) -> void:
	for enemy in get_nodes_in_group("enemy") + get_nodes_in_group("enemy_shot"):
		enemy.queue_free()
	_source.hold = {}
	game.ctx.calm = true
	await _frames(3)
	AttackBudget.reset_tree(self)
	_marks.clear()
	_blows.clear()
	_heard.clear()
	_marked.clear()
	_states.clear()
	_put(speed)
	# A group stands on an arc round a ball that waits, and along the way of one that rolls.
	for i in _crew.size():
		var side := ceilf(i * 0.5) * (1.0 if i % 2 else -1.0)
		var words: PackedStringArray = _crew[i].split(" ")
		var at: Vector3 = _spot + _way() * side * 5.0 if speed > 0.0 else _spot + _way().rotated(Vector3.UP, side * 0.9) * (3.5 if "near" in words else FROM_M)
		var unit = game.combat.spawn_enemy(words[0], game.ctx.terrain.drop_point(at.x, at.z, 1.8), "", Vector3.INF, 1.0e4)
		if words.size() > 1 and words[1] == "hurt":
			unit.hp = unit.max_hp * 0.4
			unit.set_physics_process(false)
		elif words.size() > 1 and words[1] != "near":
			EliteAffixes.apply_to_enemy(unit, words[1])
		if i == 0:
			_unit = unit
	game.ctx.calm = false


# Where the ball is put: in the middle, or at one end of its way.
func _put(speed: float) -> void:
	var way := _way()
	var at := _spot if speed <= 0.0 else _spot - way * REACH_M + way.rotated(Vector3.UP, PI * 0.5) * BESIDE_M
	game.player.reset_to(Vector3(at.x, game.ctx.terrain.height(at.x, at.z) + 1.05, at.z), way * speed)


func _way() -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, _turn)


# Keeps a rolling ball at its speed and on its way. It still meets the ground and is shoved by a blow.
func _drive(speed: float) -> void:
	if speed <= 0.0:
		return
	var past: float = (game.player.ball_position() - _spot).slide(Vector3.UP).dot(_way())
	if past > REACH_M or (game.player.ball_position() - _spot).slide(Vector3.UP).length() > REACH_M * 1.4:
		_turn += PI
		_put(speed)
		return
	game.player.set_velocity_now(_way() * speed + Vector3.UP * game.player.state.velocity.y)


func _live_mark() -> Dictionary:
	var best := {}
	var ball: Vector3 = game.player.shown_position()
	var rolls: Vector3 = game.player.state.velocity.slide(Vector3.UP)
	for id in _marks:
		var mark: Dictionary = _marks[id]
		if not is_instance_valid(mark.node) or not mark.hostile or mark.hidden or mark.last != _clock:
			continue
		var gap: float = mark.gap
		for i in 10:
			gap = minf(gap, mark.node.gap_to(ball + rolls * AHEAD_S * (i + 1) / 10.0))
		if gap <= 1.5 and (best.is_empty() or mark.from < best.from):
			best = mark
	return best


func _judge(kind: String, hz: int, speed: float) -> void:
	_hz = hz
	Engine.physics_ticks_per_second = hz
	Engine.max_physics_steps_per_frame = 8
	var label := "%s, %d Hz, ball at %d m/s" % [kind, hz, speed]
	_turn = 0.0
	await _begin(speed)
	for i in int(WATCH_S * hz):
		_drive(speed)
		await _tick()
		if speed <= 0.0 and not _blows.is_empty() and _clock - int(_blows[-1].tick) == hz / 2:
			_put(0.0)
		if _arg("answers", "") != "" and not _blows.is_empty():
			break
	var blows := _blows.duplicate()
	for blow in blows:
		print("BLOW %s: %s warned %.2f s, still for %.2f s, seen %s, sound %+.2f s, hull %.0f, %s, gap %.1f, machine in the picture %s" % [label, blow.attack if blow.attack != "" else blow.source,
			blow.warned, blow.fixed, blow.seen, blow.sound, blow.hull, blow.state, blow.gap, blow.shown])
	if blows.is_empty():
		print("NONE %s: no blow in %.0f s, %d warnings, %d over the ball, states %s" % [label, WATCH_S, _marked.size(), _marked.values().filter(func(on): return on).size(), _states])
		return
	var short := blows.filter(func(b): return b.warned < WARN_S)
	_t.check("%s: every blow is told %.1f s ahead" % [label, WARN_S], short.is_empty(), "%d of %d not, shortest %.2f s" % [short.size(), blows.size(), blows.map(func(b): return b.warned).min()])
	_t.check("%s: on screen in time" % label, blows.all(func(b): return b.seen), "%d of %d" % [blows.filter(func(b): return b.seen).size(), blows.size()])
	_t.check("%s: heard in time" % label, blows.all(func(b): return b.sound <= maxf(0.1, b.warned - WARN_S)), str(blows.map(func(b): return snappedf(b.sound, 0.01))))
	var clean := []
	var lines := []
	for answer: String in _arg("answers", ",".join(ANSWERS)).split(","):
		var hits := 0
		var tried := 0
		for n in int(_arg("trials", str(TRIALS))):
			var hit := await _answer(speed, answer, n)
			tried += int(hit >= 0)
			hits += maxi(0, hit)
		lines.append("%s %d/%d" % [answer, hits, tried])
		if tried > 0 and hits == 0:
			clean.append(answer)
	print("WAY %s: %s" % [label, ", ".join(lines)])
	_t.check("%s: there is a way out" % label, not clean.is_empty(), ", ".join(clean))


# The way off the mark by the edge the ball is nearer to, or is already rolling to.
func _off_the_mark(mark: Dictionary, rolls: Vector3) -> Vector3:
	if not is_instance_valid(mark.node):
		return Vector3.RIGHT
	var from: Vector3 = (game.player.ball_position() + rolls * 0.3 - mark.node.center).slide(Vector3.UP)
	if mark.node.shape == Telegraph.Shape.LANE:
		from = from.slide(mark.node.dir.slide(Vector3.UP).normalized())
		if from.length() < 0.01:
			from = mark.node.dir.cross(Vector3.UP)
	return from.normalized() if from.length() > 0.01 else Vector3.RIGHT


# 1 when the blow lands although the player answers, 0 when it does not, -1 when nothing was aimed at the ball.
func _answer(speed: float, answer: String, n: int) -> int:
	_turn = n * 2.1
	await _begin(speed)
	var mark := {}
	for i in int(WAIT_S * _hz):
		_drive(speed)
		await _tick()
		mark = _live_mark()
		if not mark.is_empty():
			break
	if mark.is_empty():
		return -1
	for i in int(float(_arg("react", str(REACT_S))) * _hz):
		_drive(speed)
		await _tick()
	_blows.clear()
	var flat: Vector3 = game.player.state.velocity.slide(Vector3.UP)
	var away: Vector3 = (game.player.ball_position() - (_unit.global_position if is_instance_valid(_unit) else _spot)).slide(Vector3.UP).normalized()
	var ahead := flat.normalized() if speed > 0.0 else away
	var way: Vector3 = {"left": ahead.rotated(Vector3.UP, PI * 0.5), "right": ahead.rotated(Vector3.UP, -PI * 0.5), "back": -ahead, "aside": _off_the_mark(mark, flat),
		"boost_side": ahead.rotated(Vector3.UP, PI * 0.5)}.get(answer, ahead)
	if answer == "jump":
		_source.press = {"jump_pressed": true}
	elif answer.begins_with("boost"):
		_source.press = {"boost_pressed": true}
	var until: int = _clock + int(AFTER_S * _hz)
	while _clock < until:
		var frame: Basis = game.camera.yaw_basis()
		_source.hold = {"move": Vector2(way.dot(frame.x), way.dot(-frame.z)).normalized(), "jump_held": answer == "jump"}
		await _tick()
		if not _blows.is_empty():
			return 1
		if _clock > int(mark.last) + int(0.6 * _hz):
			break
	return 0
