extends SceneTree

# smoke: timeout=300s
# What somebody in Camp wishes for (camp_wishes.gd, wish_thing.gd, camp_wish.gd), in a real park:
#   - it waits where its row says, only while its wish is open, and a ball that takes it keeps its speed;
#   - the hook finds it, and hooking takes it too;
#   - it hangs behind the ball, in the room it has there, and no hit takes it off;
#   - a run that is won has it in the yard, a run that is lost leaves it where the ball last stood, for the next run;
#   - an old profile, or a broken row in a profile, reads as a thing nobody touched.
#
#   --plant-wish-won-lost   the won run ends as a lost one
#   --plant-wish-lost-won   the lost run ends as a won one
#   --plant-wish-drags      the ball loses speed as it takes the thing

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Profile := preload("res://src/core/profile.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const CampWish := preload("res://src/world/camp_wish.gd")
const CarriedThing := preload("res://src/presentation/carried_thing.gd")

const WHO := "runner_gunner"
const AT := Vector2(-60.0, -560.0)
const YARD := Vector2(10.5, 22.0)
const ROW := {"model": "res://assets/models/world_one/flume_pump_whistle_lod60.glb", "map": "park_test", "at": AT,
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
	_table()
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
	await _start()
	var from: Vector3 = _game.ctx.terrain.spawn_point(1)
	var ahead: Vector3 = _game.ctx.terrain.entry_heading(1) * AHEAD_M
	_at = Vector2(from.x + ahead.x, from.z + ahead.z)
	Wishes.use({WHO: ROW.merged({"map": String(_game.ctx.terrain.map().park["map"]), "at": _at}, true)})
	await _start()
	_t.check("nobody is free, so nothing waits", _thing.waits_at() == null)

	_game.ctx.profile.unlock_pilot(WHO)
	await _camp(false, ROW.wish)
	await _start()
	var waits: Variant = _thing.waits_at()
	if not _t.check("the thing waits in the park", waits != null):
		_end()
		return
	_t.near("where its row says", Vector2(waits.x, waits.z).distance_to(_at), 0.0, 0.1)
	_reach(_thing.hook_at())
	var with: float = await _roll_into(waits)
	_t.eq("rolling into its post takes it", Wishes.carried(_game.run), WHO)
	_t.check("and nothing waits there any more", _thing.waits_at() == null)
	_t.near("and costs the ball no speed", with, await _roll_into(waits), 0.3)
	await _on_the_ball()
	_game.flow.enter_stage(1, Vector3.ZERO, true)
	await _frames(3)
	_t.check("after a retry it is still on the ball, and not on its post too", Wishes.carried(_game.run) == WHO and _thing.waits_at() == null)

	var fell: Vector3 = waits + Vector3(24.0, 0.0, 18.0)
	await _stand_at(fell)
	var stood: Vector3 = _game.player.shown_position()
	_game.flow.end_run_summary(T.plant_active("--plant-wish-lost-won"))
	_t.check("a lost run brings nothing home", not Wishes.is_home(_game.ctx.profile, WHO))
	await _start()
	waits = _thing.waits_at()
	_t.check("the next run finds it where the ball last stood", waits != null and waits.distance_to(stood) < 1.6, "%s, %s" % [waits, stood])
	if waits != null:
		_game.events.grapple_fired.emit(_thing.hook_at())
	_t.eq("hooking takes it", Wishes.carried(_game.run), WHO)
	_game.flow.end_run_summary(not T.plant_active("--plant-wish-won-lost"))
	_t.check("a won run brings it home", Wishes.is_home(_game.ctx.profile, WHO))
	await _camp(true, ROW.thanks)
	Wishes.use({WHO: ROW.merged({"thanks": ""}, true)})
	Wishes.bring_home(_game.ctx.profile, WHO)
	await _camp(true, "")
	await _start()
	_t.check("what is home waits nowhere", _thing.waits_at() == null and Wishes.carried(_game.run) == "")
	_end()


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
	Wishes.leave(profile, "b", "park_dam", Vector3(1.0, 2.0, 3.0))
	_t.eq("a thing that lies in a park comes before a new wish", Wishes.open(profile), "b")
	_t.check("saves", profile.save(), profile.last_error)
	var again := Profile.new(PATH)
	again.load_profile()
	_t.eq("and it lies there after a load", Wishes.place(again, "b"), {"map": "park_dam", "at": Vector3(1.0, 2.0, 3.0)})
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	Wishes.bring_home(again, "b")
	_t.check("saves again", again.save(), again.last_error)
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_t.eq("one that is home is granted", Wishes.open(again), "a")
	_t.eq("home in one copy of a profile is home", _state_of(Profile.merge(before, after)), Wishes.HOME)
	_t.eq("in either order", _state_of(Profile.merge(after, before)), Wishes.HOME)
	for broken: Variant in [7, {"a": 3}, {"a": {"state": "left", "map": "park_dam"}}, {"a": {"state": "left", "map": "park_dam", "at": [1, "x", 2]}}]:
		again.camp_set(Wishes.KEY, broken)
		_t.eq("a broken row is a thing nobody touched: %s" % str(broken), Wishes.place(again, "a"), {"map": "park_test", "at": AT})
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
	for i in 60:
		var had: bool = _thing.waits_at() != null
		await physics_frame
		if T.plant_active("--plant-wish-drags") and had and _thing.waits_at() == null:
			_game.player.reset_to(_game.player.shown_position(), _game.player.state.velocity * 0.7)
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


func _stand_at(spot: Vector3) -> void:
	_game.player.reset_to(_game.ctx.terrain.drop_point(spot.x, spot.z, 1.02))
	for i in 30:
		await physics_frame


func _camp(home: bool, words: String) -> void:
	if _game.flow.state != _game.flow.TITLE:
		_game.flow.show_title()
	await _frames(2)
	var hub = _game.camp_hub
	hub.enter_walk()
	await _frames(3)
	var wish = hub.root.get_node("Wishes")
	_t.eq("the post in the yard stands %s" % ("with the thing on it" if home else "empty"), wish.posts(), {WHO: home})
	var spoken := []
	var hear := func(_speaker: String, _row: String, line: String): spoken.append(line)
	hub.pilot_quipped.connect(hear)
	hub.ball.reset_to(hub.root.position + hub.crew_figure(WHO).position + Vector3(2.0, 1.2, 2.0))
	for i in 40:
		await physics_frame
	hub.pilot_quipped.disconnect(hear)
	if words == "":
		_t.check("without a line its pilot is silent, with no empty bubble", spoken.is_empty() and hub.quip_caller() == "", str(spoken))
	else:
		_t.eq("and its pilot says so", hub.quip_words(), words)
	hub.leave_walk()
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
