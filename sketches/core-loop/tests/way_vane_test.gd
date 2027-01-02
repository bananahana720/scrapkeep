extends SceneTree
# guards: src/world/way_vane.gd _init fits step
# guards: src/world/cable_hoop.gd comes_wrong
# guards: src/world/contraptions.gd step _build_cable
# guards: src/world/hoop_fade.gd fix_to_hoop

# The arrow over a cable's hoop (src/world/way_vane.gd), as it is drawn and as it shines:
#   - it points the way the cable runs, on the level, stands upright over the hoop and leaves the hoop's opening free;
#   - a cable without lamps has one too, one whose ring hangs or that runs straight up has none, and nothing complains;
#   - before the lens it thins as the hoop does, and stays lit and coloured while it is thin;
#   - its face takes another colour while it is lit;
#   - it is dark until a ball rolls at the hoop from a wrong side, and dark again a while after. At 60, 90 and 120 Hz.

const T := preload("res://tests/support/t.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const WayVane := preload("res://src/world/way_vane.gd")

const RATES: Array[int] = [60, 90, 120]
const HEADINGS: Array[float] = [0.0, 50.0, 90.0, 135.0, 200.0, 290.0]
const RISES: Array[float] = [14.0, -12.0]
const RADIUS := 5.0
const LONG_M := 60.0
const APART_M := 400.0
const HIGH_M := 20.0
const SPEED := 20.0
# A face that shines less than this looks dark, one that shines more is lit.
const DARK := 0.01
const SEEN := 0.3
# So far apart, of the whole way from black to white along one colour, two paints are clearly not the same.
const OTHER_COLOUR := 0.3
const SAME_COLOUR := 0.01
const LIGHTS_IN_S := 0.3
const STAYS_S := 2.5
const ABOUT_S := 0.4


class Complaints extends Logger:
	var said: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			said.append("%s:%d %s" % [file.get_file(), line, rationale if rationale else code])


var _t: T
var _c: Contraptions
var _tick := 1.0 / 90.0


func _initialize() -> void:
	_run.call_deferred()


func _ground(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, lift, z)


func _run() -> void:
	_t = T.new("way_vane_test")
	FlashGuard.reset_for_tests()
	var complaints := Complaints.new()
	OS.add_logger(complaints)
	var rows: Array[Dictionary] = []
	for turn in HEADINGS:
		for rise in RISES:
			rows.append(_row(rows.size(), "%.0f degrees, %.0f m up" % [turn, rise], _way(turn) * LONG_M + Vector3.UP * rise))
	var across := Vector3(LONG_M, 8.0, 0.0)
	rows.append(_row(rows.size(), "roped", across, {"sag_m": 1.5, "finish": "sluice", "recipe": "gauge"}))
	rows.append(_row(rows.size(), "hung", across, {"sag_m": 0.5, "finish": "sluice", "recipe": "gauge", "hung": true}))
	rows.append(_row(rows.size(), "upright", Vector3.UP * LONG_M))
	var map := Gorge.new()
	map.contraptions = rows
	var world := Node3D.new()
	root.add_child(world)
	_c = Contraptions.new()
	world.add_child(_c)
	_c.setup(map, _ground, 14.0, 26.0)
	var _all := _t.eq("every cable stands", _c.cables.size(), rows.size())
	_step(Vector3.UP * 900.0, Vector3.ZERO)
	for i in rows.size():
		var id: String = rows[i]["id"]
		var vane := _vane(i)
		if id in ["hung", "upright"]:
			_check("%s: no arrow" % id, vane == null)
		elif _t.check("%s: an arrow is seen" % id, vane != null and vane.is_visible_in_tree()):
			_stands(id, vane, rows[i])
			_check("%s: dark at rest" % id, _shine(i) < DARK)
	var _bare := _t.eq("only the roped cable has no lamps", rows.filter(func(row: Dictionary) -> bool: return _lampless(row)).map(func(row: Dictionary) -> String: return row["id"]), ["roped", "hung"])
	# One with lamps that runs askew, and the one without.
	var askew := HEADINGS.find(50.0) * RISES.size()
	var roped := HEADINGS.size() * RISES.size()
	for hz in RATES:
		_tick = 1.0 / hz
		for i: int in [askew, roped]:
			_shines(i, "%s, %d Hz" % [rows[i]["id"], hz])
	for i: int in [askew, roped]:
		await _thins(i, rows[i]["id"])
	# Nothing here has an arrow to light. It is rolled at all the same.
	for i: int in [roped + 1, roped + 2]:
		var _longest := _rolls(i, 90.0, 20.0, SPEED, 0.5)
	OS.remove_logger(complaints)
	_check("nothing complained", complaints.said.is_empty(), ", ".join(complaints.said.slice(0, 3)))
	FlashGuard.reset_for_tests()
	world.free()
	quit(_t.verdict())


func _check(label: String, ok: bool, detail := "") -> void:
	var _held := _t.check(label, ok, detail)


func _way(turn: float) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn))


