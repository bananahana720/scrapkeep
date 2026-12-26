extends SceneTree

# Rule: a park of the third world that is built ahead gets its scenery ahead too, a piece in a picture and only between
# fights, and the picture in which the ball comes in puts up no piece and reads no file. The scenery is the one that
# build_park puts up at once.
# Fixture: the islands' park (park_islands) prepared behind another park, with its real machines. The test counts nodes
# and files, never time.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")

const TABLE := {"DEFS": [{"stage": 1, "world": 3, "map": "park_crown"}, {"stage": 2, "world": 3, "map": "park_islands"}]}
const AHEAD := 2

var t := T.new("highdraft_ahead_test")
var _files := Files.new()


# Asked before every file that is not in memory yet. It takes none.
class Files extends ResourceFormatLoader:
	var read: Array[String] = []

	func _get_recognized_extensions() -> PackedStringArray:
		return PackedStringArray()

	func _recognize_path(path: String, _type: StringName) -> bool:
		if OS.get_thread_caller_id() == OS.get_main_thread_id():
			read.append(path)
		return false


class Flow extends RefCounted:
	var quiet := false

	func can_dress_ahead(stage: int) -> bool:
		return quiet and stage == AHEAD


class Events extends RefCounted:
	signal stage_entered(stage: int, retry: bool)
	signal landed(impact: float, at: Vector3)
	signal world_fact(kind: String, at: Vector3)


class World extends RefCounted:
	var contraptions := {}


class GameStub extends RefCounted:
	var world := World.new()


class Stages extends RefCounted:
	var DEFS: Array = TABLE["DEFS"]


