extends SceneTree
# smoke: fixed-fps=60

# When the wedge rescue (core/wedge_rescue.gd) must keep its hands off in the running game, on a ball that is jammed.
#   hook, ride, mount, plant, scene, ultimate, page, start card, an enemy's hold   something has the ball or the keys
#   camp                                                            the run stands still
#   danger                                                          a marked blow lies on the last free place
# Every case is played twice, with the rescue as it is and with the one rule it is about taken out, which moves the ball.
# Both rescues wait 2 s instead of 4, to keep the test short.
# PLANT --plant-always -> [the ball is left alone], the rule of every case out at once

const Rig := preload("res://tests/support/wedge_rig.gd")
const T := preload("res://tests/support/t.gd")
const Augments := preload("res://src/movement/augments.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const HASTY := [["const STUCK_S := 4.0", "const STUCK_S := 2.0"], ["const TRIED_S := 0.75", "const TRIED_S := 0.4"]]
const PUSH_S := 1.5


# The rescue, and whether it moved the ball: a hook or a hand moves it too.
class Watched:
	var rescue: Object
	var acted := false

	func step(delta: float, ctx) -> bool:
		var freed: bool = rescue.step(delta, ctx)
		acted = acted or freed
		return freed


class Level:
	var y := 0.0

	func height_at(_point: Vector3) -> float:
		return y


var t := T.new("wedge_rescue_holds_test")
var rig: Rig


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	rig = Rig.new(self)
	await rig.boot()
	rig.low_deck()
	var game = rig.game
	var kit = game.player.kit
	var hook := func(on: bool) -> void:
		if on:
			Augments.attach(kit, game.player.ball_position(), game.player.ball_position() + Vector3(0.0, 0.0, 6.0), Vector3.UP)
		else:
			kit.hooked = false
	# Both pin the ball to a place of their own, here the one where it is jammed.
	var mount := func(on: bool) -> void:
		kit.mount_point = game.player.ball_position()
		kit.mounted = on
	var plant := func(on: bool) -> void:
		kit.plant_at = game.player.ball_position()
		kit.plant_time = 99.0 if on else 0.0
	await _never("on the hook", hook, [["kit.hooked or ", ""]])
	await _never("on a ride", func(on: bool) -> void: game.ctx.carry.ride("test", on), [["is_instance_valid(busy) and busy.riding()", "false"]])
	await _never("mounted", mount, [["kit.mounted or ", ""]])
	await _never("planted by a slam", plant, [["kit.plant_time > 0.0 or ", ""]])
	await _never("frozen for a scene", func(on: bool) -> void: game.player.set_frozen(on), [["player.frozen() or ", ""]])
	await _never("in an ultimate", func(on: bool) -> void: game.player.set_piece_phase = (func() -> String: return "flight") if on else Callable(), [[" or player.in_set_piece()", ""]])
	await _never("a page has the keys", func(on: bool) -> void: game.set_menu_held(on), [["game.has_method(\"menu_held\") and game.menu_held() or ", ""]])
	await _never("the start card is up", func(on: bool) -> void: game.flow.start_card.visible = on, [[" or ctx.flow.start_pick_open()", ""]])
	await _never("an enemy has hold of it", _grab, [["is_instance_valid(fleet) and fleet.holds.holding()", "false"]])
	await _never("a blow is marked on the last place", _mark, [[" or world.harms_at(place.at)", ""]])
	await _camp()
	rig.free_all()
	quit(t.verdict())


func _never(label: String, hold: Callable, without: Array) -> void:
	var always := T.plant_active("--plant-always")
	t.check("%s: the ball is left alone" % label, not await _acts(hold, without if always else []))
	if not always:
		t.check("%s: without the rule it is moved" % label, await _acts(hold, without))


func _acts(hold: Callable, without: Array) -> bool:
	var watched := Watched.new()
	watched.rescue = Rig.planted(HASTY + without)
	rig.rescue = watched
	# A ride goes on for a little after its end.
	while rig.ctx.screen_busy.riding():
		await rig.tick()
	await rig.roll_in()
	hold.call(true)
	for way: Vector2 in [Rig.AHEAD, Rig.BACK]:
		await rig.push(way, PUSH_S)
	hold.call(false)
	return watched.acted


func _grab(on: bool) -> void:
	var holds = rig.game.ctx.spawner.fleet.holds
	if on:
		var hand := Node3D.new()
		hand.name = "Hand"
		rig.game.add_child(hand)
		t.check("the hand has the ball", holds.catch(hand, "mag_pit", []))
	else:
		holds.clear()
		rig.game.get_node("Hand").free()


func _mark(on: bool) -> void:
	if not on:
		rig.game.get_node("Blow").free()
		return
	var level := Level.new()
	level.y = rig.pad.y
	var blow: Node3D = Telegraph.ring(rig.game, level, Threat.Type.INSTANT, rig.pad, 12.0)
	blow.name = "Blow"


# Out of play flow.gd does not ask. The fault is a flow that asks all the same.
func _camp() -> void:
	var flow = rig.game.flow
	var was: int = flow.state
	var watched := Watched.new()
	watched.rescue = Rig.planted(HASTY)
	rig.rescue = watched
	for asks: bool in [false, true]:
		await rig.roll_in()
		flow.state = flow.SUMMARY
		var ask := func() -> void:
			if asks:
				watched.step(1.0 / Engine.physics_ticks_per_second, rig.ctx)
		for way: Vector2 in [Rig.AHEAD, Rig.BACK]:
			await rig.push(way, PUSH_S, {}, ask)
		flow.state = was
		if asks:
			t.check("in camp: a flow that asks all the same moves it", watched.acted)
		else:
			t.check("in camp: the ball is left alone", not watched.acted)
