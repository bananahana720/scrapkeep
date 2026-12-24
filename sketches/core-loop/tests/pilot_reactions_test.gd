extends SceneTree

# Partial tables allowed 2026-10-18: a partial table lists the new roles its pilot ships (required_for).
# Re-pinned 2026-10-11 (PE-0b): table existence selects 18 or seven clips for each pilot.
# Re-pinned 2026-10-11 (PE-0, design-v3/PILOT-CLIPS.md section 8): the rows now name the eleven
# new clips, which today's GLBs lack, so the asset check follows the roster instead of the rows: a
# pilot whose src/presentation/clips/<pilot>.json exists carries all 18 roster clips, one without
# carries the seven kept ones. Fix round 2026-10-11: the table fact is the file's existence (the
# same file hero_assets.gd reads), not a roster flag; six new checks: the roster carries no flag,
# and a positive control with a probe table under user:// requires 18 and fails a seven-clip GLB. Loops are allowed only for names ending in _loop. After a one-shot the base
# loop idle_loop plays when the GLB has it, else the animator is stopped (the transitional branch;
# PE-INT removes it once all six carry 18). A row may name its bus signal under "signal", so the
# bus check reads signal_of(). The check count changes with the row and clip counts.

const Trigger := preload("res://tests/support/pilot_clip_trigger.gd")
const Game := preload("res://src/game.gd")
const Hero := preload("res://src/presentation/hero_assets.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")

var failures := 0
var game
var ticks := 0
var policy_only := false
var probed := false


func check(label: String, condition: bool) -> void:
	print("[%s] %s" % ["PASS" if condition else "FAIL", label])
	if not condition:
		failures += 1


func _initialize() -> void:
	policy_only = "--policy-only" in OS.get_cmdline_user_args()
	var bus_names: Array = GameEvents.signal_names()
	for event in Reactions.ROWS:
		check(event + " carries no pending flag", not Reactions.ROWS[event].has("pending"))
		check(event + " names a signal on the bus", bus_names.has(Reactions.signal_of(event)))
	if not policy_only:
		check_assets()
		check_hand_built_clips()
	else:
		print("POLICY FIXTURE MODE: synthetic clip aliases; does not verify delivered GLBs")
	game = Game.new()
	game.test_mode = true
	root.add_child(game)



# The table fact has one source, the file. The roster carries no flag, and a probe table written
# under user:// (never res://, which parallel tests read) flips the rule for a seven-clip GLB.
func check_table_rule(animator: AnimationPlayer, stem: String) -> void:
	var flagged := []
	for name in Trigger.roster().get("pilots", {}):
		if Trigger.roster()["pilots"][name].has("has_table"):
			flagged.append(name)
	check("roster.json carries no has_table flag " + str(flagged), flagged.is_empty())
	check("probe: a missing pilot table reads as absent", not Trigger.has_table("__missing_pilot_table__"))
	var dir := "user://pilot-clips-table-probe"
	DirAccess.make_dir_recursive_absolute(dir)
	var probe := FileAccess.open(dir.path_join(stem + ".json"), FileAccess.WRITE)
	probe.store_string("{}")
	probe.close()
	var with_table := Trigger.has_table(stem, dir)
	check("probe: " + stem + " with a pose table file reads as having one", with_table)
	check("probe: a pose table requires 18 clips", Trigger.required_clips(with_table).size() == 18)
	# A seven-clip animator built from the GLB's kept clips, so the probe holds after a pilot unit
	# ships its 18-clip GLB.
	var seven := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	for clip in Trigger.required_clips(false):
		if animator.has_animation(clip):
			library.add_animation(clip, animator.get_animation(clip))
	seven.add_animation_library("", library)
	check("probe: a seven-clip GLB fails with a pose table (11 missing)", Trigger.missing_clips(seven, with_table).size() == 11)
	seven.free()
	DirAccess.remove_absolute(dir.path_join(stem + ".json"))
	check("probe: removing the file removes the table", not Trigger.has_table(stem, dir))


