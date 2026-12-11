extends Control

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const LaunchCard := preload("res://src/ui/launch_card.gd")


const BONE := LaunchCard.BONE
const MAX_TUBES := 4
const MIN_TIMED := 3.0
const DIGIT_WINDOW := 9.0
const HOUSING := Vector2(48.0, 76.0)
const PITCH := 54.0
const HEIGHT := 84.0
const FLOOR := 12.0
const GLASS := Rect2(8.0, 6.0, 32.0, 56.0)
const BEZEL := 6.0
const DIGIT_HEIGHT := 30.0
const DIGIT_WIDTH := 16.0
const DIGIT_TOP := 12.0
const FILAMENT_SHARE := 0.22
const CATHODE_MIN_GLASS := 45.0
const DIAL_RADIUS := 11.0
const DIAL_PIVOT := Vector2(24.0, 73.0)
const RAIL_BAR := Rect2(0.0, 70.0, 0.0, 14.0)
const SLIDE_IN := 0.15
const RISE := 0.12
const RISE_PX := 24.0
const STRIKE := 0.4
const FADE_DIGIT := 0.15
const COOL := 0.25
const SINK := 0.18
const CLOSE := 0.2
const SLIDE_OUT := 0.2
const QUIVER_DEG := 1.5
const QUIVER_HZ := 7.0
const SET_PIECE_ALPHA := 0.4
const LAST_STEPS := [1.0, 0.8, 0.6]

const NIXIE_STROKES := [
	[[Vector2(1.0, 0.5), Vector2(0.97, 0.69), Vector2(0.89, 0.85), Vector2(0.75, 0.96), Vector2(0.5, 1.0), Vector2(0.25, 0.96),
		Vector2(0.11, 0.85), Vector2(0.03, 0.69), Vector2(0.0, 0.5), Vector2(0.03, 0.31), Vector2(0.11, 0.15), Vector2(0.25, 0.04),
		Vector2(0.5, 0.0), Vector2(0.75, 0.04), Vector2(0.89, 0.15), Vector2(0.97, 0.31), Vector2(1.0, 0.5)]],
	[[Vector2(0.22, 0.2), Vector2(0.55, 0.0), Vector2(0.55, 1.0)]],
	[[Vector2(0.04, 0.24), Vector2(0.16, 0.07), Vector2(0.38, 0.0), Vector2(0.62, 0.0), Vector2(0.84, 0.07), Vector2(0.96, 0.24),
		Vector2(0.92, 0.42), Vector2(0.0, 1.0), Vector2(1.0, 1.0)]],
	[[Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.45, 0.4), Vector2(0.7, 0.42), Vector2(0.9, 0.52), Vector2(1.0, 0.7),
		Vector2(0.92, 0.88), Vector2(0.72, 0.99), Vector2(0.42, 1.0), Vector2(0.18, 0.95), Vector2(0.0, 0.82)]],
	[[Vector2(0.72, 1.0), Vector2(0.72, 0.0), Vector2(0.0, 0.7), Vector2(1.0, 0.7)]],
	[[Vector2(0.95, 0.0), Vector2(0.12, 0.0), Vector2(0.05, 0.44), Vector2(0.3, 0.38), Vector2(0.6, 0.38), Vector2(0.85, 0.46),
		Vector2(1.0, 0.64), Vector2(0.95, 0.85), Vector2(0.76, 0.98), Vector2(0.45, 1.0), Vector2(0.18, 0.95), Vector2(0.0, 0.82)]],
	[[Vector2(0.85, 0.04), Vector2(0.6, 0.0), Vector2(0.35, 0.05), Vector2(0.14, 0.22), Vector2(0.02, 0.48), Vector2(0.0, 0.7),
		Vector2(0.08, 0.9), Vector2(0.3, 1.0), Vector2(0.62, 1.0), Vector2(0.88, 0.9), Vector2(0.98, 0.72), Vector2(0.9, 0.52),
		Vector2(0.68, 0.42), Vector2(0.38, 0.42), Vector2(0.14, 0.52), Vector2(0.02, 0.66)]],
	[[Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.35, 1.0)]],
	[[Vector2(0.9, 0.24), Vector2(0.78, 0.41), Vector2(0.5, 0.48), Vector2(0.22, 0.41), Vector2(0.1, 0.24), Vector2(0.22, 0.07),
		Vector2(0.5, 0.0), Vector2(0.78, 0.07), Vector2(0.9, 0.24)],
	[Vector2(1.0, 0.74), Vector2(0.85, 0.92), Vector2(0.5, 1.0), Vector2(0.15, 0.92), Vector2(0.0, 0.74), Vector2(0.15, 0.56),
		Vector2(0.5, 0.48), Vector2(0.85, 0.56), Vector2(1.0, 0.74)]],
	[[Vector2(0.15, 0.96), Vector2(0.4, 1.0), Vector2(0.65, 0.95), Vector2(0.86, 0.78), Vector2(0.98, 0.52), Vector2(1.0, 0.3),
		Vector2(0.92, 0.1), Vector2(0.7, 0.0), Vector2(0.38, 0.0), Vector2(0.12, 0.1), Vector2(0.02, 0.28), Vector2(0.1, 0.48),
		Vector2(0.32, 0.58), Vector2(0.62, 0.58), Vector2(0.86, 0.48), Vector2(0.98, 0.34)]],
]

