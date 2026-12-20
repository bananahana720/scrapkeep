extends SceneTree

const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KitArrival := preload("res://src/ui/kit_arrival.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const KitTransfer := preload("res://src/ui/kit_transfer.gd")
const Palette := preload("res://src/core/palette.gd")
const TreeCard := preload("res://src/ui/tree_card.gd")
const TreePick := preload("res://src/ui/tree_pick.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const T := preload("res://tests/support/t.gd")


var _t := T.new("kit_pick_art_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var device := Glyphs.device
	Glyphs.device = "kbm"
	for pilot in ["pylon_engineer", "line_splicer"]:
		_offer(pilot)
	await _glint_boundaries()
	await _arrival_boundaries()
	await _switch_device()
	await _deal()
	Glyphs.device = device
	quit(_t.verdict())


func _glint_boundaries() -> void:
	var face := Control.new()
	root.add_child(face)
	var lights: Array[int] = []
	face.draw.connect(func():
		# After 23 frames at 50 Hz the second light has just crossed zero.
		# Sending its eight coincident points to the renderer fails triangulation.
		for clock in [0.46000000000000013, 0.7199999999999999, 0.9200000000000003]:
			lights.append(KitArt.glint(face, KitArt.FLUTTER, clock)),
		CONNECT_ONE_SHOT)
	await process_frame
	await process_frame
	_t.eq("only one full-size light is drawable at each glint boundary at 50 Hz", lights, [1, 1, 1])
	face.free()


func _arrival_boundaries() -> void:
	var seal := KitArrival.new()
	root.add_child(seal)
	seal.position = Vector2(640, 195)
	seal.launch(null)
	var drawn := []
	seal.draw.connect(func(): drawn.append(seal.elapsed))
	# Exercise the real renderer where subpixel rays used to collapse into flat polygons.
	var times := [0.08000000000000002, 0.259999999, 0.31999999999999995, 0.6099999999999999, 0.609999]
	times.append(lerpf(KitArrival.SPLIT, KitArrival.SETTLE, 0.3002))  # First subpixel of the rail pointer.
	for t in times:
		seal.elapsed = t
		seal.queue_redraw()
		await process_frame
		await process_frame
	_t.check("the arrival draws the last frame of each ray and shard", times.all(func(t): return t in drawn))
	seal.free()


func _switch_device() -> void:
	var pilot := "pylon_engineer"
	var tree := UpgradeTree.new()
	tree.reset(pilot)
	tree.world_one = true
	var pick := TreePick.new()
	root.add_child(pick)
	pick.open(pilot, 1, tree.offered(pilot, 1), [], Palette.ARC)
	var cards := pick.cards()
	Glyphs.device = "pad"
	pick.step_focus(1)
	await process_frame
	await process_frame
	_t.check("the focused card takes A, its neighbour shows only the direction, and B defers",
		cards[1].drawn_words()[0] == "A" and cards[0].drawn_words()[0] == "Static Flutter" and pick.later_button().key == "pad_b")
	Glyphs.device = "kbm"
	await process_frame
	await process_frame
	_t.check("returning to keys restores both numbers and escape without moving focus",
		cards[0].drawn_words()[0] == "1" and cards[1].drawn_words()[0] == "2" and pick.later_button().key == "key_esc" and pick.focused_index() == 1)
	pick.free()


func _deal() -> void:
	var still := UiTokens.reduced_motion
	var pilot := "pylon_engineer"
	var tree := UpgradeTree.new()
	tree.reset(pilot)
	var pair := tree.offered(pilot, 1)
	var pick := TreePick.new()
	root.add_child(pick)
	for hz in [60, 90, 120]:
		UiTokens.reduced_motion = false
		pick.open(pilot, 1, pair, [], Palette.ARC)
		pick.set_process(false)
		await process_frame
		await process_frame
		var cards := pick.cards()
		var seal := pick.prize()
		var dt: float = 1.0 / hz
		var frames := 0
		var alone := 0
		var spreading := 0
		var live := true
		while seal.opening() and frames < hz:
			frames += 1
			pick._process(dt)
			if seal.elapsed >= KitArrival.LIFT and seal.elapsed < KitArrival.SPLIT and cards[0].modulate.a == 0.0 and cards[1].modulate.a == 0.0:
				alone += 1
			if cards[0].modulate.a > 0.0 and cards[0].scale.x < 0.9:
				var left: Control = cards[0]
				var right: Control = cards[1]
				if (left.position + left.pivot_offset).is_equal_approx(right.position + right.pivot_offset):
					spreading += 1
			live = live and not cards[0].disabled and not cards[1].disabled and pick.focused_index() == 0
		_t.check("at %d Hz a single prize holds then deals two live cards from the seam" % hz, live and alone * dt >= 0.12
			and spreading > 2 and absf(frames * dt - KitArrival.SETTLE) <= dt + 0.0001
			and cards.all(func(card): return card.scale == Vector2.ONE and card.rotation == 0.0 and card.modulate.a == 1.0),
			"%d ticks, %d held, %d spreading" % [frames, alone, spreading])
	UiTokens.reduced_motion = true
	pick.open(pilot, 1, pair, [], Palette.ARC)
	_t.check("still mode shows the seal and both choices at full size immediately", not pick.prize().opening()
		and pick.cards().all(func(card): return card.modulate.a == 1.0 and card.scale == Vector2.ONE and not card.disabled))
	UiTokens.reduced_motion = still
	pick.free()


func _offer(pilot: String) -> void:
	var tree := UpgradeTree.new()
	tree.reset(pilot)
	tree.world_one = true
	tree.open_checkpoint()
	var pair := tree.offered(pilot, 1)
	var def := ClassDef.by_id(pilot)
	var abilities := AbilityState.new()
	abilities.fit(def)
	var game := {"run": {"class_def": def}, "player": {"tree": tree, "abilities": abilities}}
	var reader := AbilitySlots.new()
	var bar := AbilityBar.new()
	root.add_child(bar)
	bar.position = Vector2(534, 729)
	bar.scale = Vector2(0.85, 0.85)
	var left := TreeCard.new(pair[0], "key_1", def.color, 1, true)
	var right := TreeCard.new(pair[1], "key_2", def.color, 1, true)
	root.add_child(left)
	root.add_child(right)
	_t.eq(pilot + " keeps the shared ability badge", left.node.icon, right.node.icon)
	if pilot == "line_splicer":
		_t.eq(pilot + " compares Flutter by input", Array(left.drawn_words()), ["1", "Static Flutter", "Hold", "3", "sparks", "80%", "damage per spark"])
		_t.eq(pilot + " compares Lance by input", Array(right.drawn_words()), ["2", "Rail Lance", "Hold", "1", "piercing bolt", "200%", "damage per bolt"])
	else:
		_t.eq(pilot + " compares Flutter by input", Array(left.drawn_words()), ["1", "Static Flutter", "Tap", "3", "sparks", "Hold", "6", "pulses"])
		_t.eq(pilot + " compares Lance by input", Array(right.drawn_words()), ["2", "Rail Lance", "Tap", "1", "bolt", "Hold longer", "1", "piercing lance"])
	_t.check(pilot + " preserves the full effect for screen readers", left.accessibility_description.contains("spark") and right.accessibility_description.contains("piercing"))
	var a := left.emblem()
	var b := right.emblem()
	_t.check(pilot + " pictures differ without colour", _different(a.get("picture"), b.get("picture")))
	_t.check(pilot + " slot silhouettes differ without colour", _different(a.texture, b.texture))
	_t.check(pilot + " fits the illustrations and sockets inside each pick", Rect2(Vector2.ZERO, left.size).encloses(a.rect)
		and left.size == right.size and left.size.x * 2.0 + 36.0 < 1280 and left.size.y + 160.0 < 720)
	for card in [left, right]:
		tree.reset(pilot)
		tree.open_checkpoint()
		_t.check(pilot + " resets its fitted mark", not reader.slots(game)[0].has("kit_mark"))
		_t.check(pilot + " takes " + card.accessibility_name, tree.pick(card.node_id()))
		_t.check(pilot + " waits for the emblem to land", not reader.slots(game, card.emblem().texture)[0].has("kit_mark"))
		var shown := reader.slots(game)
		_t.check(pilot + " fits the exact mark in the weapon socket", shown[0].slot == AbilityState.WEAPON
			and shown[0].get("kit_mark") == card.emblem().texture and not shown[1].has("kit_mark"))
		_t.check(pilot + " fresh HUD restores " + card.accessibility_name, AbilitySlots.new().slots(game) == shown)
		bar.update_slots(shown, Palette.SAND)
		var socket := bar.socket_on_screen(AbilityState.WEAPON)
		_t.check(pilot + " targets the fitted socket through HUD scaling", socket.has_area() and socket.get_center().distance_to(
			bar.get_global_transform_with_canvas() * bar.slot_rects()[AbilityState.WEAPON].get_center()) <= 5.0, str(socket))
		_flight(card, socket)
		if card == left and pilot == "pylon_engineer":
			_pulse(bar)
	left.free()
	right.free()
	bar.free()


# Compare the light/dark pattern at icon size. A hue swap of the same mark is insufficient.
func _different(a: Texture2D, b: Texture2D) -> bool:
	if a == null or b == null or a == b:
		return false
	var first := a.get_image()
	var second := b.get_image()
	if first == null or second == null:
		return false
	first.resize(24, 24, Image.INTERPOLATE_BILINEAR)
	second.resize(24, 24, Image.INTERPOLATE_BILINEAR)
	var difference := 0
	for y in 24:
		for x in 24:
			var l := first.get_pixel(x, y).get_luminance()
			var r := second.get_pixel(x, y).get_luminance()
			if (l > 0.65) != (r > 0.65):
				difference += 1
	return difference > 50


func _flight(card: Control, target: Rect2) -> void:
	var transfer := KitTransfer.new()
	root.add_child(transfer)
	for hz in [60, 90, 120]:
		var duration := transfer.launch(card, card.emblem(), target)
		var motion := create_tween()
		motion.pause()
		motion.tween_method(transfer.advance, 0.0, 1.0, duration)
		var frames := 0
		while transfer.visible and frames < hz:
			motion.custom_step(1.0 / hz)
			frames += 1
		motion.kill()
		_t.check("%s at %d Hz lands within a tick and never takes input" % [card.accessibility_name, hz],
			not transfer.visible and absf(float(frames) / hz - KitTransfer.DURATION) <= 1.0 / hz and transfer.mouse_filter == Control.MOUSE_FILTER_IGNORE, str(frames))
	var burst := transfer.launch(card, card.emblem(), Rect2())
	transfer.advance(1.0)
	_t.check("no empty flight after the shards clear before the HUD is ready",
		not transfer.visible and burst > 0.0 and burst <= KitTransfer.DURATION * KitTransfer.BREAK_END)
	transfer.free()


func _pulse(bar: AbilityBar) -> void:
	var still := UiTokens.reduced_motion
	for hz in [60, 90, 120]:
		for calm in [false, true]:
			UiTokens.reduced_motion = calm
			var ticks := 0
			var lit := bar.confirm_fit(AbilityState.WEAPON, Palette.ARC)
			while bar.fitted_slot() == AbilityState.WEAPON and ticks < hz:
				ticks += 1
				bar.step(1.0 / hz)
			_t.check("at %d Hz, still %s, the chosen socket clears in one short beat" % [hz, calm],
				lit and absf(float(ticks) / hz - AbilityBar.FIT_SECONDS) <= 1.0 / hz + 0.0001
				and AbilityBar.FIT_SECONDS < 0.5 and bar.fitted_slot().is_empty())
	UiTokens.reduced_motion = still
