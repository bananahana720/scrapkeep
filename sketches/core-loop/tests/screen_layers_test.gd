# smoke: fixed-fps=60 timeout=360s (two parks, from the landing to the choice after the win)
extends SceneTree

# Words, signs and pictures never lie on each other. Who gives way: danger first, then the words the player chooses by,
# then the goal, then hints, then talk. The real game stands at the landing and at the gates after the win while every
# card and hint is raised, and the boxes of everything on the screen are laid over each other. Two parks here, two in
# screen_layers_middle_test and two in screen_layers_late_test.
#   - No pair of them covers one another for longer than a blink.
#   - Nothing with words is on the screen that the register (support/screen_boxes.gd) does not know.
#   - The red marks go wherever the danger is and are drawn over all the rest of the HUD.
#   - What waited for a gate's name comes once the gates are gone, a message too, and stays long enough to be read.
#   - A line of talk that is up, or fading, where a gate's name comes leaves the place within a blink.
#   - A gate's name stands above the corner of the gauges, and a key above whatever lies in its place.
# The picture is one 1600x900 canvas that is scaled to the window, so 1280x720 and 1920x1080 show these same boxes.
# PLANT --plant-no-wait -> [no words lie on others]
# PLANT --plant-unknown -> [every box with words is known]
# PLANT --plant-never-back -> [park 1: what waited comes once the gates are gone]
# PLANT --plant-old-news -> [park 1: the message that waited is read once the gates are gone]
# PLANT --plant-slow-talk -> [a line leaves the place of a gate's name at once]
# PLANT --plant-on-gauges -> [a gate's name stands above the gauges]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parts := preload("res://src/build/parts.gd")
const Panels := preload("res://src/build/panels.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Hud := preload("res://src/ui/hud.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")
const KeyRoom := preload("res://src/ui/key_room.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const ScreenBoxes := preload("res://tests/support/screen_boxes.gd")

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080)]
# All that can be raised. At the gates of the first park each comes up by itself.
const KINDS := ["part", "unlock", "note", "side", "pickup", "message", "radio", "symbol", "story"]
# In every park, at this distance from the gates: near by the middle gate's name fills the place of the discovery card
# and the message, farther off the left one fills the place of the find's card.
const NEAR := 8.0
const RAISED := {NEAR: ["side", "message"], 16.0: ["part"]}
const LOOK_S := 4.0
# A player stands before the gates this long to choose.
const CHOOSE_S := 8
# A message that is up in full for this long can be read.
const READ_S := 1.5
const MESSAGE := "A message raised with everything else"
# What waited has its turn within this: a line of talk or the rest after another card may go first.
const BACK_S := 20
# Drawn frames in a second at the fixed rate this test runs at.
const DRAWN := 60.0
const LIFT := 1.05
# A place taken in one frame and left in the next is no cover: signs are laid out one after the other.
const BLINK_FRAMES := 3
const SPOILED := {
	"--plant-no-wait": [ScreenBusy, "	if not ScreenCards.over_choice(", "	if true or not ScreenCards.over_choice("],
	"--plant-never-back": [ScreenBusy, "	if not ScreenCards.over_choice(", "	if not _aside.has(key) and not ScreenCards.over_choice("],
	"--plant-old-news": [Hud, "			_toast[\"owed\"] = true", "			pass"],
	"--plant-slow-talk": [MossBubble, "absf(want - position.y) / YIELD_S", "0.0"],
	"--plant-on-gauges": [RewardGates, "			if rect.intersects(gauges):", "			if false:"],
}

var _t := T.new("screen_layers_test")
var _game
# Each pair on the screen now, with the frames it has lasted, and the ones that lasted too long.
var _lasting := {}
var _covered := {}
var _strange := {}
var _seen := {}
var _finds := 0
# How often a gate's name came up where a line of talk stood.
var _met := 0
var _message_s := 0.0


func _parks() -> Array:
	return [1, 2]