const FILAMENTS := {
	"frost": {"ink": Palette.ICE, "strokes": [
		[Vector2(0.5, 1.0), Vector2(0.5, 0.55)],
		[Vector2(0.5, 0.55), Vector2(0.28, 0.3)],
		[Vector2(0.5, 0.55), Vector2(0.72, 0.3)],
		[Vector2(0.28, 0.3), Vector2(0.14, 0.0)],
		[Vector2(0.28, 0.3), Vector2(0.38, 0.0)],
		[Vector2(0.72, 0.3), Vector2(0.62, 0.0)],
		[Vector2(0.72, 0.3), Vector2(0.86, 0.0)]]},
	"heat": {"ink": Palette.AMBER, "cool": Palette.COPPER, "strokes": [
		[Vector2(0.1, 0.5), Vector2(0.16, 0.16), Vector2(0.24, 0.02), Vector2(0.3, 0.16), Vector2(0.26, 0.5), Vector2(0.22, 0.84),
			Vector2(0.3, 0.98), Vector2(0.38, 0.84), Vector2(0.4, 0.5), Vector2(0.42, 0.16), Vector2(0.5, 0.02), Vector2(0.58, 0.16),
			Vector2(0.6, 0.5), Vector2(0.62, 0.84), Vector2(0.7, 0.98), Vector2(0.78, 0.84), Vector2(0.74, 0.5), Vector2(0.7, 0.16),
			Vector2(0.76, 0.02), Vector2(0.84, 0.16), Vector2(0.9, 0.5)]]},
	"overdrive": {"ink": Palette.COPPER, "strokes": [
		[Vector2(0.2, 0.55), Vector2(0.5, 0.05), Vector2(0.8, 0.55)],
		[Vector2(0.2, 1.0), Vector2(0.5, 0.5), Vector2(0.8, 1.0)]]},
	"chain": {"ink": Palette.STEEL, "core": BONE, "strokes": [
		[Vector2(0.08, 0.1), Vector2(0.4, 0.1), Vector2(0.28, 0.55), Vector2(0.68, 0.45), Vector2(0.56, 0.9), Vector2(0.92, 0.9)]]},
	"guard": {"ink": BONE, "strokes": [
		[Vector2(0.5, 0.0), Vector2(0.72, 0.1), Vector2(0.8, 0.45), Vector2(0.72, 0.8), Vector2(0.5, 1.0), Vector2(0.28, 0.8),
			Vector2(0.2, 0.45), Vector2(0.28, 0.1), Vector2(0.5, 0.0)]]},
	"utility": {"ink": Palette.STEEL, "strokes": [
		[Vector2(0.2, 0.5), Vector2(0.8, 0.5)],
		[Vector2(0.5, 0.0), Vector2(0.5, 1.0)]]},
	"plain": {"ink": Palette.STEEL, "strokes": [[Vector2(0.15, 0.5), Vector2(0.85, 0.5)]]},
}
const SHAPE_FILAMENTS := {
	"hex": "frost",
	"triangle": "heat",
	"chevron": "overdrive",
	"spark": "chain",
	"shield": "guard",
	"square": "guard",
	"ring": "utility",
	"diamond": "overdrive",
}
const KEYWORDS := [
	["frost", ["frost", "ice", "slow", "chill"]],
	["heat", ["heat", "fire", "burn"]],
	["overdrive", ["overdrive", "damage", "crit", "blast"]],
	["chain", ["chain", "arc", "charge", "shock", "spark"]],
	["guard", ["guard", "defense", "defence", "brace", "armor", "armour", "shield"]],
	["utility", ["utility", "drone"]],
]

const BODY := Palette.CHARCOAL
const EDGE := Palette.STEEL
const TRIM := Palette.COPPER
const BOLT := BONE
const NEEDLE := BONE
const GLOW := Palette.AMBER
const GLASS_WARM := Color("2a2420")

