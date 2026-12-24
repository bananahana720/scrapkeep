# smoke: timeout=240s (the real Pit, headless)
extends SceneTree

# The haul skip on the floor it fights on, in the real Pit (assets/park/park_pit/sites.json), stepped by hand at
# 60, 90 and 120 Hz: rammed before it got there it goes on to that floor, and a ball that stands there is hit
# again and again, whether it carries its pile or nothing. `-- 60`, `-- 90` or `-- 120` runs one rate.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const Hauler := preload("res://src/combat/rogue_hauler.gd")

const STANDS_FOR := 45.0
const PEACE_AT_MOST := 8.0
# The middle of the floor, and a corner of it.
const SPOTS := [Vector2(0, 146), Vector2(-20, 172)]
# So far before the floor it is caught.
# There it stands with a corner of its hull in the slope, as after a hard landing.
const CAUGHT_AT := 82.0
const CAUGHT_AT_X := [0.0, -14.0, 8.0]

var t := T.new("rogue_pit_stand_test")
var game
var row := {}


func _initialize() -> void:
	await _open()
	row = RogueDirector.read_sites("park_pit").rogue_places[0]
	var usual := Engine.physics_ticks_per_second
	var asked := OS.get_cmdline_user_args()
	for hz in [60, 90, 120]:
		if not asked.is_empty() and str(hz) not in asked:
			continue
		Engine.physics_ticks_per_second = hz
		for i in 60:
			await physics_frame
		for x in CAUGHT_AT_X:
			_caught_on_the_way(hz, x)
		for spot in SPOTS:
			for laden in [true, false]:
				_no_peace(hz, spot, laden)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _open() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break


func _rogue(at: Vector2) -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_skip", game.ctx.terrain.drop_point(at.x, at.y, 2.6))
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place(row)
	return rogue


func _ball_to(at: Vector2, velocity := Vector3.ZERO) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.y, 1.05), velocity)


func _step(rogue: Node3D, hz: int) -> void:
	rogue.step_sim(1.0 / hz)
	for thing in rogue.things():
		thing.step_sim(1.0 / hz)


func _forget(rogue: Node3D) -> void:
	for thing in rogue.things():
		thing.free()
	rogue.free()


# Rammed before it got to its floor: that starts the fight, and it goes on to the floor instead of standing there.
func _caught_on_the_way(hz: int, x: float) -> void:
	var rogue := _rogue(Vector2(x, CAUGHT_AT))
	_ball_to(Vector2(x, CAUGHT_AT + 5.0), Vector3(0.0, 0.0, -22.0))
	rogue.judge_afresh()
	game.ctx.spawner.strike(rogue, "ram", 22.0)
	t.check("%d Hz, caught at x %.0f: a good ram before its floor starts the fight" % [hz, x], rogue.started)
	var seconds := 0.0
	var told := ""
	while rogue.global_position.z < float(row.starts_past_z) and seconds < 12.0:
		_ball_to(Vector2(x, rogue.global_position.z - 14.0), Vector3(0.0, 0.0, 10.0))
		_step(rogue, hz)
		seconds += 1.0 / hz
		if fmod(seconds, 1.0) < 1.0 / hz:
			told += " %s %s," % [String(Hauler.Act.keys()[rogue.act]).to_lower(), rogue.global_position.round()]
	t.check("%d Hz, caught at x %.0f: and it makes for its floor" % [hz, x], seconds < 9.0, "%.0f m of the %.0f on after %.1f s:%s" % [rogue.global_position.z - CAUGHT_AT, float(row.starts_past_z) - CAUGHT_AT, seconds, told])
	_forget(rogue)


# A ball that stands still: hit again and again, each time with a mark it stood in, and never a second piece
# let go while the first is still to be had. Between the blows it lies open.
func _no_peace(hz: int, here: Vector2, laden: bool) -> void:
	var rogue := _rogue(here + Vector2(0.0, 20.0))
	rogue.started = true
	rogue.begin_act(Hauler.Act.RUN)
	while not laden and rogue.carries() > 0:
		rogue.spill(Vector3.UP).free()
	_ball_to(here)
	game.camera.snap(Vector3(0.0, 0.0, 1.0))
	var blows := []
	rogue.hit_player.connect(func(_amount: float, _shove: Vector3): blows.append(true))
	var counted := 0
	var last := 0.0
	var longest := 0.0
	var shown := 0.0
	var least := INF
	var opened := 0.0
	var greedy := 0
	var kinds := {}
	var told := ""
	var had: int = rogue.lying()
	for i in int(STANDS_FOR * hz):
		var seconds := float(i) / hz
		var out_before: bool = rogue.has_one_out()
		var was: int = rogue.act
		_ball_to(here)
		_step(rogue, hz)
		if rogue.act != was:
			told += " %.1f %s" % [seconds, String(Hauler.Act.keys()[rogue.act]).to_lower()]
		var mark = rogue.telegraph()
		greedy += 1 if rogue.lying() > had and out_before else 0
		had = rogue.lying()
		opened += 1.0 / hz if rogue.is_weak() else 0.0
		if blows.size() > counted:
			counted = blows.size()
			longest = maxf(longest, seconds - last)
			last = seconds
			least = minf(least, shown)
			kinds[rogue.attack] = true
		shown = shown + 1.0 / hz if mark != null and mark.contains(game.player.ball_position()) else 0.0
	longest = maxf(longest, STANDS_FOR - last)
	var name := "%d Hz, a ball that stands at %s, the machine %s" % [hz, here, "laden" if laden else "empty"]
	print("     %s:%s" % [name, told])
	t.check(name + ": it is never long in peace", longest <= PEACE_AT_MOST, "%d blows in %.0f s, never more than %.1f s apart" % [counted, STANDS_FOR, longest])
	t.check(name + ": each time it stood in the mark long enough to go", least >= 1.2, "%.2f s at least" % least)
	t.check(name + ": it lies open for a fifth of the time", opened >= 9.0, "%.0f s" % opened)
	t.check(name + ": it lets go of no second piece", greedy == 0, "%d" % greedy)
	if laden:
		t.check(name + ": it tips on it, comes through it and gets things back", kinds.size() == 2 and rogue.fetched > 0, "%s, %d back" % [kinds.keys(), rogue.fetched])
	_forget(rogue)
