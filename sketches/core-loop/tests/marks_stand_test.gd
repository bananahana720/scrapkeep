extends SceneTree

# Every mark in a park stands on something: the lowest point of each sign, seal and shop hoop is
# within reach of the ground or a solid under it, in all six parks. Nothing hangs in the sky. What hangs caged from the
# arm of a boost lock is as firm as the post that carries the arm, so there the post is asked.

const Game := preload("res://src/game.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const RadioCache := preload("res://src/world/radio_cache.gd")
const BoostLock := preload("res://src/world/boost_lock.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

const REACH_M := 0.3
# A post is sunk this deep at most into the wall it stands on.
const SUNK_M := 1.0
const SETTLE_TICKS := 16
const LOOK_DOWN_M := 80.0
# A launcher sets the ball down this close over what its target stands on, and no roof is in the way.
const SET_DOWN_M := 2.5
const ROOF_M := 8.0

var _t := T.new("marks_stand_test")
var _game
var _ticks := 0
var _stage := 1
var _locks := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	if _ticks == 0:
		_game.flow.press_start()
		_game.flow.choose_class(0)
	_ticks += 1
	if _ticks < SETTLE_TICKS:
		return false
	var park := String(ParkDefs.of(_stage)["map"])
	var marks := _marks()
	_t.check("%s has marks to check" % park, marks.size() > 0, "%d" % marks.size())
	var floating: Array[String] = []
	for mark: Node3D in marks:
		var gap := _gap(mark)
		if gap > REACH_M:
			floating.append("%s %.1f m over %s" % [mark.get_path(), gap, mark.global_position.round()])
	_t.eq("%s: every mark stands on something" % park, floating, [] as Array[String])
	var hung: Array[String] = []
	for paint: Node in root.find_children("LandingMark_*", "MeshInstance3D", true, false):
		var mesh := paint as MeshInstance3D
		if mesh.is_visible_in_tree():
			var gap := _paint_gap(mesh)
			if gap > REACH_M:
				hung.append("%s %.1f m over %s" % [mesh.name, gap, mesh.get_aabb().get_center().round()])
	_t.eq("%s: launch paint lies on something" % park, hung, [] as Array[String])
	var missed: Array[String] = []
	for launcher: Dictionary in _game.world.contraptions[_stage].launchers if _game.world.contraptions.has(_stage) else []:
		var target: Vector3 = launcher["spec"]["target"]
		if not _lands(target):
			missed.append("%s at %s" % [launcher["spec"]["id"], target])
	_t.eq("%s: every launcher sets the ball down on its target" % park, missed, [] as Array[String])
	if _stage == 1:
		_planted_faults(marks[0])
	var caged := marks.filter(func(mark: Node3D) -> bool: return mark.find_parent("BoostLock") != null)
	for mark: Node3D in caged.slice(0, 1):
		_locks += 1
		var lock := mark.find_parent("BoostLock") as BoostLock
		lock.position.y += SUNK_M
		@warning_ignore("return_value_discarded")
		_t.check("%s, planted: a lock lifted off its wall is caught" % park, _gap(mark) > REACH_M, "%.2f" % _gap(mark))
		lock.position.y -= SUNK_M
	if _stage == ParkDefs.COUNT:
		@warning_ignore("return_value_discarded")
		_t.check("fixture: a park has a prize in a lock", _locks > 0)
		quit(_t.verdict())
		return true
	_stage += 1
	_ticks = 1
	_game.flow.enter_stage(_stage, Vector3.ZERO, false)
	return false


# Signs and seals wherever they are built, radio caches, and the shop hoops that carry their own
# sign.
func _marks() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: Node in root.find_children("*", "Node3D", true, false):
		var script: Variant = node.get_script()
		var hoop := node.has_node("PartGem")
		var carried: bool = node.get_parent().get_script() == RadioCache
		if not carried and (script == CrewSign or script == SalvageSignal or script == RadioCache or hoop) and (node as Node3D).is_visible_in_tree():
			found.append(node)
	return found


func _gap(mark: Node3D) -> float:
	var lock := mark.find_parent("BoostLock") as BoostLock
	if lock != null:
		return _lock_gap(lock)
	var low := INF
	for view: Node in mark.find_children("*", "MeshInstance3D", true, false):
		var mesh := view as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		low = minf(low, (mesh.global_transform * mesh.mesh.get_aabb()).position.y)
	var at := mark.global_position
	var ground: float = _game.world.terrain.height(at.x, at.z)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, low + REACH_M, at.z), Vector3(at.x, low - REACH_M, at.z))
	if not mark.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return 0.0
	return low - ground