func _row(place: int, id: String, run: Vector3, more: Dictionary = {}) -> Dictionary:
	var from := Vector3(APART_M * place, HIGH_M, 0.0)
	return {"kind": "cable", "id": id, "from": from, "to": from + run, "radius": RADIUS, "floor": 20.0}.merged(more)


func _vane(i: int) -> WayVane:
	var cable: Dictionary = _c.cables[i]
	return cable["vane"]


func _id(i: int) -> String:
	var cable: Dictionary = _c.cables[i]
	var spec: Dictionary = cable["spec"]
	return spec["id"]


func _lampless(row: Dictionary) -> bool:
	return _c.cables.any(func(cable: Dictionary) -> bool: return is_same(cable["spec"], row) and cable["lamps"] == null)


# From the corners of what is drawn, as they lie in the world.
func _stands(id: String, vane: WayVane, row: Dictionary) -> void:
	var from: Vector3 = row["from"]
	var to: Vector3 = row["to"]
	var run := to - from
	var way := Vector3(run.x, 0.0, run.z).normalized()
	var side := way.cross(Vector3.UP)
	var all := PackedVector3Array()
	var nearest := INF
	for surface in vane.mesh.get_surface_count():
		var corners: PackedVector3Array = vane.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		corners = vane.global_transform * corners
		all.append_array(corners)
		for k in corners.size():
			var next := k + 1 if k % 3 < 2 else k - 2
			nearest = minf(nearest, from.distance_to(Geometry3D.get_closest_point_to_segment(from, corners[k], corners[next])))
		var points := _points(corners)
		_check("%s: part %d points the way the cable runs" % [id, surface], points.dot(way) > 0.999, "%.3f" % points.dot(way))
	var low := INF
	var high := -INF
	var aside := 0.0
	var middle := Vector3.ZERO
	for corner in all:
		low = minf(low, corner.y - from.y)
		high = maxf(high, corner.y - from.y)
		aside = maxf(aside, absf((corner - from).dot(side)))
		middle += (corner - from) / all.size()
	_check("%s: it stands upright" % id, aside < 0.05 * (high - low), "%.2f m thick, %.2f m high" % [aside * 2.0, high - low])
	_check("%s: it stands over the hoop" % id, low > 0.0 and high < RADIUS * 3.0 and absf(middle.dot(way)) < RADIUS * 0.3, "from %.2f to %.2f m over its middle" % [low, high])
	_check("%s: the hoop's opening is free" % id, nearest > RADIUS, "%.2f m off its middle" % nearest)


# From the blunt end to the one where the sheet comes to a point, on the level. Zero where the two ends look alike, or where
# the head, the highest place of all, is nearer to the blunt end.
func _points(corners: PackedVector3Array) -> Vector3:
	var a := corners[0]
	var b := corners[0]
	for corner in corners:
		if _flat(corner - corners[0]).length() > _flat(a - corners[0]).length():
			a = corner
	for corner in corners:
		if _flat(corner - a).length() > _flat(b - a).length():
			b = corner
	var long := _flat(b - a).length()
	var tall_a := _tall(corners, a, long * 0.02)
	var tall_b := _tall(corners, b, long * 0.02)
	if absf(tall_a - tall_b) < long * 0.1:
		return Vector3.ZERO
	var tip := a if tall_a < tall_b else b
	var tail := b if tall_a < tall_b else a
	# The widest place of the front half is a head: wider than the shaft behind it in the middle.
	var head := 0.0
	var shaft := INF
	for corner in corners:
		var back := _flat(corner - tip).length() / long
		var up := corner.y - tip.y
		if back < 0.5:
			head = maxf(head, up)
			if back > 0.25 and up > 0.0:
				shaft = minf(shaft, up)
	return _flat(tip - tail).normalized() if head > shaft * 1.5 else Vector3.ZERO


