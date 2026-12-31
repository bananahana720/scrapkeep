extends Node3D

# The racing wheelbarrow, drawn: how it moves is in barrow_race.gd. One fat wheel, a tray and two handles that stick
# up behind like arms. What it carried for the pump crew flies out in an arc when it is beaten, comes down with a clatter
# and bounces to rest. It is far too big for a real wheelbarrow, so that its load can be told from 20 m away.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const BarrowRace := preload("res://src/presentation/barrow_race.gd")
const PlainShapes := preload("res://src/presentation/plain_shapes.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")

const SIZE := 2.5
const AXLE := Vector3(0.0, 0.22, 0.0)
const MIDDLE := Vector3(0.0, 0.5, -0.45)
# On its legs when it stands, on the wheel alone when it runs.
const STANDS := -0.1
const RUNS := 0.16
const ENAMEL := Color(0.9, 0.85, 0.7)
const RUBBER := Color(0.1, 0.1, 0.11)
const STEEL := Color(0.62, 0.64, 0.66)
const WOOD := Color(0.56, 0.38, 0.22)
const BRASS := Color(0.85, 0.66, 0.3)
const LIE_S := 6.0
# What lies in the tray: which thing, where, how it is turned, and how high its middle is when it has come to rest. In
# metres of the world, from the ground under the wheel.
const LOAD := [
	["cog", Vector3(0.0, 2.15, -0.75), Vector3(1.2, 0.0, 0.2), 0.14],
	["crate", Vector3(0.1, 1.95, -1.55), Vector3(0.0, 0.3, 0.1), 0.5],
	["pipe", Vector3(-0.45, 1.75, -1.0), Vector3(-0.15, 0.1, 0.0), 0.26],
	["nut", Vector3(0.5, 1.75, -0.55), Vector3(0.4, 0.2, 0.3), 0.2],
]
# Each comes down with its own sound: which file, how loud, and at what pitch, lower than life because they are so big.
const SOUNDS := {
	"cog": ["res://assets/audio/baked_sfx/reveal_clank.wav", -5.0, 0.85],
	"crate": ["res://assets/audio/baked_sfx/destructible_wood.wav", -6.0, 0.62],
	"pipe": ["res://assets/audio/baked_sfx/clank.wav", -5.0, 0.55],
	"nut": ["res://assets/audio/baked_sfx/bench_clank.wav", -10.0, 1.25],
}
# As the barrow lands from a jump, its load only stirs.
const STIR := 0.3
# When it topples over on its lap of honour, all of it rattles at once as its side meets the ground: that far over.
const TOPPLE := 0.6
const TOPPLED := 1.25
const HEAR_M := 9.0
const GRAVITY := 22.0
const UP_MPS := 7.0
const BOUNCE := 0.48
const SLIDE := 0.6
# They are heavy: the first time they come down most of their way ends there.
const BITE := 0.25
# Slower than this they stay down.
const REST_MPS := 2.2
# How far to either side of their middle the four lie, along the way and across it, with what they measure themselves.
const SPREAD_M := Vector2(1.7, 3.8)
const LIE_ASIDE_M := 0.8
const LIE_ALONG_M := Vector2(-2.6, 1.7)
# With room, they come down where the ball will be and end up this much further on.
# How hard it hops when it has to make way.
const HOP_MPS := 4.0
const MAKE_WAY_MPS := 20.0
# This far above the ball it flies over it.
const OVER_M := 2.6
const SLIDE_ON_M := 6.0
# The water it runs into and through.
const DROPS := 18
const DROP_S := 0.8
const WATER := Color(0.78, 0.9, 0.93)

var race := BarrowRace.new()

var _body := Node3D.new()
var _wheel := Node3D.new()
var _load: Array[Loose] = []
var _spilt := -1.0
var _stirs := 0
var _toppling := false
var _drops := MultiMeshInstance3D.new()
# How long each drop has been out, where it is and where it goes.
var _drop_t := PackedFloat32Array()
var _drop_at := PackedVector3Array()
var _drop_v := PackedVector3Array()
var _next_drop := 0
var _drop_wait := 0.0
# What happened since the last read, the race and the load: [what, where, how hard].
var happened: Array = []
# Where a sound comes from: path in, stream out.
var open := func(path: String) -> AudioStream: return load(path)


