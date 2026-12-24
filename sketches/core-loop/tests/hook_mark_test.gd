# smoke: solo timeout=120s fixed-fps=90 (looks at the marks of the Flume's Warden through its three rounds)
extends SceneTree

# "Hook this" and "ram this" are two signs. The pump's wheel has no body a ball could strike, so at no moment of the fight
# does it carry the ram's arrowheads: it has the ring with the hook's sign, or nothing. In the picture and at its edge.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const T := preload("res://tests/support/t.gd")
const LINE_S := 6
var t := T.new("hook_mark_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver
var seen := {}
var aimed_at_mouth := 0
var _shut_for := INF


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	t.eq("a hanging wheel or weight is hooked", BossSpot.call_of("latch"), "hook")
	for what: String in ["ram", "core", "magnet", "cap", "plate", "skip", "prop", "rope", "wheel", "", "a word nobody knows"]:
		t.eq("'%s' keeps the ram's mark" % what, BossSpot.call_of(what), "ram")
	for round_no: int in [1, 2, 3]:
		await _boot()
		await _round(round_no)
		driver = null
		game.free()
		await physics_frame
	t.check("(premise) an open mouth was aimed at with the hook", aimed_at_mouth > 5, "%d frames" % aimed_at_mouth)
	quit(t.verdict())


# A game of its own for each round: a torn horn has its own moment on the screen, and no round may begin under it.
func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		game.run.hp = game.run.max_hp
		if driver != null and is_instance_valid(w):
			driver.pressure.warning = 0.0
			_look()


# What stands on the screen in this frame.
func _look() -> void:
	var marks = game.hud.edge_markers
	# A mark that was right goes softly, and the screen follows the fight by a frame.
	_shut_for = 0.0 if w.staggered() or driver.swing.ready() else _shut_for + 1.0 / hz
	var open := _shut_for <= BossSpot.FADE_S + 0.05
	var spot: Vector3 = game.hud.boss_spot.spot()
	for mark in marks.shown():
		if mark.get("here", false):
			_count("mark " + mark.call)
			_count("ram on a shut pump", int(mark.call == "ram" and not open))
			_count("two rings", int(mark.ring and game.hud.boss_spot.shown() and mark.box.get_center().distance_to(Vector2(spot.x, spot.y)) > spot.z))
		elif mark.has("head"):
			_count("head " + (mark.call if mark.open else "plain"))
			_count("ram on a shut pump", int(mark.open and mark.call == "ram" and not open))
	_count("ram on a shut pump", int(game.hud.boss_spot.ringed() and not open))
	var aimed: bool = game.player.verb_ready("harpoon") and marks.asks_ram(game.player.kit.aim.get("body"))
	_count("aimed at what is to be rammed", int(aimed))
	_count("hook key on it", int(aimed and "harpoon" in game.hud.key_glyphs.shown_prompts()))


func _count(what: String, by := 1) -> void:
	seen[what] = seen.get(what, 0) + by


func _place(ahead: Vector3) -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
	game.player.reset_to(driver.pressure.origin + out * (26.0 if driver.swing.phase == 3 else 22.0) + Vector3.UP * 1.05, Vector3.UP.cross(out) * 12.0)
	game.camera.snap(ahead)


func _round(round_no: int) -> void:
	game.player.source.hold = {}
	game.player.release_grapple()
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(3)
	w = game.flow.warden
	driver = w.mount_driver
	var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
	_place(-out)
	for i in hz:
		await _frames(1)
		if driver.clock > 0.0:
			break
	for lost in round_no - 1:
		w.posture_model().chunks -= 1
		await _frames(2)
	driver.swing.catch_crest()
	driver.swing.return_left = 0.0
	await _frames(20)
	seen.clear()
	for i in hz:
		_place(-out)
		await _frames(1)
	var label := "round %d" % round_no
	t.check(label + ", wheel in the picture: ring and hook's sign", seen.get("mark hook", 0) > hz / 2 and not seen.has("mark ram"), str(seen))
	_all(label + ", wheel in the picture")
	for i in hz:
		_place(out)
		await _frames(1)
	t.check(label + ", wheel behind the player: its head has the hook's sign", seen.get("head hook", 0) > hz / 2 and not seen.has("head ram"), str(seen))
	_all(label + ", wheel behind the player")
	_place(-out)
	await _frames(2)
	game.player.grapple_to(driver.grip_point(), Vector3.UP, w)
	game.player.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	for i in LINE_S * hz:
		await _frames(1)
	_all(label + ", on the line and after")
	# Its last horn may have gone by now, and the Warden with it.
	if not is_instance_valid(w) or w.hp <= 0.0:
		return
	game.player.release_grapple()
	game.player.source.hold = {}
	_place(-out)
	w.posture_model().stagger_seconds = 1.0
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	await _frames(hz)
	t.check(label + ", a mouth stands open: no hook key beside the ram mark", seen.get("hook key on it", 0) <= 2, str(seen))
	aimed_at_mouth += seen.get("aimed at what is to be rammed", 0)
	_all(label + ", a mouth stands open")


func _all(label: String) -> void:
	t.eq(label + ": no ram mark while no mouth is open", seen.get("ram on a shut pump", 0), 0)
	t.eq(label + ": never two rings", seen.get("two rings", 0), 0)
	print("%s: %s" % [label, seen])
	seen.clear()
