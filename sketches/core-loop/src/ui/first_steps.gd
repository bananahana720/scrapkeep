extends Control

const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")


const RETIRE_AFTER := {"roll": 3, "slam": 3, "plate": 1}
const DRIVE_LEARNED := 0.3
const DRIVE_LEAD := 2.5
const STEER_DEADZONE := 0.3
const DRIVE_ACTIONS := ["cl_forward", "cl_left", "cl_back", "cl_right"]
const DRIVE_WORD := "DRIVE"
const DRIVE_KEY := 26.0
const DRIVE_GAP := 2.0
const DRIVE_DIRS := [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT]
const SLAM_WORD := "SLAM"
const CORE_LIFT := Vector3(0.0, 3.0, 0.0)
const SLAM_REACH := 8.0
const SKIP_LESSON_REACH := 45.0
const BALL_OFFSET := Vector2(-UiTokens.GAP_XXL - 34.0, -2.0)
const KEY_H := 28.0
const GAP := 6.0
const WORD_SIZE := UiTokens.BODY
const PLATE_SHOW := 1.4
const STREAK_GROW := 0.18
const STREAK_FADE := 0.35
const STREAK_SHORT := UiTokens.TARGET
const STREAK_LONG := UiTokens.TARGET * 2.5
const STREAK_SPREAD := UiTokens.GAP_S
const STREAK_LEAD := UiTokens.GAP_S
const STREAK_WIDTH := UiTokens.GAP_S

var game
var profile
var shown: Array = []
var _placed: Array = []
var _steered := 0.0
var _lead_left := 0.0
var _drive_done := false
var _was_drawn := {}
var _glance := {}
var _contact := {}
var _plate_shown := false
var _plate_retired := false


func setup(game_ref, profile_ref) -> void:
	game = game_ref
	profile = profile_ref
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.events.run_started.connect(func(_class_id: String): new_run())
	game.events.warden_engaged.connect(func(_stage: int): _lead_left = 0.0)
	game.events.slammed.connect(func(at: Vector3, _strength: float, _flatness: float):
		if game.flow.in_play() and not game.player.harpoon_landing() and _slam_spots().any(func(spot): return at.distance_to(spot) <= SLAM_REACH):
			profile.add_use("slam"))
	game.events.strike_deflected.connect(_on_glanced)
	game.events.enemy_struck.connect(_on_struck)
	if game.events.has_signal("tree_picked"):
		# The kit of last time is taken before the stage, when nobody has steered yet.
		game.events.tree_picked.connect(func(_c: String, _id: String, _d: int): _drive_done = _drive_done or game.flow.in_stage())


func new_run() -> void:
	_steered = 0.0
	_lead_left = 0.0 if retired("roll") else DRIVE_LEAD
	_drive_done = false
	shown = []
	_was_drawn = {}
	_glance = {}
	_plate_retired = false


func retired(id: String) -> bool:
	return profile.uses(id) >= RETIRE_AFTER[id]


func drive_leads() -> bool:
	return _lead_left > 0.0 and _can_teach_drive()


func _can_teach_drive() -> bool:
	return not _drive_done and game.flow.in_stage() and not game.flow.engaged()


func core_open() -> bool:
	var warden = game.flow.warden if is_instance_valid(game.flow.warden) else null
	return warden != null and warden.has_method("staggered") and warden.staggered() and _machine() == null


# The Warden's driver, when the place's own machine is the fight and an open core asks for a ram.
func _machine():
	var driver = game.flow.warden.get("mount_driver") if is_instance_valid(game.flow.warden) else null
	return driver if driver != null and driver.has_method("machine_runs") and driver.machine_runs() else null


func _slam_spots() -> Array:
	if core_open():
		return [game.flow.warden.global_position]
	var machine = _machine()
	if machine == null:
		return []
	return machine.plate_targets(game.flow.warden).filter(func(target): return target["what"] == "skip").map(func(target): return target["at"])


