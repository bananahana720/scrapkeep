extends SceneTree

# The places people left (scene_set.gd), on level ground with no drawn world.
# (a) every row in every park's props file has its own id and a model that is there;
# (b) none of it is solid, so nothing in it can hold a ball;
# (c) a ball passing in front leaves it whole; one rolling through between the posts takes bench, boots and boards
#     with it, and the roof and the posts stay up;
# (d) a chain knocked off its rail lets down what hangs on it; the clothes over the ball fly on with it, past the wall;
#     and no boot is left where its plank was; the breaking raises dust and is heard;
# (e) two posts gone bring down the roof over them with its clothes, and no other roof;
# (f) a second scene, a shelter against flying rock: its flag comes down with its pole, a ball through the open side takes
#     bench and board and stops at nothing, and the roof stays up as long as three of its posts do;
# (g) what flew lies on the ground, in the same place at 60, 90 and 120 Hz;
# (h) a third scene, a rack of empty hooks: a ball through the middle takes boards, hooks and shelf, both posts and the roof
#     stay up; and a row that asks for clear ground around it gets it from the scattered scenery, while the others ask nothing;
# (i) a fourth, a deck beside fallen rock: whatever stands on the deck goes with it, and the hammer comes down with the
#     plank it hangs on.
# PLANT --plant-solid -> (b) a solid stands in it
# PLANT --plant-rate  -> (g) one run is thrown a little harder
# PLANT --plant-clear -> (h) the clear ground is looked for beside the place it was asked for

