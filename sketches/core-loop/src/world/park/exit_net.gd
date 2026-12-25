extends RefCounted
# The net under a park's way out. After the win a ball that has its card and lies still past the arches leaves from there,
# whatever holds it, so no pocket behind an arch can keep a player. A park switches it on with a row here. The arches come
# from the park's own gate slots. It never pushes or slows a ball.

# reach_m: how far to either side of the middle arch the way out counts.
const ROWS := {
	"park_dam": {"reach_m": 102.0},
	"park_flume": {"reach_m": 79.0},
	"park_pit": {"reach_m": 100.0},
}

# Lying still means staying this close to one spot, so a ball that shivers or rocks in a corner counts too.
const SPOT_M := 2.0
const STILL_S := 4.0
const VEIL_S := 0.8

# How far the picture is covered before the ball goes, 0 to 1.
var veil := 0.0
var _middle: Vector3
var _way: Vector3
var _reach_m: float
var _still_s := 0.0
var _spot := Vector3.INF


func _init(row: Dictionary, slots: Array) -> void:
	var middle: Vector2 = (slots[0]["at"] + slots[-1]["at"]) * 0.5
	_middle = Vector3(middle.x, 0.0, middle.y)
	_way = slots[0]["facing"]
	_reach_m = float(row["reach_m"])


# One tick of a ball with its card. True once, when it leaves from where it lies.
func step(delta: float, player) -> bool:
	var at: Vector3 = player.ball_position()
	var moves := false
	if at.distance_to(_spot) > SPOT_M:
		_spot = at
		moves = true
	var at_exit := past_arches(at, _middle, _way) >= 0.0 and absf((at - _middle).dot(_way.cross(Vector3.UP))) <= _reach_m
	if not at_exit or moves or player.is_frozen() or not lets_go(player, _way):
		_still_s = 0.0
	else:
		_still_s += delta
	veil = smoothstep(STILL_S - VEIL_S, STILL_S, _still_s)
	return _still_s >= STILL_S


# Which way a ball leaves that lay still: where its player looks. `flies` is a park that shows the flight, and there a look
# back into the park would throw it back through the arches, so it takes the way out.
func leaves_along(player, flies: bool) -> Vector3:
	var looks: Vector3 = -player.view_basis().z
	looks = Vector3(looks.x, 0.0, looks.z).normalized()
	return _way if flies and looks.dot(_way) < 0.0 else looks


# How many metres the ball's middle is past the arches' line, below 0 while it is still before them. `arch` is any point on
# that line and `facing` the level way the arches lead: offers[0]["at"] and offers[0]["facing"], or a park's gate slot.
static func past_arches(ball: Vector3, arch: Vector3, facing: Vector3) -> float:
	return (ball - arch).dot(facing)


# Whether the player steers nowhere or the way out. Every other way is the player's own.
static func lets_go(player, way: Vector3) -> bool:
	var held: Vector3 = player.held_heading()
	return held.length() <= 0.15 or held.dot(way) >= held.length() * 0.7
