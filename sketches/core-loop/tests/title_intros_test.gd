extends SceneTree

# The rotating title openings: the pick per profile state (title_intros.gd) and one playback on
# the real title stage (title_intro_player.gd). TTL_CAPTURE_DIR saves a still of every shot of
# the given rows (TTL_INTRO_ROWS, comma separated; default sable) on a rendered display.

const Game := preload("res://src/game.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const T := preload("res://tests/support/t.gd")

# The subject shows as a speck under the pointer's arrow; it must still be a measurable share of the frame.
const MIN_SUBJECT_SCREEN_FRACTION := 0.01
# How far under the subject's feet the set's surface may lie.
const SUPPORT_GAP_M := 1.0
# The boss and his machine in their action shot, as a share of the picture's height.
const MIN_BOSS_SHARE := 1.0 / 3.0

var _t := T.new("title_intros_test")


# The profile surface the pick reads, in memory.
class FakeProfile:
	var seen: Array[String] = []
	var stats := {}
	var achievements: Array[String] = []

	func earned(id: String) -> bool:
		return achievements.has(id)

	func is_seen(id: String) -> bool:
		return seen.has(id)

	func mark_seen(id: String) -> bool:
		if seen.has(id):
			return false
		seen.append(id)
		return true

	func stat(stat_name: String) -> float:
		return float(stats.get(stat_name, 0.0))

	func set_stat(stat_name: String, value: float) -> void:
		stats[stat_name] = value


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_picks()
	var capture := OS.get_environment("TTL_CAPTURE_DIR")
	if capture != "":
		if DisplayServer.get_name() == "headless":
			_t.check("capture requires a rendered display", false)
			quit(_t.verdict())
			return
		root.size = Vector2i(1600, 900)
		DirAccess.make_dir_recursive_absolute(capture)
	await _playback(capture)
	quit(_t.verdict())


func _picks() -> void:
	var starters := ["pylon_engineer", "runner_gunner", "demolitions_caster"]
	var flyable := func(pilot: String) -> bool: return starters.has(pilot)
	var none := func(_pilot: String) -> bool: return false
	_t.eq("no profile plays Sable", TitleIntros.pick(TitleIntros.facts_from(null, flyable)), "sable")
	var profile := FakeProfile.new()
	_t.eq("first launch plays Sable", _pick(profile, flyable), "sable")
	TitleIntros.mark_shown(profile, "sable")
	_t.check("Sable is marked seen", profile.is_seen(TitleIntros.SEEN_PREFIX + "sable"))
	_t.eq("then the newest unseen unlock: Kest", _pick(profile, flyable), "kest")
	TitleIntros.mark_shown(profile, "kest")
	_t.eq("then Rivet", _pick(profile, flyable), "rivet")
	TitleIntros.mark_shown(profile, "rivet")
	_t.eq("then Spillway", _pick(profile, flyable), "spillway")
	TitleIntros.mark_shown(profile, "spillway")
	var open := TitleIntros.available(TitleIntros.facts_from(profile, flyable))
	_t.eq("fresh profile offers Sable, Spillway, Rivet, Kest", str(open), str(["sable", "spillway", "rivet", "kest"]))
	_t.check("no boss before it is met", not open.has("brindle") and not open.has("waking") and not open.has("mind"))
	_t.check("no Dig or Highdraft before they are reached", not open.has("dig") and not open.has("highdraft"))
	_t.eq("all seen: round robin after the last shown (Spillway) is Rivet", _pick(profile, flyable), "rivet")
	TitleIntros.mark_shown(profile, "rivet")
	_t.eq("round robin goes on to Kest", _pick(profile, flyable), "kest")
	TitleIntros.mark_shown(profile, "kest")
	_t.eq("round robin wraps to Sable", _pick(profile, flyable), "sable")
	TitleIntros.mark_shown(profile, "sable")
	_t.eq("and on to Spillway", _pick(profile, flyable), "spillway")
	_t.check("the pointer only grows, so a max-merge save keeps it", profile.stat(TitleIntros.LAST_STAT) > TitleIntros.ROWS.size())
	_t.check("meeting Brindle records once", TitleIntros.mark_met(profile, "brindle") and not TitleIntros.mark_met(profile, "brindle"))
	_t.check("an unknown boss is not recorded", not TitleIntros.mark_met(profile, ""))
	_t.eq("a met boss is the newest unseen", _pick(profile, flyable), "brindle")
	TitleIntros.mark_shown(profile, "brindle")
	profile.achievements.append("ach_d7_mushroom")
	_t.eq("reaching the Dig unlocks its opening", _pick(profile, flyable), "dig")
	TitleIntros.mark_shown(profile, "dig")
	profile.achievements.append("waking_stilled")
	_t.eq("beating the Waking counts as meeting it", _pick(profile, flyable), "waking")
	var everything := func(_pilot: String) -> bool: return true
	_t.check("the Cannon waits for the ending", not TitleIntros.available(TitleIntros.facts_from(profile, everything)).has("cannon"))
	profile.achievements.append("mind_quieted")
	_t.eq("after the ending the Cannon is newest", _pick(profile, everything), "cannon")
	_late_unlocks()
	var locked := FakeProfile.new()
	TitleIntros.mark_shown(locked, "sable")
	_t.eq("with nothing flyable, Sable and Spillway still rotate", str(TitleIntros.available(TitleIntros.facts_from(locked, none))), str(["sable", "spillway"]))
	for row in TitleIntros.ROWS:
		var length := TitleIntros.length_seconds(String(row.id))
		_t.check("%s opening is 30 to 45 s (%.1f)" % [row.id, length], length >= 30.0 and length <= 45.0)
		_t.eq("%s card holds three stats" % row.id, row.card.size(), 8)
		_t.eq("%s ends on the slam" % row.id, TitleIntros.shots(String(row.id)).back().kind, "slam")
		var line := TitleIntros.pointer_line(String(row.id))
		_t.check("%s postcard line is a sentence (%s)" % [row.id, line], line.split(" ").size() >= 3 and line.ends_with(".")
			and line == line.strip_edges() and not line.contains("  "))
	_t.eq("Sable's postcard line", TitleIntros.pointer_line("sable"), "this is her.")
	_t.eq("a world's postcard line", TitleIntros.pointer_line("spillway"), "you are here.")
	_t.eq("a boss's postcard line names it", TitleIntros.pointer_line("brindle"), "this is Admiral Brindle.")
	_t.eq("a name that starts with The keeps a small the", TitleIntros.pointer_line("waking"), "this is the Waking.")


func _pick(profile, flyable: Callable) -> String:
	return TitleIntros.pick(TitleIntros.facts_from(profile, flyable))


func _playback(capture: String) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	await process_frame
	await physics_frame
	var display = game.presentation.title_stage
	_t.check("bots and tests never autoplay", not display.intro_autoplay and not display.intro_playing())
	var bodies := _bodies(root)
	var rows := TitleIntros.ROWS.filter(func(row): return row.kind == "pilot").map(func(row): return row.id) + ["brindle", "mind"]
	if capture != "":
		var requested := OS.get_environment("TTL_INTRO_ROWS")
		rows = requested.split(",") if requested != "" else ["sable"]
	for id in rows:
		await _play_row(game, display, String(id), capture)
	await _workshop_key(game, display)
	var saved: int = game.ctx.profile.generation()
	game.ctx.run.world = 1
	game.ctx.events.boss_arena_entered.emit()
	_t.check("entering a boss arena marks it met", game.ctx.profile.is_seen(TitleIntros.MET_PREFIX + "brindle"))
	_t.eq("and adds no disk write", game.ctx.profile.generation(), saved)
	_t.eq("body count unchanged after the openings", _bodies(root), bodies)
	_t.check("played opening is recorded as shown", game.ctx.profile.is_seen(TitleIntros.SEEN_PREFIX + String(rows[0])))
	_t.check("an opening refuses to start off the title", (func() -> bool:
		game.flow.press_start()
		var refused: bool = not display.play_intro("sable")
		game.flow.show_title()
		return refused).call())
	await _hold(game, display)
	game.free()
	await process_frame


# intro_hold keeps the autoplay off until release_intro(); released twice it still starts once.
func _hold(game: Node, display) -> void:
	display.intro_autoplay = true
	display.intro_hold = true
	display._intro_tried = false
	game.flow.press_start()
	game.flow.show_title()
	await process_frame
	await process_frame
	_t.check("a held title starts no opening", not display.intro_playing() and not display._intro_tried)
	display.release_intro()
	_t.check("release lifts the hold", not display.intro_hold)
	await process_frame
	_t.check("release leaves the menu usable", not display.intro_playing())
	display.step_intro_idle(display.INTRO_IDLE_S - 1.0)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(6, 0)
	root.push_input(move)
	display.step_intro_idle(1.1)
	_t.check("mouse movement renews the full delay", not display.intro_playing())
	display.step_intro_idle(display.INTRO_IDLE_S - 2.0)
	game.screens.toggle_settings()
	await process_frame
	await process_frame
	game.screens.toggle_settings()
	display.step_intro_idle(1.1)
	_t.check("visiting settings renews the delay", not display.intro_playing())
	display.reset_intro_idle()
	display.step_intro_idle(display.INTRO_IDLE_S - 1.0)
	var drift := InputEventJoypadMotion.new()
	drift.axis_value = 0.04
	root.push_input(drift)
	display.step_intro_idle(1.1)
	_t.check("an idle title plays despite slight stick drift", display.intro_playing())
	display.intro.skip()
	await process_frame
	display.release_intro()
	await process_frame
	display.step_intro_idle(display.INTRO_IDLE_S)
	_t.check("a second release starts nothing", not display.intro_playing())
	# Off the title a release leaves the opening untried.
	display.intro_hold = true
	display._intro_tried = false
	game.flow.press_start()
	display.release_intro()
	await process_frame
	display.step_intro_idle(display.INTRO_IDLE_S)
	_t.check("release off the title starts nothing", not display.intro_playing() and not display._intro_tried)
	# Planted control: a hold that is never released shows no opening on the title.
	display.intro_hold = true
	game.flow.show_title()
	await process_frame
	await process_frame
	_t.check("an unreleased hold never plays", not display.intro_playing() and not display._intro_tried)
	display.intro_hold = false
	display.intro_autoplay = false


func _play_row(game: Node, display, id: String, capture: String) -> void:
	var held: Transform3D = display.camera.transform
	_t.check(id + " starts", display.play_intro(id))
	var player = display.intro
	_t.check(id + " shows the comic layer and its own set", display.get_node_or_null("TitleIntroPlayer/TitleIntro") != null
		and display.stage.get_node_or_null("IntroSet") != null)
	_t.eq(id + " set has no collision objects", _colliders(display.stage), 0)
	_t.check(id + " renders every frame while playing", display.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	var shots: Array = TitleIntros.shots(id)
	var at := 0.0
	var kinds: Array[String] = []
	for i in shots.size():
		var middle: float = at + float(shots[i].bars) * TitleIntros.BAR * 0.5
		player.advance(middle - player.clock)
		kinds.append(player.shot_kind())
		if TitleIntros.row(id).kind == "pilot" and player.shot_kind() in ["hero", "card"]:
			var pod := display.stage.get_node("IntroSet/Subject") as Node3D
			var portrait := pod.find_child("TitlePortrait", true, false) as SkeletonModifier3D
			var lens := pod.global_position.direction_to(display.camera.global_position)
			_t.check(id + " faces the lens in " + player.shot_kind(), portrait != null and portrait.active and -pod.global_basis.z.normalized().dot(lens) > 0.7)
			var parts := pod.find_child("AnimatedPilot", true, false).find_children("*", "MeshInstance3D", true, false)
			parts.append(pod.find_child("Cockpit", true, false))
			parts.append(pod.find_child("YokeRig", true, false))
			parts.append(pod.find_child("GaugeCluster", true, false))
			for part: MeshInstance3D in parts:
				var finish := part.material_override as ShaderMaterial
				_t.check(id + " carries the portrait light to " + part.name + " in " + player.shot_kind(),
					finish != null and finish.get_shader_parameter("coverage") == 1.0)
			if player.shot_kind() == "card":
				var panel := player.get_node("TitleIntro/IntroOverlay/NameCard") as PanelContainer
				var column := panel.get_child(0) as VBoxContainer
				var heading := column.get_child(0) as Label
				_t.check(id + " uses the title spacing scale", column.get_theme_constant("separation") in UiTokens.SPACE
					and column.get_child(2).get_theme_constant("separation") in UiTokens.SPACE)
				for line: Label in column.find_children("*", "Label", true, false):
					_t.check(id + " uses the title type scale for " + line.text, line.get_theme_font_size("font_size") in UiTokens.TYPE)
				_t.check(id + " leaves room for the brass latch beside the pilot name", heading.text == TitleIntros.row(id).card[0]
					and heading.has_theme_stylebox_override("normal") and heading.get_theme_stylebox("normal").content_margin_right >= 64.0)
				var screen: Vector2 = display.camera.unproject_position(pod.global_position) / Vector2(display.viewport.size)
				_t.check(id + " stays clear of the name card", screen.x > 0.2 and screen.x < 0.43, str(screen))
		if id == "brindle":
			_t.check("Brindle's opening shouts no words and draws no rays in " + player.shot_kind(),
				player.get_node("TitleIntro/IntroOverlay").find_children("Sfx*", "", true, false).is_empty() and player.get_node("TitleIntro/IntroLines").mode != "speed")
			_t.check("and his face has its light in " + player.shot_kind(), display.stage.get_node("BrindleFaceLight").visible)
			if player.shot_kind() == "action":
				var share := _height_share(display.camera, _world_box(display.stage.get_node("IntroSet/Subject")))
				_t.check("Brindle and his machine fill a third of the picture's height", share >= MIN_BOSS_SHARE, "%.0f %%" % (share * 100.0))
		if id == "mind" and kinds.back() in ["hero", "card", "action"]:
			var machine: Node = root.find_child("Subject", true, false)
			@warning_ignore("return_value_discarded")
			_t.check("the Mind's opening shows its own machine with its lens in " + kinds.back(),
				machine.find_child("CrownFrame", true, false) != null and machine.find_child("MainLens", true, false) != null)
		if String(shots[i].kind) == "postcard":
			# The label over the tiny subject is a whole sentence with an arrow under its middle:
			# one word read as a caption that had lost its words, and a box as a speech bubble.
			await process_frame
			var pointer: Control = display.find_child("Pointer", true, false)
			var words: Label = pointer.get_node_or_null("Words") if pointer != null else null
			var arrow: Control = pointer.get_node_or_null("Arrow") if pointer != null else null
			_t.check(id + " pointer shows the row's line", words != null and words.text == TitleIntros.pointer_line(id) and words.text != "")
			_t.check(id + " pointer has no box", pointer != null and not (pointer is PanelContainer))
			# The arrow is drawn from its own left edge, so it must be no wider than a line.
			_t.check(id + " pointer's arrow hangs under the middle of its words", arrow != null and pointer.size.x > 0.0
				and arrow.size.x < 2.0 and absf(arrow.position.x - pointer.size.x * 0.5) < 2.0)
			if TitleIntros.row(id).has("postcard"):
				_check_postcard(display)
		if id == "sable" and i == 1:
			var set_root: Node3D = display.stage.get_node("IntroSet")
			var postcard := set_root.get_node_or_null("Postcard") as Node3D
			var subject := set_root.get_node("Subject") as Node3D
			_t.check("Sable's hero shot leaves the dam set and dawn behind", postcard != null and not postcard.visible
				and display.camera.environment == display.stage_environment())
			_t.check("Sable's hero shot restores the normal subject pose", subject.position.is_equal_approx(Vector3.UP * 1.04)
				and subject.scale.is_equal_approx(Vector3.ONE))
		if capture != "":
			for frame in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(capture.path_join("%s-%02d-%s.png" % [id, i + 1, shots[i].kind]))
		at += float(shots[i].bars) * TitleIntros.BAR
	var want: Array[String] = []
	for shot in shots:
		want.append(String(shot.kind))
	_t.eq(id + " walks every shot in order", kinds, want)
	_t.check(id + " name card is drawn on the card shot", _seen_card(player, shots))
	var press := InputEventKey.new()
	press.keycode = KEY_ENTER
	press.physical_keycode = KEY_ENTER
	press.pressed = true
	var state: String = game.flow.state_name()
	# A human's press: test_mode off, so game._input would start a run if the press got through.
	game.test_mode = false
	Input.parse_input_event(press)
	await process_frame
	await process_frame
	game.test_mode = true
	_t.check(id + " any key skips", not display.intro_playing())
	_t.eq(id + " the skip press does not also start a run", game.flow.state_name(), state)
	await process_frame
	_t.check(id + " removes its set and layer", display.stage.get_node_or_null("IntroSet") == null
		and display.get_node_or_null("TitleIntroPlayer/TitleIntro") == null)
	_t.check(id + " takes Brindle's light away again", not display.stage.get_node("BrindleFaceLight").visible)
	_t.check(id + " cuts back to the deck", display.camera.position.distance_to(held.origin) < 1.5)
	var sun := display.stage.get_node("PosterSun") as Sprite3D
	_t.check(id + " gives the menu its own view and light back", not sun.visible and display.camp.visible
		and display.camera.environment == display.camp.environment)


func _check_postcard(display: Node) -> void:
	var set_root: Node3D = display.stage.get_node("IntroSet")
	var postcard := set_root.get_node_or_null("Postcard") as Node3D
	if not _t.check("the postcard shows its set", postcard != null and postcard.visible):
		return
	var camera: Camera3D = display.camera
	var box := _world_box(set_root.get_node("Subject"))
	var centre := box.get_center()
	var head := Vector3(centre.x, box.end.y, centre.z)
	var feet := Vector3(centre.x, box.position.y, centre.z)
	_t.check("the subject is inside the camera frustum", camera.is_position_in_frustum(head) and camera.is_position_in_frustum(feet),
		"head %s, feet %s" % [head, feet])
	var screen: float = camera.get_viewport().get_visible_rect().size.y
	var shown := (camera.unproject_position(feet).y - camera.unproject_position(head).y) / screen
	_t.check("the subject is at least %.1f%% of the screen tall" % (MIN_SUBJECT_SCREEN_FRACTION * 100.0),
		shown >= MIN_SUBJECT_SCREEN_FRACTION, "%.2f%%" % (shown * 100.0))
	var floor_y := _floor_below(postcard, centre)
	_t.check("set geometry lies under the subject's feet", floor_y != -INF and absf(floor_y - feet.y) <= SUPPORT_GAP_M,
		"floor %.1f, feet %.1f" % [floor_y, feet.y])
	var water: Node3D = postcard.get_node("Tailwater")
	var camera_height: float = camera.global_position.y - water.global_position.y
	_t.check("the postcard looks up at its set from just over the water", camera_height > 0.0 and camera_height < 10.0)


# The world-space box of every mesh under a node.
func _world_box(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var part: AABB = view.global_transform * view.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _height_share(camera: Camera3D, box: AABB) -> float:
	var top := INF
	var bottom := -INF
	for i in 8:
		var y := camera.unproject_position(box.get_endpoint(i)).y
		top = minf(top, y)
		bottom = maxf(bottom, y)
	return (bottom - top) / camera.get_viewport().get_visible_rect().size.y


# The height of the highest set surface straight below a point, -INF where there is none. The tailwater is the water
# plane, not the set a subject stands on.
func _floor_below(postcard: Node3D, from: Vector3) -> float:
	var best := -INF
	for view: MeshInstance3D in postcard.find_children("*", "MeshInstance3D", true, false):
		if view.name == "Tailwater" or view.mesh == null:
			continue
		var local_from: Vector3 = view.global_transform.affine_inverse() * from
		var local_dir: Vector3 = view.global_transform.basis.inverse() * Vector3.DOWN
		var hit: Dictionary = view.mesh.generate_triangle_mesh().intersect_ray(local_from, local_dir)
		if not hit.is_empty():
			best = maxf(best, (view.global_transform * Vector3(hit.position)).y)
	return best


# The workshop's companion key (M) runs before the title stage in tree order; the opening must
# still take it as a skip and the panel must stay shut.
func _workshop_key(game: Node, display) -> void:
	_t.check("plays again for the workshop key", display.play_intro("spillway"))
	var key := InputEventKey.new()
	key.keycode = KEY_M
	key.physical_keycode = KEY_M
	key.pressed = true
	game.test_mode = false
	Input.parse_input_event(key)
	await process_frame
	await process_frame
	game.test_mode = true
	var panel_open := false
	for child in game.get_children():
		if child.get("companion_panel") != null and child.companion_panel.is_open():
			panel_open = true
	_t.check("the companion key skips the opening", not display.intro_playing())
	_t.check("and does not open the companion panel", not panel_open)
	await process_frame


func _seen_card(player, shots: Array) -> bool:
	var at := 0.0
	for shot in shots:
		if shot.kind == "card":
			player.clock = at
			player.shot_index = -1
			player.advance(0.01)
			return player.get_node_or_null("TitleIntro/IntroOverlay/NameCard") != null
		at += float(shot.bars) * TitleIntros.BAR
	return false


func _bodies(node: Node) -> int:
	var count := 1 if node is PhysicsBody3D else 0
	for child in node.get_children():
		count += _bodies(child)
	return count


func _colliders(node: Node) -> int:
	var count := 1 if node is CollisionObject3D else 0
	for child in node.get_children():
		count += _colliders(child)
	return count


# The rows the main walk never reaches: Tarn and Tally once flyable, the Highdraft once reached,
# the Mind once its arena is entered (mark_met, as the title stage does on boss_arena_entered).
func _late_unlocks() -> void:
	var profile := FakeProfile.new()
	var pilots: Array[String] = ["pylon_engineer", "runner_gunner", "demolitions_caster"]
	var flyable := func(pilot: String) -> bool: return pilots.has(pilot)
	for id in ["sable", "kest", "rivet", "spillway"]:
		TitleIntros.mark_shown(profile, id)
	pilots.append("tarn")
	_t.eq("unlocking Tarn plays Tarn next", _pick(profile, flyable), "tarn")
	TitleIntros.mark_shown(profile, "tarn")
	pilots.append("tally")
	_t.eq("unlocking Tally plays Tally next", _pick(profile, flyable), "tally")
	TitleIntros.mark_shown(profile, "tally")
	_t.check("no Highdraft before it is reached", not TitleIntros.available(TitleIntros.facts_from(profile, flyable)).has("highdraft"))
	profile.achievements.append("highdraft_reached")
	_t.eq("reaching the Highdraft unlocks its opening", _pick(profile, flyable), "highdraft")
	TitleIntros.mark_shown(profile, "highdraft")
	_t.check("no Mind before its arena", not TitleIntros.available(TitleIntros.facts_from(profile, flyable)).has("mind"))
	_t.check("entering the Mind's arena records it", TitleIntros.mark_met(profile, "mind"))
	_t.eq("a met Mind is the newest unseen", _pick(profile, flyable), "mind")
	_t.check("meeting the Mind is not the ending", not TitleIntros.available(TitleIntros.facts_from(profile, func(_p): return true)).has("cannon"))
