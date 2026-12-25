extends Control

# How many throws of the hook hang together. An arm on the end of the pipe holds a real chain, a link for every machine it
# bit, and at its end a small counter. Each new link drops it a bit further and makes it swing. When the chain ends it
# falls off, and only then the arm pulls in.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const CogCounter := preload("res://src/ui/instruments/cog_counter.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const PULSE := 0.14
const FALL := 0.42
# The arm waits this long before it pulls in: by then the counter is out of the picture.
const ARM_STAYS := 0.28
const ARM_S := 0.12
const TIMES := "×"
const FAST_CHAIN_S := 0.55
const TIER_COMBOS := [2, 4, 6, 8]
const TIER_SWELL := [0.25, 0.30, 0.36, 0.42]
const FAST_BONUS_SWELL := 0.08
const INK := Palette.LEDGER_CREAM

# The end of the pipe lies at PIPE_AT in the box.
const BOX := Vector2(127.0, 142.0)
const PIPE_AT := Vector2(0.0, 6.0)
const ARM := Rect2(2.0, -5.0, 86.8, 21.7)
const HOOK := Vector2(78.5, 12.0)
const LINK := Vector2(15.5, 24.8)
const LINKS := 6
const LINK_STEP := 13.0
const CASE := Vector2(84.0, 53.0)
# From the hook to the first link, and from the last link to the middle of the case.
const TOP_LINK := 6.0
const CASE_UNDER := 30.0
# The opening for the figures in the case, from its middle.
const SLOT := Rect2(-31.0, -8.5, 62.0, 26.0)
const SIGN_W := 18.0
const SIGN := 30
const FIGURE := 23
const WHEELS := 2
const SWING := [2.2, 2.8, 3.4, 4.2]
const DROPS_AT := 160.0
const GRAVITY := 3000.0

var shown := 0
var _combo := 0
var _pulse := -1.0
var _fall := -1.0
var _since_bump := 999.0
var _fast_links := 0
var _tier := 0
var _punch_peak := 0.0
var _rolled := 0.0
var _off := 0.0
var _out := 0.0
var _drop := Needle.new(3.2, 0.45)
var _sway := Needle.new(1.5, 0.16)
var _arm := ToolFace.Layer.new(_draw_arm)
var _hanging := Node2D.new()
var _links := ToolFace.Layer.new(_draw_links)
var _case := Node2D.new()
var _metal := ToolFace.Layer.new(_draw_case)
var _sign := ToolFace.Layer.new(_draw_sign)
var _window := Control.new()
var _figures := ToolFace.Layer.new(_draw_figures)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = BOX
	size = BOX
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for layer: Node2D in [_arm, _links, _metal]:
		layer.material = Kit.lit()
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.position = SLOT.position + Vector2(SIGN_W, 0.0)
	_window.size = SLOT.size - Vector2(SIGN_W, 0.0)
	_window.clip_contents = true
	_window.add_child(_figures)
	_hanging.position = HOOK
	add_child(_hanging)
	add_child(_arm)
	_hanging.add_child(_case)
	_hanging.add_child(_links)
	for part: Node in [_metal, _sign, _window]:
		_case.add_child(part)


static func momentum_tier(combo: int, fast := 0) -> int:
	var rung := 0
	for i in TIER_COMBOS.size():
		if combo >= int(TIER_COMBOS[i]):
			rung = i
	if combo >= 3 and fast >= 2:
		rung = mini(rung + 1, TIER_COMBOS.size() - 1)
	return rung


# While more messages are up than a player can follow, the count goes on unseen.
var gives_way := false:
	set(value):
		gives_way = value
		visible = showing() and not gives_way


func showing() -> bool:
	return _combo >= 2 or _fall >= 0.0


func text() -> String:
	return str(shown) if showing() else ""


func drawn_words() -> PackedStringArray:
	return PackedStringArray([TIMES + str(shown)]) if showing() else PackedStringArray()


func word_colors() -> Array[Color]:
	if not showing():
		return []
	return [Color(INK, 1.0 - smoothstep(0.6, 1.0, _fall / ARM_STAYS) if _fall >= 0.0 else 1.0)]


func current_tier() -> int:
	return _tier


func fast_links() -> int:
	return _fast_links


func links_drawn() -> int:
	return clampi(shown, 0, LINKS) if showing() else 0


func reset() -> void:
	shown = 0
	_combo = 0
	_pulse = -1.0
	_fall = -1.0
	_since_bump = 999.0
	_fast_links = 0
	_tier = 0
	_punch_peak = 0.0
	visible = false


