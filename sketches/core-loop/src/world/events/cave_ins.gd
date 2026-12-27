extends Node3D


const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const CaveInView := preload("res://src/world/events/cave_in_view.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")

const RADIUS_M := 4.5
const WARN_S := 1.2
const DAMAGE := 6
const GAP_S := 4.0
const MAX_LIVE := 1
const LIFT_MPS := 6.0
# Every cave that has rock overhead is in this group and answers roof_at(x, z).
const ROOF_GROUP := &"cave_roof"
# What the floor of a park throws up when it breaks. Not in park_defs.gd: every line there is an input of the baked maps.
const DUST := {"park_pit": Color("cdc0af"), "park_sinkhole": Color("8a7050")}
const DUST_ELSEWHERE := Color("a49078")

var world
var active := false
var falls_started := 0
var balls_hit := 0
var last_at := Vector3.INF
var _seen := {}
var _live: Array = []
var _views: Array[CaveInView] = []
var _dust := DUST_ELSEWHERE
var _since_last := INF


static func reset_for_tests() -> void:
	CraftPropMeshes.reset_for_tests()


static func warm_materials() -> Array[Material]:
	return CaveInView.warm_materials()


func setup(world_ref) -> void:
	world = world_ref
	name = "CaveIns"
	add_to_group("world_telegraphs")
	var map = world.terrain.map()
	if not "park" in map or map.park.is_empty():
		return
	for home in map.park.get("home_rows", []):
		if String(home.get("enemy", "")) == "burrower":
			active = true
	_dust = DUST.get(String(map.park.get("map", "")), DUST_ELSEWHERE)
	if active:
		_free_view()


func telegraphs(ball: Vector3) -> Array:
	var out: Array = []
	for fall in _live:
		if is_instance_valid(fall) and fall.hazard != null and is_instance_valid(fall.hazard):
			out.append({"id": fall.hazard.get_instance_id(), "cause": "cave_in", "covers": fall.hazard.contains(ball)})
	return out


func handle(_action: String, _row: Dictionary, _ctx: Dictionary) -> void:
	pass


func _physics_process(delta: float) -> void:
	for view in _views:
		view.advance(delta)
	if not active or world == null or not is_inside_tree():
		return
	_since_last += delta
	if not _live.is_empty():
		for i in range(_live.size() - 1, -1, -1):
			if not is_instance_valid(_live[i]):
				_live.remove_at(i)
	for burrower: Node in get_tree().get_nodes_in_group(&"enemy"):
		if burrower.get(&"kind") != "burrower":
			continue
		if burrower.has_method(&"is_dead") and burrower.is_dead():
			continue
		if _surfaced(burrower):
			surface_at(burrower.global_position)


func _surfaced(burrower: Object) -> bool:
	var id: int = burrower.get_instance_id()
	var raw_bursts: Variant = burrower.get(&"bursts")
	var bursts: int = int(raw_bursts) if raw_bursts != null else 0
	var raw_hidden: Variant = burrower.get(&"hidden")
	var hidden: bool = bool(raw_hidden) if raw_hidden != null else true
	var state: int = (bursts << 1) | (1 if hidden else 0)
	var was: Variant = _seen.get(id)
	if was == null:
		_seen[id] = state
		return false
	var prev: int = int(was)
	if prev == state:
		return false
	_seen[id] = state
	return bursts > (prev >> 1) or ((prev & 1) != 0 and not hidden)


func surface_at(at: Vector3) -> Node3D:
	if _live.size() >= MAX_LIVE or _since_last < GAP_S:
		return null
	var player = world.ctx.player if "ctx" in world and world.ctx != null else null
	var ground_y: float = world.terrain.height(at.x, at.z)
	var fall = RubbleFall.new()
	fall.configure("cave_in_%d" % falls_started, Vector3(at.x, ground_y, at.z), RADIUS_M, WARN_S, world.terrain, player,
		Callable(self, "_hit_ball"))
	fall.burst = false
	fall.voice = "clank"
	fall.warn_sound = "cave_in_rumble"
	fall.land_sound = "cave_in_debris"
	add_child(fall)
	_live.append(fall)
	_free_view().begin(fall.centre, RADIUS_M, WARN_S, _rock_over(fall.centre), world.terrain.height, _dust, fall.committed)
	_since_last = 0.0
	falls_started += 1
	last_at = at
	return fall


# The lowest rock over a place, INF under open sky. A cave answers for itself.
func _rock_over(at: Vector3) -> float:
	var low := INF
	for cave in get_tree().get_nodes_in_group(ROOF_GROUP):
		var roof: float = cave.roof_at(at.x, at.z)
		if roof > at.y:
			low = minf(low, roof)
	return low


# A fall can wait for its turn to warn, so its dust may still hang when the next one starts.
func _free_view() -> CaveInView:
	for view in _views:
		if not view.busy():
			return view
	var view := CaveInView.new()
	add_child(view)
	_views.append(view)
	return view


func _hit_ball() -> void:
	balls_hit += 1
	if world == null or not "ctx" in world or world.ctx == null or world.ctx.run == null:
		return
	var player = world.ctx.player
	var ball: Vector3 = player.ball_position()
	var taken: int = world.ctx.run.lose_scrap(DAMAGE, ball, "cave_in")
	if taken < DAMAGE:
		player.shove(Vector3.UP * maxf(0.0, LIFT_MPS - player.state.velocity.y))


func release() -> void:
	for fall in _live:
		if is_instance_valid(fall):
			fall.free()
	_live.clear()
	for view in _views:
		view.free()
	_views.clear()
	_seen.clear()
	world = null
	active = false
