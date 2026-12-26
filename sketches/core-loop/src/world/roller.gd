extends RefCounted

# One heavy drum rolling down a channel: a pipe pig, a surge tank. It has no body, so it is never a wall: whatever
# way the ball meets it, the drum is knocked on ahead and the ball keeps its way. It bowls over the enemies it rolls into.

const Route := preload("res://src/world/route.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")

enum { RESTING, ROLLING, SINKING, SPENT }

const GRAVITY := 22.0
const BOUNCE := 0.3
const HOLD := 1.4
const AXLE_EASE := 3.0
const SINK_DRAG := 2.2
const SINK_S := 1.6

const BALL_M := 1.0
const KICK_GAIN := 1.25
const KICK_MORE := 5.0
const KICK_LIFT := 3.0
const KICK_GAP_S := 0.35
const HIT_MPS := 7.0
const HIT_MORE_M := 1.4


# Where drums roll: a line and its half width at each point, from [x, z, half width] rows.
class Channel:
	var line: Route
	var halves := PackedFloat32Array()

	func _init(run: Array) -> void:
		var flat := PackedVector2Array()
		for p in run:
			flat.append(Vector2(p[0], p[1]))
			halves.append(float(p[2]))
		line = Route.new(flat)

	func half_at(m: float) -> float:
		for i in range(1, line.lengths.size()):
			if m < line.lengths[i]:
				return lerpf(halves[i - 1], halves[i], inverse_lerp(line.lengths[i - 1], line.lengths[i], m))
		return halves[halves.size() - 1]


var phase := SPENT
var at := Vector3.ZERO
var velocity := Vector3.ZERO
var axle := Vector3.RIGHT
var turn := 0.0
var age := 0.0
# From -1 to 1 across the channel: the lane it is drawn to.
var lane := 0.0
var view: Node3D

var radius := 1.0
var pace := 17.0
var fastest := 34.0
var ease_in := 1.1
var damage := 60.0
var toss := 15.0
# The turn that lays the model's own long axis on Z.
var model_turn := Basis.IDENTITY

var _kick_wait := 0.0
var _struck := {}


func roll(from: Vector3, with: Vector3) -> void:
	phase = ROLLING
	at = from
	velocity = with
	age = 0.0
	_struck.clear()


# Drawn to its lane, up to its pace and down where the floor drops away. Standing water and the channel's end take it.
func step(channel: Channel, ground, delta: float) -> void:
	if phase != ROLLING and phase != SINKING:
		return
	age += delta
	_kick_wait -= delta
	var here := channel.line.project(Vector2(at.x, at.z)).x
	var along := channel.line.tangent(here)
	var across := Vector2(-along.y, along.x)
	var flat := Vector2(velocity.x, velocity.z)
	if phase == ROLLING:
		var off := (Vector2(at.x, at.z) - channel.line.at(here)).dot(across) - lane * channel.half_at(here)
		var side := flat.dot(across)
		var speed := flat.dot(along)
		speed += (pace - speed) * (1.0 - exp(-ease_in * delta))
		side += (-off * HOLD - side * 2.0) * minf(1.0, 2.0 * delta)
		flat = along * speed + across * side
	else:
		flat *= exp(-SINK_DRAG * delta)
	velocity = Vector3(flat.x, velocity.y - GRAVITY * delta, flat.y)
	at += velocity * delta
	var floor_y: float = ground.height(at.x, at.z) + radius
	if phase == SINKING:
		floor_y -= age / SINK_S * radius * 2.2
	var landed := at.y < floor_y
	if landed:
		at.y = floor_y
		velocity.y = -velocity.y * BOUNCE if velocity.y < -3.0 else 0.0
	if flat.length() > 0.5:
		var level := Vector3(flat.y, 0.0, -flat.x).normalized()
		axle = axle.lerp(level if level.dot(axle) >= 0.0 else -level, 1.0 - exp(-AXLE_EASE * delta)).normalized()
	# Forward is a positive turn only while the axle points to the left of the way.
	turn = fposmod(turn + Vector3(flat.x, 0.0, flat.y).dot(axle.cross(Vector3.UP)) / radius * delta, TAU)
	if phase == SINKING:
		if age > SINK_S:
			phase = SPENT
	elif here >= channel.line.total - 1.0 or (landed and ground.material_at(at).get("material", "") == "water"):
		phase = SINKING
		age = 0.0


# True when the ball has just knocked it on.
func meet_ball(ball: Vector3, ball_velocity: Vector3) -> bool:
	var gap := at - ball
	if phase != ROLLING or _kick_wait > 0.0 or gap.length() > radius + BALL_M + 0.3:
		return false
	_kick_wait = KICK_GAP_S
	var out := Vector3(gap.x, 0.0, gap.z).normalized()
	var way := Vector3(ball_velocity.x, 0.0, ball_velocity.z)
	var speed := clampf(maxf(way.length(), pace * 0.6) * KICK_GAIN + KICK_MORE, pace, fastest)
	velocity = (way.normalized() + out * 0.8).normalized() * speed + Vector3.UP * KICK_LIFT
	_struck.clear()
	return true


func meet_enemies(tree: SceneTree, source: String) -> int:
	if phase != ROLLING or Vector2(velocity.x, velocity.z).length() < HIT_MPS:
		return 0
	var foot := at - Vector3.UP * radius
	var reach := radius + HIT_MORE_M
	if not _anybody_near(tree, foot, reach):
		return 0
	return HazardHits.strike(tree, func(feet: Vector3) -> bool: return Vector2(feet.x - foot.x, feet.z - foot.z).length() < reach and absf(feet.y - foot.y) < reach,
		source, damage, toss, _struck, func(_feet: Vector3) -> Vector3: return velocity.normalized() + Vector3.UP * 0.6)


# Nearly always nobody is. The long questions are for those it could reach.
static func _anybody_near(tree: SceneTree, foot: Vector3, reach: float) -> bool:
	for enemy: Node3D in tree.get_nodes_in_group("enemy"):
		var stands := enemy.global_position
		if Vector2(stands.x - foot.x, stands.z - foot.z).length() < reach:
			return true
	return false


func show() -> void:
	if view == null:
		return
	view.visible = phase != SPENT
	view.transform = Transform3D(Basis(axle, turn) * Basis(Vector3.UP.cross(axle), Vector3.UP, axle) * model_turn, at)
