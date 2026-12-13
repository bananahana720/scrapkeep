# smoke: solo timeout=300s (waits on the overlay workers)
extends SceneTree

# A changed footprint invalidates the plan. Unrelated terrain elsewhere should not.
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const EventGround := preload("res://src/world/events/event_ground.gd")

const SETTLE_TICKS := 30

var _game
var _t := T.new("event_overlays_planned_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SimClock.ticks = true
	seed(11)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await physics_frame
	await physics_frame
	_game.run.run_seed_override = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in SETTLE_TICKS:
		await physics_frame
	var world = _game.world
	_t.check("the run is on park stage 1", _game.flow.stage() == 1, "stage %d" % _game.flow.stage())
	for family in ["ancient", "industrial", "fleet"]:
		_check_family(world, family)
	_game.queue_free()
	await physics_frame
	quit(_t.verdict())


func _check_family(world, family: String) -> void:
	var handler = world.event_families.get(family)
	if not _t.check("%s: a handler on stage 1" % family, handler != null):
		return
	var plan: Dictionary = handler._plan
	EventGround.settle_overlays(plan)
	var rows: Array = world.terrain.map().park.event_rows.filter(func(row): return row.family == family and (family == "fleet" or String(row.get("effect", {}).get("swap", "")) != ""))
	_t.check("%s: the stage has a surface" % family, not rows.is_empty())
	for row in rows:
		var id := String(row.id)
		_t.check("%s %s: its ground is planned" % [family, row.id], plan.get("out", {}).has(id), str(plan.get("out", {}).keys()))
		if not plan.get("out", {}).has(id):
			continue
		var site: Dictionary = handler._site(row) if handler.has_method("_site") else handler._sites[row.site]
		var at := Vector3(float(site.at[0]), 0.0, float(site.at[1]))
		var geometry: Dictionary
		var live: EventGround.Surface
		if family == "fleet":
			var size: Array = row.effect.footprint_m
			var half := Vector2(size[0], size[1]) * 0.5
			geometry = {"at": at, "yaw": deg_to_rad(float(site.yaw_deg)), "half": half}
			live = EventGround.project_surface(world, geometry, [[-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]])
		else:
			geometry = handler._geometry(site, at)
			live = EventGround.overlay_surface(world, row.kind, geometry)
		_t.check("%s %s: the planned surface equals a live projection" % [family, row.id], plan.out[id].vertices == live.vertices,
			"%d vs %d vertices" % [plan.out[id].vertices.size(), live.vertices.size()])
		var terrain = world.terrain
		terrain.overlays.append("some_overlay")
		_t.check("%s %s: with an overlay down the plan is not handed out" % [family, row.id], EventGround.planned_overlay(world, plan, id).is_empty())
		terrain.overlays.erase("some_overlay")
		var other := plan.duplicate()
		other.stage = plan.stage + 1
		_t.check("%s %s: nor on another stage" % [family, row.id], EventGround.planned_overlay(world, other, id).is_empty())
		var prepared := EventGround.planned_overlay(world, plan, id)
		_t.check("%s %s: on the ground as planned it is handed out, its mesh built" % [family, row.id],
			prepared.get("surface") == plan.out[id] and plan.out[id].mesh != null)
		if family == "fleet":
			handler.handle("telegraph", row, {})
			var ship: MeshInstance3D = handler.active[id].mark.get_node("Vessel")
			_t.check("%s uses the projected mesh without rebuilding it" % id, ship.mesh == prepared.surface.mesh)
			handler.handle("end", row, {})
			terrain.overlays.append("some_overlay")
			handler.handle("telegraph", row, {})
			ship = handler.active[id].mark.get_node("Vessel")
			_t.check("%s checks the new ground before calling it clear" % id, ship.mesh != prepared.surface.mesh)
			handler.handle("end", row, {})
			terrain.overlays.erase("some_overlay")
			continue
		var record := {"site": site, "at": geometry.at, "overlay": null, "geometry": geometry}
		EventGround.prepare_overlay(world, handler, row, record, Callable(), prepared)
		var body: Node = record.overlay
		_t.check("%s %s: the swap body uses the planned mesh" % [family, row.id],
			body != null and body.get_child(0).mesh == plan.out[id].mesh)
		# An overlay down counts only where its footprint (where overlay_height answers) meets the
		# swap's rectangle: the dam's boiler lands with the toe vents' lip down across the dam.
		var overlay_map = world.terrain.map()
		overlay_map.profiles["far_after"] = {"site": {"at": [site.at[0] + 5000.0, site.at[1]], "size": [4.0, 2.0, 4.0], "yaw_deg": 0.0}}
		terrain.overlays.append("far_after")
		_t.check("%s %s: with an overlay down away from it the plan is still handed out" % [family, row.id],
			EventGround.planned_overlay(world, plan, id).get("surface") == plan.out[id])
		terrain.overlays.append(id + "_after")
		_t.check("%s %s: with one down across its own ground it is not" % [family, row.id], EventGround.planned_overlay(world, plan, id).is_empty())
		terrain.overlays.erase(id + "_after")
		terrain.overlays.erase("far_after")
		overlay_map.profiles.erase("far_after")
