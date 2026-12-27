# smoke: solo timeout=240s
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const T := preload("res://tests/support/t.gd")

# The big tool between a prize and the way out. The player still rolls and fights there, so its key works; on the water
# over the dam it does not, and then no sign offers it. The ride still ends in the next park.

var t := T.new("ultimate_after_prize_test")
var game


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	var source := Intent.Scripted.new()
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(1)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _leave(hz)
	game.free()
	quit(t.verdict())


func _offered() -> bool:
	return KeyGlyphs.view_of(game.player)["ready"]["ultimate"]


func _key() -> String:
	return AbilitySlots.ultimate_slot(game)["key"]


func _leave(hz: int) -> void:
	var player = game.player
	var ult = game.combat.ultimate
	if game.run.stage != 1:
		game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var at: Vector3 = game.ctx.terrain.drop_point(0.0, 540.0, player.tuning.RADIUS + 0.05)
	game.flow.unseal()
	for i in floori(hz * 0.5):
		player.reset_to(at)
		await physics_frame
	game.build.gates.close()
	game.events.reward_chosen.emit("")
	ult.meter.refund(ult.meter.CAP)
	var say := "%d Hz: " % hz
	t.eq(say + "the prize is taken and the ball is still in the park", [game.flow.state_name(), game.flow.leaving()], ["launch", false])
	t.eq(say + "a charged big tool may start, and both its signs say so", [ult.can_start(), _offered(), _key() != ""], ["", true, true])
	var refused: Array = []
	var note := func(verb: String, why: String, _at: Vector3): refused.append([verb, why])
	game.events.verb_failed.connect(note)
	player.source.press = {"ultimate_pressed": true}
	await physics_frame
	await physics_frame
	t.eq(say + "the press starts it", [ult.active(), refused], [true, []])
	t.eq(say + "while it runs no sign offers it again", _offered(), false)
	var last := 0.0
	var falls := false
	for i in hz * 6:
		if not ult.active():
			break
		var now: float = ult.progress()
		falls = falls or now < last
		last = now
		await physics_frame
	t.check(say + "its progress only grows, up to the end", last > 0.95 and not falls, "%.2f" % last)
	game.events.verb_failed.disconnect(note)
	ult.meter.refund(ult.meter.CAP)
	var rides := 0
	var wrong := 0
	for i in hz * 45:
		if game.run.stage != 1:
			break
		if game.flow.ride_carrying():
			rides += 1
			if ult.can_start() == "" or _offered() or _key() != "":
				wrong += 1
		await physics_frame
	t.check(say + "on the water it is refused and no sign offers it", rides > hz and wrong == 0, "%d of %d ticks wrong" % [wrong, rides])
	t.eq(say + "the ride still ends in the next park", game.run.stage, 2)