# How far the lowest of the lock's own ironwork, which is all but what hangs, stands over a solid.
func _lock_gap(lock: BoostLock) -> float:
	var best := INF
	for child: Node in lock.get_children():
		var iron := child as MeshInstance3D
		if iron == null or iron.mesh == null:
			continue
		var box := iron.global_transform * iron.mesh.get_aabb()
		var at := box.get_center()
		var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, box.position.y + SUNK_M, at.z), Vector3(at.x, box.position.y - LOOK_DOWN_M, at.z))
		var hit := lock.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			var under: Vector3 = hit["position"]
			best = minf(best, box.position.y - under.y)
	return best


# The corner of the paint that hangs highest over what lies under it. Paint follows the ground, so its middle says
# nothing about a mark that lies across a kerb.
func _paint_gap(paint: MeshInstance3D) -> float:
	var space := paint.get_world_3d().direct_space_state
	var worst := -INF
	var seen := {}
	for corner: Vector3 in paint.mesh.get_faces():
		if seen.has(corner):
			continue
		seen[corner] = true
		var at := paint.global_transform * corner
		var gap: float = at.y - _game.world.terrain.height(at.x, at.z)
		if gap > REACH_M:
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * LOOK_DOWN_M)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				gap = minf(gap, at.y - (hit["position"] as Vector3).y)
		worst = maxf(worst, gap)
	return INF if seen.is_empty() else worst


func _lands(target: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(target + Vector3.UP * ROOF_M, target + Vector3.DOWN * SET_DOWN_M)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and (hit["position"] as Vector3).y <= target.y + REACH_M


func _planted_faults(standing: Node3D) -> void:
	var floor_y: float = _game.world.terrain.height(0.0, 600.0)
	_t.check("planted: a target on the ground passes", _lands(Vector3(0.0, floor_y + 1.05, 600.0)))
	_t.check("planted: a target in the air is caught", not _lands(Vector3(0.0, floor_y + 5.3, 600.0)))
	_t.check("planted: a target under a roof is caught", not _lands(Vector3(0.0, floor_y - 5.0, 600.0)))
	var sign: Node3D = CrewSign.make("cross", Color.WHITE)
	_game.add_child(sign)
	sign.global_position = standing.global_position + Vector3(0.0, 3.0, 6.0)
	_t.check("planted: a sign lifted off the ground is caught", _gap(sign) > REACH_M, "%.2f" % _gap(sign))
	sign.free()
	var stand := Node3D.new()
	_game.add_child(stand)
	stand.global_position = standing.global_position + Vector3(0.0, 0.0, 6.0)
	var bare: Node3D = SalvageSignal.mount(stand, Vector3.UP * 5.0, "cross", 1.0, 5.0)
	_t.check("planted: a seal with no post is caught", _gap(bare) > REACH_M, "%.2f" % _gap(bare))
	stand.free()
	var sky := MeshInstance3D.new()
	sky.mesh = PlaneMesh.new()
	_game.add_child(sky)
	sky.global_position = standing.global_position + Vector3(0.0, 9.0, 6.0)
	_t.check("planted: paint hung in the air is caught", _paint_gap(sky) > REACH_M, "%.2f" % _paint_gap(sky))
	sky.global_position = standing.global_position + Vector3(0.0, 0.0, 6.0)
	sky.global_position.y = _game.world.terrain.height(sky.global_position.x, sky.global_position.z)
	sky.rotation.x = 0.6
	sky.scale = Vector3.ONE * 3.0
	_t.check("planted: paint with one edge in the air is caught", _paint_gap(sky) > REACH_M, "%.2f" % _paint_gap(sky))
	sky.free()
