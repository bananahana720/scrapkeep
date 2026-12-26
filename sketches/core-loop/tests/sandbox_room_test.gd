extends SceneTree

# The test room for prototypes: every entry comes on, goes off again and leaves nothing behind, in the real game.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SandboxRoom := preload("res://src/dev/sandbox_room.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("sandbox_room_test")
var _game
var _room


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	if not _game.table:
		_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_room = SandboxRoom.hook(_game)
	_t.check("there is one room, however often it is asked for", _room != null and SandboxRoom.hook(_game) == _room, "")
	_t.check("it finds the entries by itself", _room.entries.size() >= 4, "%d" % _room.entries.size())
	_room.turn_to(1)
	_t.check("before a run nothing is switched on", _room.at == -1, "")
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 8:
		await physics_frame
	_game.ctx.calm = true
	var parts: Array = _game.run.parts.duplicate()
	for i in _room.entries.size():
		_room.turn_to(i)
		var one = _room.entry()
		_t.check("%s: it is on and has words" % one.title, _room.on and one.title != "" and one.how != "", "")
		for j in 6:
			await physics_frame
		_room.poke()
		for j in 30:
			await physics_frame
		_room.switch_off()
		await process_frame
		_t.eq("%s: its furniture is gone" % one.title, _room.stand.get_child_count(), 0)
		_t.eq("%s: its parts are gone" % one.title, _game.run.parts, parts)
		_t.eq("%s: no hook is left in the scrap" % one.title, _game.build.scrap_taker.is_valid(), false)
	_room.entries[1].how = "A long line of words. ".repeat(20)
	_room.turn_to(1)
	for i in 3:
		await process_frame
	_t.check("the card breaks a long line and stays clear of the tool display in the corner", _room.card_width() <= SandboxRoom.CARD_W + 40.0, "%.0f px wide" % _room.card_width())
	_t.eq("a run with a prototype in it saves nothing", [_game.flow.store, _game.ctx.profile.can_save], [null, false])
	_game.workshop().armed = true
	_t.check("asked for by the test ground later on, it becomes the test ground's", SandboxRoom.hook(_game, true) == _room and _room.on_yard, "")
	_t.eq("no choice of upgrades covers the test ground", _game.workshop().armed, false)
	_game.run.hp = 5.0
	for i in 3:
		await physics_frame
	_t.eq("no run ends on the test ground: a beaten ball is made whole", _game.run.hp, _game.run.max_hp)
	_game.queue_free()
	await process_frame
	quit(_t.verdict())
