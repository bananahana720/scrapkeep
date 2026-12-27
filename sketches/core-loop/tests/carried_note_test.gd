extends SceneTree

const Game := preload("res://src/game.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Intent := preload("res://src/movement/intent.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const T := preload("res://tests/support/t.gd")

# The carried item says what its key does when it is picked up, and again when it is used. What a run starts with, and
# what an earlier attempt used, is no news.


class Crowd extends SpatialHash:
	func size() -> int:
		return 99


var t := T.new("carried_note_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _said() -> String:
	return game.hud.carried_note.line if game.hud.carried_note.showing() else ""


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _wait(1.0)
	for id in Consumables.all_order():
		var words: String = Consumables.said_of(id)
		t.check("%s says it in at most 5 words" % id, words.split(" ").size() in [2, 3, 4, 5], words)
	t.eq("nothing carried, nothing said", _said(), "")
	game.run.add_consumable(Consumables.MOSS_PATCH)
	await _wait(0.2)
	t.eq("picked up: what the key does", _said(), "Repairs your ball")
	var note: Control = game.hud.carried_note
	var card: Rect2 = game.hud.consumable_slot.piece_rect()
	t.check("beside the card, not over it", note.position.x + note.size.x <= card.position.x and Rect2(note.position, note.size).grow(1.0).end.x > card.position.x - 30.0,
		"%s card %s" % [Rect2(note.position, note.size), card])
	t.check("the line fits its plate", UiFonts.width(note.line, UiTokens.BODY) < note.size.x - 20.0)
	await _wait(note.PICKED_S + 0.3)
	t.eq("then it is quiet", _said(), "")
	game.combat.consumables.use()
	await _wait(0.2)
	t.eq("used: what happened", [_said(), game.hud.consumable_slot.showing()], ["Repairs your ball", false])
	await _wait(note.USED_S + 0.3)
	t.eq("then it is quiet again", _said(), "")
	await _in_a_crowd(note)
	game.run.add_consumable(Consumables.SCRAP_DICE)
	await _wait(0.2)
	t.eq("the die on pickup", _said(), "Swaps prizes, at a cost")
	game.combat.consumables.use()
	await _wait(0.2)
	var came: Dictionary = game.combat.last_consumable
	var none: bool = came["rerolled_shop"] + came["rerolled_gates"] == 0
	t.eq("the die says whether it did anything", _said(), "No prizes to swap here" if none else "Swaps prizes, at a cost")
	game.run.add_consumable(Consumables.CAP_CHARGE)
	note.clear()
	await _wait(0.2)
	t.eq("what one comes back with is no news", _said(), "")
	game.free()
	quit(t.verdict())


# In a crowd the screen leaves out many pictures. The line still stands its own time, however fast they come.
func _in_a_crowd(note: Control) -> void:
	var real = game.combat.spatial_hash
	for fps: int in [60, 144]:
		game.run.add_consumable(Consumables.MOSS_PATCH)
		await _wait(0.2)
		game.combat.spatial_hash = Crowd.new()
		note.clear()
		game.hud._process(0.1)
		game.run.clear_consumables()
		game.hud._process(0.1)
		game.run.add_consumable(Consumables.MOSS_PATCH)
		var stood := 0.0
		while stood < note.PICKED_S * 3.0 and (stood < 0.5 or note.showing()):
			game.hud._process(1.0 / fps)
			stood += 1.0 / fps
		game.combat.spatial_hash = real
		t.check("in a crowd at %d pictures a second it stands its time" % fps, absf(stood - note.PICKED_S) < 0.3, "%.2f s" % stood)
		game.run.clear_consumables()
		await _wait(0.2)
