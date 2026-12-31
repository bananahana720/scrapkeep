# smoke: solo timeout=1500s fixed-fps=60
extends SceneTree
# guards: src/combat/way_out.gd ground_ahead _ground_after pick
# The arrow that shows the way out of a mark leads over no drop, in the six real parks at 60, 90 and 120 Hz. A ball lies
# still close to an edge with four line cutters round it. As soon as one of them marks the ground, the ball boosts along
# the arrow. It must not fall, and the ground along the arrow must go on for as far as a boost throws the ball. Where the
# test's own rays find no such heading at all, the case is counted apart and nothing is asked of it.
# --stages=, --rates= and --back= pick some of it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 4, 5, 6]
const RATES := [60, 90, 120]
const BACKS := [3.0, 5.0]
const PLACES := 4
const TURNS := 4
const APART_M := 14.0
const PACK_M := 7.0
const FAR_M := 28.0
const FALL_M := 4.0
const HEADINGS := 16

var _t := T.new("way_out_drop_test")
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _some(key: String, all: Array) -> Array:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--%s=" % key):
			return Array(word.get_slice("=", 1).split(",")).map(func(s: String) -> float: return float(s))
	return all


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for stage in _some("stages", STAGES):
		Engine.physics_ticks_per_second = 90
		_game.ctx.calm = true
		for part: Node in [_game.world, _game.presentation, _game.hud]:
			part.process_mode = Node.PROCESS_MODE_INHERIT
		_game.flow.enter_stage(int(stage), Vector3.ZERO, false)
		for i in 10:
			await physics_frame
		_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
		_game.world.process_mode = Node.PROCESS_MODE_DISABLED
		_game.presentation.process_mode = Node.PROCESS_MODE_DISABLED
		_game.hud.process_mode = Node.PROCESS_MODE_DISABLED
		for back: float in _some("back", BACKS):
			var places := _edges(int(stage), back)
			for hz in _some("rates", RATES):
				Engine.physics_ticks_per_second = int(hz)
				var sum := {"arrows": 0, "no_arrow": 0, "leads_over": 0, "fell": 0, "no_good_heading": 0, "fell_there": 0}
				for place: Dictionary in places:
					for turn in TURNS:
						await _case(place, TAU * turn / TURNS, int(hz), sum)
				_t.check("stage %d, %d Hz: the pilot is still in play" % [int(stage), int(hz)], _game.flow.in_play())
				var where := "stage %d, %.0f m from the edge, %d Hz" % [int(stage), back, int(hz)]
				print("ROW %s: %d edges %s" % [where, places.size(), sum])
				if not places.is_empty():
					_t.check(where + ": marks show an arrow", sum.arrows > 0, str(sum))
					_t.eq(where + ": no arrow leads over a drop", sum.leads_over, 0)
					_t.eq(where + ": no ball that boosts along it falls", sum.fell, 0)
	_game.free()
	quit(_t.verdict())


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _game.player.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, 1, [_game.player.active_body().get_rid()]))


func _floor(at: Vector3) -> float:
	var hit := _ray(at + Vector3.UP * 1.5, at + Vector3.DOWN * FALL_M)
	return INF if hit.is_empty() else float(hit.position.y)


# {"ground": metres until the ground falls away, "wall": metres until a wall} along `way`, each no more than `most`.
# Ground that lies FALL_M lower than `steep` metres before has fallen away.
func _along(at: Vector3, way: Vector3, most: float, steep := 4) -> Dictionary:
	var foot := at
	var heights: Array[float] = [at.y]
	for m in range(1, int(most) + 1):
		var next := Vector3(at.x + way.x * m, foot.y, at.z + way.z * m)
		if not _ray(foot + Vector3.UP * 0.8, next + Vector3.UP * 0.8).is_empty():
			return {"ground": most, "wall": float(m)}
		var y := _floor(next)
		if y == INF or y < heights[maxi(0, m - steep)] - FALL_M:
			return {"ground": float(m), "wall": most}
		heights.append(y)
		next.y = y
		foot = next
	return {"ground": most, "wall": most}