func _initialize() -> void:
	for plant: String in SPOILED:
		if T.plant_active(plant):
			var script: GDScript = SPOILED[plant][0]
			_t.check("the plant finds its place", script.source_code.count(SPOILED[plant][1]) == 1)
			script.source_code = script.source_code.replace(SPOILED[plant][1], SPOILED[plant][2])
			script.reload()
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var first: bool = 1 in _parks()
	if first:
		_check_gauges()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	for size: Vector2i in SIZES:
		root.size = size
		await process_frame
		_t.check("%dx%d shows the same canvas" % [size.x, size.y], root.get_visible_rect().size == Vector2(1600.0, 900.0), str(root.get_visible_rect().size))
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	ClearScreen.openings_heard(_game)
	if T.plant_active("--plant-unknown"):
		var stranger := Label.new()
		stranger.text = "Nobody knows me"
		_game.hud.add_child(stranger)
	# A planted fault shows in the first park, but for the talk: only in the second a gate's name comes where a line stands.
	for stage: int in _parks().slice(0, 1) if _planted() and not T.plant_active("--plant-slow-talk") else _parks():
		await _park(stage)
	_t.check("no words lie on others", _covered.is_empty(), str(_covered))
	_t.check("every box with words is known", _strange.is_empty(), str(_strange.keys()))
	if first:
		@warning_ignore("return_value_discarded")
		_t.check("a gate's name came up where a line stood", _met > 0)
	for name in ["health", "tools", "count", "job line", "stage card", "lesson key", "gate name", "side card", "message", "find card",
			"pickup names", "radio chip", "symbol card", "story card"] if first else []:
		_t.check("the %s was on the screen" % name, _seen.has(name), str(_seen))
	var hud = _game.hud
	var under: bool = hud.find_children("*", "CanvasItem", true, false).all(func(item: CanvasItem) -> bool:
		return item == hud.danger_mark or item == hud.hurt_mark or item == hud.stop_ring.spikes or item.z_index < hud.danger_mark.z_index)
	@warning_ignore("return_value_discarded")
	_t.check("the red marks are drawn over every sign of the HUD", under and hud.hurt_mark.z_index == hud.danger_mark.z_index and hud.stop_ring.spikes.z_index == hud.danger_mark.z_index)
	@warning_ignore("return_value_discarded")
	_t.check("the marks at the edge know where the red spikes stand", hud.edge_markers.danger_rooms == hud.stop_ring.rooms)
	quit(_t.verdict())


func _planted() -> bool:
	return T.plant_active("--plant-unknown") or SPOILED.keys().any(T.plant_active)


func _park(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	while _game.run.stage != stage or not _game.ctx.terrain.is_ready(stage):
		await physics_frame
	# The lesson key comes to a ball that has lain still for a while.
	await _watch("landing in park %d" % stage, 3.0 + FirstSteps.DRIVE_WAIT)
	for kind: String in KINDS:
		_raise(kind)
	await _watch("everything at the landing in park %d" % stage, 6.0)
	var slots: Array = _game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	_place(slot, NEAR)
	await _watch("before the win in park %d" % stage, 0.2)
	_game.flow.unseal()
	await _watch("the win in park %d" % stage, 5.0)
	for fading: bool in [false, true]:
		await _names_over_talk(stage, fading)
	for away: float in RAISED:
		_place(slot, away)
		for kind: String in KINDS if stage == 1 and away == NEAR else RAISED[away]:
			_clear()
			_raise(kind)
			await _watch("%s at the gates of park %d, %.0f m away" % [kind, stage, away], LOOK_S)
	var gates = _game.build.gates
	_t.check("park %d: the gates are still open" % stage, gates.is_open())
	_place(slot, NEAR)
	_clear()
	_raise("side")
	_raise("message")
	_message_s = 0.0
	var early := false
	for i in CHOOSE_S:
		await _watch("the discovery and the message wait in park %d" % stage, 1.0)
		early = early or _up("side card")
	var message_early := _message_s
	gates.close()
	var came := false
	var seconds := 0
	while not (came and _message_s >= READ_S) and seconds < BACK_S:
		seconds += 1
		await _watch("the gates of park %d are gone" % stage, 1.0)
		came = came or _up("side card")
	_t.check("park %d: the discovery card gives way to a gate's name" % stage, not early)
	_t.check("park %d: what waited comes once the gates are gone" % stage, came, "%d s, the screen's card is '%s'" % [seconds, _game.ctx.screen_busy.showing()])
	_t.check("park %d: the message gives way to a gate's name" % stage, message_early == 0.0, "%.2f s" % message_early)
	_t.check("park %d: the message that waited is read once the gates are gone" % stage, _message_s >= READ_S, "%.2f s of %d s" % [_message_s, seconds])
	ClearScreen.hold_ball(_game, false)


# The names are held back until a line stands in its own seat, and then come all at once.
func _names_over_talk(stage: int, fading: bool) -> void:
	var game: Node = _game
	var bubble: MossBubble = game.get_node("Workshop").get("bubble")
	var gates: RewardGates = _game.build.gates
	_clear()
	var playing := gates.playing
	gates.playing = func() -> bool: return false
	bubble.say_line("flume_crew", "A line that is up when the names come, long enough for a second row")
	await _watch("a line before the names in park %d" % stage, 0.5)
	var stood := ScreenBoxes.box(bubble)
	@warning_ignore("return_value_discarded")
	_t.check("park %d: the line is up before the names come" % stage, bubble.showing())
	if fading:
		bubble.hush()
	var before := _covered.duplicate()
	_covered.clear()
	gates.playing = playing
	var moment := "the names come where a %s line stands in park %d" % ["fading" if fading else "new", stage]
	await _watch(moment, 0.1)
	_met += int(gates.keep_clear_rects().any(func(name: Rect2) -> bool: return name.intersects(stood)))
	await _watch(moment, 0.4)
	@warning_ignore("return_value_discarded")
	_t.check("a line leaves the place of a gate's name at once", _covered.is_empty(), str(_covered))
	_covered.merge(before)
	bubble.hush()
	await _watch("the line leaves in park %d" % stage, 0.5)


func _up(name: String) -> bool:
	return ScreenBoxes.of(_game).any(func(one: Dictionary) -> bool: return one.name == name)


func _clear() -> void:
	ClearScreen.now(_game)
	_game.hud.clear_toasts()


func _place(slot: Dictionary, away: float) -> void:
	var facing: Vector3 = slot["facing"]
	var at := Vector3(slot["at"].x, 0.0, slot["at"].y) - facing * away
	var foot: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, LIFT)
	_game.player.reset_to(foot, Vector3.ZERO)
	_game.player.body().global_position = foot
	_game.camera.snap(facing)
	ClearScreen.hold_ball(_game)


