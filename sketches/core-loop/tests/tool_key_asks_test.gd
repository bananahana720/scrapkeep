# smoke: timeout=240s fixed-fps=120 (one tick a frame at most, so a slip of one tick is seen at every rate)
extends SceneTree

# A key on the screen asks for a press that does something, and it does not blink.
#   - The aim slips off a target for a moment and comes back: the hook's key stays.
#   - It goes when the target stays away, at once when the target is destroyed or the hook is out.
#   - The trigger's key on a far machine waits while the tool in hand is jammed or empty.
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
const AbilityState := preload("res://src/core/ability_state.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const T := preload("res://tests/support/t.gd")
const START := Vector3(0.0, 401.5, 0.0)
const PLACE := START + Vector3(0.0, 4.0, -16.0)
const AWAY := Vector3(0.0, 500.0, 0.0)

var _t := T.new("tool_key_asks_test")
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
		await _slips(hz)
		await _destroyed(hz)
		await _trigger(hz)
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
	var camera: ChaseCamera = _game.camera
	camera.snap(Vector3.FORWARD, 0.0)
	await _ticks(2 * Engine.physics_ticks_per_second)
	_saves += 1
	var profile: UiProfile = _keys.profile
	profile.path = "user://tool_key_asks_test_%d.json" % _saves
	# The uses in a file left by an earlier run would count as this player's.
	var _gone: Error = DirAccess.remove_absolute(profile.path)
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


func _slips(hz: int) -> void:
	await _new_run("harpoon")
	var block := _box(PLACE, Vector3.ONE * 4.0)
	var _x: bool = _t.check("%d Hz: a place in reach has the hook's key" % hz, await _until("harpoon", true, hz) <= hz)
	for away: int in [1, 3, roundi(0.1 * hz)]:
		var lost := 0
		var gone := 0
		for i in hz:
			block.global_position = PLACE + (AWAY if i % roundi(hz / 3.0) < away else Vector3.ZERO)
			await _ticks(1)
			lost += int(not _player.verb_ready("harpoon"))
			gone += int(not _up("harpoon"))
		_x = _t.check("%d Hz: the aim slips off for %d ticks, the key stays" % [hz, away], lost >= 3 and gone == 0, "%d ticks without a target, %d without the key" % [lost, gone])
	block.global_position = PLACE + AWAY
	var stood: int = await _until("harpoon", false, hz)
	_x = _t.check("%d Hz: with nothing to hook any more it goes" % hz, stood <= ceili(0.3 * hz), "%d ticks" % stood)
	block.global_position = PLACE
	var _back: int = await _until("harpoon", true, hz)
	_source.hold = {"harpoon_pressed": true, "harpoon_held": true}
	await _ticks(1)
	_source.hold = {"harpoon_held": true}
	await _ticks(3)
	_x = _t.check("%d Hz: hooked, it is gone at once" % hz, _player.kit.hooked and not _up("harpoon"), str(_keys.shown_prompts()))
	block.free()
	_source.hold = {}
	await _ticks(2)


func _destroyed(hz: int) -> void:
	await _new_run("harpoon")
	var machine: Node3D = _machine(PLACE)
	var _x: bool = _t.check("%d Hz: a machine in reach has the hook's key" % hz, await _until("harpoon", true, hz) <= hz)
	machine.free()
	var stood: int = await _until("harpoon", false, hz)
	_x = _t.check("%d Hz: destroyed, it takes the key with it" % hz, stood <= 3, "%d ticks" % stood)


func _trigger(hz: int) -> void:
	await _new_run(KeyGlyphs.SHOOT)
	var machine: Node3D = _machine(START + Vector3(0.0, 1.0, -40.0))
	var _x: bool = _t.check("%d Hz: a far machine has the trigger's key" % hz, await _until(KeyGlyphs.SHOOT, true, hz) <= hz)
	var tools: AbilityState = _player.abilities
	tools.selected = AbilityState.SPECIAL
	await _ticks(2)
	_x = _t.check("%d Hz: with another tool in hand that works it stays" % hz, tools.selected == AbilityState.SPECIAL and _up(KeyGlyphs.SHOOT))
	tools.jam(1.0)
	await _ticks(2)
	_x = _t.check("%d Hz: not while the tool in hand is jammed" % hz, tools.selected == AbilityState.SPECIAL and not _up(KeyGlyphs.SHOOT))
	_x = _t.check("%d Hz: and it is back when the trigger works again" % hz, await _until(KeyGlyphs.SHOOT, true, 2 * hz) in range(1, 2 * hz))
	machine.free()


func _machine(at: Vector3) -> Node3D:
	var combat: Combat = _game.combat
	var enemy: Enemy = combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	return enemy