func _edges(stage: int, back: float) -> Array:
	var land = _game.ctx.terrain
	var start: Vector3 = land.spawn_point(stage)
	var spots := []
	for x in range(-240, 241, 3):
		for z in range(-240, 241, 3):
			spots.append(Vector2(start.x + x, start.z + z))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + stage
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Vector2 = spots[i]
		spots[i] = spots[j]
		spots[j] = held
	var out := []
	for spot: Vector2 in spots:
		if out.size() == PLACES:
			break
		if out.any(func(p: Dictionary) -> bool: return Vector2(p.at.x, p.at.z).distance_to(spot) < APART_M):
			continue
		var at := Vector3(spot.x, land.height(spot.x, spot.y), spot.y)
		var hit := _ray(at + Vector3.UP * 1.5, at + Vector3.DOWN * 1.5)
		if hit.is_empty() or hit.normal.y < 0.95 or not _ray(at + Vector3.UP * 1.5, at + Vector3.UP * 8.0).is_empty():
			continue
		at.y = hit.position.y
		for i in 8:
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / 8.0)
			var ahead := _along(at, way, back + 4.0)
			if absf(ahead.ground - back) < 0.6 and _along(at, -way, 12.0) == {"ground": 12.0, "wall": 12.0}:
				out.append({"at": at, "over": way})
				break
	return out


func _case(place: Dictionary, turn: float, hz: int, sum: Dictionary) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	AttackBudget.reset_tree(self)
	_game.run.set_max_hp(1.0e6)
	_source.hold = {}
	var at: Vector3 = place.at + Vector3.UP * (Tuning.RADIUS + 0.05)
	for k in 4:
		var spot: Vector3 = place.at + Vector3.BACK.rotated(Vector3.UP, turn + (k - 1.5) * 0.75) * PACK_M
		var y := _floor(spot)
		if y == INF or absf(y - place.at.y) > 2.5:
			continue
		var unit = _game.combat.spawn_enemy("line_cutter", Vector3(spot.x, y + 1.6, spot.z), "", Vector3.INF, 1.0e4)
		for link in unit.hit_player.get_connections():
			unit.hit_player.disconnect(link.callable)
	_game.ctx.calm = false
	var way := Vector3.ZERO
	for i in int(hz * 5.0):
		_game.player.reset_to(at)
		await physics_frame
		way = _game.combat.near_miss.escape().get("dir", Vector3.ZERO)
		if way != Vector3.ZERO and i > hz:
			break
	if way == Vector3.ZERO:
		sum.no_arrow += 1
		return
	for i in int(hz * 0.3):
		_game.player.reset_to(at)
		await physics_frame
		way = _game.combat.near_miss.escape().get("dir", way)
	sum.arrows += 1
	var out_m: float = _game.combat.near_miss.escape().get("metres", 6.0)
	var good := false
	for i in HEADINGS:
		var seen := _along(place.at, Vector3.BACK.rotated(Vector3.UP, TAU * i / HEADINGS), FAR_M + 2.0, 8)
		good = good or (seen.ground == FAR_M + 2.0 and seen.wall > out_m + 2.0)
	var leads: bool = _along(place.at, way, FAR_M).ground < FAR_M
	_game.camera.yaw = PI - atan2(-way.x, way.z)
	_source.hold = {"move": Vector2(0, 1)}
	_source.press = {"boost_pressed": true}
	var from := at.y
	var fell := false
	for i in int(hz * 1.2):
		await physics_frame
		if i == int(hz * 0.5):
			_source.hold = {}
		if _game.player.state.grounded:
			from = _game.player.ball_position().y
		fell = fell or from - _game.player.ball_position().y > FALL_M
	_source.hold = {}
	if good:
		sum.leads_over += int(leads)
		sum.fell += int(fell)
		if leads or fell:
			print("CASE at %s over %s turn %.1f: way %s leads %s fell %s" % [place.at.snappedf(0.1), place.over.snappedf(0.1), turn, way.snappedf(0.01), leads, fell])
	else:
		sum.no_good_heading += 1
		sum.fell_there += int(fell)