func step(delta: float, stage_card := false) -> void:
	shown = []
	if game == null or not game.flow.in_play():
		_was_drawn = {}
		return
	var player = game.player
	if _lead_left > 0.0 and visible and not stage_card:
		_lead_left = 0.0 if player.kit.hooked or game.flow.engaged() else maxf(0.0, _lead_left - delta)
	if _can_teach_drive() and not retired("roll"):
		if player.intent.move.length() > STEER_DEADZONE:
			_steered += delta
		if _steered >= DRIVE_LEARNED:
			_drive_done = true
			profile.add_use("roll")
		elif not player.kit.hooked:
			_add("roll", player.shown_position(), BALL_OFFSET, "end", _drive_parts())
	if not retired("slam") and not player.slam_key_busy():
		_teach_slam(player)
	if not _glance.is_empty():
		_glance["left"] = float(_glance["left"]) - delta
		_glance["age"] = float(_glance["age"]) + delta
		if retired("plate") or float(_glance["left"]) <= 0.0 or not is_instance_valid(_glance["target"]):
			_glance = {}
		else:
			_add("plate", player.shown_position(), Vector2.ZERO, "streak", [])
	var drawn_now := {}
	for lesson in shown:
		drawn_now[lesson["id"]] = true
		if not _was_drawn.has(lesson["id"]):
			game.events.prompt_shown.emit(lesson["id"])
	_was_drawn = drawn_now


func _teach_slam(player) -> void:
	var parts: Array = [{"key": Glyphs.of("haul")}, {"word": SLAM_WORD}]
	if player.state.grounded:
		parts.push_front({"key": Glyphs.of("jump")})
	if core_open():
		_add("slam", game.flow.warden.global_position + CORE_LIFT, Vector2.ZERO, "centre", parts)
		return
	var ball: Vector3 = player.shown_position()
	var hub: Vector3 = game.flow.warden.global_position if is_instance_valid(game.flow.warden) else ball
	if _slam_spots().any(func(spot): return ball.distance_to(spot) <= SKIP_LESSON_REACH and hub.distance_to(ball) > hub.distance_to(spot)):
		_add("slam", ball, BALL_OFFSET, "end", parts)


func _on_glanced(enemy: Node3D, _kind: String, punch: float, plating: float) -> void:
	if _plate_retired or game == null or not game.flow.in_play() or not is_instance_valid(enemy):
		return
	if retired("plate"):
		_plate_retired = true
		return
	if enemy.get("tint_state") != "slate":
		return
	var hit: Dictionary = _contact.get("hit", {}) if _contact.get("id", 0) == enemy.get_instance_id() else {}
	if hit.is_empty() or bool(hit.get("guarded", false)):
		return
	if enemy.has_method("flare_glance"):
		enemy.flare_glance()
	_plate_shown = true
	_glance = {"target": enemy, "short": clampf(1.0 - punch / maxf(plating, 1.0), 0.0, 1.0), "left": PLATE_SHOW,
		"age": 0.0 if _glance.is_empty() else minf(float(_glance["age"]), STREAK_GROW)}


func _on_struck(enemy: Node3D, kind: String, force: float) -> void:
	_contact = {}
	if _plate_retired or game == null or not is_instance_valid(enemy):
		return
	if retired("plate"):
		_plate_retired = true
		return
	var hit := _settled(enemy, kind, force)
	if hit.is_empty():
		return
	_contact = {"id": enemy.get_instance_id(), "hit": hit}
	if _plate_shown and bool(hit.get("full", false)) and float(hit.get("plating", 0.0)) > 0.0 and not bool(hit.get("absorbed", false)):
		profile.add_use("plate")
		_glance = {}


func _settled(enemy: Node3D, kind: String, force: float) -> Dictionary:
	var spawner = game.ctx.spawner if game.get("ctx") != null else null
	if spawner == null or not spawner.has_method("resolve") or not kind in spawner.CONTACT_KINDS:
		return {}
	if spawner.has_method("pending_strike_result"):
		var pend: Dictionary = spawner.pending_strike_result(enemy)
		if not pend.is_empty():
			return pend
	return spawner.resolve(enemy, kind, force)


func _streak(cam: Camera3D, ball_world: Vector3) -> Dictionary:
	var target: Node3D = _glance["target"]
	var ball := cam.unproject_position(ball_world)
	var radius := ball.distance_to(cam.unproject_position(ball_world + cam.global_basis.x * Tuning.RADIUS))
	var ground := ball_world - target.global_position
	ground.y = 0.0
	var away := Vector2.DOWN
	if ground.length() > 0.01:
		var back := ball_world + ground.normalized() * Tuning.RADIUS
		if not cam.is_position_behind(back) and cam.unproject_position(back).distance_to(ball) >= 1.0:
			away = cam.unproject_position(back) - ball
	var age := float(_glance["age"])
	var grow := clampf(age / STREAK_GROW, 0.0, 1.0)
	var fade := clampf(float(_glance["left"]) / STREAK_FADE, 0.0, 1.0)
	return {"at": ball.round(), "lead": round(radius) + STREAK_LEAD, "dir": away.normalized(), "length": lerpf(STREAK_SHORT, STREAK_LONG, float(_glance["short"])) * ease(grow, 0.4),
		"alpha": fade}