class Ctx extends RefCounted:
	var events := Events.new()
	var flow := Flow.new()
	var stages := Stages.new()
	var root := GameStub.new()
	var player = null
	var run = null
	var terrain


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SimClock.ticks = false
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	var ctx := Ctx.new()
	ctx.terrain = Terrain.new(TABLE)
	ctx.terrain.build(holder)
	ctx.terrain.prepare(AHEAD)
	while not ctx.terrain.is_built(AHEAD):
		await process_frame
	var stage_root: Node3D = ctx.terrain.geometry_root(AHEAD)
	var map = ctx.terrain.map_for(AHEAD)
	var ground: Callable = ctx.terrain.ground_callable(AHEAD)
	var machines := Contraptions.new()
	stage_root.add_child(machines)
	machines.setup(map, ground, 14.0, 26.0)

	for kind: String in Scenery.HEAVY:
		var gone: Array = Scenery.HEAVY[kind].filter(func(file: String) -> bool: return not ResourceLoader.exists("res://assets/" + file))
		t.check("%s: every file that is read ahead exists" % kind, gone.is_empty(), str(gone))

	# The park stands already when its world's scenery is hooked.
	Scenery.hook(ctx)
	var scenery := stage_root.get_node_or_null("HighdraftScenery") as Node3D
	t.check("a park that stood before the hook gets its scenery ahead", scenery != null and scenery.has_node("ParkBuild"))
	if scenery != null:
		var bare := _pieces(scenery)
		for n in 40:
			await process_frame
		t.check("no piece goes up while a fight goes on", _pieces(scenery) == bare, "%d, then %d" % [bare.size(), _pieces(scenery).size()])
		# The isle can hang aslant, and it stands far below its place while its crown goes up.
		while not ctx.terrain.rows_ready(AHEAD):
			await process_frame
		var rig := stage_root.find_child("IsleRig", true, false)
		var isle: Node3D = rig.landmark
		rig.process_mode = Node.PROCESS_MODE_DISABLED
		var level := isle.transform
		isle.rotate_x(0.1)
		isle.rotate_z(0.1)
		ctx.flow.quiet = true
		var pictures := 0
		var most := 0
		var before := bare.size()
		while scenery.has_node("ParkBuild") and scenery.get_node("ParkBuild").steps.size() > 0 and pictures < 4000:
			var left: int = scenery.get_node("ParkBuild").steps.size()
			await process_frame
			pictures += 1
			most = maxi(most, left - scenery.get_node("ParkBuild").steps.size())
		t.check("one piece in a picture", most == 1 and pictures > 20, "%d pictures, at most %d at once" % [pictures, most])
		t.check("the scenery grew ahead of the entry", _pieces(scenery).size() > before + 40, "%d nodes" % _pieces(scenery).size())
		for n in 5:
			await process_frame
		t.check("without the machines it waits for them", scenery.has_node("ParkBuild"))
		ctx.root.world.contraptions[AHEAD] = machines
		for n in 5:
			await process_frame
		t.check("with the machines in, the build is over", not scenery.has_node("ParkBuild"))
		var crown := isle.get_node_or_null("IsleCrown") as Node3D
		if t.check("the isle has its crown", crown != null):
			var arrival: Vector3 = ground.call(map.spawn.x, map.spawn.y, 0.0)
			var seen_from := crown.global_transform.affine_inverse() * (stage_root.global_transform * arrival)
			t.check("the crown sits on the isle", crown.position.is_zero_approx() and crown.scale.is_equal_approx(Vector3.ONE), str(crown.position))
			t.check("the crown's face looks at the place where the ball comes in",
				seen_from.z < 0.0 and absf(seen_from.x) < 0.001 * absf(seen_from.z), str(seen_from))
		isle.transform = level
		rig.process_mode = Node.PROCESS_MODE_INHERIT

	ResourceLoader.add_resource_format_loader(_files, true)
	var added: Array[String] = []
	var watch := func(node: Node) -> void:
		added.append(String(node.name))
	node_added.connect(watch)
	_files.read.clear()
	ctx.events.stage_entered.emit(AHEAD, false)
	node_added.disconnect(watch)
	t.check("the entry puts up no piece", added.is_empty(), "%d: %s" % [added.size(), str(added.slice(0, 6))])
	t.check("the entry reads no file", _files.read.is_empty(), "%d: %s" % [_files.read.size(), str(_files.read.slice(0, 6))])
	scenery = stage_root.get_node("HighdraftScenery")
	t.eq("every thermal has its vent", scenery.get_node("Presence").thermals.size(), machines.thermals.size())
	t.check("the wind effects hear the ball land once", ctx.events.landed.get_connections().size() <= 1
		and ctx.events.world_fact.get_connections().filter(func(c: Dictionary) -> bool: return c["callable"].get_method() == "on_world_fact").size() == 1)
	ctx.events.stage_entered.emit(AHEAD, true)
	t.check("a second entry does not hook them again",
		ctx.events.world_fact.get_connections().filter(func(c: Dictionary) -> bool: return c["callable"].get_method() == "on_world_fact").size() == 1)

	# The same park put up at once, and one that the ball enters halfway.
	var whole := _pieces(Scenery.build_park(_room(holder), map, null, ground))
	var cut := Scenery.build_ahead(_room(holder), map, ground, ctx.flow.can_dress_ahead.bind(AHEAD))
	var ahead := cut.get_node("ParkBuild")
	for n in 8:
		await process_frame
	t.check("the ball comes in halfway", ahead.steps.size() > 5, "%d pieces left" % ahead.steps.size())
	ahead.finish()
	await process_frame
	t.check("what is left goes up at once, and the scenery is whole", _pieces(cut) == whole, "%d and %d nodes" % [_pieces(cut).size(), whole.size()])
	var own := _pieces(scenery).filter(func(row: Array) -> bool: return not String(row[0]).contains("Vent_") and not String(row[0]).contains("Air_"))
	var missing := whole.filter(func(row: Array) -> bool: return not own.has(row))
	t.check("the scenery that was built ahead has every piece in its place", missing.is_empty(), "%d missing: %s" % [missing.size(), str(missing.slice(0, 3))])

	ResourceLoader.remove_resource_format_loader(_files)
	holder.queue_free()
	await process_frame
	quit(t.verdict())


func _room(holder: Node3D) -> Node3D:
	var at := Node3D.new()
	holder.add_child(at)
	return at


# Every node with its place below the scenery, and the seats of what is drawn many times.
func _pieces(scenery: Node3D) -> Array:
	return scenery.find_children("*", "Node3D", true, false).map(func(node: Node3D) -> Array:
		var path := String(scenery.get_path_to(node))
		var seats = node.get_meta("placements", node.get_meta("seats", []))
		# Names the engine makes up differ from build to build.
		return ["" if path.contains("@") else path, node.get_class(), node.transform, hash(seats)])
