extends Control

# The still picture of the title's yard, alive. On a computer's first start it stands for a minute and more while the
# driver learns the real yard, so it is drawn the way the menu draws every picture and asks the driver for nothing:
# as a fine sheet whose near points give way more than its far ones, with the lamps, the leaves, the fire and the smoke
# moving in it.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const CradleBall := preload("res://src/ui/cradle_ball.gd")
const NEAR_PATH := "res://assets/ui/title/near.png"
# How much wider than the picture near.png reaches, and what 1 in it means: this many metres off.
const NEAR_SPARE := 1.04
const NEAR_M := 3.0
# The lens that took the picture: how many of its points are a metre at one metre's distance.
const FOCAL := 1978.0
const SHEET := Vector2i(64, 27)
# The lens leans this far by itself and this far after the mouse, in metres, and turns a little with it, in radians.
const DRIFT_M := Vector2(0.05, 0.015)
const LEAN_M := Vector2(0.10, 0.03)
const TURN := Vector2(0.022, 0.006)
const FOLLOWS := 2.6
# The bulbs of the string, by their middles in the picture, left to right.
const BULBS: PackedVector2Array = [
	Vector2(219, 319), Vector2(332, 352), Vector2(462, 393), Vector2(532, 399), Vector2(603, 419), Vector2(723, 442), Vector2(755, 433), Vector2(904, 468),
	Vector2(925, 437), Vector2(1075, 482), Vector2(1110, 423), Vector2(1236, 481), Vector2(1318, 397), Vector2(1388, 472), Vector2(1534, 452), Vector2(1550, 347),
	Vector2(1709, 446), Vector2(1752, 462), Vector2(1804, 471), Vector2(1813, 282), Vector2(1864, 468), Vector2(1936, 445), Vector2(2023, 405), Vector2(2131, 336),
	Vector2(2270, 229)]
const BULB_PATCH := Vector2(74, 92)
const BULB_SWINGS := 9.0
const BULB_RATE := 5.2
const BULB_REST := 0.55
const WIND := 0.5
# The lamp over the cradle hangs lower and heavier than the string.
const LAMP := Vector2(2128, 116)
const LAMP_PATCH := Vector2(330, 250)
const LAMP_SWINGS := 7.0
# Where a knock at the cradle reaches the string, and how fast it runs along it, in points a second.
const POLE := Vector2(2440, 60)
const RUNS := 1900.0
const LEAVES := Rect2(0, 0, 400, 300)
const LEAVES_SWAY := 5.0
const FIRE := Vector2(1376, 822)
const FIRE_WIDE := 520.0
const SMOKE := Vector2(1385, 770)
const PUFFS := 6
const PUFF_S := 7.0
const PATCH := 6
# A bulb that does not burn yet: what lies over it, how wide, and how long it takes to come on.
const DARK := Color(0.13, 0.09, 0.09, 0.86)
const DARK_WIDE := Vector2(62, 74)
const COMES_ON_S := 0.7
# The driver does not say how far it is with its shaders, and that takes half of a first start. When nothing new has
# been heard for a while the bulbs go on by themselves, ever slower, and never to the end.
const CREEPS_AFTER_S := 5.0
const CREEPS_S := 45.0
const CREEPS_TO := 0.96

var calm := false

var _card: Texture2D
var _size := Vector2.ONE
var _points := PackedVector2Array()
var _places := PackedVector2Array()
var _near := PackedFloat32Array()
var _corners := PackedInt32Array()
var _patch_corners := PackedInt32Array()
var _white := PackedColorArray([Color.WHITE])
var _glow := GradientTexture2D.new()
var _clock := 0.0
var _lean := Vector2.ZERO
var _wanted := Vector2.ZERO
# One row for every bulb and one for the lamp: how far it hangs aside, how fast it goes, when the knock comes, how hard.
var _hangs: Array[Vector4] = []
var _bulb_near := PackedFloat32Array()
var _ball: CradleBall
var _wants_ball := false
var _burn := PackedFloat32Array()
# How many of the bulbs burn, from 0 to 1.
var _lit := 1.0
# How long `light_up` has brought nothing new, in seconds.
var _stuck_s := 0.0


func setup(card: Texture2D) -> void:
	name = "LivingCard"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	clip_contents = true
	_card = card
	_size = card.get_size()
	var reach: Image = (load(NEAR_PATH) as Texture2D).get_image()
	if reach.is_compressed():
		reach.decompress()
	for y in SHEET.y + 1:
		for x in SHEET.x + 1:
			var place := Vector2(float(x) / SHEET.x, float(y) / SHEET.y)
			_places.append(place)
			_near.append(_near_at(reach, place))
	_corners = _corners_of(SHEET)
	_patch_corners = _corners_of(Vector2i(PATCH, PATCH))
	_points.resize(_places.size())
	for at in BULBS:
		_hangs.append(Vector4(0.0, 0.0, INF, 0.0))
		_bulb_near.append(_near_at(reach, at / _size))
	_burn.resize(BULBS.size())
	_burn.fill(1.0)
	_hangs.append(Vector4(0.0, 0.0, INF, 0.0))
	_bulb_near.append(_near_at(reach, LAMP / _size))
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(0.5, 0.0)
	_glow.gradient = Gradient.new()
	_glow.gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	_glow.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])


