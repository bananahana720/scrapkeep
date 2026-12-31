extends SceneTree

# smoke: timeout=200s
# What a card to choose from says with keys and pictures (tree_card.gd, job_card.gd):
#   - the only key cap drawn on a card is the one that picks it, on any upgrade and any craft turn of any pilot,
#     with keyboard and pad;
#   - a craft turn shows the tool it changes, and it is the very picture the display has for that tool; where the hint
#     in play names a number, it is the tool with that number;
#   - the running game hands the cards that picture.
#
#   --plant-card-key   the card draws the keys of the move again (job_card.gd is changed before it is used)

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Bindings := preload("res://src/core/bindings.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const JobCard := preload("res://src/ui/job_card.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const TreeCard := preload("res://src/ui/tree_card.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")

var _t := T.new("card_keys_test")
# Every cap drawn, by the thing it was drawn on.
var _caps := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-card-key"):
		var script: GDScript = JobCard
		var head := "	var key := Vector2(size.x * 0.5, size.y - KEY_UP)\n"
		_t.check("the plant finds its place", script.source_code.contains(head))
		script.source_code = script.source_code.replace(head, head + "	Keycap.draw(canvas, size * 0.5, \"key_2\", Color.WHITE)\n")
		script.reload()
	Keycap.witness = func(canvas: CanvasItem, key: String):
		_caps[canvas] = _caps.get(canvas, []) + [key]
	for device in ["kbm", "pad"]:
		Glyphs.device = device
		for pilot: String in CraftTurns.ROWS:
			await _cards(pilot)
	Glyphs.device = "kbm"
	for pilot: String in CraftTurns.ROWS:
		_signs(pilot)
	await _in_the_game("tally")
	await _in_the_game("pylon_engineer")
	Keycap.witness = Callable()
	quit(_t.verdict())


func _cards(pilot: String) -> void:
	var nodes := []
	for row in CraftTurns.ROWS[pilot]:
		nodes.append_array(row["pair"])
	nodes.append_array(UpgradeTree.nodes(pilot) + UpgradeTree.nodes(pilot, true))
	var wrong := []
	for i in nodes.size():
		var key := "key_%d" % (i % 2 + 1)
		var card := TreeCard.new(nodes[i], key, Color.ORANGE, 1, true)
		card.tool_sign = AbilitySlots.Icons.shape("ring")
		root.add_child(card)
		await process_frame
		await process_frame
		var drawn: Array = _caps.get(card, [])
		if drawn.is_empty() or drawn.any(func(cap): return cap != KitArt.pick_key(key, false) and cap != KitArt.pick_key(key, true)):
			wrong.append([nodes[i]["id"], drawn])
		_caps.clear()
		card.free()
	_t.check("%s, %s: %d cards show the key that picks them and no other" % [pilot, Glyphs.device, nodes.size()], wrong.is_empty() and nodes.size() > 4, str(wrong))


# Against the display itself: the record it draws, and the key it writes under it.
func _signs(pilot: String) -> void:
	var def := ClassDef.by_id(pilot)
	var abilities := AbilityState.new()
	abilities.fit(def)
	var game := {"run": {"class_def": def}, "player": {"abilities": abilities}}
	for row in CraftTurns.ROWS[pilot]:
		for side in row["pair"]:
			var tool := CraftTurns.tool(side["id"])
			var entry := {}
			for record in abilities.slots():
				if record["slot"] == tool:
					entry = AbilitySlots.normalized(record, def)
			if not _t.check("%s changes a tool the display has" % side["id"], not entry.is_empty(), tool):
				continue
			_t.check("%s shows it as the display does" % side["id"], AbilitySlots.sign_in(game, tool) == AbilitySlots.sign_of(entry) and AbilitySlots.sign_of(entry) != null)
			var press: Array = side.get("press", [])
			# A tool that has a key of its own to use it shows its number in the display, so only numbers can be compared.
			if not press.is_empty() and press[0] in Bindings.SELECT_ACTIONS:
				_t.eq("%s: under it stands the number the hint names" % side["id"], entry["key"], Glyphs.of_press(press)[0])


func _in_the_game(pilot: String) -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = Game.LAUNCH_TABLE
	root.add_child(game)
	game.player.source = Intent.Scripted.new()
	await _frames(3)
	game.ctx.calm = true
	game.screens.prologue_enabled = false
	game.ctx.profile.unlock_pilot(pilot)
	game.flow.press_start()
	game.flow.choose_class(game.flow.classes.map(func(def): return String(def.id)).find(pilot))
	await _frames(5)
	game.player.tree.restore_turns([])
	game.flow.enter_stage(StageDefs.first_of(2), Vector3.ZERO, false)
	for i in 900:
		await process_frame
		if i > 60 and not game.hud.launch_card.showing() and game.ctx.screen_busy.showing() == "":
			break
	var shop = game.get_node("Workshop")
	shop.armed = true
	shop.open_pick()
	await _frames(40)
	var cards: Array = shop.pick.cards()
	var turns := cards.filter(func(card): return CraftTurns.tool(card.node_id()) != "")
	_t.check("%s is offered a craft turn" % pilot, turns.size() == 2, str(cards.map(func(card): return card.node_id())))
	for card in turns:
		_t.check("%s: its card has the picture the display has" % card.node_id(), card.tool_sign != null
			and card.tool_sign == AbilitySlots.sign_in(game, CraftTurns.tool(card.node_id())))
		_t.check("and one key", not _caps.get(card, []).is_empty() and _caps[card].all(func(cap): return cap == card.key), str(_caps.get(card, [])))
	_caps.clear()
	paused = false
	game.free()
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
