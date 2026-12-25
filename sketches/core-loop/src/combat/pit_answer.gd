extends Node3D

# What the hoist shows for a pass at a skip, in one language: how far the light runs is how far the cage will go.
# Knots of cream run up the skip's ropes and down the cage's, and a cream track runs along the ground from the skip's
# lip to the platform. A pass too weak shows a short run that goes out and an arrow down on the gantry. A pass that did
# nothing only shakes the gantry. Shapes only, and none of them is there to be rolled into.

const Hoist := preload("res://src/combat/pit_hoist.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const ClearViewProps := preload("res://src/movement/clear_view_props.gd")

const KNOTS := 4
const KNOT_GAP := 0.1
const KNOT_LONG := 3.0
const KNOT_WIDE := 0.8
# The sheave is far out of the picture, so the knots run only on the part of each rope that is in it.
const UP_RUN := 55.0
const DOWN_RUN := 40.0
const UP_SECONDS := 0.55
const DOWN_FROM := 0.4
const DOWN_SECONDS := 0.65
# The ground light keeps ahead of a ball at full roll.
const TRACK_SECONDS := 0.6
const TRACK_STAYS := 1.7
const GOES_OUT := 0.25
const TRACK_FROM := 24.0
const TRACK_TO := 5.6
const TRACKS := 9
const TRACK_HALF := 1.7
const TRACK_WIDE := 0.85
const TRACK_SWEEP := 0.5
const TRACK_LIFT := 0.12
const RING_SECONDS := 0.8
const RING_IN := 4.0
const RING_OUT := 4.7
const ARROW_SECONDS := 4.0
const ARROW_BOB := 1.0
const LAMP_TURNS := 0.6
const LAMP_STAYS := 2.0
const DIP := 0.9
const DIP_SECONDS := 0.5
const SHAKE := 0.35
const SHAKE_SECONDS := 0.6
# The amber lamp on the bar of the ramp to strike now. It flares when a blow went wrong elsewhere, and blinks for a player
# who has not found the ramp.
const FLARE_SECONDS := 1.0
const FLARE := 0.8
const BLINK_HZ := 1.5
# The hook over a machine that took no harm from a ram or a shot.
const HOOK_SECONDS := 3.0
# No part of an answer is drawn nearer to the lens than this, and each opens round a ball behind it.
const LENS_CLEAR := 4.5
# A lamp or an arrow goes as a whole when the lens is this near its middle, and comes back only this far off.
const LENS_NEAR := Vector2(4.5, 5.5)
# The hook's sign turns to the lens and cannot open: it goes while it is this near the line from the lens to the ball,
# and comes back only a little farther off it.
const HOOK_CLEAR := Vector2(2.8, 3.4)

# One row for each skip: `age` since its last answer, what that was and how far it carried.
var _rows: Array[Dictionary] = []
var _knots: Array[MeshInstance3D] = []
var _down: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _ring_age := INF
var _lead := -1
var _hook: MeshInstance3D
var _hook_age := INF
var _hook_in_way := false
var _refused_age := INF
var _up := false
var _called := -1
var _louder := false
var _clock := 0.0


# `lamps`, `arrows` and `calls` ride on the gantries, one of each to a skip. `track` gives the point on the ground so far along
# a skip's way in and so far to its side.
func build(gantries: Array[Node3D], lamps: Array[Transform3D], arrows: Array[Transform3D], calls: Array[Transform3D], track: Callable, ring_at: Vector3, iron: Material, glass_off: Material) -> void:
	var lit := Look.lit_cream()
	var amber := Look.lit_amber()
	for i in gantries.size():
		var tracks: Array[MeshInstance3D] = []
		for k in TRACKS:
			var r := lerpf(TRACK_FROM, TRACK_TO, float(k) / (TRACKS - 1))
			var faces := Look.stripe(TRACK_HALF, r, TRACK_WIDE, TRACK_SWEEP, 4,
				func(along: float, off: float) -> Vector3: return track.call(i, along, off) + Vector3.UP * TRACK_LIFT)
			tracks.append(_shape(self, Look.skin(faces), lit))
		var lamp := Node3D.new()
		lamp.name = "Lamp"
		lamp.transform = lamps[i]
		gantries[i].add_child(lamp)
		_dress_lamp(lamp, lit, iron)
		var arrow := _shape(gantries[i], Look.arrow_down(), lit)
		arrow.transform = arrows[i]
		var call_lamp := Node3D.new()
		call_lamp.name = "CallLamp"
		call_lamp.transform = calls[i]
		gantries[i].add_child(call_lamp)
		var glass := _dress_call(call_lamp, amber, glass_off, iron)
		_rows.append({"age": INF, "answer": "", "reach": 0.0, "gantry": gantries[i], "tracks": tracks, "lamp": lamp,
			"rest": lamps[i], "arrow": arrow, "hangs": arrows[i], "call": call_lamp, "glass": glass, "flare": INF})
	for k in KNOTS * 2:
		_knots.append(_shape(self, Look.drum(KNOT_WIDE, KNOT_LONG, 8), lit))
	for k in KNOTS:
		_down.append(_shape(self, Look.drum(KNOT_WIDE * 1.3, KNOT_LONG, 8), lit))
	_ring = _shape(self, Look.hoop(RING_IN, RING_OUT), lit)
	_ring.position = ring_at
	var paints := {}
	for row in _rows:
		ClearViewProps.mark(row["lamp"], paints, LENS_CLEAR)
		ClearViewProps.mark(row["arrow"], paints, LENS_CLEAR)
		ClearViewProps.mark(row["call"], paints, LENS_CLEAR)
	ClearViewProps.mark(self, paints, LENS_CLEAR)
	_hook = _shape(self, Look.hook_sign(), null)


func say(i: int, answer: String, reach: float) -> void:
	var row := _rows[i]
	row["age"] = 0.0
	row["answer"] = answer
	row["reach"] = reach
	if answer != Hoist.NOTHING:
		_lead = i


# Which ramp to strike now, -1 for none, and whether its lamp has to call louder.
func call_to(i: int, louder: bool) -> void:
	_called = i
	_louder = louder


# The lamp of the ramp to strike flares.
func flare() -> void:
	if _called >= 0:
		_rows[_called]["flare"] = 0.0


func lamp_lit(i: int) -> bool:
	return _rows[i]["glass"][0].visible


# How much larger than at rest the lamp burns.
func lamp_flares(i: int) -> float:
	return _rows[i]["call"].scale.x - 1.0


# A blow on the raised machine that did nothing: the cage only shakes. `hook_at` is where the hook's sign stands, or INF.
func refuse(hook_at: Vector3) -> void:
	_refused_age = 0.0
	if hook_at.is_finite():
		_hook_age = 0.0
		_hook.global_position = hook_at


# Lamps and arrows go while the lens is at them: the light on the ropes and the ground and the gantry's own dip and shake
# still say what a pass was worth. The hook's sign never stands between the lens and the ball.
func keep_clear(eye: Vector3, ball: Vector3) -> void:
	for row in _rows:
		for part: String in ["lamp", "arrow", "call"]:
			var key := part + "_near"
			row[key] = eye.distance_to(row[part].global_position) < (LENS_NEAR.y if row.get(key, false) else LENS_NEAR.x)
		row["lamp"].visible = not row["lamp_near"]
		row["call"].visible = not row["call_near"]
		row["arrow"].visible = _arrow_out(row)
	var line := ball - eye
	var share := (_hook.global_position - eye).dot(line) / maxf(line.length_squared(), 0.01)
	var off := _hook.global_position.distance_to(eye + line * share)
	_hook_in_way = share > 0.0 and share < 1.0 and off < (HOOK_CLEAR.y if _hook_in_way else HOOK_CLEAR.x)
	_hook.visible = _hook_age < HOOK_SECONDS and not _hook_in_way


func hook_shown() -> bool:
	return _hook.visible


# How far aside the cage is drawn while it shakes off a blow. Its Warden and the ball are not moved.
func cage_shake() -> Vector3:
	return Vector3.RIGHT * SHAKE * sin(_refused_age * 70.0) * (1.0 - _refused_age / SHAKE_SECONDS) if _refused_age < SHAKE_SECONDS else Vector3.ZERO


# The cage stands level: the track ends in a ring on the platform under it.
func arrive() -> void:
	_ring_age = 0.0
	_up = true


func sink() -> void:
	_up = false


# How far the light of a skip's last answer has run, 0 to 1.
func run_of(i: int) -> float:
	var row := _rows[i]
	return minf(row["reach"], row["age"] / TRACK_SECONDS) if _runs(row) else 0.0


func lamp_turned(i: int) -> bool:
	return _rows[i]["answer"] == Hoist.COUNTED and (_up or _rows[i]["age"] <= LAMP_STAYS)


func arrow_shown(i: int) -> bool:
	return _rows[i]["arrow"].visible


func step(delta: float) -> void:
	_ring_age += delta
	_refused_age += delta
	_hook_age += delta
	_clock += delta
	_hook.visible = _hook_age < HOOK_SECONDS and not _hook_in_way
	for i in _rows.size():
		var row := _rows[i]
		row["age"] += delta
		_step_track(row)
		_step_lamp(i, row, delta)
		_step_call(i, row, delta)
		_step_gantry(row)
	_ring.visible = _ring_age < RING_SECONDS
	if _ring.visible:
		var share := _ring_age / RING_SECONDS
		_ring.scale = Vector3.ONE * lerpf(0.9, 1.35, share) * Vector3(1.0, 1.0 - share * 0.9, 1.0)


# Puts the knots on the ropes where they are now. `ends` holds the skip's two ropes, each from its eye to the sheave.
func pose(ends: Array, cage_from: Vector3, sheave: Vector3, tied: bool) -> void:
	var row: Dictionary = _rows[_lead] if _lead >= 0 else {}
	var runs := tied and not row.is_empty() and _runs(row)
	var clock: float = minf(row["age"], row["reach"] * (DOWN_FROM + DOWN_SECONDS)) if runs else 0.0
	var size := _going(row, DOWN_FROM + DOWN_SECONDS + KNOTS * KNOT_GAP) if runs else 0.0
	for k in _knots.size():
		var rope: Array = ends[_lead][k / KNOTS] if runs else [Vector3.ZERO, Vector3.UP]
		_set_knot(_knots[k], rope[0], rope[0].move_toward(rope[1], UP_RUN), (clock - (k % KNOTS) * KNOT_GAP) / UP_SECONDS, size)
	for k in KNOTS:
		_set_knot(_down[k], cage_from.move_toward(sheave, DOWN_RUN), cage_from, (clock - DOWN_FROM - k * KNOT_GAP) / DOWN_SECONDS, size)


func lead() -> int:
	return _lead


func _runs(row: Dictionary) -> bool:
	return row["answer"] in [Hoist.COUNTED, Hoist.WEAK] and row["age"] <= TRACK_STAYS + GOES_OUT


# How big a light still is: whole while it runs, then gone in a moment where it stopped.
func _going(row: Dictionary, seconds: float) -> float:
	var stops: float = seconds * row["reach"] if row["answer"] == Hoist.WEAK else TRACK_STAYS
	return clampf(1.0 - (row["age"] - stops) / GOES_OUT, 0.0, 1.0)


func _step_track(row: Dictionary) -> void:
	var on := _runs(row)
	var share: float = minf(row["reach"], row["age"] / TRACK_SECONDS) if on else 0.0
	var size := _going(row, TRACK_SECONDS + 0.2) if on else 0.0
	for k in TRACKS:
		row["tracks"][k].visible = on and size > 0.3 and share * TRACKS > k


# A signal disc: flat like a plate at rest, whichever ramp it is seen from, and upright to its own once a pass counted.
func _step_lamp(i: int, row: Dictionary, delta: float) -> void:
	var turned: float = row.get("turn", 0.0)
	turned = move_toward(turned, 1.0 if lamp_turned(i) else 0.0, delta / LAMP_TURNS)
	row["turn"] = turned
	row["lamp"].transform = row["rest"] * Transform3D(Basis(Vector3.RIGHT, smoothstep(0.0, 1.0, turned) * PI * 1.5), Vector3.ZERO)


func _step_call(i: int, row: Dictionary, delta: float) -> void:
	row["flare"] += delta
	var on := i == _called and not (_louder and fposmod(_clock * BLINK_HZ, 1.0) > 0.6)
	row["glass"][0].visible = on
	row["glass"][1].visible = not on
	var share := maxf(0.0, 1.0 - row["flare"] / FLARE_SECONDS)
	row["call"].scale = Vector3.ONE * (1.0 + FLARE * share + (0.35 if _louder and i == _called else 0.0))


# Only what is drawn of the gantry moves here. The skip under the ball and its solid posts stay where they are.
func _step_gantry(row: Dictionary) -> void:
	var age: float = row["age"]
	var at := Vector3.ZERO
	if row["answer"] == Hoist.WEAK and age < DIP_SECONDS:
		at.y = -DIP * sin(PI * age / DIP_SECONDS)
	elif row["answer"] == Hoist.NOTHING and age < SHAKE_SECONDS:
		at.y = SHAKE * sin(age * 70.0) * (1.0 - age / SHAKE_SECONDS)
	row["gantry"].position = at
	var arrow: MeshInstance3D = row["arrow"]
	arrow.visible = _arrow_out(row)
	if arrow.visible:
		arrow.position = row["hangs"].origin + Vector3.DOWN * ARROW_BOB * absf(sin(PI * age))


func _arrow_out(row: Dictionary) -> bool:
	return row["answer"] == Hoist.WEAK and row["age"] < ARROW_SECONDS and not row.get("arrow_near", false)


static func _set_knot(knot: MeshInstance3D, from: Vector3, to: Vector3, share: float, size: float) -> void:
	knot.visible = share > 0.0 and share < 1.0 and size > 0.05
	if knot.visible:
		var along := (to - from).normalized()
		knot.transform = Transform3D(Basis(Quaternion(Vector3.UP, along) if along.y > -0.999 else Basis.IDENTITY).scaled(Vector3.ONE * size), from.lerp(to, share))


func _dress_lamp(lamp: Node3D, lit: Material, iron: Material) -> void:
	var disc := Look.view(Look.drum(1.5, 0.3, 20), iron)
	disc.rotation.x = PI * 0.5
	lamp.add_child(disc)
	for hand in [-1.0, 1.0]:
		var face := Look.view(Look.drum(1.15, 0.1, 20), lit, Vector3.BACK * 0.18 * hand)
		face.rotation.x = PI * 0.5
		lamp.add_child(face)


# The lit glass and the dark one, in one housing.
func _dress_call(lamp: Node3D, lit: Material, dark: Material, iron: Material) -> Array[Node3D]:
	lamp.add_child(Look.view(Look.drum(1.25, 0.5, 12), iron, Vector3.DOWN * 0.95))
	lamp.add_child(Look.view(Look.drum(1.0, 0.35, 12), iron, Vector3.UP * 0.95))
	var glass: Array[Node3D] = []
	for paint in [lit, dark]:
		var body := Look.view(Look.drum(1.1, 1.5, 12), paint)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.add_child(body)
		glass.append(body)
	glass[0].visible = false
	return glass


static func _shape(under: Node, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := Look.view(mesh, mat)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	under.add_child(node)
	return node
