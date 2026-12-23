extends SceneTree

# smoke: timeout=300s
# What somebody in Camp wishes for (camp_wishes.gd, wish_thing.gd, camp_wish.gd), in a real park:
#   - it waits where its row says, only while its wish is open, and a ball that takes it keeps its speed;
#   - the hook finds it, and hooking takes it too;
#   - it hangs behind the ball, in the room it has there, and no hit takes it off; off the course it is gone from it;
#   - a run that is won has it in the yard, after one that is lost it is back on its post;
#   - the wish is said once and then every third visit, the thanks count once they are spoken;
#   - an old profile, a broken row in a profile or a row with a part missing breaks nothing;
#   - with the game's own rows Camp and all six parks stay silent as long as no thing is made.
# The parks are run at 90 and at 120 Hz.
#
#   --plant-wish-won-lost   the won run ends as a lost one
#   --plant-wish-lost-won   the lost run ends as a won one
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

const WHO := "runner_gunner"
const AT := Vector2(-60.0, -560.0)
const YARD := Vector2(10.5, 22.0)
const ROW := {"model": "res://assets/models/world_one/flume_pump_whistle_lod60.glb", "map": "park_dam", "at": AT,
	"yard": {"at": YARD, "yaw": 90.0}, "does": "whistle", "wish": "It used to have a voice.", "thanks": "There it is."}
const PATH := "user://camp_wish_test/profile.json"
const ROLL := 20.0
const AHEAD_M := 45.0

var _t := T.new("camp_wish_test")
var _game
var _thing
var _at := AT


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	for file in DirAccess.get_files_at(PATH.get_base_dir()):
		DirAccess.remove_absolute(PATH.get_base_dir().path_join(file))
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-wish-drags"):
		_plant_drag()
	_table()
	_view()
	Wishes.use()
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	_game.player.source = Intent.Scripted.new()
	await _frames(3)
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_thing = _game.world.wish
	await _silent()
	for hz in [90, 120]:
		Engine.physics_ticks_per_second = hz
		await _season()
	Engine.physics_ticks_per_second = 90
	_end()


# A fault in the game's own code: taking the thing costs speed.
func _plant_drag() -> void:
	var script: GDScript = WishThing
	var head := "func _take() -> void:\n"
	_t.check("the plant finds its place", script.source_code.contains(head))
	script.source_code = script.source_code.replace(head, head + "\tctx.player.reset_to(ctx.player.shown_position(), ctx.player.state.velocity * 0.7)\n")
	script.reload()


# The game's own rows, with every pilot free.
func _silent() -> void:
	var profile = _game.ctx.profile
	for id: String in Wishes.ROWS:
		profile.unlock_pilot(id)
	if not Wishes.ids().is_empty():
		return
	await _start()
	for stage in range(1, StageDefs.COUNT + 1):
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		await _frames(2)
		_t.check("nothing waits in the park of stage %d" % stage, _thing.waits_at() == null and _thing.get_child_count() == 0)
	_game.flow.show_title()
	await _frames(2)
	var hub = _game.camp_hub
	var said := []
	var hear := func(_speaker: String, row_id: String, _line: String): said.append(row_id)
	hub.pilot_quipped.connect(hear)
	hub.enter_walk()
	await _frames(3)
	_t.eq("no post stands in the yard", hub.root.get_node("Wishes").posts(), {})
	for id: String in hub.crew_standing():
		await _beside(id)
	hub.pilot_quipped.disconnect(hear)
	_t.check("nobody wishes and nobody thanks", not said.any(func(row_id): return row_id.begins_with("wish_") or row_id.begins_with("thanks_")), str(said))
	_t.eq("and nothing is written down", profile.camp_get(Wishes.KEY, {}), {})
	hub.leave_walk()
	await _frames(2)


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
	Wishes.use({WHO: ROW.merged({"map": String(_game.ctx.terrain.map().park["map"]), "at": _at}, true)})
	for visit in 5:
		await _camp(false, ROW.wish if visit % 3 == 0 else "", visit % 3 != 0)
	await _start()
	var waits: Variant = _thing.waits_at()
	if not _t.check("the thing waits in the park", waits != null):
		return
	_t.near("where its row says", Vector2(waits.x, waits.z).distance_to(_at), 0.0, 0.1)
	_reach(_thing.hook_at())
	var with: float = await _roll_into(waits)
	_t.eq("rolling into its post takes it", Wishes.carried(_game.run), WHO)
	_t.check("and nothing waits there any more", _thing.waits_at() == null)
	_t.check("nor can the empty post be hooked", not _thing.has_node("Bite"))
	_t.near("and costs the ball no speed", with, await _roll_into(waits), 0.3)
	await _on_the_ball()
	_game.flow.enter_stage(1, Vector3.ZERO, true)
	await _frames(3)
	_t.check("after a retry it is still on the ball, and not on its post too", Wishes.carried(_game.run) == WHO and _thing.waits_at() == null)

	_game.flow.end_run_summary(T.plant_active("--plant-wish-lost-won"))
	await _frames(3)
	_t.eq("off the course nothing hangs on the ball", _hung(), "")
	_t.check("a lost run brings nothing home", not Wishes.is_home(profile, WHO))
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
	_t.eq("hooking takes it", Wishes.carried(_game.run), WHO)
	_game.flow.end_run_summary(not T.plant_active("--plant-wish-won-lost"))
	await _frames(3)
	_t.check("a won run brings it home", Wishes.is_home(profile, WHO))
	_t.eq("and off the ball", _hung(), "")
	await _walk_past()
	_t.check("thanks nobody heard are not said yet", not Wishes.thanked(profile, WHO))
	await _camp(true, ROW.thanks)
	_t.check("once spoken they are", Wishes.thanked(profile, WHO))
	_t.eq("two walks after one run are one morning", Wishes.mornings(profile, WHO), 1)
	await _start()
	_t.check("what is home waits nowhere", _thing.waits_at() == null and Wishes.carried(_game.run) == "")
	_game.flow.end_run_summary(false)
	await _walk_past()
	_t.eq("the next run brings the next morning", Wishes.mornings(profile, WHO), 2)
	Wishes.bring_home(profile, WHO)
	_t.check("home twice is home once", Wishes.mornings(profile, WHO) == 2 and Wishes.thanked(profile, WHO))
	Wishes.use({WHO: ROW.merged({"thanks": ""}, true)})
	profile.camp_set(Wishes.KEY, {})
	Wishes.bring_home(profile, WHO)
	await _camp(true, "")
	_t.check("whoever has no thanks to say is done with it", Wishes.thanked(profile, WHO))
	Wishes.use()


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


