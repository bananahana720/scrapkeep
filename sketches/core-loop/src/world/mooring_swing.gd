extends RefCounted

# Where each moored barge is at any moment of its swing: a turn about the bollard whose rope holds, eased like a
# heavy pendulum, with a small give at the end. No state and no nodes; mooring_yard.gd owns the clocks.

# barge.glb: 15.4 m square, keel 3.6 m under its origin, deck at 1.0 and the gunwale at 2.0 above it.
const HULL := Vector3(15.4, 5.6, 15.4)
const HULL_CENTRE := Vector3(0.0, -0.8, 0.0)
const KEEL_M := 3.6
# A rope leaves the bollard this far up and takes the hull at this height, where a ball can reach it.
const ROPE_UP_M := 2.2
const EYE_UP_M := 1.6
const REBOUND := 0.04


class Barge:
	var id := ""
	var home := Transform3D.IDENTITY
	var pivot := Vector3.ZERO
	var goes := Vector3.ZERO
	var swing := 0.0
	var seconds := 3.0
	var drop := 0.0
	var eye_stays := Vector3.ZERO
	var eye_goes := Vector3.ZERO
	var row := {}


var barges: Array[Barge] = []


func _init(row: Dictionary, ground: Callable) -> void:
	for spec: Dictionary in row["barges"]:
		var b := Barge.new()
		b.id = String(spec["id"])
		b.row = spec
		var at: Array = spec["at"]
		var stays: Array = spec["stays"]
		var goes: Array = spec["goes"]
		var base := Vector3(float(at[0]), 0.0, float(at[1]))
		base.y = float(ground.call(base.x, base.z)) + KEEL_M
		b.home = Transform3D(Basis(Vector3.UP, deg_to_rad(float(spec.get("yaw_deg", 0.0)))), base)
		b.pivot = _on_ground(stays, ground)
		b.goes = _on_ground(goes, ground)
		b.swing = deg_to_rad(float(spec["swing_deg"]))
		b.seconds = float(spec["swing_s"])
		var end := _turned(b, b.swing).origin
		# `sinks_m`: how far it settles into the silt where it ends.
		b.drop = float(ground.call(end.x, end.z)) + KEEL_M - base.y - float(spec.get("sinks_m", 0.0))
		b.eye_stays = _eye(b, b.pivot)
		b.eye_goes = _eye(b, b.goes)
		barges.append(b)


func index_of(id: String) -> int:
	for i in barges.size():
		if barges[i].id == id:
			return i
	return -1


# The turn made after `t` seconds: nothing at first, fastest halfway, easing into the stop.
func angle(i: int, t: float) -> float:
	var b := barges[i]
	var u := t / b.seconds
	if u <= 0.0:
		return 0.0
	if u < 1.0:
		return b.swing * (1.0 - cos(PI * u)) * 0.5
	var after := u - 1.0
	if after >= 0.5:
		return b.swing
	return b.swing * (1.0 - REBOUND * sin(TAU * after) * (1.0 - 2.0 * after))


func rest_time(i: int) -> float:
	return barges[i].seconds * 1.5


func pose(i: int, turn: float) -> Transform3D:
	var b := barges[i]
	var out := _turned(b, turn)
	out.origin.y += b.drop * clampf(turn / b.swing, 0.0, 1.0) if b.swing != 0.0 else 0.0
	return out


# How far a point is outside the hull of barge `i` turned by `turn`; zero inside it.
func distance(i: int, point: Vector3, turn: float) -> float:
	var local := pose(i, turn).affine_inverse() * point - HULL_CENTRE
	var out := local.abs() - HULL * 0.5
	return out.max(Vector3.ZERO).length()


# The two ends of a rope with the barge turned by `turn`: the bollard's first.
func rope(i: int, turn: float, stays: bool) -> PackedVector3Array:
	var b := barges[i]
	var foot := (b.pivot if stays else b.goes) + Vector3.UP * ROPE_UP_M
	return PackedVector3Array([foot, pose(i, turn) * (b.eye_stays if stays else b.eye_goes)])


func _turned(b: Barge, turn: float) -> Transform3D:
	var spin := Basis(Vector3.UP, turn)
	var centre := Vector3(b.pivot.x, b.home.origin.y, b.pivot.z)
	return Transform3D(spin * b.home.basis, centre + spin * (b.home.origin - centre))


# Where on the hull a rope from `bollard` makes fast, in the barge's own frame.
func _eye(b: Barge, bollard: Vector3) -> Vector3:
	var local := b.home.affine_inverse() * bollard
	var half := HULL.x * 0.5
	var out := Vector3(clampf(local.x, -half, half), EYE_UP_M - KEEL_M, clampf(local.z, -half, half))
	if absf(local.x) >= absf(local.z):
		out.x = half * signf(local.x)
	else:
		out.z = half * signf(local.z)
	return out


func _on_ground(at: Array, ground: Callable) -> Vector3:
	return Vector3(float(at[0]), float(ground.call(at[0], at[1])), float(at[1]))