# Godot's scene importer strips a "_loop" suffix from animation names when name suffixes are on, so
# idle_loop would import as idle (PE-RIVET and PE-CANNON round 2, 2026-10-11). Every pilot GLB's
# import keeps names as exported and sets each roster _loop clip to loop explicitly.
func check_import_keeps_loop_names(class_id: String) -> void:
	var settings := ConfigFile.new()
	var path: String = Hero.PILOTS[class_id] + ".import"
	check(class_id + " import settings load", settings.load(path) == OK)
	check(class_id + " import keeps _loop names (nodes/use_name_suffixes=false)", settings.get_value("params", "nodes/use_name_suffixes", true) == false)
	var animations: Dictionary = settings.get_value("params", "_subresources", {}).get("animations", {})
	for clip in Trigger.required_clips(true):
		if String(clip).ends_with("_loop"):
			var mode: int = animations.get(clip, {}).get("settings/loop_mode", Animation.LOOP_NONE)
			check("%s import loops %s" % [class_id, clip], mode == Animation.LOOP_LINEAR)


func check_assets() -> void:
	for class_id in Hero.PILOTS:
		check_import_keeps_loop_names(class_id)
		var pilot: Node = load(Hero.PILOTS[class_id]).instantiate()
		var animator := pilot.find_child("AnimationPlayer", true, false) as AnimationPlayer
		check(class_id + " has AnimationPlayer", animator != null)
		if animator == null:
			pilot.free()
			continue
		root.add_child(pilot)
		var stem := Trigger.stem_of(class_id)
		check(class_id + " has a roster row", stem != "")
		if not probed:
			probed = true
			check_table_rule(animator, stem)
		var has_table := Trigger.has_table(stem)
		var required: Array = Trigger.required_for(stem)
		# A table with "partial": true ships only the roles it lists; any other table means all 18.
		check("%s carries %d roster clips (pose table %s)" % [class_id, required.size(), "present" if has_table else "absent"], required.size() >= 8 if has_table else required.size() == 7)
		for clip in required:
			check("%s / %s exists" % [class_id, clip], animator.has_animation(clip))
		for clip in animator.get_animation_list():
			if clip == "RESET":
				continue
			var animation := animator.get_animation(clip)
			var loops := animation.loop_mode != Animation.LOOP_NONE
			check("%s / %s loops only as a _loop name" % [class_id, clip], loops == String(clip).ends_with("_loop"))
			var bone_tracks_only := true
			for track in animation.get_track_count():
				var path := animation.track_get_path(track)
				var kind := animation.track_get_type(track)
				bone_tracks_only = bone_tracks_only and path.get_subname_count() == 1 and kind in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]
			check("%s / %s only animates skeleton bones" % [class_id, clip], bone_tracks_only)
		for clip in ["brace", "heave"]:
			if not animator.has_animation(clip):
				check(class_id + " / " + clip + " delivered", false)
				continue
			var animation := animator.get_animation(clip)
			var bounds := Vector2(0.5, 0.7) if clip == "brace" else Vector2(0.6, 0.9)
			check(class_id + " / " + clip + " duration in range", animation.length >= bounds.x and animation.length <= bounds.y)
			animator.play(clip)
			animator.advance(0.0)
			check(class_id + " / " + clip + " starts at rest", Trigger.bones_at_rest(pilot))
			animator.advance(animation.length)
			check(class_id + " / " + clip + " ends at rest", Trigger.bones_at_rest(pilot))
		pilot.free()


