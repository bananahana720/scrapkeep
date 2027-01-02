extends SceneTree
# guards: src/boss/gale_loom_bash_toy.gd _clip_idle _clip_core_exposed_loop
# Loop seam check for every looped enemy, Warden and boss clip (AMBITION-BRIEF "keep loops
# seamless"; coordinator ruling on GitHub #149). For each looped clip and each position,
# rotation and scale track, the value at time 0 must meet the value at `length`
# (location 1 mm, rotation 0.5 degrees, scale 0.001), and the wrap from the last step
# (length - dt -> length) to the first (0 -> dt) must be no harsher than the clip already is:
# the seam's velocity change may not exceed SEAM_HARSHER times the largest frame-to-frame
# velocity change inside the clip, unless it stays under a floor nobody sees at 30 fps
# (5 mm, 0.5 degrees or 0.01 scale per frame). So a stepped track (a clock hand that ticks on
# the beat grid, kill_first_rig.py) or a footfall that reverses mid-clip may reverse at the
# seam too, while a smooth clip that arrives moving and leaves reversed fails.
# LOOPS is the hand-kept list. found_loops() adds what the game loops by a rule: clips named *_loop or imported as
# looping, the wildlife (all but react), Brindle's own list, a machine's idle and move, sails, fans and rising air.
# LOOP_SETTERS holds every script that sets a clip to loop: a new one is red until its clips are covered here.
# The four bash toys write their clips in code: _check_toys() builds each toy and measures every clip it loops.
# It does not see a new clip in a script that is already on the list: add that one to LOOPS by hand.
# Looped clips in LOOPS come from special_rig.gd CLIPS, linker.gd:48, mind_hand.gd:265, the
# hero_assets.gd idle replay and BossModel.loop_clip (boss_model.gd:72, LOOP_LINEAR): Brindle's
# idle_roll (requisition.gd:253) and the scooter's chase (requisition.gd:321), and the Mind
# kit's attention (mind_dress.gd:93). The Waking's `sleeping` is not here: the fight
# never plays it, and it is a held 3 s base pose, not a loop (waking.py:56 gives it zero key-pose seconds). Mirrors tools/blender/rig_pose_audit.py section 5.
# Real seam failures are findings. A failure that exists on the shipped clips today is listed in
# KNOWN below with its cause; the test then requires it to still fail, so fixing the clip while
# leaving its row fails the test as stale (the table ratchets down). Anything else that fails
# is red.

const T := preload("res://tests/support/t.gd")
const M := "res://assets/models/"
const DT := 1.0 / 30.0
const LOC_M := 0.001
const ROT_DEG := 0.5
const SCALE_TOL := 0.001
const SEAM_HARSHER := 1.5
const VEL_FLOOR := {Animation.TYPE_POSITION_3D: 0.005, Animation.TYPE_ROTATION_3D: 0.5, Animation.TYPE_SCALE_3D: 0.01}

const LOOPS := [
	[M + "world_one/enemy_foreman.glb", "idle"],
	[M + "world_one/enemy_dispatcher.glb", "idle"],
	[M + "world_one/enemy_splitter.glb", "crawl"],
	[M + "world_one/enemy_splitter_piece.glb", "scurry"],
	[M + "world_one/enemy_linker.glb", "idle"],
	[M + "world_one/enemy_linker.glb", "braced"],
	[M + "warden_reactor.glb", "idle"],
	[M + "warden_swarm.glb", "idle"],
	[M + "warden_swarm_kit_drones.glb", "idle"],
	[M + "warden_mind.glb", "idle"],
	[M + "bosses/mind_hand.glb", "still_track"],
	[M + "bosses/boss_brindle.glb", "idle_roll"],
	[M + "bosses/boss_brindle_scooter.glb", "chase"],
	[M + "bosses/boss_mind_kit.glb", "attention"],
]

# label -> measured cause for a seam that is known and not yet fixed. Empty: the Brindle drum
# loops were the last two (fixed in brindle_animation.py as whole numbers of turns).
const KNOWN := {
}

const LOOP_SETTERS := ["boss/boss_model.gd", "boss/gale_loom_bash_toy.gd", "boss/hoist_maw_bash_toy.gd", "boss/kiln_heart_bash_toy.gd",
	"boss/lockhouse_bash_toy.gd", "combat/linker.gd", "presentation/ambient_life.gd", "presentation/brindle_figure.gd",
	"presentation/craft_ball.gd", "presentation/hero_assets.gd", "presentation/highdraft_scenery.gd", "presentation/special_rig.gd"]