var _tubes: Array[Dictionary] = []
var _anchor := Vector2.ZERO
var _in_age := -1.0
var _out_age := -1.0
var _clock := 0.0
var _drawn := []
var set_piece := false:
	set(value):
		if value != set_piece:
			set_piece = value
			self_modulate.a = SET_PIECE_ALPHA if value else 1.0
			_refresh()
var screen_scale := -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false
	set_process(false)


func place(outer_bottom_right: Vector2) -> void:
	_anchor = outer_bottom_right
	_fit()


func set_rows(rows: Array) -> void:
	var live := {}
	var order: Array[String] = []
	for source in rows:
		if not (source is Dictionary) or not wants_tube(source):
			continue
		var row := read_row(source)
		var id: String = row["id"]
		if id == "" or live.has(id) or live.size() >= MAX_TUBES:
			continue
		live[id] = row
		order.append(id)
	for tube in _tubes:
		var id: String = tube["id"]
		if not live.has(id):
			if tube["end_age"] < 0.0:
				tube["end_age"] = 0.0
			continue
		var row: Dictionary = live[id]
		var left: float = row["left"]
		var count: int = row["count"]
		if tube["end_age"] >= 0.0:
			tube["age"] = 0.0
			tube["strike"] = 0.0
		elif left > float(tube["left"]) + 0.25 or count > int(tube["count"]):
			tube["strike"] = 0.0
		tube["end_age"] = -1.0
		_take(tube, row)
		live.erase(id)
	for id in order:
		if not live.has(id):
			continue
		if not _make_room():
			break
		var tube: Dictionary = {"id": id, "age": 0.0, "strike": 0.0, "end_age": -1.0, "r": -1.0}
		_take(tube, live[id])
		_tubes.append(tube)
	if not _tubes.is_empty() and not visible:
		_in_age = 0.0
		visible = true
	if not _tubes.is_empty():
		_out_age = -1.0
		set_process(true)
	elif visible and _out_age < 0.0:
		_out_age = 0.0
	_ease_sockets(0.0)
	_refresh()


var _nixie_horde_accum := 0.0


func _process(delta: float) -> void:
	if not visible:
		set_process(false)
		_nixie_horde_accum = 0.0
		return
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("horde_active", false)) and delta > 0.0:
		_nixie_horde_accum += delta
		if _nixie_horde_accum < 0.024:
			return
		delta = _nixie_horde_accum
		_nixie_horde_accum = 0.0
	else:
		_nixie_horde_accum = 0.0
	advance(delta)


func advance(delta: float) -> void:
	if not visible:
		set_process(false)
		return
	_clock += delta
	if _in_age >= 0.0:
		_in_age += delta
		if _in_age >= SLIDE_IN or _still():
			_in_age = -1.0
	var kept: Array[Dictionary] = []
	for tube in _tubes:
		tube["age"] += delta
		if tube["strike"] >= 0.0:
			tube["strike"] += delta
			if tube["strike"] >= STRIKE:
				tube["strike"] = -1.0
		if tube["end_age"] >= 0.0:
			tube["end_age"] += delta
			if tube["end_age"] >= _retract_time():
				continue
		kept.append(tube)
	_tubes = kept
	if _tubes.is_empty():
		if _out_age < 0.0:
			_out_age = 0.0
		else:
			_out_age += delta
		if _still() or _out_age >= SLIDE_OUT:
			_hide()
			return
	_ease_sockets(delta)
	_redraw_accum += delta
	if _in_age >= 0.0 or _out_age >= 0.0 or delta <= 0.0 or _redraw_accum >= 0.032:
		_redraw_accum = 0.0
		_refresh()


var _redraw_accum := 0.0


func clear() -> void:
	if visible or not _tubes.is_empty():
		_hide()


func showing() -> bool:
	return visible


func piece_rect() -> Rect2:
	return Rect2(position, size) if visible else Rect2()


func drawn_marks() -> bool:
	return visible and not _tubes.is_empty()


func full_rect() -> Rect2:
	var full := Vector2(PITCH * MAX_TUBES, HEIGHT)
	return Rect2(_anchor - full, full)


func housing_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for tube in _tubes:
		out.push_front(Rect2(position + Vector2(_housing_x(tube), 0.0), HOUSING))
	return out


func shown_digits() -> Array[int]:
	var out: Array[int] = []
	for tube in _tubes:
		out.push_front(digit_of(tube["left"], tube["total"], tube["count"], float(tube.get("min_timed", MIN_TIMED))))
	return out


func shown_filaments() -> Array[String]:
	var out: Array[String] = []
	for tube in _tubes:
		out.push_front(tube["filament"])
	return out


func shown_needles() -> Array[float]:
	var out: Array[float] = []
	for tube in _tubes:
		out.push_front(_needle_at(tube))
	return out


