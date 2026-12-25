extends Node3D

# The ride home of a park. When its Warden is beaten, one of the park's own lifts throws the ball up to a road the way
# in never used. A ball that rests on the lift or slams onto it is thrown, one that rolls across is not.
# Lamps hang over that road. Each one the ball passes while it burns pays at once, and behind the ball they go out one
# after another, from the top down. Whoever passes enough of them gets a find at the end, whoever passes all of them a
# better one. Machines stand on the road where a row says so, and nobody strikes while the ride lasts.
# Nobody has to take it: the gates stand open as ever, and leaving the road ends nothing but the lamps left behind.
# It has no body and never touches the ball; only the lift throws, as it does elsewhere. Nothing here is saved.
#
# The rows are kept out of the parks' layout files because an edit there makes their baked maps stale.
#   lift      the id of the park's lift, and to and heading: where it throws and which way the ball then rolls
#   road      x, z of the road, downhill, to where the finds are paid
#   lamps     how many hang over it, evenly
#   dark_mps  how fast they go out, after head_s from the landing
#   crew      at: the lamp that calls it, ahead: how many lamps further it stands, kinds: who
#   finds     share: how many lamps of all, rarities: what then is paid; the best one reached pays
const EventView := preload("res://src/world/event_view.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Palette := preload("res://src/core/palette.gd")
const Route := preload("res://src/world/route.gd")

const ROWS := {
	"park_pit": {
		"lift": "tipple_lift", "to": Vector2(-338.0, -60.0), "heading": Vector2(0.0, 1.0),
		"road": [Vector2(-338, -60), Vector2(-338, 146), Vector2(-262, 160), Vector2(-262, 306), Vector2(-188, 306),
			Vector2(-188, 186), Vector2(-150, 186), Vector2(-122, 196), Vector2(-112, 222), Vector2(-106, 262), Vector2(-80, 298), Vector2(-34, 312)],
		"lamps": 16, "head_s": 3.0, "dark_mps": 15.0, "cogs": 12,
		"crew": [
			{"at": 1, "ahead": 2, "kinds": ["lamp_swarm", "lamp_swarm"]},
			{"at": 4, "ahead": 2, "kinds": ["lamp_swarm", "lamp_swarm"]},
			{"at": 7, "ahead": 2, "kinds": ["lamp_swarm", "lamp_swarm", "lamp_swarm"]},
			{"at": 10, "ahead": 2, "kinds": ["lamp_swarm", "lamp_swarm", "lamp_swarm"]},
		],
		"finds": [{"share": 0.5, "rarities": ["uncommon"]}, {"share": 1.0, "rarities": ["rare"]}],
	},
}
const LAMP_REACH := 7.5
const LAMP_UP := 9.0
const FIRST_M := 40.0
const LAND_UP := 1.5
const LAND_NEAR := 24.0
const END_NEAR := 12.0
const CREW_SIDE := 3.0
const DROP_UP := 1.0
# So wide the road is cleared round each lamp.
const CLEAR_M := 40.0
# Under this name the ride keeps new crews away.
const HOLDS := "home_ride"
# The ring lies this far over the plate.
const OVER_LIFT := 3.0

signal ended(passed: int, of: int)

var _ctx
var _row := {}
var _road: Route
var _at: Array[Vector3] = []
var _along := PackedFloat32Array()
var _seen: Array[bool] = []
var _views: Array[MeshInstance3D] = []
var _over_lift: MeshInstance3D
var _lift := Vector3.INF
var _open := false
var _rolling := false
var _clock := 0.0
var _cleared := false
var _called := {}


static func row_of(park: String) -> Dictionary:
	return ROWS.get(park, {})


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "HomeRide"
	top_level = true
	_ctx = ctx_ref
	_row = row
	_road = Route.new(PackedVector2Array(row.road))
	var count: int = row.lamps
	for i in count:
		var d := lerpf(FIRST_M, _road.total - END_NEAR, float(i) / float(count - 1))
		_along.append(d)
		_at.append(_ground(_road.at(d)))
		_seen.append(false)
		if draw:
			_views.append(_ring(_at[i], _road.tangent(d)))
	_ctx.events.beacon_unsealed.connect(func(_stage: int): open())


func open() -> void:
	if _open or _ctx.root.get("world") == null:
		return
	var land := _ground(row_to()) + Vector3.UP * LAND_UP
	var way: Vector2 = _row.heading
	_lift = _ctx.root.world.aim_lift(String(_row.lift), land, Vector3(way.x, 0.0, way.y))
	_open = _lift != Vector3.INF
	if _open and not _views.is_empty():
		_over_lift = _ring(_lift, way)
		_over_lift.position = _lift + Vector3.UP * OVER_LIFT
		_over_lift.basis = Basis.IDENTITY
		_light(_over_lift, true)
		_over_lift.visible = true
		_show()


func row_to() -> Vector2:
	return _row.to


# Is the lift still waiting for a ball?
func waits() -> bool:
	return _open and not _rolling


func rolling() -> bool:
	return _rolling


func lift_at() -> Vector3:
	return _lift


func passed() -> int:
	return _seen.count(true)


func lamps() -> int:
	return _seen.size()


func lamp_at(i: int) -> Vector3:
	return _at[i]


func end_at() -> Vector3:
	return _ground(_road.at(_road.total))


# A point on the road this far ahead of a ball, for whoever wants to follow it.
func ahead_of(ball: Vector3, metres: float) -> Vector3:
	return _ground(_road.at(_road.project(Vector2(ball.x, ball.z)).x + metres))


func _physics_process(delta: float) -> void:
	if not _open:
		return
	var ball: Vector3 = _ctx.player.shown_position()
	if not _rolling:
		if _ctx.root.world.carries_ball() and not _cleared:
			_clear_road()
		if ball.distance_to(_ground(row_to())) < LAND_NEAR:
			_start()
		return
	_clock += delta
	var dark := dark_m()
	for i in _at.size():
		if not _seen[i] and _along[i] > dark and Vector2(ball.x - _at[i].x, ball.z - _at[i].z).length() < LAMP_REACH \
				and absf(ball.y - _at[i].y) < LAMP_UP:
			_pass(i)
	_show()
	var here := Vector2(ball.x, ball.z)
	if here.distance_to(_road.at(_road.total)) < END_NEAR or dark > _along[_along.size() - 1]:
		_finish(ball)


# How far down the road the lamps are out.
func dark_m() -> float:
	return (_clock - float(_row.head_s)) * float(_row.dark_mps)


# Whoever stands on the road when the ball is thrown goes off, and no more come until the ride is over: something heavy
# there would stop the ball.
func _clear_road() -> void:
	_cleared = true
	_ctx.root.world.director.hold_crews(HOLDS, true)
	if _ctx.flow.gate != null and _ctx.flow.gate.has_method("send_off"):
		for at in _at:
			_ctx.flow.gate.send_off(at, CLEAR_M)


func _exit_tree() -> void:
	if _cleared and _open:
		_ctx.root.world.director.hold_crews(HOLDS, false)


func _start() -> void:
	_rolling = true
	# The road belongs to the player: machines on it can be hit, and nobody strikes until the ride is over.
	if _ctx.spawner.has_method("hold_blows_while"):
		_ctx.spawner.hold_blows_while(rolling)
	_ctx.root.world.aim_lift(String(_row.lift), Vector3.ZERO, Vector3.ZERO)
	if _over_lift != null:
		_over_lift.visible = false


func _pass(i: int) -> void:
	_seen[i] = true
	_ctx.run.add_cogs(int(_row.cogs))
	_ctx.root.world.activities.cheer(_at[i] + Vector3.UP * 2.0)
	for group in _row.crew:
		if int(group.at) <= i and not _called.has(group.at):
			_called[group.at] = true
			_call_crew(group, i)


func _call_crew(group: Dictionary, i: int) -> void:
	if not _ctx.can_spawn():
		return
	var stand := mini(i + int(group.ahead), _at.size() - 1)
	var side := _road.tangent(_along[stand]).orthogonal()
	var kinds: Array = group.kinds
	for k in kinds.size():
		var spot := _road.at(_along[stand]) + side * CREW_SIDE * (float(k) - (kinds.size() - 1) * 0.5)
		PackMuster.send(_ctx.spawner, {"kind": kinds[k]}, _ctx.terrain.drop_point(spot.x, spot.y, DROP_UP))


func _finish(ball: Vector3) -> void:
	_open = false
	_rolling = false
	_ctx.root.world.director.hold_crews(HOLDS, false)
	for view in _views:
		view.visible = false
	var best := {}
	for find in _row.finds:
		if passed() >= ceili(float(find.share) * lamps()):
			best = find
	if not best.is_empty():
		_ctx.root.world.activities.pay_find("home_ride", ball, best.rarities)
	ended.emit(passed(), lamps())


func _show() -> void:
	var dark := dark_m() if _rolling else -1.0
	var next := -1
	for i in _views.size():
		var lit := not _seen[i] and _along[i] > dark
		_views[i].visible = lit
		if lit and next < 0:
			next = i
		_light(_views[i], i == next)


func _light(view: MeshInstance3D, bright: bool) -> void:
	var paint: StandardMaterial3D = view.material_override
	paint.albedo_color = Palette.AMBER if bright else Palette.SAND
	paint.emission_enabled = true
	paint.emission = paint.albedo_color if bright else paint.albedo_color.darkened(0.5)
	paint.emission_energy_multiplier = 1.0


func _ring(at: Vector3, along: Vector2) -> MeshInstance3D:
	var view := EventView.gate_ring(at, along)
	view.visible = false
	add_child(view)
	return view


func _ground(at: Vector2) -> Vector3:
	return Vector3(at.x, _ctx.terrain.height(at.x, at.y), at.y)
