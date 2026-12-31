# smoke: fixed-fps=60 timeout=600s
extends SceneTree
# guards: src/core/park_first.gd has_left
# guards: src/world/park_lead.gd _offer _key

const Continued := preload("res://tests/support/continued_run.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Objectives := preload("res://src/core/objectives.gd")
const T := preload("res://tests/support/t.gd")

# The goal lamp and the goal line name the same goal, in every park:
# - An outpost the lamp has led to and left does not take the line, though it is begun.
# - A run closed between winning an outpost and taking its part: after Continue the lamp and the line lead to that part
#   first, and leave it once it is taken.
#
# PLANT --plant-side-line -> [park_crown: an outpost the lamp has left does not take the line]
# PLANT --plant-forgets-the-part -> [park_dam: after Continue the lamp leads to the part]

const PARKS := 6

var _t := T.new("goal_continue_test")
var _c


func _initialize() -> void:
	if _t.refused:
		return
	_c = Continued.new(self, "goal_continue_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for stage in range(1, PARKS + 1):
		await _park(stage)
	_c.close()
	quit(_t.verdict())


func _park(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	var tag := "%s: " % game.ctx.terrain.map().park.map
	var camp = _c.site("enemy_camp")
	if not _t.check(tag + "(premise) it has an outpost", camp != null):
		return
	await _line_follows_lamp(tag, camp)
	game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	camp = _c.site("enemy_camp")
	await _win(camp)
	if not _t.check(tag + "(premise) the outpost is won and its part lies there", camp.done and is_instance_valid(camp.pickup)):
		return
	var id: String = camp.given_id
	game.flow.keep_now()
	_t.check(tag + "Continue goes on", await _c.again())
	game = _c.game
	await _c.built()
	await _c.ticks(Engine.physics_ticks_per_second)
	if T.plant_active("--plant-forgets-the-part"):
		game.world.park_lead.begin(game.ctx.terrain.map().park.map, {})
	var lead: Dictionary = game.world.park_lead.leading()
	var part = _site(id)
	_t.check(tag + "after Continue the lamp leads to the part", lead.get("kind", "") == "prize" and lead.site == part, str(lead))
	_t.eq(tag + "and the line names it", game.hud.objective_reading().words, Objectives.lead_words("prize"))
	await _c.roll_to(part.pickup.global_position, Engine.physics_ticks_per_second / 2)
	_t.check(tag + "once it is taken the lamp leaves it", part.pickup_taken and game.world.park_lead.leading().get("site") != part)


# The lamp leads to the outpost, the ball rolls past it and the crew wakes: the lamp goes on to the Warden, and so does
# the line.
func _line_follows_lamp(tag: String, camp) -> void:
	var game = _c.game
	var lead = game.world.park_lead
	var map_id: String = game.ctx.terrain.map().park.map
	var row: Dictionary = LockRows.park_first(map_id)
	row.merge({"most": 1}, true)
	camp.started = true
	game.world.activities.set_physics_process(false)
	var shown := await _somewhere_near(camp, func() -> bool: return lead.leading().get("site") == camp, func() -> void: lead.begin(map_id, row), [70.0, 110.0, 160.0], 0.75)
	var passed := await _somewhere_near(camp, func() -> bool: return lead.leading().is_empty(), Callable(), [160.0, 220.0, 300.0], LockRows.PARK_FIRST.pass_s + 0.25, row.pass_m)
	_t.check(tag + "(premise) the lamp led to the outpost and left it", shown and passed)
	# Begun as well: one whose crew only woke never takes the line.
	camp.crew_left = true
	if T.plant_active("--plant-side-line"):
		lead.begin(map_id, {})
	await _c.roll_to(camp.global_position + Vector3(10.0, 1.2, 0.0), Engine.physics_ticks_per_second / 2)
	_t.eq(tag + "an outpost the lamp has left does not take the line", game.hud.objective_reading().id, "find_warden")
	game.world.activities.set_physics_process(true)


# Stands the ball here and there around the outpost, so long at each place, until it is so. Places that do not lie
# `past` metres of road beyond it are left out. A pass lasts `pass_s` and one look more.
func _somewhere_near(camp, so: Callable, before: Callable, rings: Array, seconds: float, past := -INF) -> bool:
	@warning_ignore("unsafe_method_access")
	var to_warden: Vector3 = (_c.game.flow.warden.global_position - camp.global_position).slide(Vector3.UP).normalized()
	var acts: Variant = _c.game.world.activities
	@warning_ignore("unsafe_method_access")
	var graph: Variant = acts.shared_graph(acts.graph_path(_c.game.ctx.terrain.map().park.map))
	@warning_ignore("unsafe_method_access")
	var camp_left: float = graph.d_landmark(Vector2(camp.global_position.x, camp.global_position.z))
	for metres: float in rings:
		for k in 12:
			if before.is_valid():
				before.call()
			var at: Vector3 = camp.global_position + to_warden.rotated(Vector3.UP, TAU * k / 12.0) * metres
			@warning_ignore("unsafe_method_access")
			if graph.d_landmark(Vector2(at.x, at.z)) >= camp_left - past:
				continue
			var spot: Vector3 = _c.game.ctx.terrain.drop_point(at.x, at.z, 1.2)
			for i in ceili(seconds * Engine.physics_ticks_per_second):
				await _c.roll_to(spot, 1)
			if so.call():
				return true
	return false


# Its crew falls and its machine breaks.
func _win(camp) -> void:
	var pieces = _c.game.world.activities.camp_machines()
	# In its ring, out of the way of the door its crew comes through, and too far off for its part to come by itself.
	var back: Vector3 = -camp.crew_forward if camp.crew_forward != Vector3.ZERO else Vector3.BACK
	var behind: Vector3 = camp.global_position + back * (float(camp.rule.ring) + float(camp.rule.comes_m)) * 0.5
	var beside: Vector3 = _c.game.ctx.terrain.drop_point(behind.x, behind.z, 1.2)
	for i in 60:
		await _c.roll_to(beside, 12)
		for foe in camp.pack:
			if is_instance_valid(foe) and not foe.is_dead():
				foe.take_damage(100000.0)
		if camp.started and pieces.has_piece(camp.camp_piece_id) and pieces.state_of(camp.camp_piece_id) == "intact":
			pieces.hit_piece(camp.camp_piece_id, "ram", 200.0, camp.global_position, Vector3.FORWARD, 18.0, false, "ram")
		if camp.done:
			return


func _site(id: String):
	for site in _c.game.world.activities.sites:
		if site.given_id == id:
			return site
	return null
