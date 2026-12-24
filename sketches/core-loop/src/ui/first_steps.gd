extends Control

const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const Palette := preload("res://src/core/palette.gd")
const KeyRoom := preload("res://src/ui/key_room.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const TurnMoves := preload("res://src/combat/turn_moves.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")


const RETIRE_AFTER := {"roll": 3, "slam": 3, "plate": 1}
# The key of a craft turn is asked for (key_glyphs.gd) while its move would do something, until it has been done once.
# It comes after a moment and stays over a short gap. The next one waits TURN_PAUSE, and TURN_REST from when a key
# left that had its whole time.
const TURN_SETTLE := 0.2
const TURN_GAP := 0.3
const TURN_REST := 5.0
const TURN_PAUSE := 1.0
const DRIVE_LEARNED := 0.3
const DRIVE_LEAD := 2.5
# Only a ball that has lain still this long, with a player who could have steered it, is told how to drive.
const DRIVE_WAIT := 4.0
const ROLLING_MPS := 1.0
const STEER_DEADZONE := 0.3
const DRIVE_ACTIONS := ["cl_forward", "cl_left", "cl_back", "cl_right"]
const DRIVE_KEY := 26.0
const DRIVE_GAP := 2.0
const DRIVE_DIRS := [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT]
const CORE_LIFT := Vector3(0.0, 3.0, 0.0)
const SLAM_REACH := 8.0
# A plate that only a slam breaks: its key stands at the far edge, for a ball in the air above it.
const PLATE_REACH := 16.0
const PLATE_EDGE := Vector3(0.0, 1.2, 0.0)
const BALL_OFFSET := Vector2(-UiTokens.GAP_XXL - 34.0, -2.0)
const KEY_H := 28.0
const GAP := 6.0
const PLATE_PAD := 8.0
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
var _side := {}
var _steered := 0.0
# The screen's one card was refused to the leading lesson: it is not drawn and its time stands still.
var _refused := false
var _lead_left := 0.0
var _still_for := 0.0
var _drive_done := false
var _was_drawn := {}
var _glance := {}
var _contact := {}
var _plate_shown := false
var _plate_at := Vector3.INF
var _plate_retired := false
var _moves: TurnMoves
var _turn := {}
var _turn_rest := 0.0


func setup(game_ref, profile_ref) -> void:
	game = game_ref
	profile = profile_ref
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.events.run_started.connect(func(_class_id: String): new_run())
	game.events.stage_entered.connect(func(_stage: int, _retry: bool): _still_for = 0.0)
	game.events.warden_engaged.connect(func(_stage: int): _lead_left = 0.0)
	game.events.slammed.connect(func(at: Vector3, _strength: float, _flatness: float):
		if game.flow.in_play() and not game.player.harpoon_landing() and (_slam_spots() + [_plate_at]).any(func(spot): return at.distance_to(spot) <= SLAM_REACH):
			profile.add_use("slam"))
	game.events.strike_deflected.connect(_on_glanced)
	game.events.enemy_struck.connect(_on_struck)
	if game.events.has_signal("tree_picked"):
		# The kit of last time is taken before the stage, when nobody has steered yet.
		game.events.tree_picked.connect(func(_c: String, _id: String, _d: int): _drive_done = _drive_done or game.flow.in_stage())


func new_run() -> void:
	_refused = false
	_steered = 0.0
	_lead_left = 0.0 if retired("roll") else DRIVE_LEAD
	_still_for = 0.0
	_drive_done = false
	shown = []
	_was_drawn = {}
	_glance = {}
	_end_turn()
	_turn_rest = 0.0
	_plate_retired = false
	_plate_at = Vector3.INF


func retired(id: String) -> bool:
	return profile.uses(id) >= RETIRE_AFTER.get(id, 1)


func drive_leads() -> bool:
	return _lead_left > 0.0 and _drive_due() and _can_teach_drive()


func _can_teach_drive() -> bool:
	return not _drive_done and game.flow.in_stage() and not game.flow.engaged()


func _drive_due() -> bool:
	return _still_for >= DRIVE_WAIT


# Once the lesson is due it stays due until somebody steers. If a card or a voice is up just then, the keys stand by
# the ball and take the card from nobody.
func _wait_to_teach(delta: float, player) -> void:
	if _drive_due() or player.is_frozen() or game.opening.waits("title"):
		return
	_still_for = 0.0 if player.planar_velocity().length() > ROLLING_MPS else _still_for + delta
	if _drive_due() and game.ctx.screen_busy.showing() != "":
		_lead_left = 0.0


func core_open() -> bool:
	var warden = game.flow.warden if is_instance_valid(game.flow.warden) else null
	return warden != null and warden.has_method("staggered") and warden.staggered() and _machine() == null and not _rolls_in(warden)


# Whether the ball rolls into the open core by itself, so that nobody has to jump for it.
func _rolls_in(warden) -> bool:
	var driver = warden.get("mount_driver")
	return driver != null and driver.has_method("rolls_in") and driver.rolls_in()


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


# The HUD's answer from the card slot (hud.gd _step_cards).
func hold_back(refused: bool) -> void:
	_refused = refused
	if refused:
		take_down()


# The leading lesson goes the moment the slot does. Whether it may come back is the HUD's next answer: a slot
# taken and let go in between costs it no time.
func take_down() -> void:
	shown = shown.filter(func(lesson): return lesson["id"] != "roll")


func step(delta: float, stage_card := false) -> void:
	shown = []
	if game == null or not game.flow.in_play():
		_was_drawn = {}
		return
	var player = game.player
	if visible and not stage_card and not _refused:
		if drive_leads():
			_lead_left = 0.0 if player.kit.hooked or game.flow.engaged() else maxf(0.0, _lead_left - delta)
		elif _can_teach_drive():
			_wait_to_teach(delta, player)
	if _can_teach_drive() and not retired("roll"):
		if player.intent.move.length() > STEER_DEADZONE:
			_steered += delta
		if _steered >= DRIVE_LEARNED:
			_drive_done = true
			profile.add_use("roll")
		elif _drive_due() and not player.kit.hooked and not _refused:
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
	_teach_turn(delta)
	var drawn_now := {}
	for lesson in shown:
		drawn_now[lesson["id"]] = true
		if not _was_drawn.has(lesson["id"]):
			game.events.prompt_shown.emit(lesson["id"])
	_was_drawn = drawn_now


# The far edge of a whole plate that only a slam breaks, under a ball in the air. INF: none.
func _plate_below(ball: Vector3) -> Vector3:
	var pieces = game.ctx.get("destructibles") if game.get("ctx") != null else null
	if pieces == null or not pieces.has_method("break_by_of"):
		return Vector3.INF
	for id: String in pieces.ids():
		if pieces.break_by_of(id) != "slam" or pieces.state_of(id) != "intact":
			continue
		var box: AABB = pieces.bounds_of(id)
		var mid := box.get_center()
		var over := Vector3(mid.x - ball.x, 0.0, mid.z - ball.z)
		if ball.y > box.end.y and over.length() <= PLATE_REACH:
			var way: Vector3 = over.normalized() if over.length() > 1.0 else Vector3(game.player.planar_velocity()).normalized()
			return mid + way * (maxf(box.size.x, box.size.z) * 0.5 + 1.0) + PLATE_EDGE
	return Vector3.INF


func _teach_slam(player) -> void:
	var parts: Array = [{"key": Glyphs.of("haul")}]
	if player.state.grounded:
		parts.push_front({"key": Glyphs.of("jump")})
	# A skip that is the job carries its own tag; a second set of keys beside the ball reads as a second job.
	if core_open():
		_add("slam", game.flow.warden.global_position + CORE_LIFT, Vector2.ZERO, "centre", parts)
		return
	var ball: Vector3 = player.shown_position()
	var plate := _plate_below(ball) if not player.state.grounded else Vector3.INF
	if plate.is_finite():
		_plate_at = plate
		_add("slam", plate, Vector2.ZERO, "centre", parts)


func _teach_turn(delta: float) -> void:
	var combat = game.get("combat")
	var tree = game.player.get("tree")
	if combat == null or tree == null or tree.turns.is_empty():
		return
	if _moves == null:
		_moves = TurnMoves.new(game.ctx, combat)
	var keys = game.hud.key_glyphs
	var open: Array = tree.turns.filter(func(id): return TurnMoves.helps(id) and not retired(id))
	var done: Array = open.filter(_moves.done)
	for id: String in done:
		keys.record_use(id)
	if open.is_empty() or not done.is_empty():
		_end_turn()
		return
	_turn_rest = maxf(0.0, _turn_rest - delta)
	if _turn_hushed():
		keys.hold(_turn.get("id", ""))
		return
	var offer := _moves.offer(open)
	if offer.is_empty():
		_turn["gap"] = float(_turn.get("gap", 0.0)) + delta
		if float(_turn["gap"]) > TURN_GAP:
			_end_turn()
		return
	if _turn_rest > 0.0:
		return
	if _turn.get("id", offer["id"]) != offer["id"]:
		_end_turn()
		return
	_turn = {"id": offer["id"], "gap": 0.0, "age": float(_turn.get("age", 0.0)) + delta}
	if float(_turn["age"]) >= TURN_SETTLE:
		# One key at a time: first the tool, and with the tool in hand the trigger. Beside it the sign from the turn's card.
		keys.teach(offer["id"], offer["press"][0], CraftTurns.node(tree.class_id, offer["id"])["icon"], offer["at"])


func _end_turn() -> void:
	if _turn.has("id"):
		_turn_rest = maxf(TURN_PAUSE, TURN_REST - game.hud.key_glyphs.forget(_turn["id"]))
	_turn = {}


# A Warden, another card or voice line, another lesson, and whatever can be opened right here come first. Behind
# another key the turn's own waits by itself (key_glyphs.gd).
func _turn_hushed() -> bool:
	var busy = game.ctx.get("screen_busy")
	return not shown.is_empty() or game.flow.engaged() or game.player.thing_in_front() \
		or game.hud.launch_card.showing() or game.hud.holding_dialogue() \
		or busy != null and (busy.showing() != "" or busy.held_back())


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
	parts.append({"cluster": keys})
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
		return parts.back().cluster.x
	var w := 0.0
	for part in parts:
		w += Keycap.size_of(part["key"], KEY_H).x + GAP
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
			if part.has("key"):
				out.append_array(Keycap.words(part["key"]))
	return out


func word_colors() -> Array[Color]:
	if not visible or drawn_words().is_empty():
		return []
	return [Palette.LEDGER_CREAM]


func word_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not visible or shown.is_empty():
		return out
	return _rects(_placed if not _placed.is_empty() else _placements())


# Where the lessons stood when they were last drawn.
func last_rects() -> Array[Rect2]:
	return _rects(_placed if visible else [])


static func _rects(placed: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for lesson in placed:
		if not lesson.has("dir") and not lesson["parts"].is_empty():
			out.append(_row(lesson["at"], lesson["parts"]))
	return out


static func _row(at: Vector2, parts: Array) -> Rect2:
	var h: float = parts.back().cluster.y if parts.back().has("cluster") else KEY_H
	return Rect2(Vector2(at.x, at.y - h * 0.5), Vector2(row_width(parts), h))


# The other side of the ball while a machine stands on this one. INF: on both.
func _beside_ball(id: String, cam: Camera3D, ball: Vector3, at: Vector2, offset: Vector2, parts: Array) -> Vector2:
	var across := Vector2(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS).x - offset.x, at.y)
	var taken := KeyRoom.machines(cam, ball, get_tree().get_nodes_in_group("enemy"))
	taken.append_array(game.hud.key_glyphs.last_rects())
	var spot := KeyRoom.pick([_row(at, parts), _row(across, parts)], _side.get(id, -1), taken)
	_side[id] = spot
	return Vector2.INF if spot < 0 else [at, across][spot]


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
		if not lesson["parts"].back().has("cluster"):
			var room := Vector2(PLATE_PAD, KEY_H * 0.5 + PLATE_PAD * 0.7)
			var plate := Rect2(at - room, Vector2(row_width(lesson["parts"]) + PLATE_PAD * 2.0, room.y * 2.0))
			at.y = BossSpot.over_mark(plate, game.hud.boss_spot.mark_box()).position.y + room.y
		if lesson["align"] == "end" and is_inside_tree():
			at = _beside_ball(lesson["id"], cam, lesson["world"], at, lesson["offset"], lesson["parts"])
			if not at.is_finite():
				continue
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
	var live := EventKinds.role_color("live")
	for lesson in _placed:
		if lesson.has("dir"):
			_draw_streak(lesson, live)
			continue
		var at: Vector2 = lesson.at - position
		if lesson.parts.back().has("cluster"):
			_draw_drive(at, lesson.parts)
			continue
		var row := Rect2(at - Vector2(0.0, KEY_H * 0.5), Vector2(row_width(lesson.parts), KEY_H))
		UiDraw.steel_plate(self, row.grow_individual(PLATE_PAD, PLATE_PAD * 0.7, PLATE_PAD, PLATE_PAD * 0.7))
		var x := at.x
		for part in lesson["parts"]:
			var size := Keycap.size_of(part["key"], KEY_H)
			_draw_key(Vector2(x + size.x * 0.5, at.y), part["key"], KEY_H, false, 1.0)
			x += size.x + GAP


# A cream enamel key. Held down it is hollow, so the press shows by shape.
func _draw_key(at: Vector2, key: String, height: float, down: bool, alpha: float) -> void:
	var cream := Color(Palette.LEDGER_CREAM, alpha)
	var steel := Color(UiTokens.INK, alpha)
	var drawn := Keycap.is_mouse(key)
	Keycap.draw(self, at, key, cream if down or drawn else steel, height, steel if down else cream, cream if down else cream.darkened(0.35))


func _draw_drive(at: Vector2, parts: Array) -> void:
	var alpha := 1.0 - smoothstep(0.25, 1.0, _steered / maxf(DRIVE_LEARNED, 0.01))
	for i in parts.size() - 1:
		var key: Dictionary = parts[i]
		_draw_key(at + key.at, key.key, parts.back().cluster.x if parts.size() == 2 else DRIVE_KEY, key.down, alpha)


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
