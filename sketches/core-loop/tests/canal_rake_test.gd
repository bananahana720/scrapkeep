extends SceneTree

# The swinging magnet (canal_rake.gd) and the pieces it hangs from, with a made-up ground and no game.
# (a) the load swings from one side to the other, slower than any solid may move, clear of a ball on the floor;
# (b) a shot brings it down where it hung: one fact each for the letting go and the landing, and another load later;
# (c) with its machine wrecked the load falls, the magnet stops and hangs no more;
# (d) destructibles.move_piece moves the body, the bounds and what a shot finds, and leaves a broken piece alone;
# (e) a row's own model fills the piece's box;
# (f) a row's parts wait hidden in the model's place and fly when it breaks, one node each; those it names to stay do;
# (g) a piece that sets others off takes them with it, a machine too, and two that name each other go once.

const Rake := preload("res://src/world/canal_rake.gd")
const Destructibles := preload("res://src/world/destructibles.gd")

const ROW := {"id": "rake", "at": [0, 0], "yaw_deg": 0, "span": 50, "rise": 15.5, "travel": 14, "period_s": 7.5, "scrap": 10, "crew": "crew"}
const SOLID_MPS := 60.0

var tick := 1.0 / Engine.physics_ticks_per_second
var t := preload("res://tests/support/t.gd").new("canal_rake_test")


class FakeGround:
	func height(_x: float, _z: float) -> float:
		return 0.0


class FakeEvents:
	signal world_fact(kind: String, at: Vector3)


class FakePlayer:
	func ball_position() -> Vector3:
		return Vector3(0, 1, -300)


class FakeCtx:
	var terrain := FakeGround.new()
	var events := FakeEvents.new()
	var player := FakePlayer.new()
	var destructibles
	var build = null


func _initialize() -> void:
	await process_frame
	_swing()
	_shot()
	_wreck()
	_pieces()
	quit(t.verdict())


func _stand(facts: Array) -> Array:
	var ctx := FakeCtx.new()
	ctx.events.world_fact.connect(func(kind: String, at: Vector3) -> void: facts.append([kind, at]))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"no_visuals": true, "cruise": 14.0})
	pieces.add_piece({"id": "crew", "tier": 3, "at": Vector3(30, 2, 0), "size": Vector3(6, 5, 3), "hp": 60.0})
	ctx.destructibles = pieces
	var rake := Rake.new()
	root.add_child(rake)
	rake.setup(ctx, ROW, true)
	return [rake, pieces]


func _run(rake, pieces: Destructibles, seconds: float) -> void:
	for i in roundi(seconds / tick):
		pieces.on_ball(Vector3.UP * 1000.0, Vector3.ZERO, 1, tick)
		rake._physics_process(tick)
		rake._process(tick)


func _swing() -> void:
	var made := _stand([])
	var low := Vector3.INF
	var high := -Vector3.INF
	var fastest := 0.0
	var last: Vector3 = made[0].load_point()
	for i in roundi(8.0 / tick):
		made[0]._physics_process(tick)
		var at: Vector3 = made[1].bounds_of(made[0].load_id()).get_center()
		low = low.min(at)
		high = high.max(at)
		fastest = maxf(fastest, at.distance_to(last) / tick)
		last = at
	t.check("(a) it swings 12 m or more to both sides", low.x < -12.0 and high.x > 12.0, "%.1f to %.1f" % [low.x, high.x])
	t.check("(a) and no faster than a solid may", fastest < SOLID_MPS * 0.5, "%.1f m/s" % fastest)
	t.check("(a) with room for a ball and its camera under it", low.y - Rake.LOAD_M.y * 0.5 > 6.0, "%.1f" % (low.y - Rake.LOAD_M.y * 0.5))
	for node in made:
		node.free()


func _shot() -> void:
	var facts := []
	var made := _stand(facts)
	_run(made[0], made[1], 1.0)
	var hung: Vector3 = made[0].load_point()
	var id: String = made[0].load_id()
	made[1].on_damage(hung, 1.0, 40.0)
	t.eq("(b) a shot finds the load", made[1].state_of(id), "shattered")
	_run(made[0], made[1], 2.0)
	t.eq("(b) it lets go and lands, once each", facts.map(func(f): return f[0]), ["rake_let_go", "rake_load_landed"])
	t.check("(b) straight under where it hung", facts.size() == 2 and Vector2(facts[1][1].x - hung.x, facts[1][1].z - hung.z).length() < 0.5 and facts[1][1].y == 0.0)
	_run(made[0], made[1], Rake.REFILL_S)
	t.check("(b) and it fetches another", made[0].load_id() != id and made[1].state_of(made[0].load_id()) == "intact")
	for node in made:
		node.free()


