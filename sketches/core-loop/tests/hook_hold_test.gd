# smoke: solo timeout=240s fixed-fps=90 (hooks the pump's wheel: let go early, held to the end, and lost)
extends SceneTree
# guards: src/movement/player_ball.gd _publish_end
# guards: src/presentation/line_view.gd _on_line_state _on_slack

# A hook that comes off with its work not done says so once, and why. One that was let go as meant never does. The rope shows
# the same: undone it is dull, hangs through and falls, done it is drawn home. And the mark at the wheel says how long to hold.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const T := preload("res://tests/support/t.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ON := {"harpoon_held": true, "move": Vector2(0, 1)}
const OFF := {"move": Vector2(0, 1)}
# The view follows the ball's way with this delay, in seconds.
const LAG := 0.4
const FAR := 18.0
const SPEED := 13.0
# How big the white ring on the wheel is, and how far the plate reaches past the mark's own rectangle, in pixels.
const TARGET_RING := 44.0
const PLATE := 11.0
var t := T.new("hook_hold_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var told: Array[String] = []
# Both events of a line's end, each with the tick it came in.
var ends: Array = []
# The mark's plate in every picture so far: how many it stood in, in how many it lay on the ball, and how near it came to the
# middle of the wheel.
var seen := 0
var on_ball := 0
var nearest := INF


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.events.hook_went_slack.connect(func(reason: String, _at: Vector3):
		told.append(reason)
		ends.append([reason, Engine.get_physics_frames()]))
	game.events.line_state_changed.connect(func(state: String, _target: Node3D, _at: Vector3, _cause: String):
		if state in ["let_go", "broke"]:
			ends.append([state, Engine.get_physics_frames()]))
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	await _aimed()
	t.check("before the hook: the plate stands beside the wheel's white ring, not on it", seen > 30 and nearest > TARGET_RING,
			"%.0f px from its middle in %d pictures" % [nearest, seen])
	await _early("a tap", 0.02)
	await _early("half a pull", 0.5)
	await _held()
	await _slipped()
	await _runs_away()
	await _learned()
	await _free_line()
	t.check("the plate never lies on the ball", seen > 200 and on_ball == 0, "%d of %d pictures" % [on_ball, seen])
	game.free()
	await physics_frame
	quit(t.verdict())


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp
		var v: Vector3 = game.player.planar_velocity()
		if v.length() > 3.0:
			var view: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, game.camera.yaw).slerp(v.normalized(), 1.0 - exp(-1.0 / (hz * LAG)))
			game.camera.yaw = atan2(-view.x, -view.z)
		_look_at_plate()


func _look_at_plate() -> void:
	var cam: Camera3D = game.camera.cam
	var rects: Array[Rect2] = game.hud.key_glyphs.last_rects()
	var ball: Vector3 = game.player.shown_position()
	if _mark().is_empty() or rects.size() != 1 or cam.is_position_behind(ball):
		return
	var plate := rects[0].grow(PLATE)
	var middle := cam.unproject_position(ball)
	var round_it := middle.distance_to(cam.unproject_position(ball + cam.global_basis.x))
	seen += 1
	on_ball += int(_gap(plate, middle) < round_it)
	if not cam.is_position_behind(w.global_position) and cam.get_viewport().get_visible_rect().grow(-150.0).encloses(plate):
		nearest = minf(nearest, _gap(plate, cam.unproject_position(w.global_position)))


static func _gap(box: Rect2, at: Vector2) -> float:
	return at.distance_to(at.clamp(box.position, box.end))


# The ball stands and the aim wanders over the wheel, so the mark is there before the hook.
func _aimed() -> void:
	await _begin(false)
	var p = game.player
	p.source.hold = {}
	p.reset_to(p.shown_position())
	for deg: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		for tick in 12:
			var way: Vector3 = game.camera.aim_origin().direction_to(w.global_position).rotated(Vector3.UP, deg_to_rad(deg))
			game.camera.snap((way * Vector3(1, 0, 1)).normalized(), asin(way.y))
			await _frames(1)


# A fresh fight, with the ball going round the pump. `hook` puts it on the wheel's line.
func _begin(hook: bool) -> void:
	var p = game.player
	p.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	var middle: Vector3 = w.mount_driver.pressure.origin
	var start: Vector3 = middle + Vector3.RIGHT * FAR
	start.y = game.ctx.terrain.height(start.x, start.z) + 1.05
	p.reset_to(start)
	await _frames(roundi(hz * 1.1))
	p.reset_to(start, Vector3.FORWARD * SPEED)
	game.camera.snap(Vector3.FORWARD)
	await _frames(1)
	told.clear()
	ends.clear()
	if hook:
		p.grapple_to(w.mount_driver.grip_point(), Vector3.UP, w)
		p.source.hold = ON
		await _frames(1)


