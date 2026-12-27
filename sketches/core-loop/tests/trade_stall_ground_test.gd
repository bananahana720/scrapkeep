extends SceneTree

# A trade stall stands on the ground wherever a run can draw it: in all six parks both counters, the side blocks and the
# gateposts stand on the ground, and no counter is up a cliff or over an edge from its stall. In a cleft too narrow for
# the pair a counter may stand a step up or down: at one spot in a hundred at most, and never further than a fall. Every spot is asked for its counters' places; a few
# spots by a cliff or a deck's rim are built for real and measured on the built pieces.
# `-- park_crown` asks one park.
# Planted: the counters' old places, four metres left and right, fail on the same ground.

const Game := preload("res://src/game.gd")
const Graph := preload("res://src/world/park/park_graph.gd")
const Library := preload("res://src/world/pockets/pocket_library.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Trade := preload("res://src/world/trade_pockets.gd")
const T := preload("res://tests/support/t.gd")

# What a counter needs under it, and how far a piece may stand off the ground.
const FOOT_M := 1.0
const OFF_M := 0.05
const STEP_M := 4.0
# For the clefts.
const CLEFT_SHARE := 0.01
const CLEFT_STEP_M := 13.0
const APART_M := 2.9
# The stall's own sign turns in its middle.
const SIGN_M := 3.2
const BUILT := 2

var t := T.new("trade_stall_ground_test")
var game


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.flow.press_start()
	game.flow.choose_class(0)
	for stage in range(1, ParkDefs.COUNT + 1):
		if not T.plays(String(ParkDefs.of(stage)["map"])):
			continue
		if stage > 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 16:
			await physics_frame
		await _park(stage)
	quit(t.verdict())


func _park(stage: int) -> void:
	var map = game.ctx.terrain.map()
	var id := String(map.park["map"])
	var graph = Graph.read("res://assets/park/%s/graph.bin" % id)
	var acts = game.world.activities
	var site: Node3D = acts.get_script().Site.new()
	root.add_child(site)
	var hanging: Array[String] = []
	var stepped := 0
	var close: Array[String] = []
	var rims := PackedInt32Array()
	var pool: PackedInt32Array = Trade.candidates(graph, map)
	for node in pool:
		var p: Vector3 = graph.position(node)
		site.position = Vector3(p.x, game.ctx.terrain.height(p.x, p.z), p.z)
		var seats: Array[Vector2] = acts.counter_seats(site)
		for seat in seats:
			if _stands(site.position, seat):
				continue
			stepped += 1
			if not _stands(site.position, seat, CLEFT_STEP_M):
				hanging.append("%s, counter at %s" % [site.position.round(), seat.snapped(Vector2.ONE * 0.1)])
		if seats[0].distance_to(seats[1]) < APART_M or seats.any(func(seat: Vector2) -> bool: return seat.length() < SIGN_M):
			close.append("%s: %s" % [site.position.round(), seats])
		if not (_stands(site.position, Vector2.LEFT * 4.0) and _stands(site.position, Vector2.RIGHT * 4.0)):
			rims.append(node)
	site.free()
	t.check("%s: both counters have ground at each of %d spots" % [id, pool.size()], hanging.is_empty(), "%d: %s" % [hanging.size(), hanging.slice(0, 4)])
	t.check("%s: only a cleft puts a counter a step away" % id, stepped <= pool.size() * CLEFT_SHARE, "%d counters" % stepped)
	t.check("%s: the counters keep clear of each other and of the sign" % id, close.is_empty(), "%d: %s" % [close.size(), close.slice(0, 4)])
	@warning_ignore("integer_division")
	t.check("plant, %s: four metres left and right is not good enough" % id, rims.size() > pool.size() / 100, "%d spots" % rims.size())
	var off: Array[String] = []
	var ids: Array = Library.trade_ids(ParkDefs.world_of(stage))
	for i in BUILT:
		@warning_ignore("integer_division")
		var node: int = rims[(i * 2 + 1) * rims.size() / (BUILT * 2)]
		off.append_array(await _built(graph, node, String(ids[i % ids.size()]), stage))
	t.eq("%s: every piece of a built stall stands on the ground" % id, off, [] as Array[String])


func _stands(from: Vector3, seat: Vector2, step := STEP_M) -> bool:
	return [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].all(func(side: Vector2) -> bool:
		var at := seat + side * FOOT_M
		return absf(game.ctx.terrain.height(from.x + at.x, from.z + at.y) - from.y) <= step)


# The run remembers a stall it once drew, so a park entered with this one in its memory builds it.
func _built(graph, node: int, interior_id: String, stage: int) -> Array[String]:
	var row: Dictionary = Library.trade(interior_id)
	# The later worlds' counters are named in no family; either will do.
	var family := "safe"
	for name: String in Trade.FAMILIES:
		if interior_id in Trade.FAMILIES[name]:
			family = name
	var p: Vector3 = graph.position(node)
	var spec: Dictionary = Library.site_spec(row).merged({"node": node, "at": Vector2(p.x, p.z), "id": "trade_" + family})
	spec["trade"] = {"stage": stage, "interior_id": interior_id, "family": family, "curse": false, "sacrifice": false, "tier": 1}
	game.run.trade_memory.offers[str(stage)] = spec
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 16:
		await physics_frame
	var off: Array[String] = []
	var stalls: Array = game.world.activities.sites.filter(func(site) -> bool: return not site.trade.is_empty())
	if stalls.size() != 1 or stalls[0].trade_devices.size() != 2:
		return ["%s was not built" % interior_id]
	var stall: Node3D = stalls[0]
	for device: Node3D in stall.trade_devices:
		_measure(off, device, device.global_position, 0.0)
	var room: Node3D = stall.get_node("Interior_" + interior_id)
	var blocks: Array = row["terrain"]
	for i in blocks.size():
		var piece := room.get_child(i) as Node3D
		if piece.visible:
			_measure(off, piece, piece.global_position, float(blocks[i]["size"][1]) * 0.5)
	# Its blocks turn solid when a ball comes.
	game.player.reset_to(stall.global_position + Vector3.UP * 1.5)
	for i in 4:
		await physics_frame
	if not stall.interior_collision_ready:
		off.append("%s never turned solid" % interior_id)
	for body: Node in room.find_children("*", "StaticBody3D", true, false):
		if not (body as Node3D).is_visible_in_tree():
			off.append("%s: a solid nobody sees" % body.get_path())
	return off


func _measure(off: Array[String], piece: Node3D, at: Vector3, foot: float) -> void:
	var gap: float = at.y - foot - game.ctx.terrain.height(at.x, at.z)
	if absf(gap) > OFF_M:
		off.append("%s %.2f m off at %s" % [piece.name, gap, at.round()])
