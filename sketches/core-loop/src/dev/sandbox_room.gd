extends CanvasLayer

# The test room for prototypes. On the flat test ground: --yard=sandbox. In any stage of an ordinary run: --dev, then F9.
# F7 next (Shift: the one before), F2 on and off to compare old with new, F5 fresh machines, F11 make it happen, F9 hide the card.
# --proto=<number> starts with that one. Editor builds only: a release leaves the entries out and never opens the room. A prototype joins by putting one file into src/dev/sandbox/.

const Entry := preload("res://src/dev/sandbox_entry.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const DevFight := preload("res://src/dev/dev_fight.gd")
const StageMap := preload("res://src/world/stage_map.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")

const FOLDER := "res://src/dev/sandbox/"
const ENDING := "_entry.gd"
const NODE := "SandboxRoom"
const START := Vector2(0.0, -30.0)
const CLEAR_M := 1.1
const DROP_M := 2.4
const AHEAD_M := 30.0
# On the test ground blows count and show, but below this share of its health the ball is made whole: no run ends here.
const WHOLE_BELOW := 0.4
const CARD_W := 430.0
const KEYS := "F7 next    F2 on / off    F5 machines    F9 hide"
const NOT_SAVED := "This run is not saved."

var game
# True on the flat test ground, false in an ordinary stage.
var on_yard := false
var entries: Array = []
var at := -1
var on := false
# Furniture of the prototype that is on. Emptied when it goes off.
var stand: Node3D
var fight: DevFight

var _card: PanelContainer
var _title: Label
var _how: Label
var _state: Label
var _keys: Label
var _put_out: Array[Node3D] = []
var _marked := false


static func hook(game_ref, yard := false) -> Node:
	if not OS.has_feature("editor"):
		return null
	var there: Node = game_ref.get_node_or_null(NODE)
	if there != null:
		if yard:
			there.take_yard()
		return there
	var room = load("res://src/dev/sandbox_room.gd").new()
	room.name = NODE
	room.game = game_ref
	game_ref.add_child(room)
	if yard:
		room.take_yard()
	return room


static func found() -> Array:
	var out: Array = []
	var files := Array(DirAccess.get_files_at(FOLDER)).filter(func(file: String): return file.ends_with(ENDING))
	files.sort()
	for file: String in files:
		var script := load(FOLDER + file) as Script
		if script == null or not script.can_instantiate():
			push_error("sandbox: %s does not load" % file)
			continue
		out.append(script.new())
	return out


func _ready() -> void:
	layer = 80
	entries = found()
	fight = DevFight.new()
	add_child(fight)
	fight.setup(game)
	stand = Node3D.new()
	stand.name = "SandboxStand"
	game.add_child(stand)
	_build_card()
	game.events.stage_entered.connect(func(_stage: int, _retry: bool): _on_stage.call_deferred())
	_card.visible = false


# From here on the room is the test ground's. Marked at once: the start of a run already writes the profile.
func take_yard() -> void:
	on_yard = true
	_card.visible = true
	_mark_run()
	# No choice of upgrades lies over the test ground: the prototype is all that changes.
	game.workshop().armed = false


func _exit_tree() -> void:
	if is_instance_valid(stand):
		stand.queue_free()


func entry() -> Entry:
	return entries[at] if at >= 0 and at < entries.size() else null


func ready_to_play() -> bool:
	return game.flow != null and game.flow.in_play() and game.player != null


# --- What a prototype may ask the room for.

func give(part_id: String, count := 1) -> void:
	for i in count:
		game.run.add_part(part_id, "sandbox")
	game.build.recompute()


func take(part_id: String) -> void:
	while game.run.parts.has(part_id):
		game.run.parts.erase(part_id)
	game.build.recompute()


# A solid box that stands on the ground.
func block(where: Vector2, size: Vector3, color := Palette.RUST, turn := 0.0) -> StaticBody3D:
	var foot: Vector3 = game.ctx.terrain.drop_point(where.x, where.y, 0.0)
	return StageMap.box(stand, size, foot + Vector3.UP * size.y * 0.5, Palette.solid(color), turn)


func machine(kind: String, where: Vector2) -> Node3D:
	var enemy: Node3D = game.ctx.spawner.spawn_enemy(kind, game.ctx.terrain.drop_point(where.x, where.y, DROP_M))
	if enemy != null:
		_put_out.append(enemy)
	return enemy


# Where a point of the test ground lies in the stage that is played: in a park it is measured from the ball.
func spot(x: float, z: float) -> Vector2:
	if on_yard:
		return Vector2(x, z)
	var ball: Vector3 = game.player.shown_position()
	var turn: Basis = game.camera.yaw_basis()
	var there: Vector3 = ball - turn.x * x - turn.z * (z + AHEAD_M)
	return Vector2(there.x, there.z)


# --- What the keys do.

func turn_to(index: int) -> void:
	if entries.is_empty() or not ready_to_play():
		return
	switch_off()
	at = posmod(index, entries.size())
	switch_on()
	restage()


func switch_on() -> void:
	if entry() == null or on:
		return
	_mark_run()
	on = true
	entry().start(self)
	_show()


func switch_off() -> void:
	if entry() == null or not on:
		return
	on = false
	entry().stop(self)
	for piece in stand.get_children():
		piece.queue_free()
	_show()


# The ball back to the start, on the test ground only, and the prototype's machines in front of it.
func restage() -> void:
	if entry() == null or not ready_to_play():
		return
	for enemy in _put_out:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			enemy.queue_free()
	_put_out.clear()
	if on_yard:
		game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, CLEAR_M))
		game.camera.snap(Vector3.BACK)
	for row in entry().machines:
		machine(row[0], spot(row[1], row[2]))
	fight.heal()


