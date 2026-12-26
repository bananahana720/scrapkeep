extends "res://src/dev/sandbox_entry.gd"

# A chain that plays by itself, so that reel and tune can be compared without catching five machines in a row.

const Handmade := preload("res://src/core/handmade.gd")

const LINKS := 6
const EVERY_S := 0.55
const HOLDS_S := 0.18

var _wait := -1.0
var _done := 0


func _init() -> void:
	title = "A hook chain plays your pilot's tune"
	how = "Hook from machine to machine, then slam. Or press F11 and listen."
	poke_name = "a chain of six"
	machines = [["chaser", -6, 0], ["chaser", 0, 6], ["chaser", 6, 0], ["chaser", -6, 12], ["chaser", 6, 12], ["chaser", 0, 18]]


func start(_room) -> void:
	Handmade.reel = true
	Handmade.tune = true


func stop(_room) -> void:
	Handmade.reel = false
	Handmade.tune = false


func poke(room) -> void:
	room.game.player.chain.clear_active()
	_done = 0
	_wait = 0.0


func step(room, delta: float) -> void:
	if _wait < 0.0:
		return
	var player = room.game.player
	# A hop of the ball ends a chain on the ground. This one goes on where it was.
	if _done > 0 and not player.chain.active():
		for i in _done:
			player.chain.link(true, true)
		player.chain.let_go()
	var held := _wait > EVERY_S - HOLDS_S
	_wait -= delta
	if held and _wait <= EVERY_S - HOLDS_S and _done < LINKS:
		player.chain.let_go()
	if _wait > 0.0:
		return
	_wait = EVERY_S
	var told: Array
	if _done < LINKS:
		_done += 1
		told = player.chain.link(true, true)
	else:
		_wait = -1.0
		told = player.chain.pay()["events"]
		player.events.slammed.emit(player.ball_position(), 0.8, 1.0)
	for e in told:
		player.events.line_state_changed.emit(e["id"], null, player.ball_position(), e["cause"])
