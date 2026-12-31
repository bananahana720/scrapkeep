extends Node3D

# The light half of the horde: hundreds of small machines beside the few heavy ones. They pour in where the horde was
# told, heap up round a slow ball, and are gone when the rest begins. One of them alone does nothing. Many round a ball
# that has lost its speed nip at it. A ball at speed, a shot, a slam or a thrown machine mows them down, and what is mown
# down pays. When and how big is the rhythm's and the rows' to say; how they run is light_crowd.gd's.

const LightCrowd := preload("res://src/combat/light_crowd.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")

const MACHINES := "res://assets/models/machines/%s_far.glb"
# The clock's horde against one the player called.
const BY_CLOCK := 0.7
# They come in surges, this many seconds apart and so many of them.
const SURGES := 9
const SURGE_S := 1.5
# Whoever is left this far behind comes in again where the ball rolls now, so nobody outruns the horde and nobody has to
# go back for it.
const STRAY_M := 95.0
const STRAY_S := 0.75
# A ball that rolls faster than they run leaves them in its back. From here on they are out of the fight.
const BEHIND_M := 45.0
const OUTRUN_MPS := 13.0
# So long after the horde began whoever was left behind still comes in again.
const RETURN_S := 28.0
# While a Warden is fought at its beacon no horde comes, but so many are always there to throw. They pay nothing.
const ESCORT := 24
const ESCORT_SURGE := 8
const ESCORT_S := 2.5
# Nobody is set down nearer to the ball than this.
const GAP_M := 32.0
const LINE_M := 9.0
# So many as this near the ball, and the horde is not over yet.
const STILL_ON := 12
const NEAR_M := 60.0
# A nip needs this many at the ball at once, and none comes sooner than this after the last.
const NIP_FROM := 4
const NIP_S := 1.0
const NIP_HEALTH := 3.0
# Below this speed the ball has let them close in. A ball that rolls faster is never nipped.
const SLOW_MPS := 8.0
# A thrown machine at this speed takes others along.
const WRECK_MPS := 9.0
const CALLED_PAY := 12
const CLOCK_PAY := 24
# A pile that shuts a shot's pay has this many in it.
const SHUTS := 8
const SHUT_SHARE := 0.3

## Machines of the crowd that fell in this horde.
var mown := 0
var poured := 0
var nips := 0
var light := LightCrowd.new()
## One of them, as it looks: what the big ones throw.
var look: ArrayMesh

var _row := {}
var _owed := 0
var _left := 0.0
var _surges := 0
var _returns := 0.0
var _asked := false
var _escorts := false
# Who came for a beacon pays nothing, also when it is over.
var _pays := true
var _look := 0.0
var _gates: Array[Vector3] = []
var _unpaid := 0
var _clock := 0.0
var _nipped := -INF
var _ball := Vector3.ZERO
var _ground: Object
var _wants_nip := false
# (at: Vector3, cogs: int): gives the player the pay.
var pay := Callable()
# () -> Vector3: a fresh place in the way of the ball where machines may come in, INF for none.
var way_in := Callable()
# (health: float, from: Vector3): a nip.
var nip := Callable()
# (at: Vector3, count: int): so many fell.
var fell := Callable()
# (count: int): so many came in.
var came_in := Callable()


func _init() -> void:
	name = "HordeCrowd"
	add_child(light)
	var _a := light.mown.connect(_on_mown)
	var _b := light.touched_ball.connect(_on_touched)


## A park begins: `row` is that of light_crowd_rows.gd. `ground` answers heights() and drop_point().
func enter(row: Dictionary, ground: Object, space: PhysicsDirectSpaceState3D, ball_radius: float, seed_value: int, sky_below := -INF) -> void:
	_row = row
	_ground = ground
	forget()
	if _row.is_empty():
		return
	light.setup(Callable(ground, &"heights"), space, ball_radius, seed_value, sky_below)
	light.gait = float(_row["gait"])
	var kind: String = _row["kind"]
	look = figure(kind, float(_row["size"]))
	look.surface_set_material(0, WornPaint.material())
	light.dress(kind, look, WornPaint.material())


## Every trace of it goes at once: the park is over.
func forget() -> void:
	light.clear()
	_owed = 0
	_surges = 0
	_returns = 0.0
	_unpaid = 0
	_escorts = false
	_wants_nip = false
	mown = 0
	poured = 0
	_gates.clear()


## The siren sounds: where the horde will come in.
func told(gates: Array[Vector3]) -> void:
	_gates = gates


func begin(asked: bool) -> void:
	if _row.is_empty() or _gates.is_empty() or ChallengeDials.f("mobs.light_crowd") <= 0.0:
		return
	mown = 0
	poured = 0
	_asked = asked
	_pays = true
	_owed = roundi(int(_row["most"]) * (1.0 if asked else BY_CLOCK) * ChallengeDials.f("mobs.light_crowd"))
	_surges = SURGES
	_returns = RETURN_S
	_left = 0.0


## The rest begins: whoever still stands runs off.
func leave() -> void:
	_escorts = false
	_owed = 0
	_surges = 0
	_returns = 0.0
	light.draw_to(Vector3.ZERO, 0.0)
	light.leave()


## The ball is badly hurt: who is here goes on, nobody else comes.
func no_more() -> void:
	_owed = 0
	_surges = 0
	_returns = 0.0


## Are enough of them round the ball, or still to come, that the fight is not over?
func is_on() -> bool:
	return _surges > 0 or light.near(_ball, NEAR_M) >= STILL_ON


