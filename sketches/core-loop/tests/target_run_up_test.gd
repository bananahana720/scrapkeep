# guards: src/presentation/dig_scenery.gd _place_basalt_cliffs
# guards: src/presentation/dig_scenery.gd basalt_cliff_piece
extends SceneTree

# No solid that the scenery of a park puts down closes the run-up to one of its targets (table_shots.json), in every
# park that has them. Each park's scenery is built by its own builder, over the park's own ground, and the rays meet the
# solids it really made. The ground itself and what is built on it (track, walls, ramps) are not there, so not judged.
# Every degree round a target a ray follows the ground at the height of the ball's middle, as far as RUN_UP_M outside
# the mouth. A degree where it meets a solid is closed.

const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const EmbersScenery := preload("res://src/presentation/embers_scenery.gd")
const HighdraftScenery := preload("res://src/presentation/highdraft_scenery.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const T := preload("res://tests/support/t.gd")
const TableRows := preload("res://src/world/table_rows.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RUN_UP_M := 20.0
const STEP_M := 2.0
# An eighth of the way round. A stand of 22 m, 16 m from its target, closed 74 degrees. The widest that is no fault is the
# cliff piece behind corkscrew_out with 32: it stands 21 m off, on a hill that closes that side anyway.
const CLOSED_MOST := 45

var t := T.new("target_run_up_test")
var _ok := true
var _solids := 0
var _was_planted := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# The parks behind the first six too, each with its own world.
	ParkDefs.reset(ParkDefs.PARKS, true)
	for map_id: String in TableRows.tables():
		await _park(map_id)
	_ok = t.check("every free stand and cliff piece is among the solids", _solids == DigScenery.BASALT_CLIFFS.size(), "%d solids" % _solids)
	_ok = t.check("the planted stand was tried", _was_planted)
	quit(t.verdict())


func _park(map_id: String) -> void:
	var place := ParkProps.world_for(map_id)
	var map: ParkMap = place.map
	var ground: Callable = place.ground
	var holder := Node3D.new()
	root.add_child(holder)
	if not t.check("%s: its world's scenery is built" % map_id, _dress(holder, map, ground, int(place.stage))):
		return
	await physics_frame
	_solids += holder.find_children("Solid", "StaticBody3D", true, false).size()
	var shots := TableRows.shots_of(map.park)
	_ok = t.check("%s: it has targets" % map_id, not shots.is_empty())
	for shot: Dictionary in shots:
		var met := _run_up(shot.at, ground)
		_ok = t.check("%s %s: scenery closes %d degrees of its run-up at most" % [map_id, shot.id, CLOSED_MOST], met.closed <= CLOSED_MOST,
			"closed %d, nearest %s" % [met.closed, "none" if met.nearest == INF else "%.1f m, %s" % [met.nearest, met.what]])
		if not _was_planted and met.closed == 0:
			_was_planted = true
			await _planted(holder, shot.at, ground)
	holder.free()
	await physics_frame


func _dress(holder: Node3D, map: ParkMap, ground: Callable, stage: int) -> bool:
	match ParkDefs.world_of(stage):
		1:
			return SpillwayScenery.build_park(holder, map, ground, stage) != null
		2:
			return DigScenery.build_park(holder, map, ground, stage) != null
		3:
			return HighdraftScenery.build_park(holder, map, null, ground) != null
		4:
			var embers := EmbersScenery.new()
			holder.add_child(embers)
			embers.plan(map.park, ground)
			while not embers.is_built():
				embers.stand_some(EmbersScenery.EACH_FRAME)
			return true
	return false


# Planted: a free stand by the first target that nothing closes. 16 m from its middle it is a fault, 32 m from it it is none.
func _planted(holder: Node3D, at: Vector2, ground: Callable) -> void:
	var stand := DigScenery.basalt_cliff_piece("basalt_stand_a", 1.0)
	holder.add_child(stand)
	for off: float in [16.0, 32.0]:
		var foot: Vector3 = ground.call(at.x - off, at.y, 0.0)
		stand.position = foot
		await physics_frame
		await physics_frame
		var closed: int = _run_up(at, ground).closed
		_ok = t.check("planted: a stand %.0f m from a target is %s" % [off, "a fault" if off < 20.0 else "none"], (closed > CLOSED_MOST) == (off < 20.0), "closed %d" % closed)
	stand.free()
	await physics_frame


# {closed: the degrees round `at` where a solid stands, nearest: how far the nearest of them is, what: its name}
func _run_up(at: Vector2, ground: Callable) -> Dictionary:
	var met := {"closed": 0, "nearest": INF, "what": ""}
	var space := root.world_3d.direct_space_state
	for deg in 360:
		var way := Vector2.from_angle(deg_to_rad(deg))
		var from: Vector3 = ground.call(at.x, at.y, Tuning.RADIUS)
		var out := 0.0
		while out < ParkTable.REACH_M + RUN_UP_M:
			out += STEP_M
			var spot := at + way * out
			var to: Vector3 = ground.call(spot.x, spot.y, Tuning.RADIUS)
			var query := PhysicsRayQueryParameters3D.create(from, to)
			query.hit_from_inside = true
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				var point: Vector3 = hit.position
				var far := Vector2(point.x, point.z).distance_to(at)
				met.closed += 1
				if far < met.nearest:
					met.nearest = far
					var solid: Node = hit.collider
					met.what = solid.get_parent().name
				break
			from = to
	return met