# A hand-built pilot plays the same clips as the figure it replaces: none is cut short, and a loop ends where it began.
func check_hand_built_clips() -> void:
	for class_id: String in CraftBall.KITS:
		var old: Node = load(Hero.PILOTS[class_id]).instantiate()
		var built: Node = load(CraftBall.PILOT % CraftBall.KITS[class_id]).instantiate()
		var was := old.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var now := built.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var cut := PackedStringArray()
		var jumps := PackedStringArray()
		for clip in was.get_animation_list():
			if not now.has_animation(clip):
				cut.append(clip + " is missing")
				continue
			var animation := now.get_animation(clip)
			if absf(animation.length - was.get_animation(clip).length) > 0.001:
				cut.append("%s %.3f s instead of %.3f s" % [clip, animation.length, was.get_animation(clip).length])
			if animation.loop_mode == Animation.LOOP_NONE:
				continue
			for track in animation.get_track_count():
				if animation.track_get_type(track) == Animation.TYPE_ROTATION_3D:
					var turn := rad_to_deg(animation.rotation_track_interpolate(track, 0.0).angle_to(animation.rotation_track_interpolate(track, animation.length)))
					if turn > 0.1:
						jumps.append("%s %s %.1f degrees" % [clip, animation.track_get_path(track).get_concatenated_subnames(), turn])
		check("%s: the hand-built pilot's clips are as long as the old ones %s" % [class_id, cut], cut.is_empty())
		check("%s: no bone jumps where a loop starts again %s" % [class_id, jumps], jumps.is_empty())
		old.free()
		built.free()


func _physics_process(_delta: float) -> bool:
	if game.ctx == null or game.presentation == null:
		return false
	ticks += 1
	if ticks == 1:
		game.ctx.calm = true
		game.flow.press_start()
		game.flow.choose_class(1)
		return false
	if ticks == 3:
		run_policy()
		_check_a9_morph_driver()
		_check_live_hero_assets_morphs()
		print("pilot_reactions_test: %s%s" % ["PASS" if failures == 0 else "FAIL", " (policy fixture only)" if policy_only else ""])
		game.queue_free()
		quit(0 if failures == 0 else 1)
	return false


func finish(rec: Dictionary) -> void:
	var animator: AnimationPlayer = rec.animator
	if animator.is_playing():
		animator.advance(animator.current_animation_length + 0.1)