func _tall(corners: PackedVector3Array, end: Vector3, near: float) -> float:
	var low := INF
	var high := -INF
	for corner in corners:
		if _flat(corner - end).length() < near:
			low = minf(low, corner.y)
			high = maxf(high, corner.y)
	return high - low


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# What its brightest paint gives off now.
func _shine(i: int) -> float:
	var vane := _vane(i)
	var most := 0.0
	if vane == null:
		return most
	for surface in vane.mesh.get_surface_count():
		var paint := vane.get_active_material(surface) as BaseMaterial3D
		if paint != null and paint.emission_enabled:
			most = maxf(most, paint.emission_energy_multiplier * paint.emission.get_luminance())
	return most


func _step(ball: Vector3, velocity: Vector3, riding := false) -> void:
	var _facts: Array = _c.step(_tick, ball, velocity, null, riding, false)


# Long enough with no ball near for every arrow to go dark.
func _rest() -> void:
	for k in ceili(3.0 / _tick):
		_step(Vector3.UP * 900.0, Vector3.ZERO)


# A ball `off` metres before the hoop, rolling `turn` degrees off the cable's way, its line so far beside the middle. Gives the
# seconds until the arrow is lit, INF if it stays dark, -1 if it shines a little for longer than it takes to light up.
func _rolls(i: int, turn: float, off: float, speed: float, seconds: float, aside := 0.0, riding := false) -> float:
	_rest()
	var cable: Dictionary = _c.cables[i]
	var from: Vector3 = cable["from"]
	var to: Vector3 = cable["to"]
	var way := _flat(to - from).normalized().rotated(Vector3.UP, deg_to_rad(turn))
	if way == Vector3.ZERO:
		way = Vector3.RIGHT
	var ball := from - way * off + way.cross(Vector3.UP) * aside
	var lit_s := INF
	for k in roundi(seconds / _tick):
		_step(ball, way * speed, riding)
		ball += way * speed * _tick
		var shine := _shine(i)
		if shine > SEEN and lit_s == INF:
			lit_s = (k + 1) * _tick
		elif shine > DARK and lit_s == INF and k * _tick > LIGHTS_IN_S:
			return -1.0
	return lit_s


func _shines(i: int, at: String) -> void:
	for turn: float in [90.0, -90.0, 180.0, 135.0]:
		var lit_s := _rolls(i, turn, 40.0, SPEED, 0.5)
		_check("rolls at it at %.0f degrees: lit, %s" % [turn, at], lit_s > 0.0 and lit_s <= LIGHTS_IN_S, "after %.2f s" % lit_s)
	var full := _shine(i)
	var cases: Array[Array] = [
		["comes the right way", 0.0, 40.0, SPEED, 2.5, 0.0, false],
		["comes the right way at 45 degrees", 45.0, 40.0, SPEED, 2.5, 0.0, false],
		["rolls away aside", 90.0, -8.0, SPEED, 1.0, 0.0, false],
		["rolls away behind it", 180.0, -8.0, SPEED, 1.0, 0.0, false],
		["passes by", 90.0, 40.0, SPEED, 2.5, 30.0, false],
		["is too far", 90.0, 75.0, SPEED, 1.0, 0.0, false],
		["is slow", 90.0, 15.0, 4.0, 1.0, 0.0, false],
		["rides", 90.0, 40.0, SPEED, 1.0, 0.0, true],
	]
	for row in cases:
		var lit_s: float = _rolls.bindv(row.slice(1)).call(i)
		_check("%s: dark, %s" % [row[0], at], lit_s == INF, "lit after %.2f s" % lit_s)
	_c.stand_still(_id(i), true)
	_check("the cable stands still: dark, %s" % at, _rolls(i, 90.0, 40.0, SPEED, 0.5) == INF)
	_c.stand_still(_id(i), false)
	_rest()
	var resting := _face(i).albedo_color
	_goes_dark(i, at, resting)
	FlashGuard.on = true
	var _lit_s := _rolls(i, 90.0, 40.0, SPEED, 0.5)
	var calm := _shine(i)
	FlashGuard.on = false
	_check("lights less with the flash guard, %s" % at, calm > DARK and calm < full * 0.7, "%.2f of %.2f" % [calm, full])