class Loose:
	extends RefCounted
	var view: Node3D
	var vel := Vector3.ZERO
	var turn := Vector3.ZERO
	var low := 0.0
	var voice := AudioStreamPlayer3D.new()
	var loud := 0.0
	var pitch := 1.0
	var still := false
	var bounced := false

	# Harder is louder, and each bounce sounds a little higher than the hit before it.
	func sound(force: float) -> void:
		if voice.stream == null or not voice.is_inside_tree():
			return
		voice.volume_db = loud + linear_to_db(force)
		voice.pitch_scale = pitch * lerpf(1.2, 1.0, force)
		voice.play()


func setup(row: Dictionary, seed_number: int, floor_at: Callable, water_at := Callable()) -> void:
	race.setup(row, seed_number, floor_at, water_at)
	add_child(_body)
	_body.scale = Vector3.ONE * SIZE
	_wheel.position = AXLE
	_body.add_child(_wheel)
	var lying := Vector3(0.0, 0.0, PI * 0.5)
	_wheel.add_child(PlainShapes.piece(PlainShapes.rod(0.22, 0.13), RUBBER, Vector3.ZERO, lying))
	_wheel.add_child(PlainShapes.piece(PlainShapes.rod(0.12, 0.15), ENAMEL, Vector3.ZERO, lying))
	_wheel.add_child(PlainShapes.piece(PlainShapes.box(0.17, 0.2, 0.05), STEEL, Vector3.ZERO))
	for side: float in [-1.0, 1.0]:
		# One rail from the axle to the grip, and a leg under the tray.
		_body.add_child(PlainShapes.piece(PlainShapes.box(0.05, 0.05, 1.5), WOOD, Vector3(side * 0.22, 0.4, -0.66), Vector3(0.24, side * -0.1, 0.0)))
		_body.add_child(PlainShapes.piece(PlainShapes.rod(0.035, 0.2), RUBBER, Vector3(side * 0.3, 0.59, -1.4), Vector3(PI * 0.5 + 0.24, 0.0, 0.0)))
		_body.add_child(PlainShapes.piece(PlainShapes.box(0.05, 0.4, 0.05), STEEL, Vector3(side * 0.24, 0.22, -0.86)))
		_body.add_child(PlainShapes.piece(PlainShapes.box(0.03, 0.26, 0.82), ENAMEL, Vector3(side * 0.32, 0.62, -0.44), Vector3(0.0, 0.0, side * -0.35)))
	_body.add_child(PlainShapes.piece(PlainShapes.box(0.56, 0.03, 0.72), ENAMEL, Vector3(0.0, 0.5, -0.44)))
	_body.add_child(PlainShapes.piece(PlainShapes.box(0.64, 0.3, 0.03), ENAMEL, Vector3(0.0, 0.64, -0.02), Vector3(0.6, 0.0, 0.0)))
	_body.add_child(PlainShapes.piece(PlainShapes.box(0.62, 0.24, 0.03), ENAMEL, Vector3(0.0, 0.62, -0.84), Vector3(-0.3, 0.0, 0.0)))
	for thing: Array in LOAD:
		var loose := Loose.new()
		loose.view = _thing(thing[0])
		LoosePaint.wear(loose.view)
		loose.view.position = thing[1] / SIZE
		loose.view.rotation = thing[2]
		loose.view.scale = Vector3.ONE / SIZE
		loose.low = thing[3]
		var sound: Array = SOUNDS[thing[0]]
		loose.voice.stream = open.call(sound[0])
		loose.loud = sound[1]
		loose.pitch = sound[2]
		loose.voice.unit_size = HEAR_M
		loose.voice.max_distance = 80.0
		loose.voice.bus = FoleyAudio.sfx_bus()
		loose.view.add_child(loose.voice)
		_body.add_child(loose.view)
		_load.append(loose)
	_make_drops()
	_draw()


func step(dt: float, ball: Vector3, velocity: Vector3) -> void:
	race.step(dt, ball, velocity)
	for thing in race.happened:
		happened.append([thing[0], thing[1], 1.0])
		if thing[0] == "tips":
			_spill(thing[1])
		elif thing[0] == "lands":
			_load[_stirs % _load.size()].sound(STIR)
			_stirs += 1
		elif thing[0] == "falls":
			_toppling = true
		elif thing[0] == "splash":
			_splash(DROPS)
	race.happened.clear()
	if _toppling and absf(race.roll) >= TOPPLED:
		_toppling = false
		for loose in _load:
			loose.sound(TOPPLE)
	_draw()
	_make_way(dt, ball, velocity)
	_fly(dt)
	_wade(dt)


