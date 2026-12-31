extends SceneTree

const Game := preload("res://src/game.gd")
const Screens := preload("res://tests/support/menu_screens.gd")
const Palette := preload("res://src/core/palette.gd")
const ColourHelp := preload("res://src/presentation/colour_help.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const T := preload("res://tests/support/t.gd")

# With the largest words every page outside camp still fits the window, so no button is pushed off it, and a page with
# room gets the largest words again. Colour help moves danger red away from the colours of the ground, for eyes that
# see red and green alike too, and leaves the ground as it is.

const LARGEST := 1.3
const ROUNDING := 1.0
# Camp's own pages: the kit opens them from a title page that no player sees behind them.
const CAMP_PAGES := ["jukebox", "radio"]
const GROUND := {"sandstone": Palette.SANDSTONE, "rust": Palette.RUST, "copper": Palette.COPPER, "amber": Palette.AMBER, "cream": Palette.LEDGER_CREAM}
# Linear light as an eye without the green or the red cones sees it (Machado 2009, full strength).
const EYES := {
	"no green cones": [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.011820, 0.042940, 0.968881)],
	"no red cones": [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)],
}
# As the game draws them: under its light, seen by its camera.
const SCENERY := {"a goal's lamp": Color("fc8c26"), "firelight": Color("fd8f38"), "lit brick": Color("ad4c30"), "a wooden crate": Color("5c2b1c")}
const WARNINGS := {"a warning ring": Color("e94b28"), "the ring in the shade": Color("d83615"), "its edge": Color("671210")}
const APART := 0.3
# What small words need on the board behind them.
const READABLE := 4.5
const BOARDS := {"steel": Palette.STEEL_PLATE, "charcoal": UiTokens.INK}
const DANGER_WORDS := {"danger": Palette.HAZARD, "a refusal": UiTokens.ALERT}

var _t := T.new("text_size_colour_help_test")
var _kit := Screens.new()
var _held := 0
var _measured := 0

@warning_ignore_start("return_value_discarded")


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


# The words and buttons of a page that reach past the window. What a list scrolls to may lie outside.
func _cut_off(scope: Node) -> Array:
	var window := root.get_visible_rect().grow(ROUNDING)
	var out := []
	for kind: String in ["BaseButton", "Label"]:
		for piece: Control in scope.find_children("*", kind, true, false):
			if not piece.is_visible_in_tree() or _scrolls(piece) or (piece is Label and (piece as Label).text == ""):
				continue
			var box := piece.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, piece.size)
			_measured += 1
			if not window.encloses(box):
				out.append("%s %s" % [Screens.label(piece), box])
	return out


func _scrolls(piece: Node) -> bool:
	var above := piece.get_parent()
	while above != null:
		if above is ScrollContainer:
			return true
		above = above.get_parent()
	return false


func _check_fits(name: String, scope: Node, showing: bool) -> void:
	if name in CAMP_PAGES:
		return
	if not _t.check("%s: is the page showing" % name, showing):
		return
	await _frames(4)
	if root.content_scale_factor < LARGEST - 0.001:
		_held += 1
	var before := _measured
	var cut := _cut_off(scope)
	_t.check("%s: every word and button is in the window" % name, cut.is_empty() and _measured > before,
		"%d measured, words %.3f, cut off: %s" % [_measured - before, root.content_scale_factor, cut])


func _check_drawn_colours() -> void:
	for name: String in SCENERY:
		var colour: Color = SCENERY[name]
		var after := ColourHelp.shown(colour)
		_t.check("%s stays as it is" % name, after.is_equal_approx(colour), "%s to %s" % [colour, after])
	for name: String in WARNINGS:
		var after := ColourHelp.shown(WARNINGS[name])
		_t.check("%s turns violet" % name, after.b > after.r * 1.15, "%s to %s" % [WARNINGS[name], after])


func _seen(colour: Color, eye: Array) -> Vector3:
	var c := colour.srgb_to_linear()
	var light := Vector3(c.r, c.g, c.b)
	var out := Color(light.dot(eye[0]), light.dot(eye[1]), light.dot(eye[2])).clamp().linear_to_srgb()
	return Vector3(out.r, out.g, out.b)


func _check_colours() -> void:
	var danger := ColourHelp.shown(Palette.HAZARD)
	for name: String in GROUND:
		var ground: Color = GROUND[name]
		var after := ColourHelp.shown(ground)
		_t.check("%s stays as it is" % name, after.is_equal_approx(ground), "%s to %s" % [ground, after])
		for eye: String in EYES:
			var before := _seen(Palette.HAZARD, EYES[eye]).distance_to(_seen(ground, EYES[eye]))
			var apart := _seen(danger, EYES[eye]).distance_to(_seen(after, EYES[eye]))
			_t.check("danger stands off %s, %s" % [name, eye], apart >= APART, "%.2f apart, %.2f without help" % [apart, before])
	var gift := ColourHelp.shown(Palette.KINDNESS)
	for eye: String in EYES:
		var off := _seen(danger, EYES[eye]).distance_to(_seen(gift, EYES[eye]))
		_t.check("danger is not taken for a gift, %s" % eye, off >= APART, "%.2f apart" % off)
		var mine := _seen(danger, EYES[eye]).distance_to(_seen(ColourHelp.shown(Palette.ARC), EYES[eye]))
		_t.check("danger is not taken for the player's teal, %s" % eye, mine >= APART, "%.2f apart" % mine)
	for word: String in DANGER_WORDS:
		for board: String in BOARDS:
			var stands := UiTokens.contrast(ColourHelp.shown(DANGER_WORDS[word]), ColourHelp.shown(BOARDS[board]))
			_t.check("small words of %s can be read on %s" % [word, board], stands >= READABLE, "%.2f to 1" % stands)


func _run() -> void:
	_check_colours()
	_check_drawn_colours()

	root.size = Vector2i(1600, 900)
	var game := Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	await _frames(5)
	_kit.tree = self
	_kit.game = game
	_kit.screens = game.screens
	game.screens.prologue_enabled = false
	game.ctx.calm = true
	game.set_text_size(LARGEST)
	await _kit.visit(_check_fits)
	_t.check("some page needed smaller words", _held > 0, "%d pages" % _held)

	@warning_ignore("unsafe_method_access")
	game.flow.show_title()
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	game.pick_pilot(0)
	await _frames(5)
	_t.near("a fight has the largest words again", root.content_scale_factor, LARGEST, 0.001)
	await _kit.finish()
	quit(_t.verdict())