# Holds until this much of the pull is done. False: it never got there.
func _hold_to(share: float) -> bool:
	for tick in hz * 9:
		if w.held_pull()["share"] >= share:
			return true
		if not w.held_pull()["on"]:
			return false
		await _frames(1)
	return false


# Rings on the wheel besides the hold mark's: the catch's own, and the one that asks for the hook.
func _other_rings() -> int:
	var catch = game.presentation.line_view.collar
	var asks: Array = w.mount_driver.plate_targets(w).filter(func(target): return target["what"] == "latch")
	return int(is_instance_valid(catch) and catch.visible) + asks.size()


func _mark() -> Dictionary:
	return game.hud.key_glyphs.pull_mark()


# What the rope looks like now: whether it is dull, how far its middle hangs under the straight way, and where its claw is.
func _rope() -> Dictionary:
	var view = game.presentation.line_view
	var paint: StandardMaterial3D = view.cable.material_override
	var dull := paint.albedo_color.is_equal_approx(EventKinds.line_color("dry_fire")) and paint.emission_energy_multiplier == 0.0
	var hangs := 0.0
	if view.slack_way() >= 0.0:
		var points: Array[Vector3] = view.slack_points(view.cable_origin, game.player.shown_position())
		hangs = points[0].lerp(points[-1], 0.5).y - points[points.size() / 2].y
	return {"dull": view.cable.visible and dull, "hangs": hangs, "claw": view.cable_tip}


# Whoever hears both events knows by the second one that the hook came off undone.
func _slack_first(what: String, reason: String, end: String) -> void:
	t.check(what + ": it is told just before the line's end, in the same tick", ends.size() == 2 and ends[0][0] == reason
			and ends[1][0] == end and ends[0][1] == ends[1][1], str(ends))


func _let_go() -> void:
	game.player.source.hold = OFF
	game.player.source.press = {"harpoon_released": true}
	await _frames(4)


func _early(what: String, share: float) -> void:
	await _begin(true)
	t.check(what + ": the pull gets that far", await _hold_to(share))
	var had: float = w.held_pull()["share"]
	var mark := _mark()
	t.check(what + ": the mark's ring is as full as the pull, and open", not mark.is_empty() and absf(mark["ring"] - had) < 0.05
			and not mark["done"] and not mark["lost"], "%s at %.2f" % [mark, had])
	var claw: Vector3 = _rope()["claw"]
	t.eq(what + ": it is the only ring", _other_rings(), 0)
	await _let_go()
	t.check(what + ": the line is off with the work undone", not game.player.kit.hooked and had < 1.0, "%.2f done" % had)
	t.eq(what + ": it says so once", told, ["early"] as Array[String])
	_slack_first(what, "early", "let_go")
	t.eq(what + ": and counts for nothing", w.held_pull()["times"], 0)
	mark = _mark()
	t.eq(what + ": still the only ring", _other_rings(), 0)
	t.check(what + ": the ring is lost and runs empty", not mark.is_empty() and mark["lost"] and mark["ring"] < had, str(mark))
	await _frames(roundi(hz * 0.3))
	_check_limp(what, claw)
	await _frames(roundi(hz * 0.15))
	mark = _mark()
	t.check(what + ": then it is empty and still there", not mark.is_empty() and mark["ring"] == 0.0, str(mark))
	await _frames(roundi(hz * 0.5))
	t.check(what + ": and the rope is home", game.presentation.line_view.slack_way() < 0.0)


func _check_limp(what: String, claw: Vector3) -> void:
	var rope := _rope()
	t.check(what + ": the rope is dull", rope["dull"], str(rope))
	t.check(what + ": it hangs through", rope["hangs"] > 0.5, "%.2f m" % rope["hangs"])
	t.check(what + ": the claw falls", rope["claw"].y < claw.y - 0.5, "%.2f m" % (claw.y - rope["claw"].y))