# The counter jumps towards the player with every new link.
func draw_scale() -> float:
	if UiTokens.reduced_motion or _fall >= 0.0 or _pulse < 0.0:
		return 1.0
	var u := clampf(_pulse / PULSE, 0.0, 1.0)
	return 1.0 + _punch_peak * (ease(u / 0.3, 0.35) if u < 0.3 else (1.0 - ease((u - 0.3) / 0.7, 0.55)))


func step(delta: float, combo: int) -> void:
	_since_bump += delta
	if combo >= 2:
		if _combo < 2:
			_hang_up()
		if combo > _combo:
			_add_link(combo)
		_fall = -1.0
		if shown != combo:
			shown = combo
			_figures.queue_redraw()
			_links.queue_redraw()
	elif _combo >= 2 and _fall < 0.0:
		_fall = 0.0
		_off = 0.0
		_pulse = -1.0
		_fast_links = 0
	_combo = combo
	if _pulse >= 0.0:
		_pulse += delta
		if _pulse >= PULSE:
			_pulse = -1.0
	if _fall >= 0.0:
		_fall += delta
		if _fall >= FALL:
			_fall = -1.0
			_tier = 0
	visible = showing() and not gives_way


func _hang_up() -> void:
	_out = 1.0 if UiTokens.reduced_motion else 0.0
	_off = 0.0
	_drop.jump(LINK_STEP)
	_sway.jump(0.0)
	_rolled = 1.0


func _add_link(combo: int) -> void:
	var fast := _combo >= 2 and _since_bump <= FAST_CHAIN_S
	_fast_links = _fast_links + 1 if fast else 0
	_tier = momentum_tier(combo, _fast_links)
	_punch_peak = float(TIER_SWELL[_tier]) + (FAST_BONUS_SWELL if fast else 0.0)
	_pulse = 0.0
	_since_bump = 0.0
	_sway.kick(float(SWING[_tier]) * (1.0 if combo % 2 == 0 else -1.0))


func _process(delta: float) -> void:
	if not visible:
		return
	var links := _links_length(shown)
	if UiTokens.reduced_motion:
		_drop.jump(links)
		_sway.jump(0.0)
		_rolled = shown
		_figures.queue_redraw()
		_links.queue_redraw()
	else:
		if not _drop.still(links):
			_drop.step(links, delta)
			_links.queue_redraw()
		_sway.step(0.0, delta)
		if _rolled != shown:
			_rolled = CogCounter.rolled(_rolled, shown, delta)
			_figures.queue_redraw()
	_out = move_toward(_out, 0.0 if _fall >= ARM_STAYS else 1.0, delta / ARM_S)
	# It slides out of the pipe with the chain on its hook.
	var in_pipe := -60.0 * (1.0 - _out)
	_arm.position.x = in_pipe
	_arm.modulate.a = _out
	if _fall >= 0.0:
		_off += delta
	var gone := 0.0 if UiTokens.reduced_motion else _off
	_hanging.position = HOOK + Vector2(in_pipe if _fall < 0.0 else 0.0, DROPS_AT * gone + 0.5 * GRAVITY * gone * gone)
	_hanging.rotation = _sway.at + gone * 1.2
	_hanging.modulate.a = _out if _fall < 0.0 else 1.0 - smoothstep(0.6, 1.0, _off / ARM_STAYS)
	_case.position = Vector2(0.0, TOP_LINK + _drop.at + CASE_UNDER)
	_case.scale = Vector2.ONE * draw_scale()


static func _links_length(combo: int) -> float:
	return (clampi(combo, 2, LINKS) - 1) * LINK_STEP


func _draw_arm(on: CanvasItem) -> void:
	Kit.part(on, "chain_arm", ARM)


# Every other link is seen from its edge and holds the two beside it.
func _draw_links(on: CanvasItem) -> void:
	var count := clampi(shown, 2, LINKS)
	for edge in 2:
		for i in range(edge, count, 2):
			var at := Vector2(0.0, TOP_LINK + _drop.at * i / (count - 1))
			Kit.part(on, "chain_edge" if edge == 1 else "chain_link", Rect2(at - LINK * 0.5, LINK))


func _draw_case(on: CanvasItem) -> void:
	Kit.part(on, "chain_case", Rect2(-CASE * 0.5, CASE))


func _draw_sign(on: CanvasItem) -> void:
	var font := UiFonts.mono()
	var fs := SIGN
	var base := SLOT.get_center().y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	on.draw_string(font, Vector2(SLOT.position.x + (SIGN_W - UiFonts.width(TIMES, fs, true)) * 0.5 + 1.0, base), TIMES,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK * CogCounter.light())


func _draw_figures(on: CanvasItem) -> void:
	CogCounter.draw_wheels(on, _window.size, _rolled, WHEELS, FIGURE)
