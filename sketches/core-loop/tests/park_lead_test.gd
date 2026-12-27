# smoke: fixed-fps=60 timeout=300s
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Objectives := preload("res://src/core/objectives.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const GuardRows := preload("res://src/world/guard_rows.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const T := preload("res://tests/support/t.gd")

# The goal lamp in the six parks as they are built (src/world/park_lead.gd; the choice itself is unit/park_first_case).
# From the arrival it stands on something of the park, or on the stop that leads round the rock to it, never on the
# Warden, and the goal line names the same thing. A finished thing hands over to the next, a Warden near by takes the
# lamp, and his fight ends it. `--seed=N` begins another run: what a park has to offer is drawn anew.
#
# PLANT --plant-no-lead -> [park_pit: the lamp shows the park first]
# PLANT --plant-short-reach -> [park_islands: from the guard the lamp goes straight to the outpost]
# PLANT --plant-two-leaders -> [an untouched job of two parts leaves the lamp alone]
# PLANT --plant-side-line -> [park_sinkhole: with the lamp on the Warden no place beside the road takes the goal line]
# PLANT --plant-back-wall -> [park_islands: no cache shows the road its back]

const ARRIVES_S := 2.0
# Posts for parks that have no guard of their own yet: the first thing there, and from it the lamp goes straight on to
# the outpost.
const GUARDS := {
	"park_pit": {"id": "try_guard", "enemy": "plated_brute", "at": [-36, -325], "wears": "missing_half"},
	"park_islands": {"id": "try_guard", "enemy": "plated_brute", "at": [-30, -445], "wears": "missing_half"},
}

var _t := T.new("park_lead_test")
var _game


func _initialize() -> void:
	if not _t.refused:
		_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			_game.ctx.run.run_seed_override = int(arg.trim_prefix("--seed="))
			_game.ctx.rng.seed = int(arg.trim_prefix("--seed="))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	if T.plant_active("--plant-no-lead"):
		_game.world.park_lead.set_physics_process(false)
	var handed_over := false
	for stage in range(1, ParkDefs.COUNT + 1):
		var map_id := String(ParkDefs.of(stage).get("map", ""))
		if LockRows.park_first(map_id).is_empty():
			continue
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		if GUARDS.has(map_id):
			await _guard_first(map_id)
			_game.flow.enter_stage(stage, Vector3.ZERO, false)
		await _arrival(map_id)
		await _only_his(map_id)
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		await _hold(_game.player.shown_position(), ARRIVES_S)
		if not handed_over and _game.world.park_lead.leading().get("site") != null and _game.ctx.terrain.map().goal_stops.is_empty():
			handed_over = true
			await _handing_over()
	await _two_parts()
	_t.check("one park begins with a site on an open road", handed_over)
	_game.queue_free()
	quit(_t.verdict())


func _hold(at: Vector3, seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		_game.player.reset_to(at)
		await physics_frame


func _guard_first(map_id: String) -> void:
	if T.plant_active("--plant-short-reach"):
		_game.world.park_lead.begin(map_id, LockRows.PARK_FIRST)
	if GuardRows.of(map_id).is_empty():
		_game.world.host_work(PartGuard, GUARDS[map_id])
	await _hold(_game.player.shown_position(), ARRIVES_S)
	var lead: Dictionary = _game.world.park_lead.leading()
	print("%s: %s at %s, %.0f m along the road" % [map_id, lead.get("kind"), lead.get("at"), lead.get("road", INF)])
	if not _t.check(map_id + ": its guard is the first thing shown", lead.get("kind", "") == "guard" and _lamp().is_equal_approx(lead.at), str(lead)):
		return
	await _hold(lead.at + Vector3.UP * 30.0, 0.3)
	_game.world.guards()[0].state = PartGuard.TAKEN
	await _hold(lead.at + Vector3.UP * 30.0, 0.3)
	_t.eq(map_id + ": from the guard the lamp goes straight to the outpost", _game.world.park_lead.leading().get("kind", ""), "enemy_camp")


# Wins an outpost: the ball wakes its crew, the crew falls and its machine breaks.
func _win(site) -> void:
	for i in 40:
		await _hold(site.global_position + Vector3.UP * 1.2, 0.2)
		for foe in site.pack:
			if is_instance_valid(foe) and not foe.is_dead():
				foe.take_damage(100000.0)
		# An outpost is won once its machine is broken as well.
		var pieces = _game.world.activities.camp_machines()
		if site.started and pieces.has_piece(site.camp_piece_id) and pieces.state_of(site.camp_piece_id) == "intact":
			pieces.hit_piece(site.camp_piece_id, "ram", 200.0, site.global_position, Vector3.FORWARD, 18.0, false, "ram")
		if site.done:
			break
	_t.check("the outpost can be won", site.done)
	await _hold(site.global_position + Vector3.UP * 30.0, 0.3)


# A job of two parts, wherever the draw has one. Untouched it has no marks; half done it leads, and the goal line and
# the lamp name its other half; whole, the park's next thing or the Warden follows.
func _two_parts() -> void:
	var seen := 0
	for stage in range(1, ParkDefs.COUNT + 1):
		var map_id := String(ParkDefs.of(stage).get("map", ""))
		for draw in 2:
			var needs: Array = LockRows.job(map_id, draw).get("needs", [])
			if needs.size() != 2 or LockRows.park_first(map_id).is_empty():
				continue
			seen += 1
			_game.run.run_seed_override = draw
			_game.run.run_seed = draw
			_game.flow.enter_stage(stage, Vector3.ZERO, false)
			await _two_parts_in(map_id + " ", needs)
	_t.check("a park has a job of two parts", seen > 0)


func _two_parts_in(tag: String, needs: Array) -> void:
	var gate = _game.world.locks
	await _hold(_game.player.shown_position(), ARRIVES_S)
	if T.plant_active("--plant-two-leaders"):
		_game.flow.lead_to(_game.flow.goal_stop(), false)
	_t.check(tag + "has both parts open", gate.open_part().get("step", 0) == 1)
	_t.eq("an untouched job of two parts leaves the lamp alone", _job_marks().size(), 0)
	_one_place(tag + "untouched: ")
	var first: Dictionary = gate.open_part()
	for site in _game.world.activities.sites:
		if site.id == first.kind:
			site.done = true
	_game.events.activity_done.emit(first.kind, first.at)
	await _hold(_game.player.shown_position(), 0.3)
	var second: Dictionary = gate.open_part()
	_t.eq(tag + "half done, its other half is left", [second.get("kind"), second.get("step")], [needs[1], 2])
	_t.check(tag + "the lamp stands on it, or on the stop before it", _leads_to(second.at), str(_lamp()))
	_t.eq(tag + "its own mark is back", _job_marks().size(), 1)
	_t.check(tag + "the crew's word about it is due", not LoreRows.job_handoff(first.kind, second).is_empty())
	_one_place(tag + "half done: ")
	_game.events.activity_done.emit(second.kind, second.at)
	for site in _game.world.activities.sites:
		if site.id == second.kind:
			site.done = true
	await _hold(_game.player.shown_position(), 0.3)
	_t.check(tag + "whole, it leads no more", _job_marks().is_empty() and String(_game.world.park_lead.leading().get("key", "")) != "part:" + String(second.kind))
	_one_place(tag + "whole: ")


func _job_marks() -> Array:
	return _game.hud.edge_markers.targets().filter(func(target): return target.has("job_step"))


# The lamp and the goal line name the same place.
func _one_place(tag: String) -> void:
	var lead: Dictionary = _game.world.park_lead.leading()
	var reading: Dictionary = _game.hud.objective_reading()
	var same: bool = reading.id != "park_first" if lead.is_empty() else reading.id == "park_first" and reading.words == Objectives.lead_words(lead.kind)
	var lamp := _lamp()
	var on_it: bool = not _game.flow.goal_stop().is_finite() or lamp.is_equal_approx(_game.flow.goal_stop()) if lead.is_empty() else _leads_to(lead.at)
	_t.check(tag + "the lamp and the goal line name one place", same and on_it, "%s, %s, lamp %s" % [lead, reading.words, lamp])


# The lamp is on this place, or on one of the park's stops.
func _leads_to(at: Vector3) -> bool:
	var lamp := _lamp()
	var stops: Array = LockRows.park_first(String(_game.ctx.stages.of(_game.run.stage).map)).get("stops", _game.ctx.terrain.map().goal_stops)
	var on_stop: bool = stops.any(func(row): return Vector2(lamp.x, lamp.z).distance_to(Vector2(row["at"][0], row["at"][1])) < 0.5)
	return lamp.is_equal_approx(at) or on_stop


# Where the lamp on the screen stands: the one mark of the goal.
func _lamp() -> Vector3:
	var goals: Array = _game.hud.edge_markers.targets().filter(func(target): return target.kind == "warden_engaged")
	return goals[0].at if goals.size() == 1 else Vector3.INF


func _arrival(map_id: String) -> void:
	await _hold(_game.player.shown_position(), ARRIVES_S)
	var lead: Dictionary = _game.world.park_lead.leading()
	if not _t.check(map_id + ": the lamp shows the park first", not lead.is_empty()):
		return
	print("%s: %s at %s, %.0f m along the road" % [map_id, lead.kind, lead.at.round(), lead.road])
	_t.check(map_id + ": the lamp stands there, or on the stop before it", _leads_to(lead.at), str(_lamp()))
	var reading: Dictionary = _game.hud.objective_reading()
	_t.eq(map_id + ": the goal line names it", [reading.id, String(reading.words).is_empty()], ["park_first", false])
	var backward := []
	for site in _game.world.activities.on_offer():
		if site.wall != null and T.plant_active("--plant-back-wall"):
			site.rotate_y(PI)
	for offer in _game.world.park_lead.offers():
		if offer.kind == "cracked_cache":
			var way: Vector3 = _game.ctx.terrain.spawn_point(_game.run.stage) - offer.at
			if way.slide(Vector3.UP).normalized().dot(offer.site.global_basis.z) < -0.5:
				backward.append(offer.key)
	_t.eq(map_id + ": no cache shows the road its back", backward, [])


# The lamp has gone on to the Warden. The ball rolls past what the park still has, also what the lamp never shows.
func _only_his(map_id: String) -> void:
	var park_lead = _game.world.park_lead
	var row: Dictionary = LockRows.park_first(map_id)
	row.merge({"most": 0, "stops": []}, true)
	park_lead.begin(map_id, {} if T.plant_active("--plant-side-line") else row)
	var places: Array = _game.world.activities.sites.filter(func(site): return site.id in ["enemy_camp", "cracked_cache"])
	var took := []
	for site in places:
		# As after the ball has come near it: its crew is awake, or its box stands ready.
		site.started = true
		await _hold(site.global_position + Vector3(0.0, 30.0, 0.0), 0.3)
		var reading: Dictionary = _game.hud.objective_reading()
		if reading.id == "find_activity":
			took.append("%s: %s" % [site.given_id, reading.words])
	_t.eq(map_id + ": with the lamp on the Warden no place beside the road takes the goal line", took, [])


func _handing_over() -> void:
	var park_lead = _game.world.park_lead
	var first: Dictionary = park_lead.leading()
	await _hold(first.at + Vector3(0.0, 30.0, -40.0), 0.3)
	_t.eq("rolling up to it changes nothing", park_lead.leading().get("key", ""), first.key)
	await _win(first.site)
	_t.eq("once it is won the lamp and the goal line ask for its prize",
		[park_lead.leading().get("kind", ""), park_lead.leading().get("key", ""), _game.hud.objective_reading().words], ["prize", first.key, Objectives.lead_words("prize")])
	first.site.pickup_taken = true
	await _hold(first.at + Vector3(0.0, 30.0, 0.0), 0.3)
	_t.check("once the prize is taken the lamp leaves it", park_lead.leading().get("key", "") != first.key)
	var warden: Vector3 = _game.flow.warden.global_position
	await _hold(warden + Vector3(0.0, 40.0, -180.0), 0.3)
	_t.check("near the Warden the lamp is his", park_lead.leading().is_empty() and not _game.flow.goal_stop().is_finite())
	_t.eq("and so is the goal line", _game.hud.objective_reading().id, "find_warden")
	await _hold(first.at + Vector3(0.0, 30.0, -200.0), 0.5)
	_t.check("and stays his when the ball rolls away again", park_lead.leading().is_empty() and not _game.flow.goal_stop().is_finite())
	_game.flow.retry_stage()
	await _hold(_game.player.shown_position(), ARRIVES_S)
	_t.check("a park tried again shows itself first again", not park_lead.leading().is_empty())
	_game.events.enemy_struck.emit(_game.flow.warden, "ram", 1.0)
	await _hold(_game.player.shown_position(), 0.3)
	_t.check("once his fight has begun nothing else is shown", not _game.flow.goal_stop().is_finite() and _game.hud.objective_reading().id != "park_first")
