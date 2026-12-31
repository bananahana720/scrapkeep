extends Node3D
# The wall of glazed brick in an arch over a siding, brick by brick, and how the great ball goes through it. It looks along +z, at
# the great ball that comes. What was hit first flies first and farthest, no two alike, and none of it comes down on the bed
# in front of the great ball: each has its own place to lie beside it. Most of them sink into the ash there, the ones at
# the foot of the piers stay. A drawing only.

const BrickModel: PackedScene = preload("res://assets/models/world_four/track_brick.glb")
const GreatBody := preload("res://src/world/great_body.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")

const ARCH_M := 11.0
const TALL := 0.95
const LONG := 2.7
const FROM_Y := -1.9
const SEEN_M := 620.0
# The blow runs through the wall this fast from where it lands, this high up.
const BLOW_MPS := 70.0
const BLOW_UP_M := 7.0
const FALL := 26.0
const BOUNCE := 0.28
# On its hop it goes on by about this share of its flight.
const SLIDES := 0.04
const FEEL_S := 0.04
const LONGEST_S := 4.0
# Beside the bed, from its middle. And past its place along the way.
const LIES_M := Vector2(12.5, 20.0)
const THROWN := Vector2(0.75, 1.25)
# The ones right before the great ball stay ahead of it.
const FIRST := Vector2(1.02, 1.3)
const UP_MPS := Vector2(5.0, 13.0)
const TURNS := Vector2(2.0, 8.0)
# The ones that hardly fly.
const STAY_SHARE := 0.18
const SINKS_FROM_S := 5.0
const SINKS_S := 2.5
const GLAZE := Color(1.0, 1.0, 1.0)
# Clay, as a share of glaze in the table of finishes.
const CLAY := 1.5 / 4.5

var _many := MultiMesh.new()
var _sheet: MeshInstance3D
var _height: Callable
var _since := -1.0
# Each brick: where it was, how long, when it goes, its speed, when it lands, how it turns and where it rests.
var _from: Array[Transform3D] = []
var _goes := PackedFloat32Array()
var _speed := PackedVector3Array()
var _lands := PackedFloat32Array()
var _axis := PackedVector3Array()
var _turns := PackedFloat32Array()
var _stays := PackedByteArray()
var _last := 0.0


func _ready() -> void:
	set_process(false)


# `speed` is how fast the great ball will come through, `bend` how far to the side of the arch the bed's middle lies so many
# metres behind it. Where every brick will fly to is worked out here, long before.
func build(ground: Callable, speed: float, bend: Callable) -> void:
	_height = ground
	var model: Node = BrickModel.instantiate()
	_many.transform_format = MultiMesh.TRANSFORM_3D
	_many.use_colors = true
	_many.mesh = (model.get_node("Loose") as MeshInstance3D).mesh
	_sheet = MeshInstance3D.new()
	_sheet.mesh = (model.get_node("Sheet") as MeshInstance3D).mesh
	model.free()
	_sheet.material_override = GreatStone.FINISH
	_sheet.position.z = 0.4
	_sheet.visibility_range_end = SEEN_M
	add_child(_sheet)
	var chance := RandomNumberGenerator.new()
	chance.seed = 3
	var looks: Array[Color] = []
	for row in courses():
		var bulge := 0.5 - 0.0022 * pow(row.x + row.y, 2.0) * 0.25 + chance.randf_range(-0.05, 0.05)
		_from.append(Transform3D(Basis.from_scale(Vector3(row.y - row.x - 0.05, 1.0, 1.0)), Vector3((row.x + row.y) * 0.5, row.z, bulge)))
		var other := chance.randf()
		var tone := 0.6 if other > 0.94 else chance.randf_range(0.86, 1.05)
		looks.append(Color(tone, CLAY if other < 0.05 else 1.0, 1.0))
	_many.instance_count = _from.size()
	for i in _from.size():
		_many.set_instance_transform(i, _from[i])
		_many.set_instance_color(i, looks[i])
	var bricks := MultiMeshInstance3D.new()
	bricks.multimesh = _many
	bricks.material_override = GreatStone.FINISH
	bricks.visibility_range_end = SEEN_M
	# They fly out of the box they stand in.
	bricks.custom_aabb = AABB(Vector3(-30, -8, -90), Vector3(60, 45, 100))
	add_child(bricks)
	_plan(speed, bend)


# Every brick as x from, x to and the height of its middle, each course half a brick on from the last, cut at the arch.
static func courses() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var y := FROM_Y
	var k := 0
	while y < ARCH_M * 2.0:
		var half := ARCH_M if y + TALL < ARCH_M else sqrt(maxf(0.0, ARCH_M * ARCH_M - pow(y + TALL - ARCH_M, 2.0)))
		var x := -half + (0.0 if k % 2 == 1 else -LONG * 0.5)
		while x < half:
			var a := maxf(x, -half)
			var b := minf(x + LONG, half)
			if b - a > 0.25:
				out.append(Vector3(a, b, y + TALL * 0.5))
			x += LONG
		y += TALL
		k += 1
	return out