func _drive_parts() -> Array:
	var parts: Array = []
	var keys := Vector2.ZERO
	if Glyphs.is_pad():
		keys = Vector2.ONE * 54.0
		parts.append({"key": Glyphs.of("roll"), "at": Vector2(keys.x * 0.5, 0), "down": false})
	else:
		# Match the physical cluster, including the player's rebound keys.
		var move: Vector2 = game.player.intent.move
		move.y = -move.y
		keys.y = DRIVE_KEY * 2.0 + DRIVE_GAP
		for i in DRIVE_ACTIONS.size():
			var key := Glyphs.of_action(DRIVE_ACTIONS[i], "key_w")
			var width := Keycap.size_of(key, DRIVE_KEY).x
			var at := Vector2(keys.x + width * 0.5, (DRIVE_KEY + DRIVE_GAP) * 0.5)
			parts.append({"key": key, "at": at, "down": move.dot(DRIVE_DIRS[i]) > STEER_DEADZONE})
			if i > 0:
				keys.x += width + DRIVE_GAP
		keys.x -= DRIVE_GAP
		parts[0].at = parts[2].at * Vector2(1, -1)
	parts.append({"word": DRIVE_WORD, "cluster": keys})
	return parts


func _add(id: String, world: Vector3, offset: Vector2, align: String, parts: Array) -> void:
	if not visible:
		return
	var camera = game.get("camera")
	if camera != null:
		var cam: Camera3D = camera.cam
		if cam.is_position_behind(world) or not cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(world)):
			return
	shown.append({"id": id, "world": world, "offset": offset, "align": align, "parts": parts})


static func row_width(parts: Array) -> float:
	if not parts.is_empty() and parts.back().has("cluster"):
		return parts.back().cluster.x + UiFonts.width(DRIVE_WORD, UiTokens.CAPTION) + 44.0
	var w := 0.0
	for part in parts:
		w += Keycap.size_of(part["key"], KEY_H).x + GAP if part.has("key") else UiFonts.width(part["word"], WORD_SIZE) + GAP * 2.0
	return w - GAP


func shown_ids() -> Array[String]:
	var out: Array[String] = []
	for lesson in shown:
		out.append(lesson["id"])
	return out


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if not visible:
		return out
	for lesson in shown:
		for part in lesson["parts"]:
			out.append_array(Keycap.words(part["key"]) if part.has("key") else PackedStringArray([part["word"]]))
	return out


func word_colors() -> Array[Color]:
	if not visible or drawn_words().is_empty():
		return []
	return [EventKinds.UI_ROWS["key_glyph"]["color"], EventKinds.role_color("live")]


func word_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not visible or shown.is_empty():
		return out
	var placed := _placed if not _placed.is_empty() else _placements()
	for lesson in placed:
		if lesson.has("dir") or lesson["parts"].is_empty():
			continue
		var w := row_width(lesson["parts"])
		var h: float = lesson.parts.back().cluster.y if lesson.parts.back().has("cluster") else KEY_H
		out.append(Rect2(Vector2(float(lesson["at"].x), float(lesson["at"].y) - h * 0.5), Vector2(w, h)))
	return out


var _phys_accum := 0.0
var _proc_accum := 0.0


func _physics_process(delta: float) -> void:
	_phys_accum += delta
	if _phys_accum < 0.032:
		return
	var dt := _phys_accum
	_phys_accum = 0.0
	step(dt, _lead_left > 0.0 and game.hud.launch_card.showing())


func _placements() -> Array:
	var out := []
	var camera = game.get("camera") if game != null else null
	if camera == null:
		return out
	var cam: Camera3D = camera.cam
	for lesson in shown:
		if cam.is_position_behind(lesson["world"]):
			continue
		if lesson["align"] == "streak":
			if not _glance.is_empty() and is_instance_valid(_glance["target"]):
				out.append(_streak(cam, lesson["world"]))
			continue
		var point: Vector3 = lesson["world"]
		if lesson["align"] == "end":
			point -= cam.global_basis.x * Tuning.RADIUS
		var at: Vector2 = cam.unproject_position(point) + lesson["offset"]
		at.x -= row_width(lesson["parts"]) * (1.0 if lesson["align"] == "end" else 0.5)
		out.append({"at": at.round(), "parts": lesson["parts"]})
	return out