func _raise(kind: String) -> void:
	var events = _game.events
	var at: Vector3 = _game.player.shown_position()
	match kind:
		"part":
			_game.run.add_part(_fresh_part(), "cache")
		"unlock":
			events.achievement_earned.emit("first_win")
		"note":
			_game.codex.lore_found.emit("test_note")
		"side":
			_finds += 1
			_game.presentation.banner.show_discovery("Crack the Clamp", "", "Hit it while it is open", "New", "find %d" % _finds)
		"pickup":
			events.panel_gained.emit(Panels.ids()[0], 1, at, false)
		"message":
			_game.hud.toast(MESSAGE)
		"radio":
			_game.radio_deck.dial.swell()
		"symbol":
			_game.build.field_rig.reacted.emit("Thermal Shatter Steam", at)
		"story":
			_game.presentation.flourish.play("dig_clear")


func _fresh_part() -> String:
	for id in Parts.ids():
		if not _game.run.parts.has(id) and not _game.presentation.ceremony.seen(id):
			return id
	return ""


func _watch(moment: String, seconds: float) -> void:
	for i in roundi(seconds * DRAWN):
		await process_frame
		_look(moment, i % 20 == 0)


func _look(moment: String, words_too: bool) -> void:
	var boxes := ScreenBoxes.of(_game)
	for one in boxes:
		_seen[one.name] = true
		if one.name == "message" and _game.hud.toast_on_screen() == MESSAGE and ScreenBoxes.alpha(one.node) >= 0.9:
			_message_s += 1.0 / DRAWN
	var now := {}
	for pair in ScreenBoxes.covers(boxes):
		var key := "%s <- %s" % [pair[0].name, pair[1].name]
		if now.has(key):
			continue
		now[key] = int(_lasting.get(key, 0)) + 1
		if now[key] >= BLINK_FRAMES and not _covered.has(key):
			_covered[key] = "%s: %s over %s" % [moment, pair[0].rect, pair[1].rect]
	_lasting = now
	if words_too:
		for words in ScreenBoxes.strangers(_game, boxes):
			_strange[words] = true


func _check_gauges() -> void:
	var screen := Vector2(1600.0, 900.0)
	var gauges := ScreenRegions.corner(screen)
	var low: Array[Rect2] = []
	for x in range(0, 700, 20):
		for y in range(500, 900, 10):
			var at := Vector2(x, y)
			var gate := {"index": 0, "col": at, "low": at, "dist": 20.0, "over": false, "w1": 190.0, "h1": 36.0, "w2": 120.0, "h2": 60.0,
				"dw": 0.0, "dh": 0.0, "was_shown": true, "was_detail": false, "was_rows": 1, "was_above": false}
			var got: Dictionary = RewardGates.fit_names([gate], RewardGates.name_space(screen), Rect2(), gauges)[0]
			if got.shown and got.rect.intersects(gauges):
				low.append(got.rect)
	_t.check("a gate's name stands above the gauges", low.is_empty(), "%d places, first %s" % [low.size(), low[0] if not low.is_empty() else ""])
	var pieces: Array[Rect2] = [Rect2(18, 700, 182, 182), Rect2(208, 706, 96, 34), Rect2(208, 676, 26, 26), Rect2(216, 784, 381, 98)]
	var wrong := 0
	for x in range(0, 700, 10):
		for y in range(500, 870, 10):
			var key := Rect2(x, y, 28, 28)
			var stands := KeyRoom.above(key, pieces)
			wrong += int(pieces.any(func(piece: Rect2) -> bool: return piece.intersects(stands)) or stands.position.x != key.position.x
				or stands != key and not pieces.any(func(piece: Rect2) -> bool: return piece.intersects(key)))
	_t.check("a key stands above the gauges and stays put where it is clear", wrong == 0, "%d places" % wrong)