func _held() -> void:
	await _begin(true)
	t.check("held to the end: the pull is done", await _hold_to(1.0))
	t.check("held to the end: now it waits for the release", w.held_pull()["let_go"])
	await _frames(2)
	var mark := _mark()
	t.check("held to the end: the mark asks for the release", not mark.is_empty() and mark["let_go"] and mark["ring"] == 1.0, str(mark))
	await _let_go()
	mark = _mark()
	t.check("held to the end: the mark closes", not mark.is_empty() and mark["done"] and mark["ring"] == 1.0, str(mark))
	t.check("held to the end: the rope is no limp one", game.presentation.line_view.slack_way() < 0.0 and not _rope()["dull"], str(_rope()))
	t.eq("held to the end: nothing went slack", told, [] as Array[String])
	t.eq("held to the end: it counts", w.held_pull()["times"], 1)


# The rope tears off when the ball gets too far away.
func _slipped() -> void:
	await _begin(true)
	await _hold_to(0.2)
	var claw: Vector3 = _rope()["claw"]
	game.player.cut_line("out_of_reach")
	await _frames(4)
	t.eq("lost its hold: it says so once", told, ["slipped"] as Array[String])
	_slack_first("lost its hold", "slipped", "broke")
	await _frames(roundi(hz * 0.3))
	_check_limp("lost its hold", claw)


# A machine on the hook gets away faster than the rope can pull the ball along, and the game itself lets the line go.
func _runs_away() -> void:
	await _begin(false)
	var p = game.player
	var prey: Node3D = game.ctx.spawner.spawn_enemy("chaser", p.shown_position() + Vector3(0.0, 1.0, -14.0))
	prey.max_hp = 99999.0
	prey.hp = 99999.0
	await _frames(2)
	p.grapple_to(prey.global_position, Vector3.UP, prey)
	p.source.hold = ON
	await _frames(4)
	var held: bool = p.kit.hooked
	for tick in hz * 2:
		if not p.kit.hooked:
			break
		prey.global_position += Vector3(0.0, 90.0, -90.0) / hz
		await _frames(1)
	t.check("a machine runs away: it was on the hook and got off", held and not p.kit.hooked, "%.1f m away" % p.shown_position().distance_to(prey.global_position))
	await _frames(3)
	t.eq("a machine runs away: it says so once", told, ["slipped"] as Array[String])
	_slack_first("a machine runs away", "slipped", "broke")
	t.check("a machine runs away: the rope falls", game.presentation.line_view.slack_way() >= 0.0)
	prey.queue_free()


# The mark and its words stay for the whole fight: every round goes another way than the one before.
func _learned() -> void:
	await _begin(true)
	await _hold_to(0.2)
	t.check("before the second pull: the mark stands", not _mark().is_empty())
	w.mount_driver.pulls_done = 2
	await _frames(roundi(hz * 0.8))
	var glyphs: KeyGlyphs = game.hud.key_glyphs
	var _ok := t.check("after two pulls that hit nothing: the mark still asks", not _mark().is_empty() and not glyphs.drawn_words().is_empty(), str(_mark()))
	await _begin(true)
	await _hold_to(0.2)
	w.mount_driver.swing.phase = 3
	w.mount_driver.pulls_done = 2
	await _frames(roundi(hz * 0.8))
	t.check("in the last round: the mark stands", w.held_pull()["on"] and not _mark().is_empty(), str(_mark()))
	for round_now: int in [1, 2, 3]:
		await _begin(true)
		await _hold_to(0.2)
		var swing: Swing = w.mount_driver.swing
		swing.phase = round_now
		for lift: Array in [[0.9, "HOLD"], [Swing.NEARLY + 0.01, "LET GO"]]:
			swing.lift = lift[0]
			await _frames(2)
			_ok = t.check("round %d, the pull at %.2f: the sign says %s, and that is what counts" % [round_now, lift[0], lift[1]],
				glyphs.drawn_words().has(lift[1]) and swing.counts() == (lift[1] != "HOLD"), str(glyphs.drawn_words()))
	await _begin(true)
	await _hold_to(0.2)
	t.check("in the next fight: the mark stands", not _mark().is_empty())


# On a line to the world there is no work to finish: letting go is what the player means.
func _free_line() -> void:
	await _begin(false)
	var p = game.player
	p.grapple_to(p.shown_position() + Vector3(0.0, 9.0, -14.0), Vector3.UP)
	p.source.hold = ON
	await _frames(roundi(hz * 0.4))
	t.check("a swing: the line holds", p.kit.hooked)
	await _let_go()
	t.check("a swing: let go", not p.kit.hooked)
	t.eq("a swing: nothing went slack", told, [] as Array[String])