static func _min_timed(row: Dictionary) -> float:
	if bool(row.get("short_flash", false)) or bool(row.get("flash", false)) or bool(row.get("pinned", false)):
		return maxf(0.05, float(row.get("rail_min_s", 0.25)))
	if row.has("rail_min_s") and float(row.get("rail_min_s", MIN_TIMED)) < MIN_TIMED:
		return maxf(0.05, float(row.get("rail_min_s", MIN_TIMED)))
	return MIN_TIMED


static func wants_tube(row: Dictionary) -> bool:
	var seen := read_row(row)
	return seen["count"] >= 0 or seen["total"] >= float(seen.get("min_timed", MIN_TIMED))


static func read_row(row: Dictionary) -> Dictionary:
	var count := int(row.get("count", -1))
	if count < 0:
		var digit: bool = bool(row["show_digit"]) if row.has("show_digit") \
			else str(row.get("kind", "")) == "count" or int(row.get("stacks", 0)) > 1
		if digit:
			count = int(row.get("stacks", 0))
	var min_t := _min_timed(row)
	return {"id": str(row.get("id", "")), "filament": filament_of(row), "count": count,
		"left": float(row.get("left_s", row.get("seconds_left", 0.0))),
		"total": float(row.get("duration_s", row.get("seconds_total", 0.0))),
		"min_timed": min_t, "short_flash": min_t < MIN_TIMED,
		"shape": str(row.get("shape", ""))}


static func filament_of(row: Dictionary) -> String:
	var named := str(row.get("filament", "")).to_lower()
	if FILAMENTS.has(named):
		return named
	for text in [named, str(row.get("icon", "")).to_lower(), str(row.get("id", "")).to_lower()]:
		for entry in KEYWORDS:
			for word in entry[1]:
				if text.contains(word):
					return entry[0]
	var sh := str(row.get("shape", "")).to_lower()
	if SHAPE_FILAMENTS.has(sh):
		return String(SHAPE_FILAMENTS[sh])
	return "plain"


static func digit_of(left: float, total: float, count: int, min_timed := MIN_TIMED) -> int:
	if count >= 0:
		return mini(count, 9)
	if total >= min_timed and left > 0.0 and left <= DIGIT_WINDOW:
		return clampi(ceili(left), 1, 9)
	return -1


static func brightness_of(left: float, count: int) -> float:
	if count >= 0 or left > 3.0:
		return 1.0
	return LAST_STEPS[clampi(3 - ceili(left), 0, 2)]


static func fill_of(left: float, total: float, min_timed := MIN_TIMED) -> float:
	if total < min_timed:
		return -1.0
	return clampf(left / total, 0.0, 1.0)


static func needle_deg(fill: float) -> float:
	return 180.0 * (1.0 - clampf(fill, 0.0, 1.0))


static func topology(shape: String) -> Array:
	var strokes: Array = FILAMENTS[shape]["strokes"]
	var ends := {}
	var loops := 0
	var corners := 0
	var turns := 0
	for stroke in strokes:
		var points: Array = stroke
		if (points[0] as Vector2).is_equal_approx(points[-1]):
			loops += 1
		for p in [points[0], points[-1]]:
			var key := "%.2f,%.2f" % [p.x, p.y]
			ends[key] = int(ends.get(key, 0)) + 1
		var winding := 0.0
		for i in range(1, points.size() - 1):
			var bend: float = (points[i] - points[i - 1]).angle_to(points[i + 1] - points[i])
			winding += bend
			if absf(bend) > deg_to_rad(100.0):
				corners += 1
		turns += int(absf(winding) / TAU)
	var branches := 0
	for key in ends:
		if ends[key] >= 3:
			branches += 1
	return [strokes.size(), branches, loops, corners, turns]


static func inks() -> Array[Color]:
	var out: Array[Color] = [BODY, EDGE, TRIM, BOLT, NEEDLE, GLOW, GLASS_WARM, core_ink()]
	for shape in FILAMENTS:
		for key in ["ink", "cool", "core"]:
			if FILAMENTS[shape].has(key):
				out.append(FILAMENTS[shape][key])
	return out


static func core_ink() -> Color:
	return GLOW.lerp(Palette.LEDGER_CREAM, 0.5)


static func digit_px(window_height: float) -> float:
	return DIGIT_HEIGHT * window_height / 900.0


static func cathodes_shown(scale: float) -> bool:
	return GLASS.size.y * scale >= CATHODE_MIN_GLASS


func _take(tube: Dictionary, row: Dictionary) -> void:
	for key in ["filament", "left", "total", "count", "min_timed", "short_flash", "shape"]:
		tube[key] = row.get(key)