func _goes_dark(i: int, at: String, resting: Color) -> void:
	var _lit_s := _rolls(i, 90.0, 40.0, SPEED, 0.5)
	var lit := _face(i).albedo_color
	_check("its face has another colour while lit, %s" % at, _apart(lit, resting) > OTHER_COLOUR, "%.2f apart" % _apart(lit, resting))
	var dark_s := INF
	for k in roundi((STAYS_S + 1.0) / _tick):
		_step(Vector3.UP * 900.0, Vector3.ZERO)
		if _shine(i) < DARK:
			dark_s = (k + 1) * _tick
			break
	var _ok := _t.near("dark again about so many seconds after, %s" % at, dark_s, STAYS_S, ABOUT_S)
	_check("its face has its own colour again, %s" % at, _apart(_face(i).albedo_color, resting) < SAME_COLOUR)


# The lens comes up to the crown of the hoop, under the arrow, while a ball rolls at the hoop from the side, and then none does.
func _thins(i: int, id: String) -> void:
	_rest()
	var resting := _face(i).albedo_color
	var cable: Dictionary = _c.cables[i]
	var from: Vector3 = cable["from"]
	var to: Vector3 = cable["to"]
	var way := _flat(to - from).normalized()
	var aside := way.cross(Vector3.UP)
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	for off: float in [30.0, 3.5, 2.5]:
		lens.global_position = from + Vector3.UP * RADIUS - way * off
		await _passes(from - aside * 40.0, aside * SPEED)
		_is_thin(i, "%s, lens %.1f m before the rim" % [id, off], off < 10.0)
		_check("lit and coloured, %s, lens %.1f m before the rim" % [id, off], _shine(i) > SEEN and _apart(_face(i).albedo_color, resting) > OTHER_COLOUR, "shines %.2f, %.2f apart" % [_shine(i), _apart(_face(i).albedo_color, resting)])
	for k in ceili(3.0 / _tick):
		_step(Vector3.UP * 900.0, Vector3.ZERO)
	_is_thin(i, "%s, no ball" % id, true)
	_check("dark and its own colour while thin, %s" % id, _shine(i) < DARK and _apart(_face(i).albedo_color, resting) < SAME_COLOUR)
	lens.free()


# Long enough for the hoop to thin and the arrow to light up, however fast the frames come.
func _passes(ball: Vector3, velocity: Vector3) -> void:
	var left_s := 0.6
	while left_s > 0.0:
		_step(ball, velocity)
		await process_frame
		left_s -= root.get_process_delta_time()
	_step(ball, velocity)


func _is_thin(i: int, at: String, thin: bool) -> void:
	var cable: Dictionary = _c.cables[i]
	var ring: Node3D = cable["ring"]
	var hoop: MeshInstance3D = ring.find_children("*", "MeshInstance3D", true, false)[0]
	var hoop_seen: float = hoop.get_instance_shader_parameter(&"hoop_alpha")
	_check("the hoop is %s, %s" % ["thin" if thin else "whole", at], hoop_seen > 0.05 and hoop_seen < 0.95 if thin else hoop_seen > 0.999, "%.3f" % hoop_seen)
	var vane := _vane(i)
	for surface in vane.mesh.get_surface_count():
		var paint: BaseMaterial3D = vane.get_active_material(surface)
		var seen := 1.0 if paint.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else paint.albedo_color.a
		_check("part %d of the arrow is seen as much as the hoop, %s" % [surface, at], absf(seen - hoop_seen) < 0.01, "%.3f" % seen)


# The paint that is on its face now: the one that can glow. Without an arrow, one that never does.
func _face(i: int) -> BaseMaterial3D:
	var vane := _vane(i)
	for surface in vane.mesh.get_surface_count() if vane != null else 0:
		var paint: BaseMaterial3D = vane.get_active_material(surface)
		if paint.emission_enabled:
			return paint
	return StandardMaterial3D.new()


func _apart(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
