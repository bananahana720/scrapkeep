extends SceneTree

# smoke: timeout=420s
# What somebody in Camp wishes for (camp_wishes.gd, wish_thing.gd, camp_wish.gd), in a real park:
#   - it waits where its row says, only while its wish is open, and a ball that takes it keeps its speed;
#   - the hook finds it, and hooking takes it too;
#   - it hangs behind the ball, in the room it has there, and no hit takes it off; off the course it is gone from it;
#   - a run that is won has it in the yard, after one that is lost it is back on its post;
#   - the wish is said once and then every third visit, the thanks count once they are spoken;
#   - an old profile, a broken row in a profile or a row with a part missing breaks nothing;
#   - with the game's own rows one thing waits, in its own park and nowhere else, and nobody else in Camp wishes;
#   - each of them stands clear in its own place there, the hook finds it, and it costs no speed;
#   - one that sits on a pole turns, and whirls when the ball rolls by;
#   - rubbed bright, a thing keeps its lamps;
#   - its place in the yard is off the ways the ball takes from the start, and in sight from there;
#   - a hook aimed at a machine beside it takes the machine, and takes the thing only where that covers the machine;
#   - closing the game with it on the ball and going on with the run keeps it there, and after a crash it is in one
#     place, on the ball or on its post, and the post itself stands there either way;
#   - a seat has somebody on it in Camp, who sinks with it once the ball is near, and is back at the table without it;
#   - a seat on its pole looks at the road, and nods without leaving the pole;
#   - the bright edge is one material, however many things wear it;
#   - the moment it is taken is seen and heard at the ball: it leaps there, lands large under its star, a bell rings once,
#     and nothing stops. One that comes back with the run has none. With less motion it only gleams.
# The parks are run at 60, 90 and 120 Hz, with a thing that hangs from an arm and with one that sits on a pole.
#
#   --plant-wish-won-lost   the won run ends as a lost one
#   --plant-wish-lost-won   the lost run ends as a won one
#   --plant-wish-still     the thing on the pole does not notice the ball
#   --plant-wish-stiff     the seat does not give under whoever sits on it
#   --plant-wish-no-post   the post goes away together with the thing
#   --plant-wish-opens     what hangs on the ball has the paint of what stands in the park
#   --plant-wish-unseen     the thing is on the ball without a moment of its own
#   --plant-wish-again      what comes back with the run has the moment too
#   --plant-wish-drags      the game itself slows the ball as it takes the thing (wish_thing.gd is changed before it loads)

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Profile := preload("res://src/core/profile.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const CampWish := preload("res://src/world/camp_wish.gd")
const CarriedThing := preload("res://src/presentation/carried_thing.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Layout := preload("res://src/world/camp_layout.gd")
const Kit := preload("res://src/world/camp_kit.gd")
const Continued := preload("res://tests/support/continued_run.gd")

const WHO := "runner_gunner"
const AT := Vector2(-60.0, -560.0)
const YARD := Vector2(10.5, 22.0)
const ROW := {"model": "res://assets/models/world_one/flume_pump_whistle_lod60.glb", "map": "park_dam", "at": AT,
	"yard": {"at": YARD, "yaw": 90.0}, "does": "whistle", "wish": "It used to have a voice.", "thanks": "There it is."}
const ON_TOP := "pylon_engineer"
const SITS := "tarn"
const PATH := "user://camp_wish_test/profile.json"
const ROLL := 20.0
const AHEAD_M := 45.0
const CLEAR_M := 2.6
# How far a post in the yard keeps from the straight ways out of the start, and how far off and aside it may stand.
const WAY_M := 4.5
const SIGHT_M := 45.0
const SIGHT_DEG := 30.0
# How far beside the thing, seen from the ball, a machine behind it has to be for the hook to take the machine.
const COVER_M := 1.8
# The longest the moment of taking may last after the ball has rolled on.
const WATCH_S := 3.0

var _t := T.new("camp_wish_test")
var _game
var _thing
var _at := AT
# The pilot whose thing is looked at, and its row.
var _who := WHO
var _row: Dictionary = ROW


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	for file in DirAccess.get_files_at(PATH.get_base_dir()):
		DirAccess.remove_absolute(PATH.get_base_dir().path_join(file))
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-wish-drags"):
		_plant(WishThing, "func _take() -> void:\n", "\tctx.player.reset_to(ctx.player.shown_position(), ctx.player.state.velocity * 0.7)\n")
	if T.plant_active("--plant-wish-still"):
		_plant(CampWish, "func _spin(_id: String) -> void:\n", "\treturn\n")
	if T.plant_active("--plant-wish-stiff"):
		_plant(CampWish, "func _sit(id: String) -> void:\n", "\treturn\n")
	if T.plant_active("--plant-wish-opens"):
		_plant(Kit, "static func carried(key: String) -> Material:\n", "\treturn polished(key)\n")
	if T.plant_active("--plant-wish-unseen"):
		_plant(CarriedThing, "func _take() -> void:\n", "\treturn\n")
	if T.plant_active("--plant-wish-again"):
		_plant(WishThing, "func left_from() -> Vector3:\n", "\treturn global_position\n")
	if T.plant_active("--plant-wish-no-post"):
		_plant(WishThing, "func _bare() -> void:\n", "\t_id = \"\"\n\t_stand.queue_free()\n\treturn\n")
	_table()
	_view()
	_paints()
	_lamps()
	_edge_widths()
	_edges()
	_leaning()
	_calmly()
	Wishes.use()
	_yard()
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	_game.player.source = Intent.Scripted.new()
	await _frames(3)
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_thing = _game.world.wish
	await _own_rows()
	await _seat()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for id: String in [WHO, ON_TOP]:
			_who = id
			_row = ROW if id == WHO else Wishes.ROWS[id]
			await _season()
	Engine.physics_ticks_per_second = 90
	_end()


# A fault in the game's own code, as the first thing a function does.
func _plant(what: GDScript, head: String, fault: String) -> void:
	_t.check("the plant finds its place", what.source_code.contains(head))
	what.source_code = what.source_code.replace(head, head + fault)
	what.reload()


# The game's own rows, with every pilot free.
func _own_rows() -> void:
	var profile = _game.ctx.profile
	for id: String in Wishes.ROWS:
		profile.unlock_pilot(id)
	var first := Wishes.open(profile)
	var order: Array[String] = []
	while Wishes.open(profile) != "":
		var next_id := Wishes.open(profile)
		order.append(next_id)
		Wishes.bring_home(profile, next_id)
	var prof_obj: Object = profile
	var thing_obj: Object = _thing
	prof_obj.call("camp_set", Wishes.KEY, {})
	await _start()
	for stage in range(1, StageDefs.COUNT + 1):
		prof_obj.call("camp_set", Wishes.KEY, {})
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		await _frames(2)
		for i in order.size():
			_who = order[i]
			if i > 0:
				thing_obj.call("refresh")
				await _frames(2)
			await _check_own_stage(stage)
			Wishes.bring_home(profile, _who)
	prof_obj.call("camp_set", Wishes.KEY, {})
	_game.flow.show_title()
	await _frames(2)
	var hub = _game.camp_hub
	var said := []
	var hear := func(_speaker: String, row_id: String, _line: String): said.append(row_id)
	hub.pilot_quipped.connect(hear)
	hub.enter_walk()
	await _frames(3)
	_t.eq("one post stands in the yard, and it is empty", hub.root.get_node("Wishes").posts(), {first: false} if first != "" else {})
	for id: String in hub.crew_standing():
		await _beside(id)
	hub.pilot_quipped.disconnect(hear)
	var odd := said.filter(func(row_id): return (row_id.begins_with("wish_") and row_id != "wish_" + first) or row_id.begins_with("thanks_"))
	_t.eq("nobody else wishes and nobody thanks", odd, [])
	hub.leave_walk()
	profile.camp_set(Wishes.KEY, {})
	await _frames(2)
	await _all_home()


# A thing in the place its row gives it, and in no other park.
func _check_own_stage(stage: int) -> void:
	var row := Wishes.row(_who)
	var here: bool = String(_game.ctx.terrain.map().park.get("map", "")) == row["map"]
	_t.check("%s: %s in the park of stage %d" % [_who, "it waits" if here else "nothing waits", stage], (_thing.waits_at() != null) == here)
	if not here or _thing.waits_at() == null:
		return
	var waits: Vector3 = _thing.waits_at()
	_t.near("where its row says", Vector2(waits.x, waits.z).distance_to(row["at"]), 0.0, 0.1)
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = SphereShape3D.new()
	room.shape.radius = CLEAR_M
	room.transform.origin = waits + Vector3.UP * (CLEAR_M + 1.2)
	var close: Array = _game.get_world_3d().direct_space_state.intersect_shape(room).filter(func(hit): return hit.collider.name != "Bite")
	_t.check("with open air round it", close.is_empty(), str(close.map(func(hit): return hit.collider.get_path())))
	_reach(_thing.hook_at())
	_beside_a_machine(_thing.hook_at())
	var with: float = await _roll_into(waits)
	_t.eq("rolling into it takes it", Wishes.carried(_game.run), _who)
	_t.near("at no cost in speed", with, await _roll_into(waits), 0.3)
	Wishes.carry(_game.run, "")


func _beside(id: String) -> void:
	var hub = _game.camp_hub
	# Behind its back, where nobody else at the table is nearer.
	hub.ball.reset_to(hub.root.global_transform * (hub.crew_figure(id).position + hub.crew_figure(id).basis.z.normalized() * 2.0 + Vector3.UP * 1.2))
	for i in roundi(0.45 * Engine.physics_ticks_per_second):
		await physics_frame


# From the first wish to the thing at home.
func _season() -> void:
	var profile = _game.ctx.profile
	profile.camp_set(Wishes.KEY, {})
	await _start()
	var from: Vector3 = _game.ctx.terrain.spawn_point(1)
	var ahead: Vector3 = _game.ctx.terrain.entry_heading(1) * AHEAD_M
	_at = Vector2(from.x + ahead.x, from.z + ahead.z)
	Wishes.use({_who: _row.merged({"map": String(_game.ctx.terrain.map().park["map"]), "at": _at}, true)})
	for visit in 5:
		await _camp(false, _row.wish if visit % 3 == 0 else "", visit % 3 != 0)
	await _at_the_gate()
	await _start()
	var waits: Variant = _thing.waits_at()
	if not _t.check("the thing waits in the park", waits != null):
		return
	_t.near("where its row says", Vector2(waits.x, waits.z).distance_to(_at), 0.0, 0.1)
	_reach(_thing.hook_at())
	var with: float = await _roll_into(waits, true)
	_t.eq("rolling into its post takes it", Wishes.carried(_game.run), _who)
	_t.check("and nothing waits there any more", _thing.waits_at() == null)
	_t.check("nor can the empty post be hooked", not _thing.has_node("Bite"))
	_t.near("and costs the ball no speed", with, await _roll_into(waits), 0.3)
	await _on_the_ball()
	_game.flow.enter_stage(1, Vector3.ZERO, true)
	await _frames(3)
	_t.check("after a retry it is still on the ball, and not on its post too", Wishes.carried(_game.run) == _who and _thing.waits_at() == null)
	# A run that goes on finds it noted, and hangs it on a ball that has nothing yet.
	Wishes.carry(_game.run, "")
	await _frames(2)
	Wishes.carry(_game.run, _who)
	await _frames(2)
	_t.check("one that comes back with the run just hangs there", _hung() == _who and not _hanging().arriving())

	_game.flow.end_run_summary(T.plant_active("--plant-wish-lost-won"))
	await _frames(3)
	_t.eq("off the course nothing hangs on the ball", _hung(), "")
	_t.check("a lost run brings nothing home", not Wishes.is_home(profile, _who))
	await _start()
	waits = _thing.waits_at()
	_t.check("the next run finds it on its post again", waits != null and Vector2(waits.x, waits.z).distance_to(_at) < 0.1, str(waits))
	if waits != null:
		_game.player.reset_to(waits + Vector3(0.0, 2.0, 14.0))
		await physics_frame
		_game.player.grapple_to(_thing.hook_at(), Vector3.BACK, _thing.get_node("Bite"))
		await physics_frame
		_t.check("the rope holds as long as the ball hangs on it", _thing.has_node("Bite") and _game.player.kit.hooked)
		_game.player.release_grapple()
		for i in 3:
			await physics_frame
		_t.check("and then the post is nothing to hook", not _thing.has_node("Bite"))
	_t.eq("hooking takes it", Wishes.carried(_game.run), _who)
	_game.flow.end_run_summary(not T.plant_active("--plant-wish-won-lost"))
	await _frames(3)
	_t.check("a won run brings it home", Wishes.is_home(profile, _who))
	_t.eq("and off the ball", _hung(), "")
	await _walk_past()
	_t.check("thanks nobody heard are not said yet", not Wishes.thanked(profile, _who))
	await _camp(true, _row.thanks)
	if WishThing.turns(_who):
		await _whirls()
	_t.check("once spoken they are", Wishes.thanked(profile, _who))
	_t.eq("two walks after one run are one morning", Wishes.mornings(profile, _who), 1)
	await _start()
	_t.check("what is home waits nowhere", _thing.waits_at() == null and Wishes.carried(_game.run) == "")
	_game.flow.end_run_summary(false)
	await _walk_past()
	_t.eq("the next run brings the next morning", Wishes.mornings(profile, _who), 2)
	Wishes.bring_home(profile, _who)
	_t.check("home twice is home once", Wishes.mornings(profile, _who) == 2 and Wishes.thanked(profile, _who))
	Wishes.use({_who: _row.merged({"thanks": ""}, true)})
	profile.camp_set(Wishes.KEY, {})
	Wishes.bring_home(profile, _who)
	await _camp(true, "")
	_t.check("whoever has no thanks to say is done with it", Wishes.thanked(profile, _who))
	Wishes.use()


# The pilot who wishes is the one who flies next, so nobody says it, and still its post stands empty.
func _at_the_gate() -> void:
	await _start(_who)
	_game.flow.end_run_summary(false)
	_game.flow.show_title()
	await _frames(2)
	var hub = _game.camp_hub
	hub.enter_walk()
	await _frames(3)
	_t.check("the pilot at the gate is not at the table", not _who in hub.crew_standing(), str(hub.crew_standing()))
	_t.eq("and the empty post stands all the same", hub.root.get_node("Wishes").posts(), {_who: false})
	hub.leave_walk()
	await _frames(2)


# How far the thing turns in ten frames, with the ball far off and then beside it.
func _whirls() -> void:
	var hub = _game.camp_hub
	_game.flow.show_title()
	await _frames(2)
	hub.enter_walk()
	await _frames(3)
	var post: Node3D = hub.root.get_node("Wishes").post_of(_who)
	var far := await _turned(post, Vector3(0.0, 1.2, 30.0))
	var near := await _turned(post, Vector3(0.0, 1.2, 3.0))
	_t.check("it turns by itself", far > 0.01, "%.3f" % far)
	_t.check("and whirls when the ball rolls by", near > far * 2.5, "%.3f, %.3f by itself" % [near, far])
	hub.leave_walk()
	await _frames(2)


# Everybody home with what they wished for: each has a corner, and a coat stand is no weather vane.
func _all_home() -> void:
	var profile: Object = _game.ctx.profile
	for id: String in Wishes.ids():
		Wishes.bring_home(profile, id)
	var hub: Node = _game.camp_hub
	hub.call("enter_walk")
	await _frames(3)
	var yard: Node3D = hub.get("root")
	var standing: Array = hub.call("crew_standing")
	var bare := standing.filter(func(id: String) -> bool: return not yard.has_node("Company_" + id))
	var _corners: bool = _t.check("everybody who is home has a corner", standing.size() >= 6 and bare.is_empty(), "%s without, of %s" % [bare, standing])
	for id: String in Wishes.ids().filter(func(id: String) -> bool: return WishThing.stands(id) and not WishThing.is_seat(id)):
		var post: Node3D = yard.get_node("Wishes").call("post_of", id)
		var turned := await _turned(post, Vector3(0.0, 1.2, 3.0))
		var _still: bool = _t.check("%s: its thing turns only if the wind can take it" % id, turned > 0.01 if id == ON_TOP else turned < 0.001, "%.3f" % turned)
	var post_at: Node3D = yard.get_node("Wishes").call("post_of", WHO)
	var mouth: Vector3 = yard.get_node("Wishes").call("mouth", WHO)
	var hung: Vector3 = post_at.transform * (post_at.get_node("Thing") as Node3D).position
	var off := Vector2(mouth.x - post_at.position.x, mouth.z - post_at.position.z).length()
	var _steam: bool = _t.check("the whistle's steam leaves the whistle, clear of its post", mouth.distance_to(hung) < 0.05 and off > 0.4, "%.2f m from the post" % off)
	hub.call("leave_walk")
	profile.call("camp_set", Wishes.KEY, {})
	await _frames(2)


func _turned(post: Node3D, off: Vector3) -> float:
	var thing: Node3D = post.get_node("Thing")
	var sum := 0.0
	for i in 12:
		_game.camp_hub.ball.reset_to(post.global_position + off)
		var before := thing.rotation.y
		await process_frame
		if i >= 2:
			sum += absf(angle_difference(before, thing.rotation.y))
	return sum


func _walk_past() -> void:
	_game.flow.show_title()
	await _frames(2)
	_game.camp_hub.enter_walk()
	await _frames(3)
	_game.camp_hub.leave_walk()
	await _frames(2)


func _hung() -> String:
	var seen: Array = _game.find_children(CarriedThing.NODE, "", true, false)
	return seen[0].shown() if seen.size() == 1 else "none"


# A model that brings a body of its own hangs there without it.
func _view() -> void:
	var source := Node3D.new()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	source.add_child(body)
	for part in [shape, mesh]:
		body.add_child(part)
	for part in [body, shape, mesh]:
		part.owner = source
	var scene := PackedScene.new()
	scene.pack(source)
	source.free()
	var path := PATH.get_base_dir().path_join("solid.tscn")
	_t.eq("a model with a body is written", ResourceSaver.save(scene, path), OK)
	Wishes.use({"a": ROW.merged({"model": path}, true)})
	var thing := WishThing.view("a", Vector3.ONE)
	_t.check("nothing in the thing can be touched", thing.find_children("*", "CollisionShape3D", true, false).is_empty()
		and thing.find_children("*", "CollisionObject3D", true, false).all(func(part): return part.collision_layer == 0 and part.collision_mask == 0))
	_t.eq("and it is still to be seen", thing.find_children("*", "MeshInstance3D", true, false).size(), 1)
	thing.free()


# A lamp has no metal to rub.
func _lamps() -> void:
	var source := Node3D.new()
	for slot in ["camp_bulb", "camp_iron"]:
		var mesh := MeshInstance3D.new()
		mesh.name = slot
		mesh.mesh = BoxMesh.new()
		mesh.mesh.material = StandardMaterial3D.new()
		mesh.mesh.material.resource_name = slot
		source.add_child(mesh)
		mesh.owner = source
	var scene := PackedScene.new()
	scene.pack(source)
	source.free()
	var path := PATH.get_base_dir().path_join("lamp.tscn")
	_t.eq("a model with a lamp is written", ResourceSaver.save(scene, path), OK)
	Wishes.use({"a": ROW.merged({"model": path}, true)})
	for clean in [false, true]:
		var thing := WishThing.view("a", Vector3.ONE, clean)
		var wears := {}
		for mesh: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
			wears[String(mesh.name)] = mesh.get_surface_override_material(0)
		_t.eq("its lamp shines, rubbed bright or not", wears.get("camp_bulb"), Kit.material("bulb"))
		_t.eq("and its iron is as it should be", wears.get("camp_iron"), Kit.polished("iron") if clean else Kit.material("iron"))
		thing.free()


# A big thing drawn small kept an edge too thin to hold together.
func _edge_widths() -> void:
	var off := ""
	for id: String in Wishes.ids().filter(func(id: String) -> bool: return WishThing.glints(id)):
		var thing := WishThing.view(id, WishThing.ROOM)
		WishThing.add_edge(thing)
		var scaled := (thing.get_child(0) as Node3D).scale.x
		for mesh: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
			var wide := (mesh.material_overlay as StandardMaterial3D).grow_amount * scaled
			if absf(wide - WishThing.EDGE_M) > 0.005:
				off += "%s %.3f m " % [id, wide]
		thing.free()
	var _even: bool = _t.check("the bright edge is as wide on every wish", off == "", off)


func _edges() -> void:
	Wishes.use({"a": ROW.merged({"glints": true})})
	var holder := Node3D.new()
	var worn := {}
	for i in 2:
		var post := WishThing.post(holder, Transform3D.IDENTITY, "a")
		for mesh: MeshInstance3D in WishThing.hang(post, "a").find_children("*", "MeshInstance3D", true, false):
			worn[mesh.material_overlay] = true
	_t.check("two things share one bright edge", worn.size() == 1 and worn.keys().all(is_instance_valid), str(worn))
	holder.free()


func _leaning() -> void:
	Wishes.use()
	var holder := Node3D.new()
	var post := WishThing.post(holder, Transform3D.IDENTITY, SITS, 2.0)
	var thing := WishThing.hang(post, SITS)
	var model := thing.get_child(0) as Node3D
	var face := deg_to_rad(float(Wishes.ROWS[SITS]["face"]))
	var road := Vector3(sin(face), 0.0, cos(face))
	var least := INF
	var most := -INF
	var off := 0.0
	for i in 600:
		WishThing.nod(post, thing, SITS, i * 0.05)
		off = maxf(off, (thing.transform * model.transform * Vector3.ZERO).distance_to(Vector3.UP * 2.0))
		var lean := (thing.transform * model.transform).basis.y.normalized().dot(road)
		least = minf(least, lean)
		most = maxf(most, lean)
	_t.check("the pan of a seat on its pole looks at the road", least > 0.4 and most < 0.9, "%.2f to %.2f" % [least, most])
	_t.check("it nods", most - least > 0.08, "%.2f" % (most - least))
	_t.check("and its foot stays on the pole", off < 0.001, "%.4f m" % off)
	holder.free()


# The seat under its pilot in Camp.
func _seat() -> void:
	var profile = _game.ctx.profile
	_who = SITS
	Wishes.use({SITS: Wishes.ROWS[SITS]})
	profile.unlock_pilot(SITS)
	await _start()
	_game.flow.end_run_summary(false)
	var hub = _game.camp_hub
	await _walk(true)
	var table: Vector3 = hub.crew_figure(SITS).position
	_t.eq("its arm in the yard is empty", hub.root.get_node("Wishes").posts(), {SITS: false})
	await _walk(false)
	Wishes.bring_home(profile, SITS)
	await _walk(true)
	var figure: Node3D = hub.crew_figure(SITS)
	var post: Node3D = hub.root.get_node("Wishes").post_of(SITS)
	hub.ball.reset_to(post.global_position + Vector3(0.0, 1.2, 30.0))
	await _frames(3)
	var high := figure.position.y
	_t.check("its pilot sits there instead of at the table", Vector2(figure.position.x, figure.position.z).distance_to(Wishes.ROWS[SITS]["yard"]["at"]) < 0.4, str(figure.position))
	_t.near("where the ball meets them", hub.zone_position("crew_" + SITS).distance_to(figure.global_position), 0.0, 0.01)
	await _frames(20)
	_t.near("high on it while nobody is near", figure.position.y, high, 0.001)
	var said := []
	var hear := func(_speaker: String, row_id: String, _line: String): said.append(row_id)
	hub.pilot_quipped.connect(hear)
	hub.ball.reset_to(post.global_position + Vector3(8.0, 1.2, 8.0))
	var last := high
	var drop := 0.0
	var off := 0.0
	for i in ceili(CampWish.SIT_S / 0.05):
		hub.ball.reset_to(post.global_position + Vector3(8.0, 1.2, 8.0))
		hub.root.get_node("Wishes")._process(0.05)
		drop = maxf(drop, last - figure.position.y)
		last = figure.position.y
		off = maxf(off, _off_the_seat(post, figure))
	hub.pilot_quipped.disconnect(hear)
	_t.check("the seat gives", high - figure.position.y > 0.12, "%.3f m" % (high - figure.position.y))
	_t.check("very slowly", drop < 0.006, "%.4f m in a twentieth of a second" % drop)
	_t.check("with them on it all the way", off < 0.01, "%.3f m" % off)
	_t.eq("and nothing is said about it", said.filter(func(row_id): return row_id.ends_with(SITS)), [])
	var low := figure.position.y
	await _frames(20)
	_t.near("and then it holds", figure.position.y, low, 0.001)
	await _walk(false)
	profile.camp_set(Wishes.KEY, {})
	await _walk(true)
	_t.near("without it they are at the table again", hub.crew_figure(SITS).position.distance_to(table), 0.0, 0.001)
	await _walk(false)
	# Whoever flies next is out at the gate, and their seat stands empty.
	Wishes.bring_home(profile, SITS)
	# Only a pilot whose body is ready can wait at the gate.
	var def: Resource = _game.flow.classes.filter(func(row): return String(row.id) == SITS)[0]
	var was_ready: bool = def.body_ready
	def.body_ready = true
	await _start(SITS)
	_game.flow.end_run_summary(false)
	await _walk(true)
	post = hub.root.get_node("Wishes").post_of(SITS)
	var bare := (post.get_node("Thing") as Node3D).position.y
	hub.ball.reset_to(post.global_position + Vector3(3.0, 1.2, 3.0))
	await _frames(30)
	_t.check("with its pilot at the gate nobody sits on it", not SITS in hub.crew_standing() and absf((post.get_node("Thing") as Node3D).position.y - bare) < 0.001)
	def.body_ready = was_ready
	await _walk(false)
	profile.camp_set(Wishes.KEY, {})


# How far above or below the top of the pan somebody sits.
func _off_the_seat(post: Node3D, figure: Node3D) -> float:
	var thing: Node3D = post.get_node("Thing")
	return (thing.global_transform * (thing.get_child(0) as Node3D).transform * Vector3(0.0, WishThing.SIT_M, 0.0)).distance_to(figure.global_position)


func _walk(on: bool) -> void:
	if on:
		if _game.flow.state != _game.flow.TITLE:
			_game.flow.show_title()
			await _frames(2)
		_game.camp_hub.enter_walk()
	else:
		_game.camp_hub.leave_walk()
	await _frames(3)


func _yard() -> void:
	for id: String in Wishes.ids():
		var at: Vector2 = Wishes.row(id)["yard"]["at"]
		var close := []
		for place: String in Layout.PLACES:
			var near := Geometry2D.get_closest_point_to_segment(at, Layout.START, Layout.spot(place))
			if near.distance_to(at) < WAY_M:
				close.append("%s %.1f m" % [place, near.distance_to(at)])
		_t.eq("%s: its post stands off every way out of the start" % id, close, [])
		var from := at - Layout.START
		_t.check("and in sight from there", from.length() < SIGHT_M
			and absf(rad_to_deg(from.angle_to(Layout.spot("gate") - Layout.START))) < SIGHT_DEG, str(from))


# A ball goes for a machine with the thing near its line: aimed at the middle of the machine, first out of nothing and
# then with the thing as the last look's choice, which is held on to a little.
func _beside_a_machine(bite: Vector3) -> void:
	var kit = _game.player.kit
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var ball := bite + Vector3(0.0, 0.5, 18.0)
	var eye := ball + Vector3(0.0, 1.0, 4.0)
	var machine := StaticBody3D.new()
	machine.collision_layer = Augments.ENEMY_MASK
	machine.add_to_group("enemy")
	_game.add_child(machine)
	var took := func(off: Vector3, held: bool) -> bool:
		kit.lock_body = null
		kit.aim = Harpoon.target(kit, _game.tuning, space, [], eye, eye.direction_to(bite), ball) if held else {}
		machine.global_position = bite + off
		var aim: Dictionary = Harpoon.target(kit, _game.tuning, space, [machine], eye, eye.direction_to(machine.global_position), ball)
		return aim.get("body") == machine
	for held in [false, true]:
		var how := "held on to before" if held else "at first look"
		_t.check("a machine in front of it is hooked, %s" % how, took.call(Vector3(0.0, 0.0, 5.0), held))
		for side: float in [-1.0, 1.0]:
			_t.check("one beside it too", took.call(Vector3(2.0 * side, 0.0, 0.0), held))
			var least := 0.0
			while least < 6.0 and not took.call(Vector3(least * side, 0.0, -5.0) * Vector3(27.0 / 22.0, 1.0, 1.0), held):
				least += 0.1
			print("camp_wish_test: %s, a machine 5 m behind the thing is hooked from %.1f m beside it on" % [how, least])
			_t.check("and one behind it, as soon as the thing no longer covers it", least <= COVER_M, "%.1f m" % least)
	machine.free()


func _closed_and_continued() -> void:
	_who = WHO
	var kept = Continued.new(self, "camp_wish_test_run")
	for crash in [false, true]:
		await kept.start(1)
		_game = kept.game
		_game.ctx.calm = true
		_game.ctx.profile.unlock_pilot(WHO)
		# The profile lives on from one round to the next, and the first round has brought the thing home.
		_game.ctx.profile.camp_set(Wishes.KEY, {})
		_game.ctx.profile.save()
		var from: Vector3 = _game.ctx.terrain.spawn_point(1) + _game.ctx.terrain.entry_heading(1) * AHEAD_M
		Wishes.use({WHO: ROW.merged({"map": String(_game.ctx.terrain.map().park["map"]), "at": Vector2(from.x, from.z)}, true)})
		_game.flow.enter_stage(1, Vector3.ZERO, false)
		await kept.built()
		var waits: Variant = _game.world.wish.waits_at()
		if not _t.check("it waits before the game is closed", waits != null):
			break
		await _roll_into(waits)
		_t.eq("and rides on the ball", Wishes.carried(_game.run), WHO)
		if not crash:
			_game.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		kept.close()
		_game = kept.boot()
		await _frames(2)
		# A test's game begins with an empty profile.
		_game.ctx.profile.unlock_pilot(WHO)
		_t.check("the run goes on after %s" % ("a crash" if crash else "the window was closed"), _game.flow.resume_run())
		await kept.built()
		await _frames(3)
		var rides := Wishes.carried(_game.run) == WHO
		_t.check("it is in one place", rides != (_game.world.wish.waits_at() != null), "on the ball: %s" % rides)
		_t.eq("and the ball shows it when it is there", _hung(), WHO if rides else "")
		var posts: Array = _game.world.wish.get_children().filter(func(part): return String(part.name).begins_with("WishPost") and not part.is_queued_for_deletion())
		_t.check("its post stands all the same", posts.size() == 1 and posts[0].has_node("Thing") != rides, str(posts))
		if not crash:
			_t.check("closed in good order, that is the ball", rides)
			_game.flow.end_run_summary(true)
			await _frames(3)
			_t.check("and a won run still brings it home", Wishes.is_home(_game.ctx.profile, WHO))
		kept.close()
	_game = null


func _end() -> void:
	_game.free()
	await _closed_and_continued()
	Wishes.use()
	if _game != null:
		_game.free()
	await _frames(2)
	quit(_t.verdict())


func _table() -> void:
	var fresh := Profile.new(PATH.replace("profile", "waiting"))
	fresh.load_profile()
	for id: String in Wishes.ROWS:
		fresh.unlock_pilot(id)
	_t.check("nobody wishes for a thing that is not made yet", Wishes.open(fresh) == "" or Wishes.ROWS[Wishes.open(fresh)].has("model"), Wishes.open(fresh))
	var rows := {"a": ROW, "b": ROW, "c": ROW}
	Wishes.use(rows)
	var profile := Profile.new(PATH)
	profile.load_profile()
	_t.eq("a profile from before there were wishes has none open", Wishes.open(profile), "")
	for id in ["b", "a"]:
		profile.unlock_pilot(id)
	_t.eq("whoever was freed last wishes first", Wishes.open(profile), "a")
	profile.camp_set(Wishes.KEY, {"b": {"state": "left", "map": "park_dam", "at": [1.0, 2.0, 3.0]}})
	_t.eq("a place a thing was once dropped at counts no more", Wishes.open(profile), "a")
	Wishes.heard(profile, "a")
	_t.check("saves", profile.save(), profile.last_error)
	var again := Profile.new(PATH)
	again.load_profile()
	_t.check("a wish that was said is not said again after a load", not Wishes.due(again, "a"))
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	Wishes.bring_home(again, "b")
	_t.check("saves again", again.save(), again.last_error)
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_t.eq("one that is home is granted", Wishes.open(again), "a")
	_t.eq("home in one copy of a profile is home", _state_of(Profile.merge(before, after)), Wishes.HOME)
	_t.eq("in either order", _state_of(Profile.merge(after, before)), Wishes.HOME)
	var odd := {"camp": {Wishes.KEY: {"b": {"state": 5}}}}
	_t.eq("home wins over a broken row", _state_of(Profile.merge(before.merged(odd, true), after)), Wishes.HOME)
	for broken: Variant in [7, {"a": 3}, {"a": {"state": 5}}, {"a": {"since": "x", "mornings": [], "thanked": 3}}]:
		again.camp_set(Wishes.KEY, broken)
		_t.check("a broken row is a thing nobody touched: %s" % str(broken),
			Wishes.open(again) == "a" and Wishes.due(again, "a") and Wishes.mornings(again, "a") == 0 and not Wishes.thanked(again, "a"))
	for part in ["model", "map", "at", "yard"]:
		var half := ROW.duplicate(true)
		half.erase(part)
		Wishes.use({"a": half})
		_t.eq("a row without its %s is no wish yet" % part, Wishes.ids(), [])
	for wrong: Dictionary in [{"map": "park_nowhere"}, {"map": 4}, {"yard": {"at": YARD}}, {"at": "here"}]:
		Wishes.use({"a": ROW.merged(wrong, true)})
		_t.eq("nor is one with a wrong part: %s" % str(wrong), Wishes.ids(), [])
	_t.check("the parks a row can name are there", ParkDefs.PARKS.size() == StageDefs.COUNT)
	_t.check("the whistle comes closer to right every morning",
		absf(CampWish.pitch(1) - 1.0) > absf(CampWish.pitch(2) - 1.0) and absf(CampWish.pitch(5) - 1.0) < 0.03)


func _state_of(doc: Dictionary) -> String:
	return doc["camp"][Wishes.KEY]["b"]["state"]


# With `flies` at the controls, or else anybody but the pilot whose thing is looked at: whoever flew last sits at the gate.
func _start(flies := "") -> void:
	if _game.flow.state != _game.flow.TITLE:
		_game.flow.show_title()
	_game.flow.press_start()
	var pilots: Array = _game.flow.classes.map(func(def): return String(def.id))
	_game.flow.choose_class(pilots.find(flies) if flies != "" else 1 if pilots[0] == _who else 0)
	await _frames(4)


# The hook's own aim, from a ball a rope's length off.
func _reach(bite: Vector3) -> void:
	var ball := bite + Vector3(0.0, 0.5, 18.0)
	var aim: Dictionary = Harpoon.target(_game.player.kit, _game.tuning, _game.get_world_3d().direct_space_state, [], ball + Vector3(0, 1, 4),
		(ball + Vector3(0, 1, 4)).direction_to(bite), ball)
	_t.check("the hook finds it", bool(aim.get("hook_point", false)) and (aim.point as Vector3).distance_to(bite) < 1.2, str(aim))


# How fast the ball is past the post. The second time there is nothing to take.
func _roll_into(waits: Vector3, watch := false) -> float:
	_game.player.reset_to(_game.ctx.terrain.drop_point(waits.x, waits.z + 9.0, 1.02), Vector3(0.0, 0.0, -ROLL))
	var rung := _bells()
	var seen := {"large": 0.0, "star": false, "off": 0.0, "slow": 1.0}
	for i in roundi(0.67 * Engine.physics_ticks_per_second):
		await physics_frame
		if watch:
			_look(seen)
	var speed: float = _game.player.state.velocity.length()
	if watch:
		var left := WATCH_S
		while _hanging().arriving() and left > 0.0:
			await process_frame
			left -= _game.get_process_delta_time()
			_look(seen)
		_t.check("it leaps to the ball from outside it", seen.off > 1.5, "%.2f m off its place" % seen.off)
		_t.check("it lands there large", seen.large > 1.8, "%.2f times its size" % seen.large)
		_t.check("under its star", seen.star)
		_t.eq("a bell rings for it once", _bells() - rung, 1)
		_t.check("nothing stops for it", is_equal_approx(seen.slow, 1.0) and not paused, "time at %.2f" % seen.slow)
		_t.check("and then it hangs in its place", not _hanging().arriving() and not _hanging().has_node("Flash")
			and _hanging().get_node("Thing").scale.is_equal_approx(Vector3.ONE))
	return speed


func _look(seen: Dictionary) -> void:
	var hung := _hanging()
	seen.slow = minf(seen.slow, Engine.time_scale)
	if hung == null or not hung.arriving():
		return
	var thing: Node3D = hung.get_node("Thing")
	seen.large = maxf(seen.large, thing.scale.x)
	seen.off = maxf(seen.off, thing.position.length())
	seen.star = seen.star or hung.get_node("Flash").visible


func _hanging() -> Node3D:
	var all: Array = _game.find_children(CarriedThing.NODE, "", true, false)
	return all[0] if all.size() == 1 else null


func _bells() -> int:
	return _game.presentation.audio.cue_log.filter(func(cue): return "bay_bell_ring" in str(cue)).size()


# With less motion it does not leap and does not swell.
func _calmly() -> void:
	for k in 30:
		var now := CarriedThing.moment(k * 0.05, true)
		if now.way != 1.0 or now.large != 1.0 or now.bright > WishThing.GLEAM:
			_t.check("with less motion the thing only gleams", false, str(now))
			return
	_t.check("with less motion the thing only gleams", CarriedThing.moment(0.5, true).bright > 0.0)


func _on_the_ball() -> void:
	await _frames(3)
	var seen: Array = _game.find_children(CarriedThing.NODE, "", true, false)
	if not _t.check("it hangs on the ball", seen.size() == 1 and seen[0].shown() == _who and seen[0].has_node("Thing"), str(seen)):
		return
	var hung = seen[0]
	var room: Vector3 = CarriedThing.ROOM
	var box := AABB(CarriedThing.HOOK - Vector3(room.x * 0.5, room.y, room.z * 0.5), room).grow(0.05)
	# A seat hangs a little further back, clear of the iron that holds it.
	box = box.expand(box.end + Vector3(0.0, 0.0, CarriedThing.SEAT_BACK))
	for mesh: MeshInstance3D in hung.get_node("Thing").find_children("*", "MeshInstance3D", true, false):
		var at: Transform3D = Transform3D(Basis.IDENTITY, CarriedThing.HOOK) * hung.global_transform.affine_inverse() * mesh.global_transform
		_t.check("inside the room it has: %s" % mesh.name, box.encloses(at * mesh.get_aabb()), str(at * mesh.get_aabb()))
	_t.eq("nothing of it opens up before the lens", _opening(hung), [])
	var most := 0.0
	for i in 30:
		_game.player.reset_to(_game.player.shown_position(), Vector3(0.0, 0.0, -8.0 if i % 10 < 5 else -24.0))
		await process_frame
		most = maxf(most, hung.swing().length())
	_t.check("it swings when the ball is pulled about", most > 0.05, "%.3f" % most)
	_game.run.damage(5.0, "test")
	await _frames(2)
	_t.eq("a hit does not take it off", Wishes.carried(_game.run), _who)


# What the game's own rows hang on the ball stays whole, and the same thing on its post opens like the park round it.
func _paints() -> void:
	Wishes.use(Wishes.ROWS)
	for id: String in Wishes.ROWS:
		if not Wishes.ROWS[id].has("model"):
			continue
		var worn := WishThing.view(id, CarriedThing.ROOM, true, true)
		var waits := WishThing.view(id, CarriedThing.ROOM)
		_t.eq("%s on the ball stays whole" % id, _opening(worn), [])
		_t.check("%s on its post opens" % id, not _opening(waits).is_empty())
		worn.free()
		waits.free()


# The surfaces that the lens looks through when the ball is behind them.
func _opening(of: Node3D) -> Array:
	var open := []
	for mesh: MeshInstance3D in of.find_children("*", "MeshInstance3D", true, false):
		for k in mesh.mesh.get_surface_count():
			var look := mesh.get_active_material(k) as ShaderMaterial
			if look != null and look.get_shader_parameter("carried") != true:
				open.append("%s %d" % [mesh.name, k])
	return open


# `other`: whatever else its pilot says on this visit is all right.
func _camp(home: bool, words: String, other := false) -> void:
	if _game.flow.state != _game.flow.TITLE:
		_game.flow.show_title()
	await _frames(2)
	var hub = _game.camp_hub
	hub.enter_walk()
	await _frames(3)
	var wish = hub.root.get_node("Wishes")
	_t.eq("the post in the yard stands %s" % ("with the thing on it" if home else "empty"), wish.posts(), {_who: home})
	var voice := String(LoreRows.camp_quip(_who)["speaker"])
	var said := []
	var hear := func(speaker: String, row_id: String, line: String):
		if speaker == voice:
			said.append([row_id, line])
	hub.pilot_quipped.connect(hear)
	# Whoever spoke on the walk before may still have to finish.
	for i in 8:
		await _beside(_who)
		if not said.is_empty():
			break
	hub.pilot_quipped.disconnect(hear)
	if other:
		_t.check("the wish is not said on this visit", not said.is_empty() and said[0][0] != "wish_" + _who, str(said))
	elif words == "":
		_t.eq("without a line its pilot is silent, with no empty bubble", said, [])
	else:
		_t.eq("and its pilot says so", said.map(func(line): return line[1]), [words])
	hub.leave_walk()
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