func _draw() -> void:
	var stands := race.state in [BarrowRace.REST, BarrowRace.BEATEN, BarrowRace.FALLEN]
	var tumble := race.tumble()
	var turned := Basis(Vector3.UP, race.yaw + tumble.y) * Basis(Vector3.BACK, race.roll + tumble.z) * Basis(Vector3.RIGHT, race.pitch + tumble.x + (STANDS if stands else RUNS))
	# Whole turns go round its middle, everything else round the foot of the wheel.
	var about := MIDDLE * SIZE if tumble.length() > 0.0 else Vector3.ZERO
	_body.transform = Transform3D(turned.scaled_local(Vector3.ONE * SIZE), race.pos + about - turned * about)
	_wheel.rotation.x = fmod(race.wheel, TAU)


# Its load leaves the tray and comes down in a loose row beyond the gate, where the ball comes by.
func _spill(at: Vector3) -> void:
	_spilt = 0.0
	var way := Vector3(sin(race.yaw), 0.0, cos(race.yaw))
	var middle := race.rest_near(at + way * SLIDE_ON_M, SPREAD_M)
	for i in _load.size():
		var loose := _load[i]
		loose.view.reparent(self)
		loose.view.scale = Vector3.ONE
		var to := middle + way * lerpf(LIE_ALONG_M.x, LIE_ALONG_M.y, i / 3.0) + way.cross(Vector3.UP) * LIE_ASIDE_M * (1.0 if i % 2 == 0 else -1.0)
		to.y = race.ground(to) + loose.low
		var from := loose.view.position
		# High enough to clear a step in the ground on the way, one after the other.
		var up := UP_MPS + i * 0.7
		var seconds := (up + sqrt(maxf(up * up + 2.0 * GRAVITY * (from.y - to.y), 0.0))) / GRAVITY
		loose.vel = Vector3((to.x - from.x) / seconds, up, (to.z - from.z) / seconds)
		# It slides on as it bounces, so it comes down that much short of where it is to lie.
		var short := seconds / (seconds + _slides_s(GRAVITY * seconds - loose.vel.y))
		loose.vel = Vector3(loose.vel.x * short, loose.vel.y, loose.vel.z * short)
		loose.turn = way.cross(Vector3.UP) * (-7.0 - i) + Vector3.UP * (3.0 - i * 1.5)


# How long it would go on at its first speed to get as far as it slides in all its bounces.
static func _slides_s(down: float) -> float:
	var sum := 0.0
	var pace := BITE
	while down >= REST_MPS:
		down *= BOUNCE
		sum += pace * 2.0 * down / GRAVITY
		pace *= SLIDE
	return sum


func _make_drops() -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	var ball := SphereMesh.new()
	ball.radius = 0.16
	ball.height = 0.32
	ball.radial_segments = 8
	ball.rings = 4
	many.mesh = ball
	many.instance_count = DROPS
	_drops.name = "Drops"
	_drops.multimesh = many
	_drops.material_override = PlainShapes.coat(WATER)
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.visible = false
	add_child(_drops)
	_drop_t.resize(DROPS)
	_drop_t.fill(DROP_S)
	_drop_at.resize(DROPS)
	_drop_v.resize(DROPS)


# Up and out to both sides of the wheel.
func _splash(count: int) -> void:
	var way := Vector3(sin(race.yaw), 0.0, cos(race.yaw))
	for i in count:
		var k := _next_drop
		_next_drop = (_next_drop + 1) % DROPS
		var side := 1.0 if k % 2 == 0 else -1.0
		var luck := fposmod(k * 0.618, 1.0)
		_drop_t[k] = 0.0
		_drop_at[k] = race.pos + Vector3.UP * BarrowRace.DRAUGHT_M + way.cross(Vector3.UP) * side * 0.5
		_drop_v[k] = way.cross(Vector3.UP) * side * (2.0 + 3.5 * luck) + Vector3.UP * (5.0 + 4.0 * fposmod(luck * 7.0, 1.0)) + way * 3.0


# While it runs through water its wheel keeps throwing some up.
func _wade(dt: float) -> void:
	_drop_wait -= dt
	if race.wet and _drop_wait <= 0.0 and race.state in [BarrowRace.RACE, BarrowRace.LAP]:
		_drop_wait = DROP_S * 2.0 / DROPS
		_splash(2)
	_drops.visible = false
	for k in DROPS:
		_drop_t[k] += dt
		var left := 1.0 - _drop_t[k] / DROP_S
		if left > 0.0:
			_drops.visible = true
			_drop_v[k] += Vector3.DOWN * GRAVITY * dt
			_drop_at[k] += _drop_v[k] * dt
		_drops.multimesh.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * maxf(left, 0.001)), _drop_at[k]))