func poke() -> void:
	if on and ready_to_play():
		entry().poke(self)


# A run with a prototype in it is no ordinary run: it writes neither the saved run nor the profile.
# The scrapbook and the finds have writers of their own: give the game its own save folder to keep those apart too.
func _mark_run() -> void:
	if _marked:
		return
	_marked = true
	game.flow.store = null
	if game.ctx.profile != null:
		game.ctx.profile.can_save = false
	game.run.set_meta(&"sandbox", true)


func _on_stage() -> void:
	if at < 0:
		if on_yard:
			turn_to(int(AppShell.flag_value("--proto=", "1", true)) - 1)
		return
	# A new run holds none of the old one's parts.
	var was_on := on
	switch_off()
	if was_on:
		switch_on()
	if on_yard:
		restage()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F9:
			if at < 0 and not ready_to_play():
				return
			_card.visible = not _card.visible
			if _card.visible and at < 0:
				turn_to(0)
		KEY_F7:
			if not ready_to_play():
				return
			_card.visible = true
			turn_to(at + (-1 if event.shift_pressed else 1))
		KEY_F2:
			if on:
				switch_off()
			else:
				switch_on()
		KEY_F5:
			restage()
		KEY_F11:
			poke()
		_:
			return
	get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if on_yard and ready_to_play() and game.run.hp < game.run.max_hp * WHOLE_BELOW:
		fight.heal()
	if on and ready_to_play():
		entry().step(self, delta)


func _show() -> void:
	var one := entry()
	_title.text = "%d of %d   %s" % [at + 1, entries.size(), one.title]
	_how.text = one.how
	# The mark beside the word: a full square is on, an empty one is off.
	_state.text = "■  on" if on else "□  off"
	_state.add_theme_color_override("font_color", Palette.ARC if on else Palette.SAND)
	_keys.text = KEYS + ("    F11 %s" % one.poke_name if one.poke_name != "" else "") + "\n" + NOT_SAVED


func card_width() -> float:
	return maxf(_card.size.x, _card.get_combined_minimum_size().x)


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", ScrapFrame.plate(Palette.STEEL, 9))
	_card.custom_minimum_size.x = CARD_W
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var rows := VBoxContainer.new()
	_card.add_child(rows)
	var top := HBoxContainer.new()
	rows.add_child(top)
	_title = _label(top, UiTokens.BODY, Palette.LEDGER_CREAM)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state = _label(top, UiTokens.BODY, Palette.SAND)
	_how = _label(rows, UiTokens.CAPTION, Palette.LEDGER_CREAM)
	_keys = _label(rows, UiTokens.CAPTION, Palette.SAND)
	# Long lines break: the card keeps its width and grows upward, clear of the tool display in the corner.
	for line: Label in [_how, _keys]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = CARD_W


static func _label(parent: Control, px: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