# The great ball is in it.
func burst() -> void:
	_since = 0.0
	_sheet.visible = false
	set_process(true)


func _plan(speed: float, bend: Callable) -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 7
	for i in _from.size():
		var at := _from[i].origin
		var off := Vector2(at.x, at.y - BLOW_UP_M).length()
		# At the latest when the round of the great ball is there.
		var goes := minf(off / BLOW_MPS, off * off / (2.0 * GreatBody.RADIUS * speed)) * chance.randf_range(0.8, 1.0)
		var stays := chance.randf() < STAY_SHARE and off > GreatBody.RADIUS
		var up := chance.randf_range(UP_MPS.x, UP_MPS.y) * (0.5 if stays else 1.0)
		# The lowest stand in the ground and are torn out of it.
		up = maxf(up, sqrt(2.0 * FALL * maxf(0.5, 1.5 + _ground(at) - at.y)))
		var side := (1.0 if at.x > 0.0 else -1.0) if absf(at.x) > 0.8 else (1.0 if i % 2 == 0 else -1.0)
		var rest := side * chance.randf_range(LIES_M.x, LIES_M.y)
		var ahead := speed * (chance.randf_range(FIRST.x, FIRST.y) if off < GreatBody.RADIUS else chance.randf_range(THROWN.x, THROWN.y) * 0.6)
		if stays:
			ahead *= 0.2
			rest = side * chance.randf_range(LIES_M.x, LIES_M.x + 3.0)
		var level := (up + sqrt(maxf(up * up + 2.0 * FALL * at.y, 1.0))) / FALL
		rest += float(bend.call(ahead * level * (1.0 + SLIDES)))
		var velocity := Vector3((rest - at.x) / level, up, -ahead)
		var takes := _lands_after(at, velocity)
		var _a := _goes.append(goes)
		var _b := _speed.append(velocity)
		var _c := _lands.append(takes)
		var _d := _axis.append(Vector3(chance.randf_range(-1, 1), chance.randf_range(-1, 1), chance.randf_range(-0.6, 0.6)).normalized())
		var _e := _turns.append(chance.randf_range(TURNS.x, TURNS.y))
		var _f := _stays.append(1 if stays else 0)
		_last = maxf(_last, goes + takes)


# When it comes down on the ground as that is, bank or bed.
func _lands_after(at: Vector3, velocity: Vector3) -> float:
	var t := maxf(velocity.y / FALL, FEEL_S)
	while t < LONGEST_S:
		var there := at + (velocity + Vector3.DOWN * 0.5 * FALL * t) * t
		var over := there.y - _ground(there)
		if over <= 0.0:
			return maxf(FEEL_S, t + over / maxf(FALL * t - velocity.y, 4.0))
		t += FEEL_S
	return LONGEST_S


func _ground(at: Vector3) -> float:
	var there := to_global(at)
	return float(_height.call(there.x, there.z)) - global_position.y + 0.42


# Where a brick is so long after the blow: still, in the air, on its one small hop, at rest, and later under the ash.
func place(i: int, since: float) -> Transform3D:
	var t := since - _goes[i]
	var from := _from[i]
	if t <= 0.0:
		return from
	var lands := _lands[i]
	var v := _speed[i]
	var hop := v.y * BOUNCE + 2.0
	var hops := 2.0 * hop / FALL
	var air := minf(t, lands)
	var at := from.origin + Vector3(v.x, v.y - 0.5 * FALL * air, v.z) * air
	var turned := _turns[i] * air
	if t > lands:
		var after := minf(t - lands, hops)
		# Along the ground it keeps a fifth of its speed, and none of it at the end.
		var slid := after * (1.0 - 0.5 * after / hops) * 0.35
		at += Vector3(0.0, hop * after - 0.5 * FALL * after * after, v.z * slid)
		at.y += (_ground(at) - _ground(at - Vector3(0.0, 0.0, v.z * slid)))
		turned += _turns[i] * slid
	if _stays[i] == 0:
		at.y -= smoothstep(SINKS_FROM_S, SINKS_FROM_S + SINKS_S, since - (i % 7) * 0.3) * 2.4
	return Transform3D(Basis(_axis[i], turned) * from.basis, at)


func _process(delta: float) -> void:
	_since += delta
	var end := SINKS_FROM_S + SINKS_S + 2.0
	# Between lying and sinking nothing moves.
	if _since > _last + 1.2 and _since - delta < SINKS_FROM_S and _since < SINKS_FROM_S:
		return
	for i in _from.size():
		_many.set_instance_transform(i, place(i, _since))
	if _since > end:
		set_process(false)