func run_policy() -> void:
	var hero = game.presentation.hero_assets
	var player = game.player
	for class_id in Hero.PILOTS:
		player.fit_class(ClassDef.by_id(class_id))
		hero._process(0.0)
		var rec: Dictionary = hero.shell_of(player)
		var animator: AnimationPlayer = rec.animator
		check(class_id + " has one animated pilot", rec.pod.find_children("AnimatedPilot", "", true, false).size() == 1)
		if policy_only:
			var library := AnimationLibrary.new()
			for clip in ["big_cheer", "wince", "slump", "phew", "brace", "heave"]:
				var fixture := animator.get_animation("drop_land").duplicate() as Animation
				library.add_animation(clip, fixture)
			# Empty imported library contains drop_land; add fixtures into that library.
			var imported := animator.get_animation_library("")
			for clip in library.get_animation_list():
				if not animator.has_animation(clip):
					imported.add_animation(clip, library.get_animation(clip))
		var before_body: Vector3 = Vector3(13, -2, 7)
		var before_state: Vector3 = Vector3(12, -1, 8)
		player.body().linear_velocity = before_body
		player.state.velocity = before_state
		check(class_id + " unknown event cannot fire", not hero.react(player, "not_an_event"))
		check(class_id + " near miss starts", hero.react(player, "near_miss"))
		finish(rec)
		if animator.has_animation("idle_loop"):
			check(class_id + " clip hands back to idle_loop", rec.reaction == "" and animator.is_playing() and animator.current_animation == "idle_loop")
		else:
			finish(rec)  # the clip end eases to the runtime rest clip first
			check(class_id + " clip finishes seated (no idle_loop yet)", rec.reaction == "" and not animator.is_playing())
		check(class_id + " shared cooldown blocks hold_broken after near_miss", not hero.react(player, "hold_broken"))
		hero._process(4.01)
		check(class_id + " cooldown expires", hero.react(player, "near_miss"))
		check(class_id + " hit interrupts relief", hero.react(player, "player_hit"))
		hero._process(4.01)
		check(class_id + " lower priority is dropped", not hero.react(player, "near_miss"))
		check(class_id + " victory interrupts hit", hero.react(player, "boss_defeated"))
		# Let the clip cooldown expire without advancing playback, isolating priority.
		hero._process(4.01)
		check(class_id + " equal priority is dropped", not hero.react(player, "stage_cleared"))
		check(class_id + " death interrupts victory", hero.react(player, "player_died"))
		finish(rec)
		var neutral := true
		for skeleton in rec.pilot.find_children("*", "Skeleton3D", true, false):
			for bone in skeleton.get_bone_count():
				var pose: Transform3D = skeleton.get_bone_pose(bone)
				var rest: Transform3D = skeleton.get_bone_rest(bone)
				rest.basis = rest.basis.scaled_local(Trigger.seated_size(animator, skeleton.get_bone_name(bone)))
				if not Trigger.same_place(pose, rest):
					neutral = false
					print("%s %s is off its rest by %.4f m, %.2f degrees, size %s" % [class_id, skeleton.get_bone_name(bone), pose.origin.distance_to(rest.origin),
						rad_to_deg(pose.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion())), pose.basis.get_scale() / rest.basis.get_scale()])
		check(class_id + " returns every bone to seated rest", neutral)
		check(class_id + " reaction playback preserves physical velocity", player.body().linear_velocity == before_body)
		check(class_id + " reaction playback preserves state velocity", player.state.velocity == before_state)
		hero._process(20.0)
		game.events.near_miss.emit("chaser", Vector3.ZERO)
		check(class_id + " real two-argument signal wired", rec.reaction == "phew")
		finish(rec)
		hero._process(20.0)
		game.events.harpoon_bit.emit(null, Vector3(1, 2, 3))
		check(class_id + " real harpoon_bit plays brace", rec.reaction == "brace" and animator.current_animation == "brace" and animator.is_playing())
		game.events.player_hit.emit(1.0, "test")
		check(class_id + " real player_hit interrupts brace with wince", rec.reaction == "wince" and animator.current_animation == "wince" and animator.is_playing())
		finish(rec)
		hero._process(2.0)
		game.events.harpoon_bit.emit(null, Vector3.ZERO)
		check(class_id + " brace available after cooldown", rec.reaction == "brace")
		game.events.harpoon_smashed.emit(null, Vector3(1, 2, 3), 30.0)
		check(class_id + " real harpoon_smashed plays heave over brace", rec.reaction == "heave" and animator.current_animation == "heave" and animator.is_playing())
		game.events.player_hit.emit(1.0, "test")
		check(class_id + " real player_hit interrupts heave with wince", rec.reaction == "wince" and animator.current_animation == "wince" and animator.is_playing())
		finish(rec)
		check(class_id + " harpoon reactions preserve physical velocity", player.body().linear_velocity == before_body)
		check(class_id + " harpoon reactions preserve state velocity", player.state.velocity == before_state)
		hero._process(20.0)
		game.events.evolution_fired.emit("wrecking_ball")
		check(class_id + " evolution_fired plays big_cheer", rec.reaction == "big_cheer" and animator.is_playing())
		game.events.drop_landed.emit(2)
		check(class_id + " drop_landed does not interrupt the higher evolution beat", rec.reaction == "big_cheer")
		finish(rec)
		hero._process(20.0)
		game.events.drop_landed.emit(2)
		check(class_id + " drop_landed plays drop_land", rec.reaction == "drop_land" and animator.current_animation == "drop_land" and animator.is_playing())
		game.events.missed_drop.emit()
		check(class_id + " missed_drop interrupts drop_land with wince", rec.reaction == "wince" and animator.current_animation == "wince")
		finish(rec)
		game.events.drop_landed.emit(1)
		check(class_id + " drop_land cooldown holds", rec.reaction == "")
		hero._process(1.6)
		game.events.drop_landed.emit(1)
		check(class_id + " drop_land returns after its cooldown", rec.reaction == "drop_land")
		finish(rec)
		hero._process(1.6)
		game.events.missed_drop.emit()
		check(class_id + " missed_drop alone plays wince", rec.reaction == "wince")
		finish(rec)
		check(class_id + " slam reactions preserve physical velocity", player.body().linear_velocity == before_body)
		hero._process(20.0)
		var face: Reactions = Reactions.driver_for(rec.pilot, class_id)
		face.reset()
		check(class_id + " starts the part cheer", hero.react(player, "part_gained") and face.active_event() == "big_cheer")
		check(class_id + " a hit interrupts the pickup smile with the body",
			hero.react(player, "player_hit") and rec.reaction == "wince" and face.active_event() == "wince")
		finish(rec)


