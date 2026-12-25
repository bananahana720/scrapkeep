extends SceneTree

# Every park cracked_cache opens onto ground a ball can reach, and no cliff can drop a ball into it:
#   face  the ground out from its open face rises no more than RISE_M within NEAR_M, so a cliff never
#         stands across its mouth (a long slope up the run-up is fine).
#   back  the ground behind its back wall rises no more than RISE_M within BACK_M, so a ball rolling
#         off a ledge above never lands inside the open-topped room, where its walls box it in. A room
#         with a closed roof may stand under a ledge: a ball let down on it from above, at every place
#         over its floor, has to stay out. That is measured on the solid bodies the game builds.
#
# Secret spots (secrets.gd FINDS, WORLD_FINDS, DOOR, ROOMS and STAGE_ROOMS, pilot_story.gd PATCH_TRAIL) are checked
# spot by spot from the tables, not only the ones this run drew, and on top of the two checks above:
#   mouth the ground out to RUN_M in front of the face never lies more than CLIMB_M below the room's
#         floor, so a ball rolled at the face neither falls into a slot on the way nor climbs to it.
#   back  as above, but also behind both side walls (the first-win rooms keep the centreline).
#
# Planted, on ground made here so that no bake can level it: a slot and a ramp before the face, a cliff
# across it, a ledge behind it with the plain room, and with a shell whose roof is taken away. Each has a
# twin that passes. On the Dam's own ground: the radio's first slot_fin_far draft, square north beside the
# fin, fails the side-wall back check; a hidden room on the west rim that faced the canyon, its back to
# the rim wall, fails the back check.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Activities := preload("res://src/world/activities.gd")
const Secrets := preload("res://src/core/secrets.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")

const NEAR_M := 8.0
const RISE_M := 4.0
const BACK_M := 20.0
const RUN_M := 16.0
const CLIMB_M := 2.0
const BALL_R := 1.0
# A ball let down on a room starts this high over its floor, above every roof. Kept over ROOF_MIN_M, it is out of the room.
const LET_DOWN_M := 16.0
const ROOF_MIN_M := 5.0
const GRID := 9
# Shells for the spots this run did not draw stand here, far from every park, this far apart.
const YARD := Vector3(4000.0, 3000.0, 0.0)
const YARD_STEP_M := 60.0
# The radio's first slot_fin_far draft, its east wall under the fin's crest.
const FIN_DRAFT := {"at": [44, -243], "face": [0, -1]}
# The west rim's room across the shelf, 18 m from the canyon's edge.
const OLD_RIM := {"at": [-224, 304], "face": [1, 0]}