const T := preload("res://tests/support/t.gd")
const SceneSet := preload("res://src/world/scene_set.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const SetDressing := preload("res://src/presentation/set_dressing.gd")
const PROPS := "res://src/world/park/props"
const ROW := {"id": "shed", "model": "world_two/pit_change_house", "at": [30, -362], "yaw_deg": -136.3}
const SHELTER := {"id": "face_shelter", "model": "world_two/pit_face_shelter", "at": [-250, 52], "yaw_deg": 180}
const RACK := {"id": "hook_rack", "model": "world_two/sink_hook_rack", "at": [-228, -579.5], "yaw_deg": 200, "raise": 0.5}
const POST := {"id": "listening_post", "model": "world_two/sink_listening_post", "at": [-212, -512], "yaw_deg": 137}
const GROUND_Y := 3.0
const WALL_Z := -2.2
const GRAVITY := 20.0
const LONG_ENOUGH_S := 6.0

var t := T.new("scene_set_test")
var _dusts := 0
var _sounds := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rows()
	var still := _stand()
	if T.plant_active("--plant-solid"):
		still.add_child(StaticBody3D.new())
	t.eq("nothing in it is solid", still.find_children("*", "CollisionObject3D", true, false).size(), 0)
	_roll(still, Vector3(-9, 1, 4.2), Vector3(9, 1, 4.2), 30.0)
	t.check("a ball passing in front leaves it whole", not still.broken and _gone(still, "").is_empty(), str(_gone(still, "")))
	still.free()
	for speed: float in [14.0, 30.0]:
		var through := _stand()
		_dusts = 0
		_sounds = 0
		_roll(through, Vector3(-4.6, 1, 7), Vector3(-4.6, 1, -7), speed)
		t.check("dust rises at the bench and at the wall", _dusts >= 2, str(_dusts))
		t.check("and both are heard", _sounds >= 2, str(_sounds))
		var what := "a ball at %d m/s through the middle of a bay" % int(speed)
		t.check(what + " takes boots", _gone(through, "boot").size() >= 2, str(_gone(through, "boot")))
		t.check(what + " takes the bench", _gone(through, "bit_bench").size() >= 2, str(_gone(through, "bit_bench")))
		t.eq(what + " leaves no boot in the air over the broken bench", _gone(through, "boot").size(), 10)
		t.check(what + " takes boards, not the wall", _gone(through, "bit_wall").size() in range(6, 18), str(_gone(through, "bit_wall").size()))
		t.eq(what + " leaves the posts", _gone(through, "post").size(), 0)
		t.eq(what + " leaves the roof", _gone(through, "roof").size(), 0)
		for chain: String in _gone(through, "chain"):
			var number := chain.split("_")[1]
			t.check("what hung on chain %s came down" % number, not _gone(through, "cloth_" + number).is_empty())
		var clothes := _gone(through, "cloth")
		t.check(what + " takes the clothes over it and leaves the next bay's", clothes.size() in [4, 5], str(clothes))
		var ahead := clothes.filter(func(id: String) -> bool: return through.to_local(_middle(through, id)).z < WALL_Z)
		t.check("they fly on over the wall and lie there", ahead.size() >= 3, str(ahead))
		t.eq("and the empty hooks still hang", _gone(through, "hook").size(), 0)
		_on_the_ground(through)
		through.free()
	var struck := _stand()
	_roll(struck, Vector3(-2.333, 1, 7), Vector3(-2.333, 1, -7), 24.0)
	t.eq("a frame's two posts bring down the roofs on both sides", _gone(struck, "roof"), ["roof_0", "roof_1"])
	t.check("with the clothes under them", _gone(struck, "cloth").size() >= 9, str(_gone(struck, "cloth")))
	t.eq("and the empty hooks on the far side still hang", _gone(struck, "hook").size() < 5, true)
	_on_the_ground(struck)
	struck.free()
	var places := []
	for hz: int in [60, 90, 120]:
		var speed := 25.0 if T.plant_active("--plant-rate") and hz == 90 else 24.0
		var place := _stand()
		_roll(place, Vector3(-4.6, 1, 7), Vector3(-4.6, 1, -7), speed, hz)
		var at := {}
		for id: String in _gone(place, ""):
			at[id] = _middle(place, id)
		places.append(at)
		place.free()
	for k in [1, 2]:
		t.eq("the same pieces go at every rate", places[k].keys(), places[0].keys())
		var most := 0.0
		for id in places[0]:
			most = maxf(most, places[0][id].distance_to(places[k].get(id, Vector3.INF)))
		t.check("and lie in the same places", most < 0.35, "%.3f m apart" % most)
	_shelter()
	_rack()
	_post()
	_clear_ground()
	quit(t.verdict())


func _rows() -> void:
	for file in DirAccess.get_files_at(PROPS):
		if file.get_extension() != "json":
			continue
		var ids := []
		for row in SceneSet.rows_of(file.get_basename()):
			t.check("%s %s stands once" % [file, row["id"]], row["id"] not in ids)
			ids.append(row["id"])
			t.check("%s has its model" % row["id"], ResourceLoader.exists(SceneSet.MODEL % row["model"]))


func _shelter() -> void:
	var flagged := _stand(SHELTER)
	_roll(flagged, Vector3(-3.3, 1, 8), Vector3(-3.3, 1, -2), 20.0)
	t.check("the flag comes down with its pole", _gone(flagged, "pole").size() == 1 and _gone(flagged, "cloth").size() == 1, str(_gone(flagged, "")))
	_on_the_ground(flagged)
	flagged.free()
	for speed: float in [14.0, 30.0]:
		var through := _stand(SHELTER)
		_roll(through, Vector3(0, 1, 9), Vector3(0, 1, -9), speed)
		var what := "a ball at %d m/s into the open side" % int(speed)
		t.check(what + " takes the bench", not _gone(through, "bit_bench").is_empty())
		t.check(what + " takes the board", not _gone(through, "bit_board").is_empty())
		t.check(what + " goes through the stones behind it", _gone(through, "bit_crib").size() >= 6, str(_gone(through, "bit_crib").size()))
		t.eq(what + " leaves the roof", _gone(through, "roof").size(), 0)
		_on_the_ground(through)
		through.free()
	var struck := _stand(SHELTER)
	_roll(struck, Vector3(2.4, 1, 9), Vector3(2.4, 1, -9), 24.0)
	t.eq("two of its posts bring the roof down", _gone(struck, "roof"), ["roof_0"])
	_on_the_ground(struck)
	struck.free()


func _rack() -> void:
	var passed := _stand(RACK)
	_roll(passed, Vector3(-9, 1, 3.4), Vector3(9, 1, 3.4), 30.0)
	t.check("a ball passing in front of the rack leaves it whole", not passed.broken and _gone(passed, "").is_empty(), str(_gone(passed, "")))
	passed.free()
	for speed: float in [14.0, 30.0]:
		var through := _stand(RACK)
		_roll(through, Vector3(0.3, 1, 7), Vector3(0.3, 1, -7), speed)
		var what := "a ball at %d m/s through the rack" % int(speed)
		t.check(what + " takes some of its nine boards", _gone(through, "bit_wall").size() in range(2, 8), str(_gone(through, "bit_wall")))
		t.check(what + " takes hooks", not _gone(through, "bit_rail").is_empty(), str(_gone(through, "bit_rail")))
		t.check(what + " takes the shelf", not _gone(through, "bit_bench").is_empty())
		t.eq(what + " leaves both posts", _gone(through, "post").size(), 0)
		t.eq(what + " leaves the roof", _gone(through, "roof").size(), 0)
		_on_the_ground(through)
		through.free()


func _post() -> void:
	var passed := _stand(POST)
	_roll(passed, Vector3(-11, 1, 4.6), Vector3(9, 1, 4.6), 30.0)
	t.check("a ball passing in front of the deck leaves it whole", not passed.broken and _gone(passed, "").is_empty(), str(_gone(passed, "")))
	passed.free()
	for speed: float in [14.0, 30.0]:
		var through := _stand(POST)
		_roll(through, Vector3(0.7, 1, 8), Vector3(0.7, 1, -7), speed)
		var what := "a ball at %d m/s over the deck" % int(speed)
		t.check(what + " takes planks", _gone(through, "bit_bench").size() >= 6, str(_gone(through, "bit_bench").size()))
		t.eq(what + " leaves no stool and no prop in the air", _gone(through, "boot"), ["boot_0", "boot_1"])
		t.check(what + " takes some of the board", _gone(through, "bit_wall").size() in range(2, 6), str(_gone(through, "bit_wall")))
		t.eq(what + " leaves the hammer on its plank", _gone(through, "hook").size() + _gone(through, "pole").size(), 0)
		_on_the_ground(through)
		through.free()
	var struck := _stand(POST)
	_roll(struck, Vector3(3.4, 1, 8), Vector3(3.4, 1, -7), 20.0)
	t.eq("the hammer comes down with its plank", _gone(struck, "hook") + _gone(struck, "pole"), ["hook_30", "pole_30"])
	_on_the_ground(struck)
	struck.free()
	var rock := _stand(POST)
	_roll(rock, Vector3(-3.6, 1, 8), Vector3(-3.6, 1, -8), 20.0)
	t.check("the fallen rock gives way", _gone(rock, "bit_crib").size() >= 5, str(_gone(rock, "bit_crib").size()))
	_on_the_ground(rock)
	rock.free()


func _clear_ground() -> void:
	var asked := 0
	for file in DirAccess.get_files_at(PROPS):
		if file.get_extension() != "json":
			continue
		var places := SceneSet.rows_of(file.get_basename())
		if places.is_empty():
			continue
		var map := ParkMap.new("res://src/world/park/" + file)
		var kept := SetDressing.keepouts(map, 1).filter(func(row: Dictionary) -> bool: return row["what"] == "little scene")
		var asking := places.filter(func(row: Dictionary) -> bool: return row.has("clear_m"))
		asked += asking.size()
		t.eq("%s keeps clear only what asks for it" % file, kept.size(), asking.size())
		for row: Dictionary in asking:
			var at := Vector2(row["at"][0], row["at"][1])
			var reach := float(row["clear_m"])
			var off := reach * 2.0 if T.plant_active("--plant-clear") else 0.0
			t.eq("nothing is scattered around %s" % row["id"], SetDressing.blocked(kept, at + Vector2(reach - 0.5 + off, 0.0), 0.0), "little scene")
			t.eq("and scenery goes on beyond it", SetDressing.blocked(kept, at + Vector2(reach + 0.5, 0.0), 0.0), "")
	t.check("a place asks for clear ground", asked > 0)


func _stand(row := ROW) -> SceneSet:
	var place := SceneSet.new()
	root.add_child(place)
	place.setup(row, {"ground": func(_x: float, _z: float) -> float: return GROUND_Y, "gravity": GRAVITY,
		"dust": func(_at: Vector3, _half: Vector3, _kind: String, _way: Vector3, _speed: float) -> void: _dusts += 1,
		"sfx": func(_id: String, _at: Vector3, _db: float, _pitch: float) -> void: _sounds += 1})
	place.set_process(false)
	place.set_physics_process(false)
	return place


func _roll(place: SceneSet, from: Vector3, to: Vector3, speed: float, hz := 60) -> void:
	var way := (to - from).normalized() * speed
	var delta := 1.0 / hz
	var ticks := ceili(from.distance_to(to) / speed * hz)
	for k in ticks + int(LONG_ENOUGH_S * hz):
		if k <= ticks:
			place.step_ball(place.global_transform * (from + way * k * delta), place.global_basis * way, delta)
		place._process(delta)


func _gone(place: SceneSet, prefix: String) -> Array:
	var names := place.fallen().filter(func(id: String) -> bool: return id.begins_with(prefix))
	names.sort()
	return names


func _middle(place: SceneSet, id: String) -> Vector3:
	var view: MeshInstance3D = place.find_child(id, true, false)
	return view.global_transform * view.get_aabb().get_center()


func _on_the_ground(place: SceneSet) -> void:
	var worst := 0.0
	for id: String in _gone(place, ""):
		var view: MeshInstance3D = place.find_child(id, true, false)
		var low := (view.global_transform * view.get_aabb()).position.y - GROUND_Y
		worst = maxf(worst, absf(low))
	t.check("all of it lies on the ground", worst < 0.12, "%.2f m off" % worst)
