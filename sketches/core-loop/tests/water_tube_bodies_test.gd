extends SceneTree
# smoke: solo fixed-fps=60 timeout=360s

# Nothing solid stands inside a water tube: in the running game, once a park with tubes is whole, a ball-sized feeler
# goes down every bore and meets no body but the tube's own. Whatever moves by itself (enemies, loose pieces) is let pass.
# A fault is named by park, tube, metres down it and the body that stands there. water_tube_ground_test.gd asks the
# same of the baked ground, which this one sees only where it has a body.
# Planted: a rock hung in the middle of each tube is found, at its place and by its name.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parks := preload("res://src/core/park_defs.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const T := preload("res://tests/support/t.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const WonRun := preload("res://tests/support/won_run.gd")

const FEELER_R := 0.9
# Clear of the bore's wall, so what only leans on the outside of the tube is not met.
const CLEAR_M := 0.3
const ROUND := 16
const PLANT := "PlantedRock"

var _t := T.new("water_tube_bodies_test")
var _game
var _feeler := PhysicsShapeQueryParameters3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	if not _t.check("the game loads", await WonRun.until(_game, func(): return _game.flow != null and _game.gameplay_ready())):
		quit(_t.verdict())
		return
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	var ball := SphereShape3D.new()
	ball.radius = FEELER_R
	_feeler.shape = ball
	_feeler.collision_mask = _game.player.body().collision_mask
	var tubes := 0
	for def: Dictionary in Parks.DEFS:
		var rows: Array = _rows(def["map"])
		if rows.is_empty():
			continue
		_game.flow.enter_stage(def["stage"], Vector3.ZERO, false)
		_game.run.set_max_hp(99999.0)
		if not _t.check("%s is built" % def["map"], await WonRun.until(_game, _whole.bind(def["stage"]))):
			continue
		await WonRun.frames(_game, 30)
		var built: Array = _game.world.contraptions[def["stage"]].tubes.map(func(item): return item["tube"])
		_t.eq("%s has all its tubes" % def["map"], built.size(), rows.size())
		for tube in built:
			tubes += 1
			await _look(def["map"], tube)
	_t.check("there are water tubes", tubes > 0, str(tubes))
	_game.free()
	quit(_t.verdict())


static func _rows(map_id: String) -> Array:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
	return park.get("contraption_rows", []).filter(func(row: Dictionary) -> bool: return row["kind"] == WaterTube.KIND)


func _whole(stage: int) -> bool:
	var world = _game.world
	var show = _game.presentation
	var parts := [world.activities, world.interact, world.rescue, world.contraptions.get(stage), show.work_machines, show.set_dressing, show.park_props]
	return parts.all(func(part): return part != null and part.is_built()) and SpillwayScenery.is_park_built(_game.ctx.terrain.geometry_root(stage))


func _look(map_id: String, tube) -> void:
	var name := "%s, %s" % [map_id, tube.name]
	var found := _inside(tube)
	_t.check("%s: nothing solid in the bore" % name, found.is_empty(), _said(found))
	var middle: float = roundf(tube.course.total * 0.5)
	var rock := StaticBody3D.new()
	rock.name = PLANT
	rock.collision_layer = _feeler.collision_mask
	var holder := CollisionShape3D.new()
	holder.shape = BoxShape3D.new()
	rock.add_child(holder)
	_game.add_child(rock)
	rock.global_position = tube.course.frame(middle).origin
	await WonRun.frames(_game, 2)
	var planted := _inside(tube).filter(func(one): return String(one["what"]).ends_with(PLANT))
	_t.check("PLANTED: %s, a rock at %.0f m is found there" % [name, middle], not planted.is_empty()
			and planted.all(func(one): return absf(one["from"] - middle) < 4.0 and absf(one["to"] - middle) < 4.0), _said(planted))
	rock.free()
	await WonRun.frames(_game, 2)


# One row per body that stands in the bore: {what: its path in the game, from, to: metres down the tube, at}.
func _inside(tube) -> Array:
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var course = tube.course
	var bodies := {}
	for s in course.stations(0.0, course.total):
		var spots: PackedVector3Array = course.ring(s, -FEELER_R - CLEAR_M)
		var middle: Vector3 = course.frame(s) * Vector3(0.0, course.lift(s), 0.0)
		for i in ROUND:
			var out := spots[i * spots.size() / ROUND]
			for at: Vector3 in [out, middle.lerp(out, 0.5)]:
				_feeler.transform = Transform3D(Basis.IDENTITY, at)
				for hit in space.intersect_shape(_feeler, 8):
					var body: Node = hit["collider"]
					if body is RigidBody3D or body is CharacterBody3D or tube.is_ancestor_of(body):
						continue
					var row: Dictionary = bodies.get_or_add(body, {"what": String(_game.get_path_to(body)), "from": s, "to": s, "at": at.round()})
					row["to"] = s
	return bodies.values()


static func _said(found: Array) -> String:
	return "; ".join(found.map(func(one): return "%s from %.0f to %.0f m down the tube, at %s" % [one["what"], one["from"], one["to"], one["at"]]))
