extends SceneTree

const Wishes := preload("res://src/core/camp_wishes.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Layout := preload("res://src/world/camp_layout.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const T := preload("res://tests/support/t.gd")

# The crew at home (camp_hub.gd), on the real title's walk:
#   - every freed pilot but the one the gate launches sits in Camp, and nobody else does; whoever is still missing
#     has a cup waiting on their empty seat;
#   - each sits at their own place, on something, at a height a seat has, and no two share one;
#   - a pilot is drawn only: no collider, no body, no area of their own, never in a target group;
#   - each is busy with something of their own while nobody is near, holds still with reduced motion, and turns their
#     head to a ball that rolls by;
#   - the ball rolling up to one puts their line on the caller plate (caller id and words from LoreRows.CAMP_QUIPS)
#     and sends pilot_quipped once a walk, however often the ball comes back; the next walk they speak again, and a
#     pilot not there has a quip zone that does not listen;
#   - the B-sides the profile has found, and only those, stand as sleeves in the record bin by the jukebox, in the
#     order they were found, drawn as one MultiMesh each for the bins and the sleeves, from code-built meshes;
#   - the door of the stove by the road swings when the ball comes by (camp_stove_test.gd has the rest);
#   - Camp keeps to six lamps, and they are out while nobody walks there;
#   - a new walk picks up a change of gate pilot and a new B-side.

const LAMPS := 6
const SEAT_M := Vector2(0.5, 1.6)

var _t := T.new("camp_living_test")
var _game
var _hub
var _said: Array = []


func _initialize() -> void:
	# A pilot who misses something says that before their own lines; camp_wish_test has those words.
	Wishes.use({})
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _put(at: Vector3) -> void:
	_game.player.reset_to(at)
	_game.player.body().global_position = at
	await _physics(4)


# The ball set down 3 m from a pilot, off to their side and behind the bench.
func _beside(class_id: String) -> void:
	var figure: Node3D = _hub.crew_figure(class_id)
	await _put(figure.global_transform * Vector3(1.6, 0.6, 2.6))


func _away() -> void:
	await _put(_hub.spawn_position())


# Which way a sitter's head points on the ground, after `seconds` of the hub's own steps.
func _head(class_id: String, seconds := 0.0) -> Vector2:
	for i in ceili(seconds * 30.0):
		_hub._process(1.0 / 30.0)
	var sitter = _hub.crew_figure(class_id).get_meta("sitter")
	var skeleton: Skeleton3D = sitter.get_skeleton()
	skeleton.reset_bone_poses()
	sitter.step_now()
	var bone := skeleton.find_bone("head")
	var turned := skeleton.get_bone_global_pose(bone).basis * skeleton.get_bone_global_rest(bone).basis.inverse()
	var fore: Vector3 = skeleton.global_basis * turned * skeleton.global_basis.inverse() * -_hub.crew_figure(class_id).global_basis.z
	return Vector2(fore.x, fore.z).normalized()


func _pose(class_id: String) -> Array:
	var sitter = _hub.crew_figure(class_id).get_meta("sitter")
	var skeleton: Skeleton3D = sitter.get_skeleton()
	skeleton.reset_bone_poses()
	sitter.step_now()
	return range(skeleton.get_bone_count()).map(func(bone: int): return skeleton.get_bone_pose_rotation(bone))


func _b_sides(count: int, skip := 0) -> Array:
	var out: Array = []
	for id in TuneRows.ids() + RadioTakes.take_ids():
		if String(RadioTakes.track(String(id)).get("tier", "")) == "b-side":
			if skip > 0:
				skip -= 1
				continue
			out.append(String(id))
			if out.size() == count:
				break
	return out


func _not_b_side() -> String:
	for id in TuneRows.ids() + RadioTakes.take_ids():
		if String(RadioTakes.track(String(id)).get("tier", "")) == "take":
			return String(id)
	return ""


func _lamps() -> int:
	return _hub.root.find_children("*", "Light3D", true, false).filter(func(light: Light3D): return light.is_visible_in_tree() and light.light_energy > 0.0).size()


func _check_figures(ids: Array) -> void:
	var spots := {}
	for id: String in ids:
		var figure: Node3D = _hub.crew_figure(id)
		var solids := figure.find_children("*", "CollisionObject3D", true, false) + figure.find_children("*", "CollisionShape3D", true, false)
		_t.check("%s has no collider, body or area" % id, solids.is_empty(), str(solids))
		var grouped := ([figure] + figure.find_children("*", "", true, false)).filter(func(n: Node): return not n.get_groups().is_empty())
		_t.check("%s is in no group (never a target)" % id, grouped.is_empty(), str(grouped.map(func(n): return n.get_groups())))
		var high: float = figure.position.y - _hub.plaza_top(Vector2(figure.position.x, figure.position.z))
		_t.check("%s sits at the height of a seat" % id, high > SEAT_M.x and high < SEAT_M.y, "%.2f m" % high)
		spots[Vector2(snappedf(figure.position.x, 0.8), snappedf(figure.position.z, 0.8))] = id
	_t.eq("nobody shares a seat", spots.size(), ids.size())


func _check_busy(ids: Array) -> void:
	await _away()
	var before := {}
	for id: String in ids:
		before[id] = _pose(id)
	var waiting := ids.duplicate()
	for sample in 60:
		for i in 10:
			_hub._process(1.0 / 30.0)
		for id: String in waiting.duplicate():
			var now := _pose(id)
			if range(now.size()).any(func(k: int): return (now[k] as Quaternion).angle_to(before[id][k]) > 0.12):
				waiting.erase(id)
	_t.check("everyone is busy with something while nobody is near", waiting.is_empty(), "idle: %s" % [waiting])
	for id: String in ids:
		var sitter = _hub.crew_figure(id).get_meta("sitter")
		sitter.step(1.0, true)
		var still := _pose(id)
		sitter.step(1.0, true)
		var after := _pose(id)
		_t.check("%s keeps their seat with reduced motion" % id, range(still.size()).all(func(k: int): return (still[k] as Quaternion).angle_to(after[k]) < 0.12))


# At the full table every zone overlaps: one speaks, the plate is theirs until they are done, then the next does.
func _check_turns(ids: Array) -> void:
	await _quiet()
	_said.clear()
	await _beside("tally")
	await _frames(3)
	var near: int = _hub.inside_ids().filter(func(id: String): return id.begins_with("crew_")).size()
	_t.check("the ball by the table is by more than one of them", near > 1, str(_hub.inside_ids()))
	_t.eq("one speaks", _said.size(), 1)
	var words: String = _hub.quip_words()
	await _frames(10)
	_t.check("nobody talks over them", _said.size() == 1 and _hub.quip_words() == words, str(_said))
	await _quiet()
	_hub._process(_hub.QUIP_REST_S + 0.1)
	_t.check("then somebody else does", _said.size() == 2 and _said[1][0] != _said[0][0], "%s of %s" % [_said, ids])


# Lets the line on the plate run out, however long it is.
func _quiet() -> void:
	_hub._process(30.0)
	if _hub._quip_tween != null and _hub._quip_tween.is_valid():
		_hub._quip_tween.custom_step(_hub.QUIP_FADE_S + 0.1)
	await _frames(1)


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_hub = _game.camp_hub
	var profile = _game.ctx.profile
	profile.unlock_pilot("runner_gunner")
	profile.unlock_pilot("tally")
	var found := _b_sides(3)
	var other := _not_b_side()
	_t.check("the catalogue has b-sides and a take to plant", found.size() == 3 and other != "", "%s / %s" % [found, other])
	for tune in [found[0], other, found[1], found[2]]:
		profile.hear_tune(tune)
	_hub.pilot_quipped.connect(func(speaker: String, row_id: String, words: String): _said.append([speaker, row_id, words]))

	_game.screen_key(KEY_K)
	await _frames(5)
	_t.check("K enters the walk", _hub.walking and _hub.built, "")
	_t.check("Camp is lit, and by no more than six lamps", _lamps() > 0 and _lamps() <= LAMPS, str(_lamps()))
	_t.eq("the gate launches Sable on this profile", String(_game.gate_pilot().id), "pylon_engineer")
	var standing: Array = _hub.crew_standing()
	standing.sort()
	_t.eq("the freed pilots are home, and not the one the gate launches", standing, ["runner_gunner", "tally"])
	_t.check("a pilot not yet freed is not built", _hub.crew_figure("demolitions_caster") == null and not _hub.zone_ids().has("crew_demolitions_caster"), "")
	for i in _game.flow.classes.size():
		var id := String(_game.flow.classes[i].id)
		var home: bool = _game.pilot_unlocked(_game.flow.classes[i])
		var waits: Vector3 = _hub.to_local_in("camp_table", "seat_%d" % i)
		_t.eq("%s: the cup waits on the seat only while they are missing" % id, _hub.yard.cups[i].position.distance_to(waits) < 0.1, not home)
	_check_figures(standing)
	await _put(_hub.yard.places["stove"].global_transform * Vector3(0.0, 1.2, 7.0))
	for i in 12:
		_hub._process(1.0 / 30.0)
	_t.check("the stove by the road notices the ball", _hub.stove.ajar() > _hub.stove.HANGS + 0.3, "%.2f" % _hub.stove.ajar())
	_t.eq("and a lid clinks", _hub.root.find_children("WorldSound_camp_stove*", "", false, false).size(), 1)
	await _away()

	# The quip: the ball rolls up to Rivet.
	var ahead := _head("runner_gunner", 3.0)
	await _beside("runner_gunner")
	await _frames(2)
	var rivet := LoreRows.camp_quip("runner_gunner")
	_t.eq("Rivet's caller id is on the plate", _hub.quip_caller(), "rivet")
	_t.eq("the plate shows Rivet's line for this walk", _hub.quip_words(), LoreRows.camp_quip_text(rivet, _hub.walks))
	_t.check("the line is one of Rivet's", (rivet["text"] as Array).has(_hub.quip_words()), _hub.quip_words())
	_t.eq("pilot_quipped hands out the caller id, the row and the words", _said, [["rivet", "camp.quip.rivet", _hub.quip_words()]])
	_t.check("the plate is the caller plate, in Rivet's colour", _hub._quip_tile.speaker == "rivet" and _hub._quip_tile.visible, "")
	_game.ctx.calm = false
	var figure: Node3D = _hub.crew_figure("runner_gunner")
	await _put(figure.global_transform * Vector3(3.0, 0.6, -0.5))
	var to: Vector3 = _game.player.shown_position() - figure.global_position
	var way := Vector2(to.x, to.z).normalized()
	var turned := _head("runner_gunner", 3.0)
	_t.check("Rivet turns their head to the ball", turned.dot(way) > ahead.dot(way) + 0.35, "%.2f, was %.2f" % [turned.dot(way), ahead.dot(way)])
	await _away()
	await _quiet()
	await _put(figure.global_transform * Vector3(2.0, 0.6, 0.0))
	await _frames(2)
	_t.eq("once a walk: coming back says nothing new", _said.size(), 1)
	await _away()
	await _quiet()
	await _beside("tally")
	await _frames(2)
	_t.eq("Tally speaks too", _said.size() == 2 and _said[1][0] == "tally", true)
	await _quiet()
	_t.eq("the plate goes after its time", _hub.quip_words(), "")

	# The records.
	_t.eq("the bin holds the found b-sides, in the order found, and no take", _hub.shelved_records(), found)
	var records: Node3D = _hub.piece("moss_jukebox").get_node("Records")
	var sleeves := records.get_node("Sleeves") as MultiMeshInstance3D
	var bins := records.get_node("Bins") as MultiMeshInstance3D
	_t.eq("one sleeve a b-side, in one MultiMesh", sleeves.multimesh.instance_count, 3)
	_t.eq("one bin", bins.multimesh.instance_count, 1)
	_t.check("sleeve and bin are code-built meshes, not primitives", sleeves.multimesh.mesh is ArrayMesh and bins.multimesh.mesh is ArrayMesh, "")
	# A headless run keeps no MultiMesh colours, so the inks are read where the hub picks them.
	for ink: Color in _hub.SLEEVE_INKS:
		_t.check("a sleeve ink is no purple (ruling ci)", ink.s < 0.15 or ink.h * 360.0 < 300.0 or ink.h * 360.0 > 330.0, ink.to_html())
	var inked := true
	for id in found:
		inked = inked and _hub.SLEEVE_INKS.has(_hub.sleeve_ink(id)) and _hub.sleeve_ink(id) == _hub.sleeve_ink(String(id) + "")
	_t.check("a sleeve's colour is its id's pick of the inks, the same every time", inked, "")

	# A new walk: Rivet flew last, so the gate launches Rivet and Sable is home; a new b-side joins the bin.
	_game.screen_key(KEY_K)
	await _frames(3)
	_t.check("K leaves the walk", not _hub.walking, "")
	_t.eq("no lamp of Camp burns behind the title", _lamps(), 0)
	profile.set_last_pilot("runner_gunner")
	var fourth: String = _b_sides(1, 3)[0]
	profile.hear_tune(fourth)
	var walks_before: int = _hub.walks
	_game.screen_key(KEY_K)
	await _frames(5)
	standing = _hub.crew_standing()
	standing.sort()
	_t.eq("the next walk seats the crew round the new gate pilot", standing, ["pylon_engineer", "tally"])
	_t.check("the hidden pilot's quip zone stops listening, the others' listen",
		not (_hub._zones["crew_runner_gunner"]["area"] as Area3D).monitoring and (_hub._zones["crew_tally"]["area"] as Area3D).monitoring
		and (_hub._zones["crew_pylon_engineer"]["area"] as Area3D).monitoring, "")
	_t.eq("the walk count steps", _hub.walks, walks_before + 1)
	_t.eq("the new b-side joins the bin", _hub.shelved_records(), found + [fourth])
	_t.eq("four sleeves", sleeves.multimesh.instance_count, 4)
	await _beside("tally")
	await _frames(2)
	_t.check("a new walk, a new line", _said.size() == 3 and _said[2][0] == "tally"
		and _said[2][2] == LoreRows.camp_quip_text(LoreRows.camp_quip("tally"), _hub.walks), str(_said))

	# Everyone home.
	_game.screen_key(KEY_K)
	await _frames(5)
	for pilot in _game.flow.classes:
		profile.unlock_pilot(String(pilot.id))
	_game.screen_key(KEY_K)
	await _frames(5)
	standing = _hub.crew_standing()
	_t.eq("all pilots except the player have a place", standing.size(), _game.flow.classes.size() - 1)
	_check_figures(standing)
	await _check_busy(standing)
	await _check_turns(standing)
	Wishes.use()
	quit(_t.verdict())