var _t := T.new("park_cache_faces_test")
var _shells := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _build_shells()
	_planted()
	var ground: Callable = game.ctx.terrain.height
	var caches := 0
	var spots := 0
	for i in game.ctx.terrain.maps.size():
		var m = game.ctx.terrain.maps[i]
		if not "park" in m:
			continue
		var map_id := String(m.park.get("map", ""))
		game.flow.enter_stage(i + 1, Vector3.ZERO, false)
		await physics_frame
		await physics_frame
		for s in game.world.activities.sites:
			# The park's own cracked_cache rows and the field finds; other caches draw their spots per run.
			if not is_instance_valid(s) or s.id != "cracked_cache" or not (s.has_meta("find") or _authored(m, s)):
				continue
			caches += 1
			var face: Vector2 = s.rule["face"]
			var at := Vector2(s.global_position.x, s.global_position.z)
			var label := "%s %s, drawn" % [map_id, s.row_id]
			var rise := _rise(ground, at, face)
			_t.check("%s opens onto reachable ground" % label, rise <= RISE_M,
				"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
			_check_above(label, _back_rise(ground, at, face), _open_places(s, SecretFronts.room_of(s.get_meta("front_state", {}))))
		spots += _secret_spots(ground, map_id)
		if map_id == "park_dam":
			var fin := _back_rise(ground, _front(FIN_DRAFT), _face(FIN_DRAFT), true)
			_t.check("planted: the radio's slot_fin_far draft fails the side-wall back check", fin > RISE_M, "%.1f m" % fin)
			var rim := _back_rise(ground, _front(OLD_RIM), _face(OLD_RIM), true)
			_t.check("planted: the west rim's room facing the canyon fails the back check", rim > RISE_M, "%.1f m" % rim)
	_t.check("park caches found", caches >= 8, "%d" % caches)
	var want := Secrets.all_rooms().size() + 1
	for find: Dictionary in Secrets.all_finds().values():
		want += (find["spots"] as Array).size()
	for node: Dictionary in PilotStory.PATCH_TRAIL.values():
		for map_id in node.get("spots", {}):
			want += (node["spots"][map_id] as Array).size()
	_t.eq("every secret spot checked", spots, want)
	quit(_t.verdict())


func _rise(ground: Callable, at: Vector2, face: Vector2) -> float:
	var y0: float = ground.call(at.x, at.y)
	var top := -INF
	for d in [2.0, 4.0, 6.0, NEAR_M]:
		var p: Vector2 = at + face * d
		top = maxf(top, ground.call(p.x, p.y) - y0)
	return top


# The rise behind the back wall, from the room's floor at its face: on the centreline, and with
# `sides` behind both side walls too (a ridge running past one side drops a ball onto that wall as
# surely as one behind; the radio's first slot_fin_far draft stood 6 m off the fin's 20 m crest).
func _back_rise(ground: Callable, at: Vector2, face: Vector2, sides := false) -> float:
	var y0: float = ground.call(at.x, at.y)
	var wall := at - face * (Activities.WALL_DEPTH + 0.5)
	var side := Vector2(-face.y, face.x)
	var top := -INF
	for lane in ([-Activities.WALL_HALF_W, 0.0, Activities.WALL_HALF_W] if sides else [0.0]):
		for d in [0.0, 4.0, 8.0, 12.0, 16.0, BACK_M]:
			var p: Vector2 = wall - face * d + side * lane
			top = maxf(top, ground.call(p.x, p.y) - y0)
	return top


# Every secret spot on this park from the tables: each find's spots, the timed door and the first-win
# rooms (a room has no face of its own, so it takes the cache rule's).
func _secret_spots(ground: Callable, map_id: String) -> int:
	var rows := _spot_rows(map_id)
	for row in rows:
		var at := _front(row)
		var face := _face(row)
		var label := "%s %s" % [map_id, row["name"]]
		var rise := _rise(ground, at, face)
		_t.check("%s opens onto reachable ground" % label, rise <= RISE_M,
			"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
		_check_above(label, _back_rise(ground, at, face, not row.get("room", false)), _shells[_shell_key(row["shell"])])
		var drop := _drop(ground, at, face)
		_t.check("%s has a level run-up" % label, drop <= CLIMB_M,
			"ground lies %.1f m below its floor within %.0f m of its face %s" % [drop, RUN_M, face])
	return rows.size()


# One row for each spot, with the front and the shell it is built from. No map: the spots of every park.
func _spot_rows(map_id := "") -> Array:
	var rows := []
	var finds := Secrets.all_finds()
	for id in finds:
		var f: Dictionary = finds[id]
		if map_id in ["", f["map"]]:
			for spot in f["spots"]:
				rows.append({"name": "%s at %s" % [id, spot["site"]], "at": spot["at"], "face": spot["face"], "shell": _shell(spot, f)})
	for node: Dictionary in PilotStory.PATCH_TRAIL.values():
		for map in node.get("spots", {}):
			if map_id in ["", map]:
				for spot in node["spots"][map]:
					rows.append({"name": "%s at %s" % [node["id"], spot["site"]], "at": spot["at"], "face": spot["face"], "shell": _shell(spot, node)})
	if map_id in ["", Secrets.DOOR["map"]]:
		rows.append({"name": "timed door", "at": Secrets.DOOR["at"], "face": Secrets.DOOR["face"], "shell": _shell(Secrets.DOOR)})
	var rule_face: Vector2 = Activities.RULES["cracked_cache"]["face"]
	# The first-win rooms keep the centreline back check: the islands' highdraft_lookout has 5-9 m rock
	# teeth beside its west wall (7.4 m on that lane, 26 Oct), a world 3 look owed after world 1.
	var rooms := Secrets.all_rooms()
	for id in rooms:
		if map_id in ["", rooms[id]["map"]]:
			rows.append({"name": id, "at": rooms[id]["at"], "face": rooms[id].get("face", [rule_face.x, rule_face.y]), "room": true, "shell": _shell(rooms[id])})
	return rows


func _check_above(label: String, back: float, open: int) -> void:
	_t.check("%s stands clear of a ledge above" % label, _safe_above(back, open),
		"ground rises %.1f m within %.0f m behind its back wall, a ball from above gets in at %d of %d places" % [back, BACK_M, open, GRID * GRID])


func _safe_above(back: float, open: int) -> bool:
	return back <= RISE_M or open == 0


# --- the roof, measured on what the game builds ---

func _shell(row: Dictionary, parent := {}) -> Dictionary:
	var out := {}
	Secrets.copy_front(out, row, parent)
	return out


func _shell_key(shell: Dictionary) -> String:
	return "%s|%s" % [shell.get("front", ""), shell.get("housing", "")]


# How many places over its floor each kind of room lets a ball in at, one built room for each kind. "" is the plain
# room, "no roof" the Pit radio's shell with everything over its floor taken away.
func _build_shells() -> void:
	var built := {}
	var kinds := {"|": {}, "no roof": _shell(Secrets.WORLD_FINDS["pit_hoist_radio"])}
	for row in _spot_rows():
		kinds[_shell_key(row["shell"])] = row["shell"]
	for key: String in kinds:
		var site := Node3D.new()
		root.add_child(site)
		site.global_position = YARD + Vector3.RIGHT * YARD_STEP_M * built.size()
		var info := SecretFronts.from_spec(kinds[key])
		var state := {}
		if info.is_empty():
			_plain_room(site)
		else:
			state = SecretFronts.build(site, info, _wall)
		if key == "no roof":
			_take_roof(site)
		built[key] = [site, SecretFronts.room_of(state)]
	await physics_frame
	await physics_frame
	for key: String in built:
		_shells[key] = _open_places(built[key][0], built[key][1])
		print("park_cache_faces_test: %s lets a ball in from above at %d of %d places" % ["the plain room" if key == "|" else key, _shells[key], GRID * GRID])
		built[key][0].queue_free()


func _wall(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


# The four walls of activities.gd's own cache. The drawn ones are measured as they stand.
func _plain_room(site: Node3D) -> void:
	var tall := Activities.WALL_HEIGHT
	_wall(site, Vector3(Activities.WALL_HALF_W * 2.0, tall, 1.0), Vector3(0.0, tall * 0.5, 0.0))
	_wall(site, Vector3(Activities.WALL_HALF_W * 2.0 + 2.0, tall, 1.0), Vector3(0.0, tall * 0.5, -Activities.WALL_DEPTH - 0.5))
	for side: float in [-1.0, 1.0]:
		_wall(site, Vector3(1.0, tall, Activities.WALL_DEPTH), Vector3(side * (Activities.WALL_HALF_W + 0.5), tall * 0.5, -Activities.WALL_DEPTH * 0.5))


func _take_roof(site: Node3D) -> void:
	for holder: CollisionShape3D in site.find_children("*", "CollisionShape3D", true, false):
		if not holder.shape is ConcavePolygonShape3D:
			continue
		var faces: PackedVector3Array = holder.shape.get_faces()
		var kept := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			if minf(minf(faces[i].y, faces[i + 1].y), faces[i + 2].y) < ROOF_MIN_M:
				kept.append_array(faces.slice(i, i + 3))
		var open := ConcavePolygonShape3D.new()
		open.set_faces(kept)
		holder.shape = open


# At how many of the places over the room's floor a ball let down from above comes lower than a roof. Only the
# room's own bodies count: rock that hangs over it is no roof.
func _open_places(site: Node3D, room: Vector3) -> int:
	var half_w := room.x * 0.5 if room != Vector3.ZERO else Activities.WALL_HALF_W
	var deep := room.z if room != Vector3.ZERO else Activities.WALL_DEPTH
	var space := site.get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	(ball.shape as SphereShape3D).radius = BALL_R
	ball.collision_mask = 0xFFFFFFFF
	var others: Array[RID] = []
	var open := 0
	for i in GRID:
		for j in GRID:
			var x := lerpf(-half_w + BALL_R, half_w - BALL_R, float(i) / (GRID - 1))
			var z := lerpf(-deep + BALL_R, -0.5 - BALL_R, float(j) / (GRID - 1))
			var from := site.to_global(Vector3(x, LET_DOWN_M, z))
			var stopped := false
			while not stopped:
				ball.exclude = others
				ball.transform = Transform3D(Basis.IDENTITY, from)
				ball.motion = Vector3.DOWN * (LET_DOWN_M - ROOF_MIN_M - BALL_R)
				var way := space.cast_motion(ball)
				if way[1] >= 1.0:
					break
				ball.transform.origin = from + ball.motion * way[1]
				ball.motion = Vector3.ZERO
				var strangers := false
				for hit in space.intersect_shape(ball, 32):
					if site.is_ancestor_of(hit["collider"]):
						stopped = true
					elif not others.has(hit["rid"]):
						others.append(hit["rid"])
						strangers = true
				if not stopped and not strangers:
					break
			if not stopped:
				open += 1
	return open


# --- planted, each beside a twin that passes ---

# The face stands at the origin and looks along +z.
func _planted() -> void:
	var face := Vector2(0.0, 1.0)
	var at := Vector2.ZERO
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var slot := func(_x: float, z: float) -> float: return -20.0 if z > 5.0 and z < 11.0 else 0.0
	var ramp := func(_x: float, z: float) -> float: return -maxf(z, 0.0) * tan(deg_to_rad(18.0))
	var cliff := func(_x: float, z: float) -> float: return 15.0 if z > 3.0 else 0.0
	var ledge := func(_x: float, z: float) -> float: return 15.0 if z < -14.0 else 0.0
	_t.check("planted: a slot before the face fails the mouth check", _drop(slot, at, face) > CLIMB_M, "%.1f m" % _drop(slot, at, face))
	_t.check("planted: a face on top of a ramp fails the mouth check", _drop(ramp, at, face) > CLIMB_M, "%.1f m" % _drop(ramp, at, face))
	_t.check("planted: a cliff across the face fails", _rise(cliff, at, face) > RISE_M, "%.1f m" % _rise(cliff, at, face))
	var radio := _shell_key(_shell(Secrets.WORLD_FINDS["pit_hoist_radio"]))
	var back := _back_rise(ledge, at, face)
	_t.check("planted: the plain room under a ledge fails the back check", not _safe_above(back, _shells["|"]), "%.1f m, open at %d" % [back, _shells["|"]])
	_t.check("planted: the Pit radio's shell without its roof fails there too", not _safe_above(back, _shells["no roof"]), "%.1f m, open at %d" % [back, _shells["no roof"]])
	_t.check("the Pit radio's whole shell may stand there", _safe_above(back, _shells[radio]), "%.1f m, open at %d" % [back, _shells[radio]])
	_t.check("the plain room may stand on flat ground", _drop(flat, at, face) <= CLIMB_M and _rise(flat, at, face) <= RISE_M and _safe_above(_back_rise(flat, at, face), _shells["|"]))


# Where the room's face stands: the spot moved CACHE_LANE_OFFSET out along its face (activities.gd).
func _front(row: Dictionary) -> Vector2:
	return Vector2(float(row["at"][0]), float(row["at"][1])) + _face(row) * Activities.CACHE_LANE_OFFSET


func _face(row: Dictionary) -> Vector2:
	return Vector2(float(row["face"][0]), float(row["face"][1])).normalized()


# How far the run-up lies below the room's floor at its lowest, on three lanes across the face.
func _drop(ground: Callable, at: Vector2, face: Vector2) -> float:
	var y0: float = ground.call(at.x, at.y)
	var side := Vector2(-face.y, face.x)
	var deepest := -INF
	for lane in [-Activities.WALL_HALF_W * 0.5, 0.0, Activities.WALL_HALF_W * 0.5]:
		for d in range(2, int(RUN_M) + 1, 2):
			var p: Vector2 = at + face * float(d) + side * lane
			deepest = maxf(deepest, y0 - ground.call(p.x, p.y))
	return deepest


func _authored(m, s) -> bool:
	var at := Vector2(s.global_position.x, s.global_position.z)
	for row in m.activity_sites:
		if String(row["id"]) == "cracked_cache" and Vector2(row["at"]).distance_to(at) < 10.0:
			return true
	return false