func _end() -> void:
	Wishes.use()
	_game.queue_free()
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


func _start() -> void:
	if _game.flow.state != _game.flow.TITLE:
		_game.flow.show_title()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(4)


# The hook's own aim, from a ball a rope's length off.
func _reach(bite: Vector3) -> void:
	var ball := bite + Vector3(0.0, 0.5, 18.0)
	var aim: Dictionary = Harpoon.target(_game.player.kit, _game.tuning, _game.get_world_3d().direct_space_state, [], ball + Vector3(0, 1, 4),
		(ball + Vector3(0, 1, 4)).direction_to(bite), ball)
	_t.check("the hook finds it", bool(aim.get("hook_point", false)) and (aim.point as Vector3).distance_to(bite) < 1.2, str(aim))


# How fast the ball is past the post. The second time there is nothing to take.
func _roll_into(waits: Vector3) -> float:
	_game.player.reset_to(_game.ctx.terrain.drop_point(waits.x, waits.z + 9.0, 1.02), Vector3(0.0, 0.0, -ROLL))
	for i in roundi(0.67 * Engine.physics_ticks_per_second):
		await physics_frame
	return _game.player.state.velocity.length()


func _on_the_ball() -> void:
	await _frames(3)
	var seen: Array = _game.find_children(CarriedThing.NODE, "", true, false)
	if not _t.check("it hangs on the ball", seen.size() == 1 and seen[0].shown() == WHO and seen[0].has_node("Thing"), str(seen)):
		return
	var hung = seen[0]
	var box := AABB(CarriedThing.HOOK - Vector3(0.22, 0.48, 0.21), CarriedThing.ROOM).grow(0.01)
	for mesh: MeshInstance3D in hung.find_children("*", "MeshInstance3D", true, false):
		var at: Transform3D = Transform3D(Basis.IDENTITY, CarriedThing.HOOK) * hung.global_transform.affine_inverse() * mesh.global_transform
		_t.check("inside the room it has: %s" % mesh.name, box.encloses(at * mesh.get_aabb()), str(at * mesh.get_aabb()))
	var most := 0.0
	for i in 30:
		_game.player.reset_to(_game.player.shown_position(), Vector3(0.0, 0.0, -8.0 if i % 10 < 5 else -24.0))
		await process_frame
		most = maxf(most, hung.swing().length())
	_t.check("it swings when the ball is pulled about", most > 0.05, "%.3f" % most)
	_game.run.damage(5.0, "test")
	await _frames(2)
	_t.eq("a hit does not take it off", Wishes.carried(_game.run), WHO)


# `other`: whatever else its pilot says on this visit is all right.
func _camp(home: bool, words: String, other := false) -> void:
	if _game.flow.state != _game.flow.TITLE:
		_game.flow.show_title()
	await _frames(2)
	var hub = _game.camp_hub
	hub.enter_walk()
	await _frames(3)
	var wish = hub.root.get_node("Wishes")
	_t.eq("the post in the yard stands %s" % ("with the thing on it" if home else "empty"), wish.posts(), {WHO: home})
	var voice := String(LoreRows.camp_quip(WHO)["speaker"])
	var said := []
	var hear := func(speaker: String, row_id: String, line: String):
		if speaker == voice:
			said.append([row_id, line])
	hub.pilot_quipped.connect(hear)
	# Whoever spoke on the walk before may still have to finish.
	for i in 8:
		await _beside(WHO)
		if not said.is_empty():
			break
	hub.pilot_quipped.disconnect(hear)
	if other:
		_t.check("the wish is not said on this visit", not said.is_empty() and said[0][0] != "wish_" + WHO, str(said))
	elif words == "":
		_t.eq("without a line its pilot is silent, with no empty bubble", said, [])
	else:
		_t.eq("and its pilot says so", said.map(func(line): return line[1]), [words])
	hub.leave_walk()
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