# What it has thrown out gets out of the ball's line, so that whoever won rolls on through: with a hop from where it lies.
func _make_way(dt: float, ball: Vector3, velocity: Vector3) -> void:
	if _spilt < 0.0:
		return
	for loose in _load:
		var at := loose.view.position
		var move := race.out_of_the_way(at, ball, velocity)
		if move == Vector3.ZERO or at.y - ball.y > OVER_M:
			continue
		loose.view.position += move.limit_length(MAKE_WAY_MPS * dt)
		if loose.still:
			loose.still = false
			loose.vel = Vector3.UP * HOP_MPS


func _fly(dt: float) -> void:
	if _spilt < 0.0:
		return
	_spilt += dt
	for loose in _load:
		loose.view.visible = _spilt < LIE_S
		if loose.still:
			# Flat on the ground, the way it came to lie.
			var flat := Quaternion(Vector3.UP, loose.view.rotation.y)
			loose.view.quaternion = loose.view.quaternion.slerp(flat, 1.0 - exp(-12.0 * dt))
			loose.view.position.y = race.ground(loose.view.position) + loose.low
			continue
		loose.vel.y -= GRAVITY * dt
		loose.view.position += loose.vel * dt
		if loose.turn.length() > 0.01:
			loose.view.global_rotate(loose.turn.normalized(), loose.turn.length() * dt)
		var floor_y := race.ground(loose.view.position) + loose.low
		if loose.view.position.y > floor_y or loose.vel.y > 0.0:
			continue
		loose.view.position.y = floor_y
		var force := clampf(-loose.vel.y / 12.0, 0.15, 1.0)
		loose.sound(force)
		happened.append(["clatter", loose.view.position, force])
		loose.still = -loose.vel.y < REST_MPS
		var keeps := SLIDE if loose.bounced else BITE
		loose.bounced = true
		loose.vel = Vector3(loose.vel.x * keeps, -loose.vel.y * BOUNCE, loose.vel.z * keeps)
		loose.turn *= SLIDE


# What it carries, or has thrown out.
func load_out() -> Array:
	return _load.map(func(loose: Loose) -> Node3D: return loose.view)


# Whether everything it carried has come to rest.
func settled() -> bool:
	return _load.all(func(loose: Loose) -> bool: return loose.still)


static func _thing(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	match kind:
		"cog":
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.62, 0.24), BRASS, Vector3.ZERO))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.2, 0.3), RUBBER, Vector3.ZERO))
			for i in 9:
				var out := Vector3(sin(i * TAU / 9.0), 0.0, cos(i * TAU / 9.0))
				root.add_child(PlainShapes.piece(PlainShapes.box(0.26, 0.24, 0.3), BRASS, out * 0.72, Vector3(0.0, i * TAU / 9.0, 0.0)))
		"crate":
			root.add_child(PlainShapes.piece(PlainShapes.box(0.92, 0.92, 0.92), WOOD.darkened(0.25), Vector3.ZERO))
			for side: float in [-1.0, 1.0]:
				for up: float in [-1.0, 1.0]:
					root.add_child(PlainShapes.piece(PlainShapes.box(1.04, 0.16, 0.16), WOOD, Vector3(0.0, up * 0.44, side * 0.44)))
					root.add_child(PlainShapes.piece(PlainShapes.box(0.16, 0.16, 1.04), WOOD, Vector3(side * 0.44, up * 0.44, 0.0)))
					root.add_child(PlainShapes.piece(PlainShapes.box(0.16, 1.04, 0.16), WOOD, Vector3(side * 0.44, 0.0, up * 0.44)))
				root.add_child(PlainShapes.piece(PlainShapes.box(0.12, 1.1, 0.05), WOOD, Vector3(0.0, 0.0, side * 0.48), Vector3(0.0, 0.0, 0.76)))
		"pipe":
			var along := Vector3(PI * 0.5, 0.0, 0.0)
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.2, 2.1), STEEL, Vector3.ZERO, along))
			for end: float in [-1.0, 1.0]:
				root.add_child(PlainShapes.piece(PlainShapes.rod(0.3, 0.14), BRASS, Vector3(0.0, 0.0, end), along))
				root.add_child(PlainShapes.piece(PlainShapes.rod(0.15, 0.16), RUBBER, Vector3(0.0, 0.0, end), along))
		"nut":
			var nut := PlainShapes.rod(0.42, 0.36)
			nut.radial_segments = 6
			root.add_child(PlainShapes.piece(nut, STEEL, Vector3.ZERO))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.2, 0.38), RUBBER, Vector3.ZERO))
	return root