# Where the player looks, from -1 to 1 across and down the window.
func look(at: Vector2) -> void:
	_wanted = at.clampf(-1.0, 1.0)


# A long wait begins: the ball lies in its cradle, and the bulbs come on one after another as the world gets ready.
func wait_here() -> void:
	if _wants_ball:
		return
	_wants_ball = true
	_lit = 0.0
	_burn.fill(0.0)
	BackgroundLoads.request(CradleBall.SHEET_PATH)


func waits() -> bool:
	return _ball != null


# How many bulbs burn.
func burning() -> int:
	return Array(_burn).count(1.0)


# How far the lamp that hangs aside the most does so, from 0 to 1.
func swings() -> float:
	return _hangs.reduce(func(most: float, hang: Vector4) -> float: return maxf(most, absf(hang.x)), 0.0)


func picture_size() -> Vector2:
	return _size


func light_up(share: float) -> void:
	if share > _lit:
		_lit = minf(share, 1.0)
		_stuck_s = 0.0


# How much of the wait is behind, from 0 to 1, for a bar beside the bulbs.
func lit() -> float:
	return _lit


# What the player does with the ball: `push` along the rails and away from them, from -1 to 1.
func play(delta: float, push: Vector2, hop: bool) -> void:
	if _ball == null:
		return
	var nobody := push == Vector2.ZERO and not hop
	var rang: float = _ball.step(delta, _ball.fidget(delta) if nobody and not calm else push, hop)
	if rang > 0.0:
		knock(clampf(rang * 0.22, 0.05, 0.5))
		_ball.glance("string", 1.3)
	elif hop:
		_ball.glance("lamp", 0.6)


# Something struck the cradle. The lamps feel it one after another.
func knock(power: float) -> void:
	if calm:
		return
	for i in _hangs.size():
		var at := BULBS[i] if i < BULBS.size() else LAMP
		_hangs[i].z = _clock + at.distance_to(POLE) / RUNS
		_hangs[i].w = power * (1.0 if i % 2 == 0 else -1.0)