const SCENERY_LOOPS := {"prop_sail.glb": ["wind", "wind_loop"], "prop_fan.glb": ["spin", "spin_loop"], "thermal_air.glb": ["rise", "rise_loop"]}
const BashToyDefs := preload("res://src/boss/bash_toy_defs.gd")
const BrindleFigure := preload("res://src/presentation/brindle_figure.gd")

var t := T.new("rig_loop_seam_test")
var _known_seen := {}


func _initialize() -> void:
	_run.call_deferred()


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null


# What a clip written in code sets, as one of the three kinds above: an angle is a turn about its axis (so a whole
# turn ends where it began), a place is metres, and a size or a light's strength is measured as a scale.
func _written(anim: Animation, i: int, time: float) -> Variant:
	var value: Variant = anim.value_track_interpolate(i, time)
	if _kind(anim, i) != Animation.TYPE_ROTATION_3D:
		return value if value is Vector3 else Vector3(float(value), 0.0, 0.0)
	var turn: Vector3 = value if value is Vector3 else Vector3.ZERO
	if not value is Vector3:
		turn["xyz".find(String(anim.track_get_path(i)).right(1))] = float(value)
	return Quaternion.from_euler(turn)


func _kind(anim: Animation, i: int) -> int:
	var kind := anim.track_get_type(i)
	if kind != Animation.TYPE_VALUE:
		return kind
	var sets := String(anim.track_get_path(i)).get_slice(":", 1)
	return {"position": Animation.TYPE_POSITION_3D, "rotation": Animation.TYPE_ROTATION_3D}.get(sets, Animation.TYPE_SCALE_3D)


# Step of one track between two times as a vector: metres, local rotation vector in
# degrees, or scale delta.
func _value(anim: Animation, i: int, time: float):
	match anim.track_get_type(i):
		Animation.TYPE_POSITION_3D:
			return anim.position_track_interpolate(i, time)
		Animation.TYPE_ROTATION_3D:
			return anim.rotation_track_interpolate(i, time)
		Animation.TYPE_VALUE:
			return _written(anim, i, time)
		_:
			return anim.scale_track_interpolate(i, time)


func _step(kind: int, a, b) -> Vector3:
	if kind == Animation.TYPE_ROTATION_3D:
		var d: Quaternion = (a as Quaternion).inverse() * (b as Quaternion)
		if d.w < 0.0:
			d = Quaternion(-d.x, -d.y, -d.z, -d.w)
		var ang := 2.0 * acos(clampf(d.w, -1.0, 1.0))
		var s := sqrt(maxf(1.0 - d.w * d.w, 0.0))
		if s < 1e-9:
			return Vector3.ZERO
		return Vector3(d.x, d.y, d.z) / s * rad_to_deg(ang)
	return (b as Vector3) - (a as Vector3)


func _is_transform(anim: Animation, i: int) -> bool:
	var ty := anim.track_get_type(i)
	return ty == Animation.TYPE_VALUE or ty == Animation.TYPE_POSITION_3D or ty == Animation.TYPE_ROTATION_3D or ty == Animation.TYPE_SCALE_3D


# Returns {"tracks": n, "failures": [strings]}.
func compare(anim: Animation) -> Dictionary:
	var failures: Array = []
	var tracks := 0
	var length := anim.length
	var frames := int(round(length / DT))
	for i in anim.get_track_count():
		if not _is_transform(anim, i):
			continue
		tracks += 1
		var kind := _kind(anim, i)
		var path := String(anim.track_get_path(i))
		var first = _value(anim, i, 0.0)
		var last = _value(anim, i, length)
		var gap := _step(kind, first, last).length()
		var limit := LOC_M
		var unit := "m"
		if kind == Animation.TYPE_ROTATION_3D:
			limit = ROT_DEG
			unit = "deg"
		elif kind == Animation.TYPE_SCALE_3D:
			limit = SCALE_TOL
			unit = "scale"
		if gap > limit:
			failures.append("%s seam %.5f %s > %s" % [path, gap, unit, limit])
		# The largest frame-to-frame velocity change inside the clip (no wrap).
		var steps: Array[Vector3] = []
		var prev = first
		for f in range(1, frames + 1):
			var cur = _value(anim, i, minf(f * DT, length))
			steps.append(_step(kind, prev, cur))
			prev = cur
		var inside := 0.0
		for f in range(1, steps.size()):
			inside = maxf(inside, (steps[f] - steps[f - 1]).length())
		var jump := (steps[0] - steps[steps.size() - 1]).length() if not steps.is_empty() else 0.0
		if jump > maxf(SEAM_HARSHER * inside, VEL_FLOOR[kind]):
			failures.append("%s velocity jump %.5f %s/frame > %.1f x the clip's own %.5f (floor %s)" % [path, jump, unit,
				SEAM_HARSHER, inside, VEL_FLOOR[kind]])
	return {"tracks": tracks, "failures": failures}