func _process(delta: float) -> void:
	if shown.is_empty() and _placed.is_empty():
		return
	_proc_accum += delta
	if _proc_accum < 0.032 and shown.is_empty() == _placed.is_empty():
		return
	_proc_accum = 0.0
	var now := _placements()
	if now == _placed:
		return
	var previous := _placed
	_placed = now
	# One lesson can follow the camera on its canvas transform. Keep the
	# screen positions in _placed for the HUD's overlap checks.
	if now.size() == 1 and now[0].has("parts"):
		position = now[0].at
		if previous.size() == 1 and previous[0].get("parts") == now[0].parts:
			return
	else:
		position = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var cap_color: Color = EventKinds.UI_ROWS["key_glyph"]["color"]
	var live := EventKinds.role_color("live")
	for lesson in _placed:
		if lesson.has("dir"):
			_draw_streak(lesson, live)
			continue
		var at: Vector2 = lesson.at - position
		if lesson.parts.back().has("cluster"):
			_draw_drive(at, lesson.parts)
			continue
		var x := at.x
		var y := at.y
		for part in lesson["parts"]:
			if part.has("key"):
				var size := Keycap.size_of(part["key"], KEY_H)
				Keycap.draw(self, Vector2(x + size.x * 0.5, y), part["key"], cap_color, KEY_H)
				x += size.x + GAP
			else:
				var word: String = part["word"]
				UiDraw.text(self, x, y, word, WORD_SIZE, live)
				x += UiFonts.width(word, WORD_SIZE) + GAP * 2.0


func _draw_drive(at: Vector2, parts: Array) -> void:
	var alpha := 1.0 - smoothstep(0.25, 1.0, _steered / maxf(DRIVE_LEARNED, 0.01))
	var width: float = parts.back().cluster.x
	var end := at.x + row_width(parts)
	var x := at.x + width + 6.0
	var tab := Rect2(x, at.y - 18.0, end - x, 36.0)
	UiDraw.pill(self, tab, Color(Palette.CHARCOAL, 0.94), Color(Palette.COPPER, 0.85), alpha)
	UiDraw.text(self, x + 8.0, at.y, DRIVE_WORD, UiTokens.CAPTION, Color(Palette.LEDGER_CREAM, alpha))
	for i in 2:
		var tip := Vector2(end - 7.0 - i * 7.0, at.y)
		draw_polyline(PackedVector2Array([tip + Vector2(-5, -7), tip, tip + Vector2(-5, 7)]), Color(Palette.SODIUM, alpha), 3.0, true)
	for i in parts.size() - 1:
		var key: Dictionary = parts[i]
		var centre: Vector2 = at + key.at
		var height := width if parts.size() == 2 else DRIVE_KEY
		var lit_cap: bool = key.down
		Keycap.draw(self, centre, key.key, Color(Palette.CHARCOAL if lit_cap else Palette.LEDGER_CREAM, alpha), height,
			Color(Palette.SODIUM if lit_cap else Palette.CHARCOAL, 0.95 * alpha), Color(Palette.SODIUM if lit_cap else Palette.COPPER, alpha))
		if lit_cap:
			draw_line(centre + Vector2(-5, 9), centre + Vector2(5, 9), Color(Palette.CHARCOAL, alpha), 2.0)


func _draw_streak(streak: Dictionary, live: Color) -> void:
	var dir: Vector2 = streak["dir"]
	var side := dir.orthogonal()
	for i in [-1, 0, 1]:
		var length: float = float(streak["length"]) * (1.0 if i == 0 else 0.6)
		var head: Vector2 = streak["at"] + dir * float(streak["lead"]) + side * STREAK_SPREAD * 1.5 * i
		var tail := head + dir * length
		var color := Color(live, float(streak["alpha"]))
		draw_polygon(PackedVector2Array([head + side * STREAK_WIDTH * 0.5, tail, head - side * STREAK_WIDTH * 0.5]),
			PackedColorArray([color, Color(color, 0.0), color]))
