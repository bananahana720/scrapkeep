extends SceneTree
# guards: src/presentation/reward_ceremony.gd _still_driving skip _input

# A beaten boss's crest comes up while the ball is still being driven. Keys that play the game leave it up until it has
# been seen for a moment; any other key skips at once.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardCeremony := preload("res://src/presentation/reward_ceremony.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("crest_seen_test")
var _clock := 100000
var _ceremony


func _initialize() -> void:
	_run()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.boot(game)
	_ceremony = game.presentation.ceremony
	_ceremony.crest_armed = true
	_ceremony.now_ms = func() -> int: return _clock
	for i in 180:
		await physics_frame
	await _open("admirals_crest", "boss")
	await _press(KEY_W)
	_t.eq("driving on does not cut the crest being built", _ceremony.phase(), "build")
	await _until("reveal")
	await _press(KEY_D)
	_t.eq("nor the crest that has just been shown", _ceremony.phase(), "reveal")
	await _pass(RewardCeremony.CREST_SEEN_MS)
	await _press(KEY_W)
	_t.eq("once seen, any key goes on", _ceremony.phase(), "out")
	await _until("")
	await _open("admirals_crest", "boss")
	await _press(KEY_ENTER)
	_t.eq("another key skips the building at once", _ceremony.phase(), "reveal")
	await _press(KEY_ENTER)
	_t.eq("and then the crest", _ceremony.phase(), "out")
	game.free()
	quit(_t.verdict())


func _open(part: String, source: String) -> void:
	_ceremony.present(_ceremony.find_of(part, source))
	await _until("build")


func _until(phase: String) -> void:
	for i in 1200:
		if _ceremony.phase() == phase:
			return
		await _pass(16)
	_t.check("the ceremony comes to '%s'" % phase, false, _ceremony.phase())


func _pass(ms: int) -> void:
	_clock += ms
	await process_frame


func _press(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = down
		root.push_input(key)
	await process_frame