## A part of the crowd heaps up on a shot of the park and shuts its pay. The ball can always roll through.
# quirk: unused: the lit shots of a park ask for it, and they come with the park tables
func shut_shot(at: Vector3) -> void:
	light.draw_to(at, SHUT_SHARE)


# quirk: unused: the lit shots of a park ask for it, and they come with the park tables
func open_shots() -> void:
	light.draw_to(Vector3.ZERO, 0.0)


# quirk: unused: the lit shots of a park ask for it, and they come with the park tables
func shot_shut(at: Vector3, radius: float) -> bool:
	return light.alive() > 0 and light.pile_at(at, radius).x >= SHUTS


## A blast, a slam, any blow with a middle and a reach.
func struck(at: Vector3, radius: float) -> void:
	if light.alive() > 0:
		var _fell := light.blast(at, radius, Vector3.UP * 4.0)


## A stretch a shot of the player's flew: the first `most` it meets fall. Answers how many.
func shot(from: Vector3, to: Vector3, wide: float, most: int) -> int:
	return light.shot(from, to, wide, most) if light.alive() > 0 else 0


## Told every step what else goes on: `beacon`, the ball fights a Warden there. `held`, something else has its own rule for
## the crowd. A gate, a flight or another fight sends everybody off, also the last few.
func mind(beacon: bool, held: bool) -> void:
	escort(beacon)
	if held and not beacon:
		leave()


## The ball fights a Warden at its beacon: a few come and keep coming.
func escort(on: bool) -> void:
	if on == _escorts:
		return
	_escorts = on
	_pays = _pays and not on
	_owed = 0
	_surges = 0
	_returns = 0.0
	_left = 0.0


func step(delta: float, ball: Vector3, speed: Vector3) -> void:
	_clock += delta
	_ball = ball
	_left -= delta
	if _escorts:
		if _left <= 0.0 and light.alive() < ESCORT and ChallengeDials.f("mobs.light_crowd") > 0.0:
			_left = ESCORT_S
			var _came := _pour(ESCORT_SURGE)
	elif _surges > 0 and _left <= 0.0:
		_left = SURGE_S
		var came := _pour(ceili(float(_owed) / _surges))
		_owed -= came
		_surges -= 1
	elif _returns > 0.0 and _owed > 0 and _left <= 0.0:
		_left = SURGE_S
		_owed -= _pour(_owed)
	_returns -= delta
	_look -= delta
	if _look <= 0.0:
		_look = STRAY_S
		var pace := Vector2(speed.x, speed.z).length()
		if _returns > 0.0:
			_back_in(light.take_strays(ball, STRAY_M, speed, BEHIND_M if pace > OUTRUN_MPS else INF))
	if light.alive() > 0:
		for thrown: Node3D in EnemyBase.knocked_candidates():
			var flight: Vector3 = (thrown as CharacterBody3D).velocity if thrown is CharacterBody3D else Vector3.ZERO
			if flight.length() >= WRECK_MPS:
				var _fell := light.run_over(thrown.global_position, flight)
	light.step(delta, ball, speed)
	if _wants_nip:
		_wants_nip = false
		if _clock - _nipped >= NIP_S and Vector2(speed.x, speed.z).length() < SLOW_MPS:
			_nipped = _clock
			nips += 1
			if nip.is_valid():
				nip.call(NIP_HEALTH, ball)


# They are sent once more, and count as sent once.
func _back_in(count: int) -> void:
	_owed += count
	poured -= count
	if count > 0 and came_in.is_valid():
		came_in.call(-count)


func _pour(count: int) -> int:
	if _row.is_empty() or count <= 0:
		return 0
	var gate := _gate_now()
	if not gate.is_finite():
		return 0
	var way := _ball - gate
	var across := Vector3(-way.z, 0.0, way.x).normalized() * LINE_M
	var came := light.pour(gate, count, _row["kind"], across)
	poured += came
	if came_in.is_valid():
		came_in.call(came)
	return came


# A fresh place in the ball's way. Without one, the gate nearest to the ball that is not on top of it, or else the
# farthest there is, set back out of its way.
func _gate_now() -> Vector3:
	if way_in.is_valid():
		var fresh: Vector3 = way_in.call()
		if fresh.is_finite():
			return fresh
	var best := Vector3.INF
	var far := Vector3.INF
	for gate in _gates:
		var off := _flat(gate - _ball).length()
		if off >= GAP_M and (not best.is_finite() or off < _flat(best - _ball).length()):
			best = gate
		if not far.is_finite() or off > _flat(far - _ball).length():
			far = gate
	if best.is_finite() or not far.is_finite():
		return best
	var out := _flat(far - _ball)
	var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
	var spot := _ball + dir * GAP_M
	return _ground.call(&"drop_point", spot.x, spot.z, 0.0)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _on_mown(at: Vector3, count: int, _pace: float) -> void:
	mown += count
	_unpaid += count
	if not _pays:
		_unpaid = 0
	var price := CALLED_PAY if _asked else CLOCK_PAY
	@warning_ignore("integer_division")
	var cogs := _unpaid / price
	if cogs > 0:
		_unpaid -= cogs * price
		if pay.is_valid():
			pay.call(at, cogs)
	if fell.is_valid():
		fell.call(at, count)


func _on_touched(_at: Vector3, count: int) -> void:
	_wants_nip = _wants_nip or count >= NIP_FROM


## The far figure of a machine as one mesh, made small. Its feet stand at 0.
static func figure(kind: String, size: float) -> ArrayMesh:
	var scene := (load(MACHINES % kind) as PackedScene).instantiate()
	var tool := SurfaceTool.new()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			tool.append_from(part.mesh, i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3.ZERO))
	scene.free()
	return tool.commit()