func _files(folder: String, ending: String) -> Array[String]:
	var out: Array[String] = []
	for sub in DirAccess.get_directories_at(folder):
		out.append_array(_files(folder.path_join(sub), ending))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(ending):
			out.append(folder.path_join(file))
	return out


func _is_loop(path: String, clip: String, anim: Animation) -> bool:
	var file := path.get_file()
	if clip.ends_with("_loop") or anim.loop_mode != Animation.LOOP_NONE:
		return true
	if path.begins_with(M + "ambient/"):
		return not clip.ends_with("react")
	if file == "brindle.glb":
		return clip in BrindleFigure.LOOPS
	if file.ends_with("_clips.glb"):
		return clip in ["idle", "move"]
	return clip in SCENERY_LOOPS.get(file, [])


func _check_found() -> void:
	var seen := 0
	for path in _files("res://assets", ".glb"):
		# Reading the names first keeps thousands of still models from being loaded.
		var head := FileAccess.open(path, FileAccess.READ)
		if head == null:
			continue
		head.seek(12)
		var json := head.get_buffer(head.get_32() + 4).get_string_from_utf8()
		if not "\"animations\"" in json:
			continue
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		var model := scene.instantiate()
		var player := _find_player(model)
		for clip in player.get_animation_list() if player != null else PackedStringArray():
			var anim := player.get_animation(clip)
			if not _is_loop(path, clip, anim):
				continue
			seen += 1
			var label := path.get_file().get_basename() + " " + clip
			var fails: Array = compare(anim)["failures"]
			if not fails.is_empty():
				var _ok := t.check(label + " loops seamlessly", false, " | ".join(PackedStringArray(fails.slice(0, 4))))
		model.free()
	var _enough := t.check("the rule finds the game's loops", seen >= 140, str(seen))


func _check_toys() -> void:
	for row: Dictionary in BashToyDefs.ROWS:
		var script: GDScript = row["script"]
		var toy: Node3D = script.new()
		root.add_child(toy)
		toy.call("setup")
		var player := _find_player(toy)
		var seen := 0
		for clip in player.get_animation_list() if player != null else PackedStringArray():
			var anim := player.get_animation(clip)
			if anim.loop_mode == Animation.LOOP_NONE:
				continue
			seen += 1
			var out := compare(anim)
			var fails: Array = out["failures"]
			var _smooth := t.check("%s %s loops seamlessly" % [row["id"], clip], fails.is_empty() and int(out["tracks"]) > 0,
				"%d tracks; %s" % [out["tracks"], " | ".join(PackedStringArray(fails))])
		var _both := t.check("%s loops its rest and its open core" % row["id"], seen >= 2, str(seen))
		toy.free()


# The same comparison reads clips written in code: two end wrong and one is a whole turn.
func _planted_in_code() -> Animation:
	var a := Animation.new()
	a.length = 1.0
	for row: Array in [["Hull:position:y", 0.0, 0.005], ["Hinge:rotation:x", 0.0, deg_to_rad(2.0)], ["Dial:rotation:z", 0.0, TAU]]:
		var i := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(i, NodePath(String(row[0])))
		var _from := a.track_insert_key(i, 0.0, row[1])
		var _to := a.track_insert_key(i, 1.0, row[2])
	return a


