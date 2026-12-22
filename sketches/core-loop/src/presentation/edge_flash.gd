extends Control

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")


# A tint along all four sides on the player's own heavy hits. A blow that lands on the ball shows on
# the ball (hit_scrape.gd), never here. Orange and red at the edge of the picture would mean "you lost
# health", so no caller picks the colour.
const ACCENT := Palette.LEDGER_CREAM
const BAND := 0.1
const ACCENT_BAND := 0.08

var color := ACCENT
var alpha := 0.0
var flash_scale := 1.0
var _band := BAND
var _peak := 0.0
var _left := 0.0
var _life := 0.4


func _init() -> void:
	name = "EdgeFlash"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func pulse_rim(strength: float, seconds: float, band := ACCENT_BAND) -> void:
	var next_peak := clampf(strength * minf(flash_scale, FlashGuard.info(1.0)), 0.0, 1.0)
	if next_peak <= 0.001:
		return
	color = ACCENT
	_band = clampf(band, 0.04, BAND)
	_peak = next_peak
	_life = maxf(0.05, seconds)
	_left = _life
	alpha = _peak
	set_process(true)
	queue_redraw()


# Of the shorter side.
func band_fraction() -> float:
	return _band


func center_clear_rect() -> Rect2:
	var band := minf(size.x, size.y) * _band
	return Rect2(Vector2(band, band), Vector2(maxf(0.0, size.x - band * 2.0), maxf(0.0, size.y - band * 2.0)))


func _process(delta: float) -> void:
	_left = maxf(0.0, _left - delta)
	alpha = _peak * ease(_left / _life, 0.6)
	queue_redraw()
	if _left <= 0.0:
		set_process(false)


func _draw() -> void:
	if alpha <= 0.001:
		return
	var w := size.x
	var h := size.y
	var band := minf(w, h) * _band
	var clear := Color(color, 0.0)
	var edges := [
		[[Vector2(0, 0), Vector2(band, 0), Vector2(band, h), Vector2(0, h)], [1, 0, 0, 1]],
		[[Vector2(w - band, 0), Vector2(w, 0), Vector2(w, h), Vector2(w - band, h)], [0, 1, 1, 0]],
		[[Vector2(0, 0), Vector2(w, 0), Vector2(w, band), Vector2(0, band)], [1, 1, 0, 0]],
		[[Vector2(0, h - band), Vector2(w, h - band), Vector2(w, h), Vector2(0, h)], [0, 0, 1, 1]],
	]
	for edge in edges:
		var colors := PackedColorArray()
		for outer in edge[1]:
			colors.append(Color(color, alpha) if outer == 1 else clear)
		draw_polygon(PackedVector2Array(edge[0]), colors)
