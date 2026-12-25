extends SceneTree

# The Sinkhole's nests and smash points, in the real park.
# 1. Each nest's machine, hit hard, takes the nest out of the stage, and its kind with the last nest that stops it.
# 2. A ball at speed goes through a crust wall and the short cut's wall without slowing much.
# 3. A lamp post stops being a lamp when broken; the false one gets up and walks when the ball comes.
# 4. A planted fault for the speed and the lamp checks.

const Game := preload("res://src/game.gd")
const Director := preload("res://src/world/director.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const T := preload("res://tests/support/t.gd")
const Destructibles := preload("res://src/world/destructibles.gd")

const STAGE := 4
const NESTS := ["cinder_burrowers", "gallery_lamps", "drift_drill_crews", "barge_bore_crew",
	"roof_prop_crew", "lower_jaws", "hive_cells"]
const RAM_SPEED := 24.0
const KEEP := 0.8
const WALKER := "sink_false_lamp_3"

var _t := T.new("sink_smash_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await _until(func() -> bool: return _game.flow != null)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)

	for id: String in NESTS:
		await _check_nest(id)
	await _check_wall("sink_crust_east", -90.0)
	await _check_short_cut()
	await _check_lamp()
	await _check_walker()
	await _check_reap()
	_game.queue_free()
	await process_frame
	await process_frame
	quit(_t.verdict())


# A stage cleared before its models have joined the tree takes them with it.
func _check_reap() -> void:
	var row: Dictionary = {}
	for at: Dictionary in _game.ctx.terrain.map().park.destructible_rows:
		if at["id"] == "sink_lamp_1":
			row = at
	var built: Dictionary = SmashKits.rows([row], Callable(_game.ctx.terrain, "height"), true)[0]
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": [built]}, {})
	_t.check("its models are still waiting to join", built.visual.get_parent() == null and built.remains.get_parent() == null)
	pieces.prepare_reap()
	await process_frame
	await process_frame
	_t.check("clearing the stage frees the waiting models", not is_instance_valid(built.visual) and not is_instance_valid(built.remains))
	pieces.queue_free()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, ticks := 900) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _fresh() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(4)


func _dest() -> Node:
	return _game.ctx.destructibles


func _on_ground(x: float, z: float, lift := 1.05) -> Vector3:
	return Vector3(x, _game.ctx.terrain.height(x, z) + lift, z)


func _flat() -> float:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z).length()


func _strike(id: String) -> void:
	_dest().hit_piece(id, "ram", 1000.0, _dest().bounds_of(id).get_center(), Vector3.FORWARD, 14.0)


func _check_nest(id: String) -> void:
	await _fresh()
	var director = _game.world.director
	var row: Dictionary = director.home_row(id)
	if not _t.check("%s: the nest is in the park" % id, not row.is_empty()):
		return
	if row.get("dormant", false):
		director.activate_home(id)
	_game.world.host_home_body(id)
	await _ticks(2)
	_t.check("%s: it has a machine" % id, _dest().has_piece("camp_" + id))
	_t.check("%s: it is live" % id, director.home_live(id))
	_strike("camp_" + id)
	await _ticks(2)
	_t.check("%s: smashing the machine stops the nest" % id, not director.home_live(id))
	var at: Vector2 = director.home_post(row)["at"]
	# A kind stops with the last of the nests that stop it.
	if director.homes.any(func(home: Dictionary) -> bool: return home.enemy == row.enemy and home.stops_kind and not home.broken):
		_t.check("%s: %s still arrive from the other camp" % [id, row.enemy],
			director.request_arrivals(String(row.enemy), 1, at + Vector2(40.0, 0.0), Vector2.UP) == 1)
	elif row.get("stops_kind", false):
		_t.check("%s: no more %s arrive" % [id, row.enemy],
			director.request_arrivals(String(row.enemy), 1, at + Vector2(40.0, 0.0), Vector2.UP) == 0)


## Rolls the ball at a wall from 12 m out along `dir`; returns its speed before and lowest through.
func _ram(wall: Vector2, dir: Vector3) -> Dictionary:
	var from := wall - Vector2(dir.x, dir.z) * 12.0
	_game.player.reset_to(_on_ground(from.x, from.y), dir * RAM_SPEED)
	await _ticks(2)
	var before := _flat()
	var lowest := before
	for i in 60:
		await physics_frame
		lowest = minf(lowest, _flat())
	var past: Vector3 = _game.player.ball_position()
	return {"before": before, "lowest": lowest, "through": (Vector2(past.x, past.z) - wall).dot(Vector2(dir.x, dir.z))}