func _planted() -> Animation:
	var a := Animation.new()
	a.length = 1.0
	# Clean: a full sine cycle on position, rotation and scale.
	var p := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(p, NodePath("Skel:clean_pos"))
	var r := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(r, NodePath("Skel:clean_rot"))
	var s := a.add_track(Animation.TYPE_SCALE_3D)
	a.track_set_path(s, NodePath("Skel:clean_scale"))
	for f in 31:
		var u := float(f) / 30.0
		a.position_track_insert_key(p, u, Vector3(0.1 * sin(TAU * u), 0, 0))
		a.rotation_track_insert_key(r, u, Quaternion(Vector3.UP, 0.3 * sin(TAU * u)))
		a.scale_track_insert_key(s, u, Vector3.ONE * (1.0 + 0.1 * sin(TAU * u)))
	# Planted position seam: ends 5 mm off.
	var q := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(q, NodePath("Skel:seam_pos"))
	a.position_track_insert_key(q, 0.0, Vector3.ZERO)
	a.position_track_insert_key(q, 0.5, Vector3(0.1, 0, 0))
	a.position_track_insert_key(q, 1.0, Vector3(0.005, 0, 0))
	# Planted rotation seam: ends 2 degrees off.
	var w := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(w, NodePath("Skel:seam_rot"))
	a.rotation_track_insert_key(w, 0.0, Quaternion.IDENTITY)
	a.rotation_track_insert_key(w, 0.5, Quaternion(Vector3.UP, 0.5))
	a.rotation_track_insert_key(w, 1.0, Quaternion(Vector3.UP, deg_to_rad(2.0)))
	# Planted velocity jump: a smooth arch whose ends meet, so the clip arrives moving down and
	# leaves moving up (about 2 cm per frame), harsher than anything inside it.
	var v := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(v, NodePath("Skel:kink_pos"))
	for f in 31:
		var u := float(f) / 30.0
		a.position_track_insert_key(v, u, Vector3(0, 0.2 * sin(PI * u), 0))
	# Clean stepped track: a clock hand that holds, then snaps 72 degrees in one frame, five times,
	# and comes round to where it started. The clip's last frame is a snap and its first a hold, so
	# the seam jumps the full 72 degrees per frame, exactly as every tick inside the clip does.
	var k := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(k, NodePath("Skel:clean_tick"))
	a.rotation_track_insert_key(k, 0.0, Quaternion.IDENTITY)
	for f in range(1, 6):
		a.rotation_track_insert_key(k, f * 0.2 - DT, Quaternion(Vector3.FORWARD, deg_to_rad(72.0 * (f - 1))))
		a.rotation_track_insert_key(k, f * 0.2, Quaternion(Vector3.FORWARD, deg_to_rad(72.0 * f)))
	return a


func _run() -> void:
	# Positive control: the comparison must flag the planted seams and pass the clean tracks.
	var control := compare(_planted())
	var text := "\n".join(PackedStringArray(control["failures"]))
	t.check("control sees 7 transform tracks", control["tracks"] == 7, str(control["tracks"]))
	t.check("control flags the planted position seam", text.contains("seam_pos seam"), text)
	t.check("control flags the planted rotation seam", text.contains("seam_rot seam"), text)
	t.check("control flags the planted velocity jump", text.contains("kink_pos velocity"), text)
	t.check("control passes the clean tracks, the stepped one included", not text.contains("clean_"), text)

	var in_code := "\n".join(PackedStringArray(compare(_planted_in_code())["failures"]))
	var _flags := t.check("control flags a code-written place and angle that end off", in_code.contains("Hull:position:y seam") and in_code.contains("Hinge:rotation:x seam"), in_code)
	var _whole := t.check("control passes a code-written whole turn", not in_code.contains("Dial"), in_code)

	for row in LOOPS:
		var path: String = row[0]
		var clip: String = row[1]
		var label := path.get_file().get_basename() + " " + clip
		var res := load(path)
		if not t.check(label + " loads", res is PackedScene, path):
			continue
		var inst: Node = (res as PackedScene).instantiate()
		root.add_child(inst)
		var player := _find_player(inst)
		if not t.check(label + " has an AnimationPlayer", player != null):
			inst.queue_free()
			continue
		if not t.check(label + " has the clip", player.has_animation(clip), str(player.get_animation_list())):
			inst.queue_free()
			continue
		var anim := player.get_animation(clip)
		t.check(label + " length > 0", anim.length > 0.0, str(anim.length))
		var out := compare(anim)
		t.check(label + " has transform tracks", out["tracks"] > 0, str(out["tracks"]))
		var fails: Array = out["failures"]
		var detail := "%d tracks, %.3f s" % [out["tracks"], anim.length]
		if not fails.is_empty():
			detail += "; %d failing: %s" % [fails.size(), " | ".join(PackedStringArray(fails.slice(0, 12)))]
		if KNOWN.has(label):
			_known_seen[label] = true
			t.check(label + " still has its KNOWN seam failure (remove the KNOWN row once fixed)", not fails.is_empty(),
				"known cause: " + String(KNOWN[label]))
		else:
			t.check(label + " loops seamlessly", fails.is_empty(), detail)
		inst.queue_free()
	_check_found()
	_check_toys()
	var setters: Array[String] = []
	for file in _files("res://src", ".gd"):
		if "Animation.LOOP_LINEAR" in FileAccess.get_file_as_string(file):
			setters.append(file.trim_prefix("res://src/"))
	setters.sort()
	var _covered := t.check("every script that loops a clip has its clips covered here", setters == LOOP_SETTERS, str(setters))
	for label in KNOWN:
		t.check("KNOWN row was visited: " + label, _known_seen.has(label), "a KNOWN label no LOOPS entry produced is stale")
	quit(t.verdict())
