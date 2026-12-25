# smoke: solo timeout=900s fixed-fps=90
# PLANT --plant-talks-over -> [no message stands while a name is up at an arch]
# PLANT --plant-forgets -> [no find is lost]
extends SceneTree

# While the name of a find stands at an arch (build/reward_gates.gd) the player chooses, so no card of a gift and no
# message stands over it. They wait and are shown later. A part gained in the Warden's
# fight comes due just then: its card waits for quiet. The real islands, a real gain in the fight, no jump.
# `--rate=60|90|120`. Evidence limit: the Warden is made to give out, not beaten by rams.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const PAIR := ["slag_rounds", "rivet_plating"]
const NOTE := "Belt is full"
const CHOOSES_S := 20.0
const TURNS_AWAY_S := 10.0
const COMES_S := 40.0
const FAR_M := 45.0

var t := T.new("arch_card_alone_test")
var game
var hz := 90


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
	Engine.physics_ticks_per_second = hz
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var label := "%d Hz: " % hz
	var at: Array = _before_the_arches()
	await _stand(at[0], at[1], 2.0)
	game.run.set_max_hp(100000.0)
	for id: String in PAIR:
		game.run.add_part(id, "scrap")
	await _stand(at[0], at[1], 0.5)
	t.check(label + "in the fight the find waits", game.ctx.screen_busy.named_fight() or game.flow.sealed)
	game.flow.warden.give_out()
	var over := {}
	var chose := 0
	for i in _ticks(CHOOSES_S):
		await _stand(at[0], at[1], 1.0 / hz)
		if i == _ticks(CHOOSES_S * 0.5):
			game.hud.toast(NOTE)
		if T.plant_active("--plant-talks-over") and i == _ticks(CHOOSES_S * 0.6):
			# The one message that waits for nothing: a tool that flies in.
			game.hud.confirm_kit(NOTE, PlaceholderTexture2D.new(), Color.WHITE)
		await process_frame
		if not _names_up():
			continue
		chose += 1
		for up: String in _up():
			over[up] = int(over.get(up, 0)) + 1
	t.check(label + "the names stand at the arches", chose > _ticks(CHOOSES_S * 0.5), "%d of %d ticks" % [chose, _ticks(CHOOSES_S)])
	t.eq(label + "no message stands while a name is up at an arch", over, {})
	var came := {}
	for i in _ticks(TURNS_AWAY_S):
		await _stand(at[0], -at[1], 1.0 / hz)
		for up: String in _up():
			came[up] = true
	t.check(label + "the message comes once the arches are out of sight", came.has("toast " + NOTE), str(came.keys()))
	# Machines about the ball hold a gift back, and gifts come one by one, so a card may come only in the next park.
	game.flow.enter_stage(STAGE + 1, Vector3.ZERO, T.plant_active("--plant-forgets"))
	for i in _ticks(COMES_S):
		await physics_frame
		for up: String in _up():
			came[up] = true
	var ceremony = game.presentation.ceremony
	var lost := PAIR.filter(func(id: String) -> bool: return not ceremony.has_card(id) and not ceremony.seen(id))
	t.eq(label + "no find is lost: its card has come or still waits", lost, [])
	t.check(label + "and a card comes in the next park at the latest", came.has("card") or came.has("banner"), str(came.keys()))
	game.free()
	quit(t.verdict())


# The gift's card, the banner of a discovery and a message, each while it is up.
func _up() -> Array[String]:
	var out: Array[String] = []
	if not game.presentation.ceremony.view.card.is_empty():
		out.append("card")
	if game.presentation.banner.card_rect().has_area():
		out.append("banner")
	if game.hud.toast_visible():
		out.append("toast " + game.hud.toast_on_screen())
	return out


func _names_up() -> bool:
	return not game.build.gates.keep_clear_rects().is_empty()


func _before_the_arches() -> Array:
	var slots: Array = game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var way := Vector2(slot.facing.x, slot.facing.y) if slot.facing is Vector2 else Vector2(slot.facing.x, slot.facing.z)
	way = way.normalized()
	var at: Vector2 = slot.at - way * FAR_M
	return [game.ctx.terrain.drop_point(at.x, at.y, game.player.tuning.RADIUS + 0.05), Vector3(way.x, 0.0, way.y)]


func _stand(spot: Vector3, look: Vector3, seconds: float) -> void:
	for i in _ticks(seconds):
		game.player.reset_to(spot, Vector3.ZERO)
		game.camera.snap(look)
		await physics_frame


func _ticks(seconds: float) -> int:
	return maxi(1, roundi(seconds * hz))
