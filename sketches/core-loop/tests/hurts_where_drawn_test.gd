# smoke: timeout=120s
# guards: src/combat/warden_dam.gd step log_position
# guards: src/combat/dam_count.gd in_splash timber_lands
# guards: src/presentation/dam_ground.gd _warn_splash _warn_timber
# guards: src/combat/warden_islands.gd _drop_stone ballast_mark
extends SceneTree

# What hurts is what is drawn. The real driver of the dam's winch strikes a ball that lies still on one place of a grid
# after the other, and each place is looked up in the marks on the ground. The falling stone of the island hangs over its ring.

const T := preload("res://tests/support/t.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Events := preload("res://src/core/game_events.gd")

const DT := 1.0 / 90.0
const BALL_Y := 1.0
# How far outside the edge of its mark a blow may reach.
const EDGE_M := 0.3
const BESIDE_M := 2.0
# Toward the gates from here the lane runs with water when the timber comes down it.
const WAVE_FROM_M := 9.5


class Floor extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Body extends RefCounted:
	var linear_velocity := Vector3.ZERO


class State extends RefCounted:
	var grounded := true
	var velocity := Vector3.ZERO


class Exceptions extends RefCounted:
	func hold(_who: Variant) -> void:
		pass


class Ball extends RefCounted:
	var at := Vector3.ZERO
	var moving := Body.new()
	var state := State.new()
	var exceptions := Exceptions.new()

	func shown_position() -> Vector3:
		return at

	func body() -> Body:
		return moving

	func held_heading() -> Vector3:
		return Vector3.ZERO


class Flow extends RefCounted:
	func engaged() -> bool:
		return true


class World extends RefCounted:
	func shut_launcher(_id: String, _shut: bool) -> void:
		pass


class Root extends RefCounted:
	var world := World.new()


class Ctx extends RefCounted:
	var player := Ball.new()
	var flow := Flow.new()
	var root := Root.new()


class Fleet extends RefCounted:
	var ctx: Ctx
	var bus := Events.new()

	func events() -> Events:
		return bus


class Winch extends Node3D:
	var fleet := Fleet.new()
	var terrain := Floor.new()
	var home := Vector3(40.0, 0.0, -30.0)
	var hp := 100.0
	var posture := Dam.GatePosture.new()
	var driver: Driver
	# When each blow fell on the ball, by its kind.
	var blows: Dictionary[String, float] = {}

	func posture_model() -> Dam.GatePosture:
		return posture

	func family_point_at() -> Vector3:
		return Vector3(40.0, 60.0, -42.0)

	# The ball does not count as struck, so the wave does not shield it from the timber.
	func deal_big_hit(_push: Vector3) -> bool:
		blows[driver.blow()] = driver.count.time
		return false


class Driver extends Dam:
	func blow() -> String:
		return _source

	# The tick before the water of the second phase opens, with its timber.
	func open_next() -> void:
		count.phase = 2
		count.lane = 0
		count.from_x = 0.0
		count.duration = Count.OPEN
		count.time = Count.COUNT - DT
		vent.cooldown = INF
		vent.remaining = 0.0
		timber = true


class Mountain extends Node3D:
	var terrain := Floor.new()
	var target := Ball.new()
	var fleet := Fleet.new()
	var kind := "warden"
	var home := Vector3(0.0, 20.0, 520.0)
	var landed_attack := ""

	func replace_posture(_posture: Variant) -> void:
		pass

	func deal_big_hit(_shove: Vector3) -> bool:
		return true


class Fight extends Islands:
	func drop(w: Mountain) -> Telegraph:
		_drop_stone(w, w.target.at, w.target.state.velocity)
		var ring: Telegraph = _hazards[-1].mark
		return ring

	func tick(w: Mountain) -> void:
		w.target.at += w.target.state.velocity * DT
		_step_marks(w, w.target.at, w.target.state.velocity, DT)
		_view.advance(DT)

	func stone() -> Vector3:
		return _view.stone_at()


var _t := T.new("hurts_where_drawn_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Threat.reset_for_tests()
	_dam()
	_islands()
	Threat.reset_for_tests()
	quit(_t.verdict())


func _dam() -> void:
	var w := Winch.new()
	w.fleet.ctx = Ctx.new()
	root.add_child(w)
	var driver := Driver.new()
	w.driver = driver
	var ground := Ground.new()
	root.add_child(ground)
	ground.position = Vector3(w.home.x, 0.0, w.home.z)
	ground.build(w, StandardMaterial3D.new(), StandardMaterial3D.new())
	driver.open_next()
	driver.count.time = Count.COUNT * 0.5
	var foot := driver.foot(w)
	_pose(ground, w, driver)
	var wave := _mark_of(Threat.Type.INSTANT)
	var timber := _mark_of(Threat.Type.LANE)
	var _a := _t.check("the wave has a mark before it breaks", wave != null)
	var _b := _t.check("the timber has a mark before it arrives", timber != null and timber.progress < 1.0)

	var wrong: Array[Vector3] = []
	var wet := 0
	var hit := 0
	var bare := 0
	var up_lane := 0
	var highest := 0.0
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var arrives := INF
	for i: int in 41:
		for k: int in 72:
			# Never on an edge itself.
			var rel := Vector3(-10.0 + i * 0.5 + 0.1, BALL_Y, -14.0 + k * 0.5 + 0.1)
			var at := foot + rel
			_strike(w, driver, at)
			var splashed := w.blows.has("water")
			wet += int(splashed)
			if splashed != (wave != null and wave.contains(at)):
				wrong.append(rel)
			if not w.blows.has("timber"):
				continue
			hit += 1
			# In the wave's own mark the place was marked as well, until the wave broke there.
			if wave != null and wave.contains(at):
				continue
			if timber != null and timber.contains(at):
				arrives = minf(arrives, w.blows["timber"])
				continue
			if rel.z > WAVE_FROM_M:
				up_lane += 1
				highest = maxf(highest, rel.z)
				continue
			bare += 1
			var gap := minf(timber.gap_to(at) if timber != null else INF, wave.gap_to(at) if wave != null else INF)
			if gap > worst:
				worst = gap
				worst_at = rel
	var _c := _t.check("the wave strikes exactly the places of its mark", wet > 0 and wrong.is_empty(),
			"%d struck, %d places differ, first %s" % [wet, wrong.size(), str(wrong.slice(0, 3))])
	var _d := _t.check("on the yard the timber strikes only marked places", hit > 0 and worst <= EDGE_M,
			"%d struck, %d unmarked, worst %.2f m outside at %s from the foot" % [hit, bare, worst, worst_at])
	var _open := _t.check("nor does it strike an unmarked place in the lane behind the wave", up_lane == 0,
			"%d places, from %.1f to %.1f m from the foot toward the gates" % [up_lane, WAVE_FROM_M, highest])
	var early := 0.0
	var full := 0.0
	if timber != null and arrives < INF:
		driver.timber = true
		driver.count.time = arrives - 0.2
		_pose(ground, w, driver)
		early = timber.progress
		driver.count.time = arrives
		_pose(ground, w, driver)
		full = timber.progress
	var _e := _t.check("its mark is full when it arrives, and not before", early < 1.0 and full >= 0.99,
			"%.2f full 0.2 s before, %.2f as it arrives" % [early, full])
	if timber != null:
		driver.count.time = Count.COUNT + Count.TIMBER_TIME * 0.7
		_pose(ground, w, driver)
		var said: Dictionary = timber.descriptor()
		var along: float = said.get("body_m", -1.0)
		var place: float = timber.center.z - driver.log_position(w).z
		var _f := _t.check("its mark knows where the timber rolls", absf(along - place) < 0.01, "%.2f m along, the timber at %.2f" % [along, place])
	ground.free()
	w.fleet.bus.free()
	w.free()


# One water over a ball that lies still at this place.
func _strike(w: Winch, driver: Driver, at: Vector3) -> void:
	w.blows.clear()
	w.fleet.ctx.player.at = at
	driver.open_next()
	while driver.count.time < Count.COUNT + Dam.TIMBER_TIME + DT:
		driver.step(w, DT)


func _pose(ground: Ground, w: Winch, driver: Driver) -> void:
	ground.pose(w, driver, driver.foot(w) - Vector3(w.home.x, 0.0, w.home.z), DT)


func _mark_of(type: int) -> Telegraph:
	for node: Node in get_nodes_in_group(Threat.GROUP):
		var mark := node as Telegraph
		if mark != null and not mark.is_queued_for_deletion() and mark.type == type:
			return mark
	return null


func _islands() -> void:
	for speed: float in [0.0, 16.0, 28.0]:
		var w := Mountain.new()
		root.add_child(w)
		var driver := Fight.new()
		driver.install(w)
		w.target.at = Vector3(0.0, 0.5, 480.0)
		w.target.state.velocity = Vector3.BACK * speed
		var ring := driver.drop(w)
		var centre := ring.center
		var _a := _t.check("%d m/s: the ring of the stone is not cut off by the lie of the ground" % speed, ring.tall)
		var worst := 0.0
		var seen := 0
		for k: int in ceili(Islands.BALLAST_WARN / DT) - 1:
			driver.tick(w)
			var stone := driver.stone()
			if stone.is_finite():
				seen += 1
				worst = maxf(worst, Vector2(stone.x - centre.x, stone.z - centre.z).length())
		var _b := _t.check("%d m/s: the stone hangs and falls over the middle of its ring" % speed,
				seen * DT > 2.0 and worst < BESIDE_M, "%.2f m beside at worst, seen %.2f s" % [worst, seen * DT])
		w.fleet.bus.free()
		w.free()