func _make_room() -> bool:
	if _tubes.size() < MAX_TUBES:
		return true
	for i in _tubes.size():
		if _tubes[i]["end_age"] >= 0.0:
			_tubes.remove_at(i)
			return true
	return false


func _still() -> bool:
	return UiTokens.reduced_motion


func _retract_time() -> float:
	return FADE_DIGIT + COOL if _still() else FADE_DIGIT + COOL + SINK


func _ease_sockets(delta: float) -> void:
	for i in _tubes.size():
		var tube: Dictionary = _tubes[i]
		var want: float = PITCH * i
		if tube["r"] < 0.0 or _still():
			tube["r"] = want
		else:
			tube["r"] = move_toward(tube["r"], want, PITCH * delta / CLOSE)
	_fit()


func _fit() -> void:
	var reach := PITCH
	for tube in _tubes:
		reach = maxf(reach, tube["r"] + PITCH)
	size = Vector2(minf(reach, PITCH * MAX_TUBES), HEIGHT)
	position = _anchor - size


func _housing_x(tube: Dictionary) -> float:
	return size.x - tube["r"] - PITCH + (PITCH - HOUSING.x) * 0.5


func _hide() -> void:
	_tubes.clear()
	_in_age = -1.0
	_out_age = -1.0
	visible = false
	set_process(false)
	_drawn = []
	_redraw_accum = 0.0
	_fit()


func _screen_scale() -> float:
	if screen_scale > 0.0:
		return screen_scale
	return get_viewport().get_final_transform().get_scale().y if is_inside_tree() else 1.0


func _refresh() -> void:
	var sig := [_slide_x(), self_modulate.a, size.x]
	var core_sig := [_slide_x(), self_modulate.a, size.x]
	var id_sig := [_tubes.size(), self_modulate.a, size.x]
	for tube in _tubes:
		var min_t := float(tube.get("min_timed", MIN_TIMED))
		var fill := fill_of(tube["left"], tube["total"], min_t)
		var digit := digit_of(tube["left"], tube["total"], tube["count"], min_t)
		var fill_px := roundi(fill * GLASS.size.y)
		var t_light := snappedf(_tube_light(tube), 0.1)
		var d_light := snappedf(_digit_light(tube), 0.1)
		id_sig.append([tube["id"], digit, tube["end_age"] >= 0.0])
		core_sig.append([tube["id"], roundi(tube["r"]), roundi(_rise(tube)), digit, fill_px, t_light, d_light])
		sig.append([tube["id"], roundi(tube["r"]), roundi(_rise(tube)), digit,
			fill_px, roundi(_needle_at(tube) * 0.25), t_light, d_light])
	if sig != _drawn:
		_drawn = sig
		queue_redraw()


func _slide_x() -> float:
	if _still():
		return 0.0
	if _in_age >= 0.0:
		return roundf(size.x * (1.0 - ease(minf(1.0, _in_age / SLIDE_IN), 0.4)))
	if _out_age >= 0.0:
		return roundf(size.x * minf(1.0, _out_age / SLIDE_OUT))
	return 0.0


func _rise(tube: Dictionary) -> float:
	if _still():
		return 0.0
	if tube["end_age"] >= FADE_DIGIT + COOL:
		return RISE_PX * minf(1.0, (tube["end_age"] - FADE_DIGIT - COOL) / SINK)
	if tube["end_age"] < 0.0 and tube["age"] < RISE:
		return RISE_PX * (1.0 - ease(tube["age"] / RISE, 0.4))
	return 0.0


func _tube_light(tube: Dictionary) -> float:
	if tube["end_age"] >= 0.0:
		return clampf(1.0 - (tube["end_age"] - FADE_DIGIT) / COOL, 0.0, 1.0)
	return 1.0


func _digit_light(tube: Dictionary) -> float:
	if tube["end_age"] >= 0.0:
		return clampf(1.0 - tube["end_age"] / FADE_DIGIT, 0.0, 1.0)
	var flare: float = 0.25 * (1.0 - tube["strike"] / STRIKE) if tube["strike"] >= 0.0 else 0.0
	return brightness_of(tube["left"], tube["count"]) + flare


func _needle_at(tube: Dictionary) -> float:
	var fill := fill_of(tube["left"], tube["total"], float(tube.get("min_timed", MIN_TIMED)))
	if fill < 0.0:
		return -1.0
	var deg := needle_deg(fill)
	if not _still() and tube["end_age"] < 0.0:
		deg = clampf(deg + QUIVER_DEG * sin(_clock * TAU * QUIVER_HZ + float(absi(str(tube["id"]).hash()) % 97)), 0.0, 180.0)
	return deg