func _wreck() -> void:
	var facts := []
	var made := _stand(facts)
	_run(made[0], made[1], 1.0)
	made[1].hit_piece("crew", "ram", 999.0, Vector3(30, 2, 0), Vector3.RIGHT, 14.0)
	_run(made[0], made[1], 3.0)
	var rest: Vector3 = made[0].load_point()
	_run(made[0], made[1], Rake.REFILL_S * 2.0)
	t.eq("(c) the load falls once and no other comes", facts.map(func(f): return f[0]), ["rake_let_go", "rake_load_landed"])
	t.eq("(c) the magnet stands still", made[0].load_point(), rest)
	t.eq("(c) for good", made[0].phase, Rake.STOPPED)
	for node in made:
		node.free()


func _pieces() -> void:
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"cruise": 14.0})
	pieces.add_piece({"id": "bar", "tier": 1, "at": Vector3(0, 4.5, 0), "size": Vector3(0.8, 9.0, 2.5), "hp": 10.0,
		"model": "world_one/canal_trash_bar", "wreck": "world_one/canal_trash_bar_bent"})
	var box := AABB()
	for node: MeshInstance3D in pieces.find_children("TrashBar", "MeshInstance3D", true, false):
		box = node.global_transform * node.get_aabb()
	t.check("(e) the model fills the piece's box", box.get_center().distance_to(Vector3(0, 4.5, 0)) < 0.05 and absf(box.size.y - 9.0) < 0.1, str(box))
	pieces.move_piece("bar", Vector3(40, 4.5, 0))
	t.eq("(d) the body goes along", pieces.body_of("bar").position, Vector3(40, 4.5, 0))
	pieces.on_ball(Vector3.UP * 1000.0, Vector3.ZERO, 1, 1.0)
	t.eq("(d) nothing is left behind", pieces.on_damage(Vector3(0, 4.5, 0), 1.0, 1.0), "")
	t.eq("(d) a shot finds it where it is", pieces.on_damage(Vector3(40, 4.5, 0), 1.0, 40.0), "bar")
	var broke: AABB = pieces.bounds_of("bar")
	pieces.move_piece("bar", Vector3.ZERO)
	t.eq("(d) a broken piece stays", pieces.bounds_of("bar"), broke)
	pieces.add_piece({"id": "board", "tier": 1, "at": Vector3(0, 2, 20), "size": Vector3(5, 4, 0.4),
		"model": "world_one/canal_intake_board", "parts": "world_one/canal_intake_board_broken"})
	pieces.finish_build()
	var planks: Array = pieces.find_children("IntakePlank*", "MeshInstance3D", true, false)
	t.check("(f) the planks wait unseen", planks.size() == 6 and planks.all(func(p): return not p.is_visible_in_tree()), str(planks.size()))
	pieces.hit_piece("board", "ram", INF, Vector3(0, 1, 19.8), Vector3.BACK, 20.0)
	t.check("(f) and fly from where they were", planks.all(func(p): return p.is_visible_in_tree() and p.global_position.distance_to(Vector3(0, 2, 20)) < 3.0),
		str(planks.map(func(p): return p.global_position)))
	pieces.add_piece({"id": "gauge", "tier": 1, "at": Vector3(0, 1, 40), "size": Vector3(3, 2, 0.5),
		"model": "world_one/canal_gauge_board_1", "parts": "world_one/canal_gauge_board_1_broken", "stays": ["GaugeStumps"]})
	pieces.finish_build()
	pieces.hit_piece("gauge", "ram", INF, Vector3(0, 1, 39.8), Vector3.BACK, 20.0)
	var stumps: Array = pieces.find_children("GaugeStumps", "MeshInstance3D", true, false).filter(func(p): return p.is_visible_in_tree())
	t.check("(f) the stumps stay", stumps.size() == 1 and stumps[0].global_position.distance_to(Vector3(0, 0, 40)) < 0.2, str(stumps.size()))
	pieces.add_piece({"id": "mortar", "tier": 3, "at": Vector3(6, 2, 60), "size": Vector3(5, 4, 5), "hp": 80.0, "break_by": "slam"})
	pieces.add_piece({"id": "crate_1", "tier": 1, "at": Vector3(0, 1, 60), "size": Vector3.ONE, "sets_off": ["crate_2", "mortar"]})
	pieces.add_piece({"id": "crate_2", "tier": 1, "at": Vector3(2, 1, 60), "size": Vector3.ONE, "sets_off": ["crate_1", "mortar"]})
	pieces.hit_piece("crate_1", "ram", INF, Vector3(0, 1, 59), Vector3.BACK, 14.0)
	t.eq("(g) all three go", ["crate_1", "crate_2", "mortar"].map(func(id): return pieces.state_of(id)), ["shattered", "shattered", "shattered"])
	pieces.free()