func advance(delta: float) -> void:
	_clock += delta
	_lean = Vector2.ZERO if calm else _lean.lerp(_wanted, 1.0 - exp(-FOLLOWS * delta))
	for i in _hangs.size():
		var hang := _hangs[i]
		if calm:
			hang = Vector4(0.0, 0.0, INF, 0.0)
		else:
			if _clock >= hang.z:
				hang.y += hang.w * BULB_RATE
				hang.z = INF
			var wind := WIND * sin(_clock * 0.9 + i * 0.7) * sin(_clock * 0.31 + i * 0.2)
			hang.y += (wind - hang.x * BULB_RATE * BULB_RATE - hang.y * 2.0 * BULB_REST) * delta
			hang.x = clampf(hang.x + hang.y * delta, -1.0, 1.0)
		_hangs[i] = hang
	if _wants_ball and _ball == null and BackgroundLoads.status(CradleBall.SHEET_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
		_ball = CradleBall.new()
		_ball.setup(BackgroundLoads.take(CradleBall.SHEET_PATH))
	if _wants_ball:
		_stuck_s += delta
		if _stuck_s > CREEPS_AFTER_S and _lit < CREEPS_TO:
			_lit += (CREEPS_TO - _lit) * delta / CREEPS_S
	for i in _burn.size():
		_burn[i] = move_toward(_burn[i], 1.0 if i < roundi(_lit * _burn.size()) else 0.0, delta / COMES_ON_S)
	queue_redraw()


func _exit_tree() -> void:
	if _wants_ball and _ball == null:
		BackgroundLoads.drop(CradleBall.SHEET_PATH)


# How many points of the window one point of the picture takes.
func grain() -> float:
	return maxf(size.x / _size.x, size.y / _size.y)


# How far a point of the picture goes aside now, in points of the picture. `near` as in near.png.
func aside(near: float) -> Vector2:
	if calm:
		return Vector2.ZERO
	var drift := Vector2(sin(_clock * 0.21), sin(_clock * 0.28)) * DRIFT_M
	return -(drift + _lean * LEAN_M) * FOCAL * near / NEAR_M - _lean * TURN * FOCAL


# Turns points of the picture into points of this control.
func onto() -> Transform2D:
	var most := (DRIFT_M + LEAN_M) * FOCAL / NEAR_M + TURN * FOCAL
	var fit := grain()
	# Only as much larger as the edges need to stay outside the window.
	var spare := (_size - size / fit) * 0.5
	var moved := Vector2.ZERO if calm else (_lean.abs() * (LEAN_M / NEAR_M + TURN) + DRIFT_M / NEAR_M) * FOCAL
	var lacks := (moved.min(most) - spare).max(Vector2.ZERO)
	fit *= 1.0 + 2.0 * maxf(lacks.x / _size.x, lacks.y / _size.y)
	return Transform2D(0.0, Vector2.ONE * fit, 0.0, size * 0.5 - _size * 0.5 * fit)


func _draw() -> void:
	if _card == null:
		return
	draw_set_transform_matrix(onto())
	for i in _points.size():
		_points[i] = _places[i] * _size + aside(_near[i])
	_sheet(_points, _places, _corners)
	_patch(LEAVES, Vector2(sin(_clock * 0.8) + 0.5 * sin(_clock * 1.9 + 1.0), 0.4 * sin(_clock * 1.3)) * LEAVES_SWAY, aside(0.4), true)
	for i in BULBS.size():
		_patch(Rect2(BULBS[i] - BULB_PATCH * 0.5, BULB_PATCH), Vector2(_hangs[i].x, 0.0) * BULB_SWINGS, aside(_bulb_near[i]))
		if _burn[i] < 1.0:
			var middle := BULBS[i] + aside(_bulb_near[i]) + Vector2(_hangs[i].x * BULB_SWINGS, 0.0)
			draw_texture_rect(_glow, Rect2(middle - DARK_WIDE * 0.5, DARK_WIDE), false, Color(DARK, DARK.a * (1.0 - _burn[i])))
	var lamp := _hangs.size() - 1
	_patch(Rect2(LAMP - LAMP_PATCH * 0.5, LAMP_PATCH), Vector2(_hangs[lamp].x, 0.0) * LAMP_SWINGS, aside(_bulb_near[lamp]))
	if not calm:
		_draw_fire()
	if _ball != null:
		_ball.draw(self, onto(), aside(CradleBall.NEAR))


# A piece of the picture whose middle goes aside by `sway` and whose edges stay.
func _patch(box: Rect2, sway: Vector2, moved: Vector2, from_corner := false) -> void:
	if calm or sway.length_squared() < 0.0025:
		return
	var points := PackedVector2Array()
	var places := PackedVector2Array()
	for y in PATCH + 1:
		for x in PATCH + 1:
			var share := Vector2(x, y) / PATCH
			var at := box.position + box.size * share
			var off := share if from_corner else (share * 2.0 - Vector2.ONE).abs()
			var gives := (1.0 - off.x * off.x) * (1.0 - off.y * off.y)
			points.append(at + moved + sway * gives)
			places.append(at / _size)
	_sheet(points, places, _patch_corners)


func _sheet(points: PackedVector2Array, places: PackedVector2Array, corners: PackedInt32Array) -> void:
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), corners, points, _white, places, PackedInt32Array(), PackedFloat32Array(), _card.get_rid())


func _draw_fire() -> void:
	var moved := aside(0.25)
	var flare := sin(_clock * 11.3) * 0.45 + sin(_clock * 17.9 + 1.0) * 0.35 + sin(_clock * 5.1) * 0.2
	var wide := Vector2(FIRE_WIDE, FIRE_WIDE * 0.55)
	draw_texture_rect(_glow, Rect2(FIRE + moved - wide * 0.5, wide), false, Color(1.0, 0.45, 0.16, 0.10 + 0.035 * flare))
	for i in PUFFS:
		var life := fposmod(_clock / PUFF_S + float(i) / PUFFS, 1.0)
		var at := SMOKE + moved + Vector2(26.0 * sin(_clock * 0.5 + i * 1.7) * life + 40.0 * life * life, -330.0 * life)
		var across := lerpf(26.0, 130.0, life)
		draw_texture_rect(_glow, Rect2(at - Vector2.ONE * across * 0.5, Vector2.ONE * across), false, Color(0.72, 0.66, 0.66, 0.16 * sin(life * PI)))


static func _near_at(reach: Image, place: Vector2) -> float:
	var at := (Vector2(0.5, 0.5) + (place - Vector2(0.5, 0.5)) / NEAR_SPARE) * Vector2(reach.get_size())
	return reach.get_pixel(clampi(int(at.x), 0, reach.get_width() - 1), clampi(int(at.y), 0, reach.get_height() - 1)).r


static func _corners_of(cells: Vector2i) -> PackedInt32Array:
	var out := PackedInt32Array()
	for y in cells.y:
		for x in cells.x:
			var a := y * (cells.x + 1) + x
			var b := a + cells.x + 1
			out.append_array([a, a + 1, b, a + 1, b + 1, b])
	return out
