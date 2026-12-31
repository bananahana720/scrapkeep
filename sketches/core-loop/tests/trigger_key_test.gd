# smoke: timeout=240s fixed-fps=120 (one tick a frame at most)
extends SceneTree

# guards: src/ui/key_glyphs.gd _trigger_works
# slow: a real game, with the trigger jammed, emptied and working again in turn
# The trigger's key on a far machine asks for a press that does something: it waits while the tool in hand is jammed
# or empty, and comes back when the trigger works again.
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

var _t := T.new("trigger_key_test")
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
	_deck()
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _trigger(hz)
	_game.free()
	quit(_t.verdict())


# Ground high above the park, where nothing else is.
func _deck() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.global_position = START - Vector3(0.0, 1.5, 0.0)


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
	profile.path = "user://trigger_key_test_%d.json" % _saves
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