func _check_wall(id: String, face: float) -> void:
	await _fresh()
	var bounds: AABB = _dest().bounds_of(id)
	var at := bounds.get_center()
	var dir := -Vector3(sin(deg_to_rad(face)), 0.0, cos(deg_to_rad(face)))
	var got := await _ram(Vector2(at.x, at.z), dir)
	_t.check("%s: it breaks" % id, _dest().state_of(id) != "intact", _dest().state_of(id))
	_t.check("%s: the ball goes through" % id, got.through > 1.0, str(got))
	_t.check("%s: the ball keeps its speed" % id, got.lowest >= got.before * KEEP, str(got))
	print("MEASURE %s: speed %.1f, lowest %.1f" % [id, got.before, got.lowest])
	# Planted fault: the rock beside it does not break, so the same ram must fail the speed check.
	await _fresh()
	var jamb: AABB = _dest().bounds_of(id + "_jamb_w")
	var rock := Vector2(jamb.get_center().x, jamb.get_center().z)
	var across := Vector3(cos(deg_to_rad(face)), 0.0, -sin(deg_to_rad(face)))
	var stopped := await _ram(rock, across)
	_t.check("planted fault: ramming solid rock fails the speed check", not stopped.lowest >= stopped.before * KEEP, str(stopped))


func _check_short_cut() -> void:
	await _fresh()
	var spec: Dictionary = {}
	for row: Dictionary in _game.ctx.terrain.map().park.contraption_rows:
		if row["id"] == "sealed_crosscut":
			spec = row
	var turn := float(spec["turn"])
	var at := Vector2(float(spec["at"][0]), float(spec["at"][1]))
	var got := await _ram(at, Vector3(sin(turn), 0.0, cos(turn)))
	_t.check("short cut: the ball goes through the crust", got.through > 1.0, str(got))
	_t.check("short cut: the ball keeps its speed", got.lowest >= got.before * KEEP, str(got))
	print("MEASURE sealed_crosscut: speed %.1f, lowest %.1f" % [got.before, got.lowest])


func _lamps_lit() -> int:
	return get_nodes_in_group(SmashKits.LAMP_GROUP).size()


# The park's own lamp row, filled out with its model as a drawn park fills it.
func _check_lamp() -> void:
	var row: Dictionary = {}
	for at: Dictionary in _game.ctx.terrain.map().park.destructible_rows:
		if at["id"] == "sink_lamp_1":
			row = at
	if not _t.check("the first lamp is in the park", not row.is_empty()):
		return
	var before := _lamps_lit()
	var built: Dictionary = SmashKits.rows([row], Callable(_game.ctx.terrain, "height"), true)[0]
	root.add_child(built.visual)
	_t.check("a standing lamp post is a lamp", _lamps_lit() == before + 1)
	_t.check("planted fault: an unbroken post fails the dark check", not _lamps_lit() == before)
	built.on_break.call(built.id, built.at)
	_t.check("a broken lamp is dark", _lamps_lit() == before)
	built.visual.queue_free()
	built.remains.free()


func _walking() -> Node:
	for enemy in get_nodes_in_group("enemy"):
		if enemy.get_node_or_null(SmashKits.COSTUME) != null:
			return enemy
	return null


func _check_walker() -> void:
	await _fresh()
	_game.ctx.calm = false
	_game.player.reset_to(_on_ground(0.0, -80.0), Vector3.ZERO)
	await _ticks(40)
	_t.check("the false lamp stays put while the ball is far", _walking() == null)
	_game.player.reset_to(_on_ground(8.0, -40.0), Vector3.ZERO)
	_t.check("it gets up when the ball comes near", await _until(func() -> bool: return _walking() != null, 120))
	var walker := _walking()
	if walker != null:
		_t.check("it is a lamp swarm", String(walker.get("kind")) == "lamp_swarm")
		var bsize := float(walker.get("body_size"))
		var is_lead := bool(walker.get("leads_pack")) or walker.has_meta("pack_lead")
		var worn := walker.get_node_or_null(SmashKits.COSTUME) as Node3D
		var worn_y := worn.global_position.y if worn != null else INF
		var worn_s := worn.global_basis.get_scale().y if worn != null else 0.0
		_t.check("the waking false lamp stays plain size with no crown", is_equal_approx(bsize, 1.0) and not is_lead,
			"body_size=%.3f leads_pack=%s" % [bsize, str(is_lead)])
		_t.check("its lamp costume keeps unscaled height", is_equal_approx(worn_s, 1.0),
			"worn_scale=%.3f worn_y=%.3f" % [worn_s, worn_y])
		print("MEASURE walker: kind=%s body_size=%.3f leads_pack=%s worn_y=%.3f worn_scale=%.3f" % [
			String(walker.get("kind")), bsize, str(is_lead), worn_y, worn_s
		])
	_game.ctx.calm = true
