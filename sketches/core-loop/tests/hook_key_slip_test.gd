# smoke: timeout=420s fixed-fps=120 (one tick a frame at most, so a slip of one tick is seen at every rate)
extends SceneTree

# guards: src/movement/harpoon.gd slipped
# slow: one press at every tick after the slip, for slips of several widths
# The hook's key is a promise: while it stands there, a press hooks. The aim slips off a target for a moment, and the key
# stays on it exactly as long as the press still takes that target (harpoon.gd, slipped).
#   - For slips of several widths the press is made at every tick after the slip, one press a time.
#   - The key goes at once with a wide turn, and when the target is destroyed or gone.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Combat := preload("res://src/combat/combat.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Hud := preload("res://src/ui/hud.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Workshop := preload("res://src/ui/workshop.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const T := preload("res://tests/support/t.gd")
const START := Vector3(0.0, 401.5, 0.0)
const PLACE := START + Vector3(0.0, 4.0, -16.0)
const AWAY := Vector3(0.0, 500.0, 0.0)
# How far the look turns off the target, in degrees.
const NARROW := 9.0
const WIDE := 30.0

var _t := T.new("hook_key_slip_test")
var _source := Intent.Scripted.new()
var _saves := 0
var _game: Game
var _flow: Flow
var _player: PlayerBall
var _keys: KeyGlyphs
var _busy: ScreenBusy
var _bubble: MossBubble


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_flow = _game.flow
	_player = _game.player
	_busy = _game.ctx.screen_busy
	var shop: Workshop = _game.get_node("Workshop")
	_bubble = shop.bubble
	_player.source = _source
	var hud: Hud = _game.hud
	_keys = hud.key_glyphs
	Glyphs.device = "kbm"
	var _deck := _box(START - Vector3(0.0, 1.5, 0.0), Vector3(900.0, 1.0, 900.0))
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _pressed(hz)
		await _blinks(hz)
		await _gone(hz)
	_game.free()
	quit(_t.verdict())


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	return body


# A new save in which every key is learned but `open`.
func _new_run(open: String) -> void:
	_source.hold = {}
	_flow.show_title()
	var _started: bool = _flow.launch_from_title(ClassDef.by_id("pylon_engineer"))
	_flow.enter_stage(1, Vector3.ZERO, false)
	_player.reset_to(START)
	_look(0.0)
	await _ticks(2 * Engine.physics_ticks_per_second)
	_saves += 1
	var profile: UiProfile = _keys.profile
	profile.path = "user://hook_key_slip_test_%d.json" % _saves
	# The uses in a file left by an earlier run would count as this player's.
	var _removed: Error = DirAccess.remove_absolute(profile.path)
	profile.glyph_uses = {"roll": 99, "slam": 99, "plate": 99}
	for verb: String in KeyGlyphs.RETIRE_AFTER:
		profile.glyph_uses[verb] = 0 if verb == open else 99
	_keys.new_run()


func _ticks(count: int) -> void:
	for i in count:
		if _bubble.greeting():
			_bubble.hush()
		_busy.drop_all()
		await physics_frame


# How many ticks until the key of `verb` stands there (or not), and one more than `most` if it never does.
func _until(verb: String, there: bool, most: int) -> int:
	for i in most + 1:
		if _up(verb) == there:
			return i
		await _ticks(1)
	return most + 1


func _up(verb: String) -> bool:
	return verb in _keys.shown_prompts() and not _keys.shown_glyphs().is_empty()


# Turns the look this far to the side, in degrees.
func _look(deg: float) -> void:
	var camera: ChaseCamera = _game.camera
	camera.snap(Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(deg)), 0.0)


# The key stands on the target at PLACE, the hook is in and the ball at rest.
func _ready_again(hz: int) -> bool:
	_player.release_grapple()
	_player.kit.forget_press()
	_player.reset_to(START)
	_look(0.0)
	await _ticks(roundi(0.1 * hz))
	return await _until("harpoon", true, hz) <= hz


# One press at each tick after the slip. While the key stands there the press hooks the target.
func _pressed(hz: int) -> void:
	await _new_run("harpoon")
	var block := _box(PLACE, Vector3.ONE * 4.0)
	for deg: float in [NARROW, -NARROW, 11.0, 14.0, WIDE]:
		var broken: Array[int] = []
		var stood := 0
		var slipped := 0
		# A turn as wide as WIDE within one step is ahead of every picture, so its first step does not count.
		for after in range(2 if deg == WIDE else 1, roundi(0.3 * hz)):
			if not await _ready_again(hz):
				broken.append(-1)
				break
			# The uses of these presses would retire the key.
			_keys.profile.glyph_uses["harpoon"] = 0
			_look(deg)
			await _ticks(after)
			slipped += int(not _player.verb_ready("harpoon"))
			var up := _up("harpoon")
			stood += int(up)
			_source.press = {"harpoon_pressed": true}
			await _ticks(1)
			_source.press = {}
			await _ticks(2)
			if up and not (_player.kit.hooked and _player.kit.anchor.distance_to(PLACE) < 4.0):
				broken.append(after)
		var _x: bool = _t.check("%d Hz: %.0f degrees off, every press with the key there hooks" % [hz, deg], broken.is_empty() and slipped > 0.2 * hz,
			"%d ticks with the key, %d without a target, lost at %s" % [stood, slipped, broken])
		if absf(deg) <= NARROW:
			_x = _t.check("%d Hz: %.0f degrees off, the key stays for a moment" % [hz, deg], stood >= floori(0.1 * hz) and stood <= ceili(0.22 * hz), "%d ticks" % stood)
		if deg == WIDE:
			_x = _t.check("%d Hz: turned far away, the key is gone at once" % hz, stood <= 2, "%d ticks" % stood)
	block.free()


# Looks that leave the target for a few ticks and come back: the key never blinks.
func _blinks(hz: int) -> void:
	await _new_run("harpoon")
	var block := _box(PLACE, Vector3.ONE * 4.0)
	var _x: bool = _t.check("%d Hz: a place in reach has the hook's key" % hz, await _ready_again(hz))
	for away: int in [1, 3, roundi(0.1 * hz)]:
		var lost := 0
		var out := 0
		for i in hz:
			_look(NARROW if i % roundi(hz / 3.0) < away else 0.0)
			await _ticks(1)
			lost += int(not _player.verb_ready("harpoon"))
			out += int(not _up("harpoon"))
		_x = _t.check("%d Hz: the aim slips off for %d ticks, the key stays" % [hz, away], lost >= 3 and out == 0, "%d ticks without a target, %d without the key" % [lost, out])
	block.free()


# A target that is not there any more has no key, and a press does not hook the air.
func _gone(hz: int) -> void:
	await _new_run("harpoon")
	var block := _box(PLACE, Vector3.ONE * 4.0)
	var _x: bool = _t.check("%d Hz: the block has the key" % hz, await _ready_again(hz))
	block.global_position = PLACE + AWAY
	var stood: int = await _until("harpoon", false, hz)
	_x = _t.check("%d Hz: moved away, it takes the key with it" % hz, stood <= 3, "%d ticks" % stood)
	block.free()
	var combat: Combat = _game.combat
	var machine: Enemy = combat.spawn_enemy("chaser", PLACE)
	machine.global_position = PLACE
	machine.live = func() -> bool: return false
	_x = _t.check("%d Hz: a machine has the key" % hz, await _ready_again(hz))
	machine.free()
	stood = await _until("harpoon", false, hz)
	_x = _t.check("%d Hz: destroyed, it takes the key with it" % hz, stood <= 3, "%d ticks" % stood)