func _draw() -> void:
	var slide := _slide_x()
	var ink := BODY.darkened(0.68)
	var rail := Rect2(slide, RAIL_BAR.position.y, size.x, RAIL_BAR.size.y)
	var cathodes := cathodes_shown(_screen_scale())
	# Pass 1: all solid rects (rail + housings + glass + washes + bezels + sides)
	draw_rect(rail.grow(1.5), ink)
	draw_rect(rail, BODY)
	draw_rect(Rect2(rail.position, Vector2(rail.size.x, 3.0)), BODY.lightened(0.14))
	var tube_ats: Array[Vector2] = []
	var tube_lights: Array[float] = []
	var tube_fills: Array[float] = []
	var tube_inks: Array[Color] = []
	for tube in _tubes:
		var at := Vector2(slide + _housing_x(tube), _rise(tube))
		tube_ats.append(at)
		var light := _tube_light(tube)
		tube_lights.append(light)
		var spec: Dictionary = FILAMENTS[tube["filament"]]
		var glass := Rect2(at + GLASS.position, GLASS.size)
		var body_rect := Rect2(at, HOUSING)
		draw_rect(body_rect.grow(1.5), ink)
		draw_rect(body_rect, BODY)
		draw_rect(Rect2(at + Vector2(1.0, 1.0), Vector2(HOUSING.x - 2.0, 3.0)), BODY.lightened(0.14))
		draw_rect(glass.grow(1.2), ink)
		var min_t := float(tube.get("min_timed", MIN_TIMED))
		var fill := fill_of(tube["left"], tube["total"], min_t)
		tube_fills.append(fill)
		var ink_col: Color = spec["ink"]
		if spec.has("cool") and fill >= 0.0:
			ink_col = (spec["cool"] as Color).lerp(spec["ink"], fill)
		tube_inks.append(ink_col)
	# Pass 2: glass gradient polygons
	var top := Color(BODY.darkened(0.35), 0.94)
	var low := Color(GLASS_WARM, 0.82)
	var glass_cols := PackedColorArray([top, top, low, low])
	for i in _tubes.size():
		var glass := Rect2(tube_ats[i] + GLASS.position, GLASS.size)
		draw_polygon(PackedVector2Array([glass.position, Vector2(glass.end.x, glass.position.y), glass.end, Vector2(glass.position.x, glass.end.y)]), glass_cols)
	# Pass 3: washes + bezels + side frame rects
	for i in _tubes.size():
		var at := tube_ats[i]
		var glass := Rect2(at + GLASS.position, GLASS.size)
		var fill := tube_fills[i]
		var light := tube_lights[i]
		if fill > 0.0:
			var h := roundf(glass.size.y * fill)
			draw_rect(Rect2(glass.position.x, glass.end.y - h, glass.size.x, h), Color(tube_inks[i], 0.18 * light))
		draw_rect(Rect2(glass.position + Vector2(2.5, 2.5), Vector2(glass.size.x * 0.2 - 2.0, glass.size.y * 0.72)), Color(BONE, 0.1))
		draw_rect(Rect2(at, Vector2(HOUSING.x, BEZEL)), BODY)
		draw_rect(Rect2(at + Vector2(1.0, 1.0), Vector2(HOUSING.x - 2.0, 2.0)), BODY.lightened(0.16))
		draw_rect(Rect2(at + Vector2(0.0, BEZEL), Vector2(GLASS.position.x - 1.0, GLASS.size.y)), BODY)
		draw_rect(Rect2(at + Vector2(GLASS.end.x + 1.0, BEZEL), Vector2(HOUSING.x - GLASS.end.x - 1.0, GLASS.size.y)), BODY)
	# Pass 4: batched lines & polylines & arcs grouped by width
	var pts_thin := PackedVector2Array()
	var cols_thin := PackedColorArray()
	var pts_mid := PackedVector2Array()
	var cols_mid := PackedColorArray()
	var pts_glow := PackedVector2Array()
	var cols_glow := PackedColorArray()
	var pts_wide := PackedVector2Array()
	var cols_wide := PackedColorArray()
	var arcs := []
	var rail_top_col := EDGE
	var rail_bot_col := TRIM
	pts_mid.append(Vector2(slide, RAIL_BAR.position.y + 0.5))
	pts_mid.append(Vector2(slide + size.x, RAIL_BAR.position.y + 0.5))
	cols_mid.append(rail_top_col)
	pts_mid.append(Vector2(slide, RAIL_BAR.end.y - 1.5))
	pts_mid.append(Vector2(slide + size.x, RAIL_BAR.end.y - 1.5))
	cols_mid.append(rail_bot_col)
	for i in _tubes.size():
		var tube := _tubes[i]
		var at := tube_ats[i]
		var glass := Rect2(at + GLASS.position, GLASS.size)
		var fill := tube_fills[i]
		var light := tube_lights[i]
		var spec: Dictionary = FILAMENTS[tube["filament"]]
		pts_mid.append(at + Vector2(0.0, 0.5))
		pts_mid.append(at + Vector2(HOUSING.x, 0.5))
		cols_mid.append(EDGE)
		if fill > 0.0:
			var h := roundf(glass.size.y * fill)
			pts_mid.append(Vector2(glass.position.x, glass.end.y - h + 0.75))
			pts_mid.append(Vector2(glass.end.x, glass.end.y - h + 0.75))
			cols_mid.append(Color(tube_inks[i], 0.58 * light))
		pts_thin.append(Vector2(glass.end.x - 2.5, glass.position.y + 4.0))
		pts_thin.append(Vector2(glass.end.x - 2.5, glass.end.y - 6.0))
		cols_thin.append(Color(BONE, 0.06))
		pts_mid.append(at + Vector2(0.0, BEZEL - 0.5))
		pts_mid.append(at + Vector2(HOUSING.x, BEZEL - 0.5))
		cols_mid.append(TRIM)
		pts_mid.append(Vector2(glass.position.x - 1.0, glass.end.y + 0.8))
		pts_mid.append(Vector2(glass.end.x + 1.0, glass.end.y + 0.8))
		cols_mid.append(TRIM)
		pts_thin.append(at + Vector2(0.8, BEZEL))
		pts_thin.append(at + Vector2(0.8, HOUSING.y))
		cols_thin.append(Color(EDGE, 0.35))
		pts_thin.append(at + Vector2(HOUSING.x - 0.8, BEZEL))
		pts_thin.append(at + Vector2(HOUSING.x - 0.8, HOUSING.y))
		cols_thin.append(ink)
		if cathodes and _tubes.size() <= 2:
			var dim_col := Color(EDGE, 0.09)
			for d in 10:
				_append_digit_segs(d, at, dim_col, pts_thin, cols_thin)
		var min_t := float(tube.get("min_timed", MIN_TIMED))
		var digit := digit_of(tube["left"], tube["total"], tube["count"], min_t)
		var lit := _digit_light(tube)
		if digit >= 0 and lit > 0.0:
			if _tubes.size() <= 2:
				_append_digit_segs(digit, at, Color(GLOW, minf(1.0, 0.2 * lit)), pts_wide, cols_wide)
				_append_digit_segs(digit, at, Color(GLOW, minf(1.0, 0.5 * lit)), pts_glow, cols_glow)
			else:
				_append_digit_segs(digit, at, Color(GLOW, minf(1.0, 0.38 * lit)), pts_wide, cols_wide)
			_append_digit_segs(digit, at, Color(core_ink(), minf(1.0, lit)), pts_mid, cols_mid)
		var band := glass.size.y * FILAMENT_SHARE
		var fil := Rect2(glass.position.x + 4.0, glass.end.y - band - 1.0, glass.size.x - 8.0, band - 1.0)
		var wire := tube_inks[i].lerp(EDGE.darkened(0.6), 1.0 - light)
		var fil_glow := Color(wire, 0.34 * maxf(light, 0.3))
		for stroke in spec["strokes"]:
			var prev := Vector2.ZERO
			for si in (stroke as Array).size():
				var p: Vector2 = stroke[si]
				var cur := fil.position + Vector2(p.x * fil.size.x, p.y * fil.size.y)
				if si > 0:
					pts_glow.append(prev)
					pts_glow.append(cur)
					cols_glow.append(fil_glow)
					pts_mid.append(prev)
					pts_mid.append(cur)
					cols_mid.append(wire)
					if spec.has("core"):
						pts_thin.append(prev)
						pts_thin.append(cur)
						cols_thin.append(Color(spec["core"], 0.9 * light))
				prev = cur
		var needle := _needle_at(tube)
		if needle >= 0.0:
			var pivot := at + DIAL_PIVOT
			arcs.append(pivot)
			var tick_col := Color(EDGE, 0.7)
			for ti in 5:
				var a := PI + PI * float(ti) / 4.0
				var d := Vector2(cos(a), sin(a))
				pts_thin.append(pivot + d * (DIAL_RADIUS - 2.8))
				pts_thin.append(pivot + d * (DIAL_RADIUS + 0.4))
				cols_thin.append(tick_col)
			var tip := pivot + Vector2(cos(deg_to_rad(-needle)), sin(deg_to_rad(-needle))) * DIAL_RADIUS
			pts_glow.append(pivot)
			pts_glow.append(tip)
			cols_glow.append(ink)
			pts_mid.append(pivot)
			pts_mid.append(tip)
			cols_mid.append(Color(NEEDLE, maxf(0.45, light)))
	if not pts_wide.is_empty():
		draw_multiline_colors(pts_wide, cols_wide, 5.5 if _tubes.size() > 2 else 6.5, false)
	if not pts_glow.is_empty():
		draw_multiline_colors(pts_glow, cols_glow, 3.2, false)
	if not pts_mid.is_empty():
		draw_multiline_colors(pts_mid, cols_mid, 1.5, false)
	if not pts_thin.is_empty():
		draw_multiline_colors(pts_thin, cols_thin, 0.95, false)
	if not arcs.is_empty():
		var dial_out_pts := PackedVector2Array()
		var dial_in_pts := PackedVector2Array()
		for pivot: Vector2 in arcs:
			var prev_out := Vector2.ZERO
			var prev_in := Vector2.ZERO
			for si in 13:
				var a := PI + PI * float(si) / 12.0
				var dir := Vector2(cos(a), sin(a))
				var p_out := pivot + dir * (DIAL_RADIUS + 1.0)
				var p_in := pivot + dir * DIAL_RADIUS
				if si > 0:
					dial_out_pts.append(prev_out)
					dial_out_pts.append(p_out)
					dial_in_pts.append(prev_in)
					dial_in_pts.append(p_in)
				prev_out = p_out
				prev_in = p_in
		draw_multiline(dial_out_pts, ink, 3.0, false)
		draw_multiline(dial_in_pts, Color(EDGE, 0.65), 1.2, false)
	# Pass 5: bolts, screws, and dial caps (batched by color/ring)
	var bolt_pts: Array[Vector2] = []
	var screw_pts: Array[Vector2] = []
	var pivot_pts: Array[Vector2] = []
	for bx in [slide + 4.0, slide + size.x - 4.0]:
		var bp := Vector2(bx, RAIL_BAR.end.y - 5.5)
		bolt_pts.append(bp)
	for i in _tubes.size():
		var at := tube_ats[i]
		for sx in [3.8, HOUSING.x - 3.8]:
			screw_pts.append(at + Vector2(sx, GLASS.position.y + GLASS.size.y * 0.5))
		if _needle_at(_tubes[i]) >= 0.0:
			pivot_pts.append(at + DIAL_PIVOT)
	for bp in bolt_pts:
		draw_circle(bp, 2.6, ink)
	for sp in screw_pts:
		draw_circle(sp, 2.8, ink)
	for pp in pivot_pts:
		draw_circle(pp, 2.8, ink)
	for bp in bolt_pts:
		draw_circle(bp, 1.7, BOLT)
	for sp in screw_pts:
		draw_circle(sp, 2.0, BOLT)
	for pp in pivot_pts:
		draw_circle(pp, 2.0, TRIM)
	var screw_slits := PackedVector2Array()
	for bp in bolt_pts:
		screw_slits.append(bp - Vector2(1.1, 0.0))
		screw_slits.append(bp + Vector2(1.1, 0.0))
	for sp in screw_pts:
		screw_slits.append(sp - Vector2(1.4, 0.0))
		screw_slits.append(sp + Vector2(1.4, 0.0))
	draw_multiline(screw_slits, ink, 0.9, false)


