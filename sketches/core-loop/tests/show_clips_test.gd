extends SceneTree

# A figure moves only when its model has the clip that the script asks for; a wrong name is silent, it just stands still.
# The three judges and the three on their pipe are stood up with their real bodies here and have to move, all the way through
# their show. For every other show and crew the names in the script are looked up in the models it uses. Bosses have tests
# of their own. Goes red when one side renames a clip: with "idle_loop" in judges.gd, three judges stand still.
# The steps of detail of a body that wears pictures have to be that body (tools/bake_body_detail.gd makes them), and three of
# them in the crew cost less from CREW_FROM_M on than the plainer bodies before them.

const T := preload("res://tests/support/t.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const BrindleFigure := preload("res://src/presentation/brindle_figure.gd")
const Companion := preload("res://src/core/companion.gd")
const DetailChain := preload("res://src/core/detail_chain.gd")
const FreedShow := preload("res://src/presentation/freed_show.gd")
const Judges := preload("res://src/presentation/judges.gd")
const Neighbours := preload("res://src/presentation/neighbours.gd")
const PipeCrewShow := preload("res://src/presentation/pipe_crew_show.gd")
const Cage := preload("res://src/world/rescue_site.gd")
const SpecialRig := preload("res://src/presentation/special_rig.gd")

const MODELS := "res://assets/models/"
const ROW := {"at": [14.0, 0.0], "yaw_deg": 0.0, "road": 1.0, "near_m": 15.0, "room": [12.0, -8.0, 20.0, 60.0]}
const CREW_FROM_M := 15.0
# The bodies before them had 2,244 triangles each at that distance.
const CREW_MOST := 3 * 2244
const SAME_M := 0.0005

var _t := T.new("show_clips_test")
var _clips := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_judges()
	_crew()
	_names()
	_far_bodies()
	quit(_t.verdict())


func _bodies(kind: String) -> Array:
	var people := Neighbours.new()
	var out := []
	for i in 3:
		var body := people.somebody(kind)
		out.append([body, body.find_child("AnimationPlayer", true, false)])
	people.free()
	return out


# How many of them play a clip that goes on.
func _moving(bodies: Array) -> int:
	return bodies.filter(func(row: Array) -> bool:
		var player: AnimationPlayer = row[1]
		return player.is_playing() and player.get_animation(player.current_animation).loop_mode != Animation.LOOP_NONE).size()


func _judges() -> void:
	var bodies := _bodies(Neighbours.JUDGE_KIND)
	var show := Judges.new()
	root.add_child(show)
	show.setup(bodies, Judges.verdict(0.5, 1))
	var least := 3
	var up := 0.0
	for i in 60 * 6:
		up = minf(up + 0.004, 1.0)
		show.step(1.0 / 60.0, up)
		least = mini(least, _moving(bodies))
	var _said := _t.check("the judges get to their verdict", show.all_up())
	var _said_too := _t.eq("all three judges move from the first pull to the verdict", least, 3)
	show.free()


func _crew() -> void:
	var bodies := _bodies(Neighbours.CREW_KIND)
	var show := PipeCrewShow.new()
	root.add_child(show)
	show.setup(bodies, ROW, 4, func(_x: float, _z: float) -> float: return 0.0)
	var ball := Vector3(0.0, 1.0, -50.0)
	var least := 3
	for i in 60 * 5:
		ball.z += 0.25
		show.step(1.0 / 60.0, ball, Vector3.BACK * 15.0)
		least = mini(least, _moving(bodies))
	var _said := _t.eq("all three on the pipe move while the ball comes and goes", least, 3)
	show.free()


func _names() -> void:
	var people := AmbientKinds.KINDS.keys().filter(func(id: String) -> bool: return AmbientKinds.KINDS[id].role == "local")
	var bodies: Array = people.map(func(id: String) -> String: return String(AmbientKinds.KINDS[id].model).trim_prefix(MODELS))
	var _said := _t.check("there are people to look at", people.size() >= 3, str(people))
	for model: String in bodies:
		_has("somebody in a cage", model, Cage.GUEST_CLIPS.values())
		# The first of these that is there is played.
		_has("somebody set free, running", model, FreedShow.RUN_CLIPS.slice(0, 1))
		_has("somebody set free, cheering", model, FreedShow.ACT_CLIPS.slice(1, 2))
	for model in _files("", "pilot_*_anim.glb"):
		_has("a pilot in a cage", model, Cage.GUEST_CLIPS.keys() + ["idle_loop"])
		_has("a pilot set free", model, FreedShow.ACT_CLIPS.slice(0, 1) + FreedShow.RUN_CLIPS.slice(1))
	_has("the pilot in the pit's cage", "pilot_kest_anim.glb", ["idle_loop", "big_cheer", "unlock"])
	_has("the scrap king at his desk", "brindle.glb", BrindleFigure.LOOPS)
	for kind: String in SpecialRig.CLIPS:
		var clips: Dictionary = SpecialRig.CLIPS[kind]
		_has(kind, "world_one/enemy_%s.glb" % kind, clips.values())
	_has("the anchor's eye", "highdraft/anchor_eye.glb", ["idle", "ready", "attached"])
	_has("the anchor's collar", "highdraft/anchor_collar.glb", ["open", "close"])
	_has("the warm air's vent", "highdraft/thermal_vent.glb", ["idle", "occupied"])
	_has("the warm air", "highdraft/thermal_air.glb", ["rise"])
	_has("the sail", "highdraft/prop_sail.glb", ["wind"])
	_has("the fan", "highdraft/prop_fan.glb", ["spin"])
	# The small companion wears two parts at a time, and each part brings its own clips.
	var any := {}
	for model in _files("companion/assembled/", "*.glb"):
		_has("the companion", model, ["idle", "follow"])
		for clip: String in _of(model):
			any[clip] = true
	for event: String in Companion.CUES:
		var clip := String(Companion.CUES[event].clip)
		var _known := _t.check("the companion's %s: some pair of parts has %s" % [event, clip], any.has(clip))


func _has(who: String, model: String, wanted: Array) -> void:
	var missing := wanted.filter(func(clip: String) -> bool: return not _of(model).has(clip))
	var _said := _t.check("%s: %s has every clip it is asked for" % [who, model], not wanted.is_empty() and missing.is_empty(), "not there: %s" % [missing])


func _of(model: String) -> PackedStringArray:
	if not _clips.has(model):
		var body := (load(MODELS + model) as PackedScene).instantiate()
		var names := PackedStringArray()
		for player: AnimationPlayer in body.find_children("*", "AnimationPlayer", true, false):
			names.append_array(player.get_animation_list())
		_clips[model] = names
		body.free()
	return _clips[model]


func _files(folder: String, like: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(MODELS + folder):
		if file.match(like):
			out.append(folder + file)
	var _said := _t.check("%s%s: there are files" % [folder, like], not out.is_empty())
	return out


func _far_bodies() -> void:
	var seen := 0
	for id: String in AmbientKinds.KINDS:
		var file := AmbientKinds.steps_file(id)
		if file.is_empty():
			continue
		seen += 1
		if not _t.check("%s has its steps of detail" % id, ResourceLoader.exists(file), file):
			continue
		var mesh: Mesh = load(file)
		var source := AmbientKinds.skin_of(id)
		var _same := _t.check("%s: full detail is the model's, corner for corner" % id, _far_apart(source.get_faces(), mesh.get_faces()) < SAME_M)
		var rows := DetailChain.steps_of(mesh)
		var _steps := _t.check("%s: a half, 15 and 3.5 in 100" % id, rows.size() == 4 and range(1, 4).all(func(i: int) -> bool:
			return rows[i].x <= rows[0].x * DetailChain.SHARES[i - 1] + 1.0), str(rows))
	var _some := _t.check("two bodies or more wear pictures", seen >= 2, str(seen))
	var bodies := _bodies(Neighbours.CREW_KIND)
	var sum := 0.0
	for row: Array in bodies:
		var body: Node3D = row[0]
		var view: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0]
		# The engine divides the distance by the view's scale and multiplies it by its bias.
		var least := 0.0
		for step: Vector2 in DetailChain.steps_of(view.mesh):
			if step.y <= CREW_FROM_M / PipeCrewShow.SIZE / view.lod_bias * DetailChain.PIXEL:
				least = step.x
		sum += least
		body.free()
	var _cheap := _t.check("the crew from %d m costs less than the one before" % CREW_FROM_M, sum < CREW_MOST, "%d triangles, most %d" % [sum, CREW_MOST])


func _far_apart(a: PackedVector3Array, b: PackedVector3Array) -> float:
	if a.size() != b.size():
		return INF
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, a[i].distance_to(b[i]))
	return worst