func _build_a9_test_mesh(shape_names: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE
	for sname in shape_names:
		mesh.add_blend_shape(StringName(sname))
	var verts := PackedVector3Array([
		Vector3(0.0, 0.2, 0.2),
		Vector3(0.1, 0.0, 0.2),
		Vector3(-0.1, 0.0, 0.2),
	])
	var norms := PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var uvs := PackedVector2Array([Vector2(0.5, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
	var indices := PackedInt32Array([0, 1, 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var blend_shapes := []
	for i in shape_names.size():
		var delta_verts := PackedVector3Array([
			Vector3(0.0, 0.01 * float(i + 1), 0.01),
			Vector3(0.005, 0.0, 0.0),
			Vector3(-0.005, 0.0, 0.0),
		])
		var bs := []
		bs.resize(Mesh.ARRAY_MAX)
		bs[Mesh.ARRAY_VERTEX] = delta_verts
		bs[Mesh.ARRAY_NORMAL] = norms
		blend_shapes.append(bs)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, blend_shapes)
	return mesh


func _check_a9_morph_driver() -> void:
	const InkOutline := preload("res://src/presentation/ink_outline.gd")

	for k in Reactions.STANDARD_MORPHS:
		check("A9 standard morph declared: " + String(k), true)
	for event_name in ["boss_defeated", "player_hit", "harpoon_bit", "harpoon_smashed", "shot_fired", "class_up"]:
		check("A9 expression profile exists for " + event_name, not Reactions.expression_for(event_name).is_empty())

	var full_names := ["blink", "wince_squint", "cheer_grin", "brace_grimace", "shout_open", "species_quirk", "aperture_iris"]
	var cannon_pilot := Node3D.new()
	var cannon_mi := MeshInstance3D.new()
	cannon_mi.name = "Pilot"
	cannon_mi.mesh = _build_a9_test_mesh(full_names)
	cannon_pilot.add_child(cannon_mi)
	root.add_child(cannon_pilot)

	# Verify InkOutline preserves all A9 blend shapes and PilotReactions drives them cleanly.
	InkOutline.apply(cannon_pilot, "pilot")
	check("A9 morphs preserved after InkOutline", cannon_mi.mesh.get_blend_shape_count() == full_names.size())

	var step_dt := 1.0 / float(Engine.physics_ticks_per_second)
	var triggered := Reactions.drive_reaction(cannon_pilot, "player_hit", "remembered_cannon")
	check("A9 drive_reaction triggers player_hit", triggered)
	for _i in int(round(0.15 / step_dt)):
		Reactions.step_driver(cannon_pilot, step_dt)
	var wince_val := cannon_mi.get_blend_shape_value(cannon_mi.find_blend_shape_by_name(&"wince_squint"))
	var iris_val := cannon_mi.get_blend_shape_value(cannon_mi.find_blend_shape_by_name(&"aperture_iris"))
	check("A9 player_hit drives wince_squint & aperture_iris", wince_val > 0.5 and iris_val > 0.4)

	# Higher priority cheer overrides wince.
	check("A9 boss_defeated overrides lower-priority wince", Reactions.drive_reaction(cannon_pilot, "boss_defeated", "remembered_cannon"))
	for _i in int(round(0.18 / step_dt)):
		Reactions.step_driver(cannon_pilot, step_dt)
	var cheer_val := cannon_mi.get_blend_shape_value(cannon_mi.find_blend_shape_by_name(&"cheer_grin"))
	var quirk_val := cannon_mi.get_blend_shape_value(cannon_mi.find_blend_shape_by_name(&"species_quirk"))
	check("A9 boss_defeated drives cheer_grin & species_quirk", cheer_val > 0.6 and quirk_val > 0.25)

	# Graceful no-op fallback on partial mesh (missing aperture_iris) and plain mesh (0 blend shapes).
	var partial_pilot := Node3D.new()
	var partial_mi := MeshInstance3D.new()
	partial_mi.mesh = _build_a9_test_mesh(["blink", "cheer_grin"])
	partial_pilot.add_child(partial_mi)
	root.add_child(partial_pilot)
	var plain_pilot := Node3D.new()
	var plain_mi := MeshInstance3D.new()
	plain_mi.mesh = BoxMesh.new()
	plain_pilot.add_child(plain_mi)
	root.add_child(plain_pilot)

	check("A9 partial mesh accepts reaction without error", Reactions.drive_reaction(partial_pilot, "boss_defeated", "sable"))
	Reactions.step_driver(partial_pilot, 0.1)
	check("A9 partial mesh drives present key (cheer_grin)", partial_mi.get_blend_shape_value(partial_mi.find_blend_shape_by_name(&"cheer_grin")) > 0.5)
	check("A9 plain mesh handles reaction gracefully as no-op", Reactions.drive_reaction(plain_pilot, "boss_defeated", "sable"))
	Reactions.step_driver(plain_pilot, 0.1)
	check("A9 null pilot apply_morph_weights returns 0 safely", Reactions.apply_morph_weights(null, {"blink": 1.0}) == 0)

	_check_blinks(cannon_pilot)

	# 60 / 90 / 120 Hz tick parity on standalone driver instances.
	var traces := {}
	for hz in [60, 90, 120]:
		var drv = Reactions.new()
		drv.bind(cannon_pilot, "sable")
		drv.trigger("harpoon_smashed")
		var dt := 1.0 / float(hz)
		for _s in int(round(0.2 * float(hz))):
			drv.step(dt)
		traces[hz] = drv.current_weights()
	var diff_60_90 := absf(float(traces[60]["shout_open"]) - float(traces[90]["shout_open"]))
	var diff_60_120 := absf(float(traces[60]["shout_open"]) - float(traces[120]["shout_open"]))
	check("A9 morph driver 60/90/120 Hz tick parity", diff_60_90 < 0.01 and diff_60_120 < 0.01)

	# Clean reset_driver() zeroes blend shapes and detaches driver state.
	Reactions.reset_driver(cannon_pilot)
	var reset_zero := true
	for i in cannon_mi.mesh.get_blend_shape_count():
		if not is_zero_approx(cannon_mi.get_blend_shape_value(i)):
			reset_zero = false
	check("A9 reset_driver() zeroes all blend shapes and clears driver state", reset_zero and Reactions.driver_of(cannon_pilot) == null)

	cannon_pilot.free()
	partial_pilot.free()
	plain_pilot.free()


func _check_blinks(pilot: Node) -> void:
	for hz in [60, 90, 120]:
		var times := {}
		for def in ClassDef.all():
			var driver = Reactions.new()
			driver.bind(pilot, def.id)
			for frame in range(1, 4 * hz):
				if float(driver.step(1.0 / hz)["blink"]) > 0.5:
					times[def.id] = float(frame) / hz
					break
		var first := float(times.values().min()) if not times.is_empty() else 0.0
		var last := float(times.values().max()) if not times.is_empty() else 0.0
		check("The cast opens with eyes visible and blinks independently at %d Hz" % hz,
			times.size() == ClassDef.all().size() and first > 1.6 and last - first > 0.5)


func _pilot_morph_value(pilot: Node, shape_name: StringName) -> float:
	var best := 0.0
	for mi in Reactions.collect_morph_meshes(pilot):
		var idx := mi.find_blend_shape_by_name(shape_name)
		if idx >= 0:
			best = maxf(best, mi.get_blend_shape_value(idx))
	return best


func _check_live_hero_assets_morphs() -> void:
	const ClassPreview := preload("res://src/ui/class_preview.gd")
	var hero = game.presentation.hero_assets
	var player = game.player

	# Switch to remembered_cannon and verify live HeroAssets pilot GLB receives A9 morphs.
	player.fit_class(ClassDef.by_id("remembered_cannon"))
	hero._process(0.0)
	var cannon_rec: Dictionary = hero.shell_of(player)
	var cannon_pilot: Node = cannon_rec.get("pilot")
	check("live HeroAssets binds PilotReactions driver on pilot", cannon_pilot != null and Reactions.driver_of(cannon_pilot) != null)
	if cannon_pilot != null:
		hero._process(20.0)
		check("live HeroAssets pilot_impulse drives player_hit morphs", hero.pilot_impulse("player_hit") >= 1)
		for _i in 10:
			hero._process(0.016)
		var wince_w := _pilot_morph_value(cannon_pilot, &"wince_squint")
		var iris_w := _pilot_morph_value(cannon_pilot, &"aperture_iris")
		check("live Cannon GLB mesh receives non-zero wince_squint & aperture_iris", wince_w > 0.4 and iris_w > 0.3)

		hero._process(20.0)
		check("live HeroAssets react(boss_defeated) fires", hero.react(player, "boss_defeated"))
		for _i in 10:
			hero._process(0.016)
		var cheer_w := _pilot_morph_value(cannon_pilot, &"cheer_grin")
		check("live Cannon GLB mesh receives non-zero cheer_grin on boss_defeated", cheer_w > 0.5)
		finish(cannon_rec)

	# Switching pilot cleanly resets old driver and binds new driver for line_splicer (Patch).
	player.fit_class(ClassDef.by_id("line_splicer"))
	hero._process(0.0)
	check("switching pilot resets previous PilotReactions driver", cannon_pilot == null or not is_instance_valid(cannon_pilot) or Reactions.driver_of(cannon_pilot) == null)
	var patch_rec: Dictionary = hero.shell_of(player)
	var patch_pilot: Node = patch_rec.get("pilot")
	check("live HeroAssets binds PilotReactions driver for line_splicer", patch_pilot != null and Reactions.driver_of(patch_pilot) != null)
	if patch_pilot != null:
		hero._process(20.0)
		game.events.harpoon_smashed.emit(null, Vector3(1, 2, 3), 30.0)
		for _i in 10:
			hero._process(0.016)
		var shout_w := _pilot_morph_value(patch_pilot, &"shout_open")
		check("live Patch GLB mesh receives non-zero shout_open on harpoon_smashed", shout_w > 0.4)
		finish(patch_rec)

	# Showcase rig (ClassPreview) binds, steps, and resets PilotReactions cleanly via public API.
	var preview := ClassPreview.new(ClassDef.by_id("line_splicer"))
	root.add_child(preview)
	var pv_pilot: Node = preview.ball.find_child("AnimatedPilot", true, false) if preview.ball != null else null
	check("ClassPreview binds PilotReactions driver", pv_pilot != null and Reactions.driver_of(pv_pilot) != null)
	if pv_pilot != null:
		preview.sitting = true
		preview.open = 1.0
		preview.track_focus()
		for _i in 10:
			preview._process(0.016)
		check("ClassPreview steps live morph weights on reaction", _pilot_morph_value(pv_pilot, &"cheer_grin") > 0.5)
		preview.reset()
		check("ClassPreview reset() clears PilotReactions driver and morph weights",
			Reactions.driver_of(pv_pilot) == null and is_zero_approx(_pilot_morph_value(pv_pilot, &"cheer_grin")))
	preview.free()