func _draw_housing(_tube: Dictionary, _at: Vector2, _cathodes: bool) -> void:
	pass


func _append_digit_segs(digit: int, at: Vector2, color: Color, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	var box := Rect2(at + Vector2((HOUSING.x - DIGIT_WIDTH) * 0.5, DIGIT_TOP), Vector2(DIGIT_WIDTH, DIGIT_HEIGHT))
	for stroke in NIXIE_STROKES[digit]:
		var prev := Vector2.ZERO
		for si in (stroke as Array).size():
			var p: Vector2 = stroke[si]
			var cur := box.position + Vector2(p.x * box.size.x, p.y * box.size.y)
			if si > 0:
				pts.append(prev)
				pts.append(cur)
				cols.append(color)
			prev = cur


func _draw_digit(digit: int, at: Vector2, color: Color, width: float, antialiased := true) -> void:
	var box := Rect2(at + Vector2((HOUSING.x - DIGIT_WIDTH) * 0.5, DIGIT_TOP), Vector2(DIGIT_WIDTH, DIGIT_HEIGHT))
	for stroke in NIXIE_STROKES[digit]:
		var pts := PackedVector2Array()
		for p in stroke:
			pts.append(box.position + Vector2(p.x * box.size.x, p.y * box.size.y))
		draw_polyline(pts, color, width, antialiased)
