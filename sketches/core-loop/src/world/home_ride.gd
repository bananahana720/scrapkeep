extends Node3D

# The ride home of a park. When its Warden is beaten, one of the park's own lifts throws the ball far out. A ball that
# rests on the lift or slams onto it is thrown, one that rolls across is not.
# A chute stands where the throw comes down and takes the ball along with all its speed; a high bank turns it round, and
# from there it goes straight home, over the edges of the benches, down to something big that bursts.
# Lamps on poles stand in pairs over that way. Each pair the ball passes between while it burns pays at once, and behind
# the ball they go out one after another. Whoever passes enough of them gets a find when it has grown quiet, whoever
# passes all of them a better one. Machines stand where the ball comes down, and nobody strikes while the ride lasts.
# Nobody has to take it: the gates stand open as ever, and leaving the way ends nothing but the lamps left behind.
# The lamps stand there from the start of the park. Chute, bank and ramps would be in the way of a ball that comes by,
# so they rise while the ball is in the throw and sink again after the ride. Nothing here steers or slows the ball: the lift
# throws, as it does elsewhere, and the rest is ground. After Continue the lift waits again until the ride was taken once.
#
# The rows are kept out of the parks' layout files because an edit there makes their baked maps stale.
#   lift      the id of the park's lift
#   slide     the chute: foot, where it is level; level, its height there; tail_m, how far it runs on level; way;
#             radius and deg of its bend; lead_m, the straight above it; half_m, half its width
#   wall      the bank, see ride_bank.gd
#   kicks     where the ramps end, each at the edge of a bench
#   road      x, z of the way from the end of the bank to where it is over
#   lamps     at; wide: how far to each side a pole stands; on_wall: it stands on the bank
#   burst     the big things at the end, side by side across the way. They come while the ball flies, far off and out of
#             the player's sight. Before that they would stand in the way to the Warden
#   dark_mps  how fast the lamps go out, after head_s from the landing
#   calm_s    how long it is quiet after the last lamp before the find is paid
#   crew      at: the lamp that calls it, stand: where, kinds: who
#   finds     share: how many lamps of all, rarities: what then is paid; the best one reached pays
const PackMuster := preload("res://src/combat/pack_muster.gd")
const RideBank := preload("res://src/world/ride_bank.gd")
const RideLamp := preload("res://src/world/ride_lamp.gd")
const RisenGround := preload("res://src/world/risen_ground.gd")
const Route := preload("res://src/world/route.gd")
const SweptDeck := preload("res://src/world/swept_deck.gd")

const ROWS := {
	"park_pit": {
		"lift": "tipple_lift",
		"slide": {"foot": Vector2(-302.5, -84), "level": -39.92, "tail_m": 14.0, "way": Vector2(-0.717, -0.697), "radius": 50.0, "deg": 45.0,
			"lead_m": 14.0, "half_m": 8.0},
		"wall": {"from": Vector2(-303.8, -86.7), "way": Vector2(-0.717, -0.697), "turn_deg": 188.0, "radius": 22.0, "ease_m": 30.0,
			"lead_m": 20.0, "lead_out_m": 3.0, "foot_m": 2.2, "height_m": 10.0, "lean_m": 2.0},
		"kicks": [Vector2(-306, -26), Vector2(-227, 40), Vector2(-152, 102)],
		"road": [Vector2(-306, -26), Vector2(-227, 40), Vector2(-152, 102), Vector2(-82, 156), Vector2(-40, 194)],
		"lamps": [{"at": Vector2(-288, -70), "wide": 13.0, "top": -18.0}, {"at": Vector2(-370, -102), "wide": 12.0, "on_wall": true}, {"at": Vector2(-306, -26), "wide": 17.0},
			{"at": Vector2(-227, 40), "wide": 19.0}, {"at": Vector2(-152, 102), "wide": 20.0}, {"at": Vector2(-82, 156), "wide": 25.0}],
		"burst": {"id": "ride_haul_truck", "at": [Vector2(-73.4, 144), Vector2(-82.6, 156), Vector2(-91.8, 168)], "yaw_deg": -38.0, "model": "park/props/pit/haul_truck_b", "finish": "ride_truck", "size": Vector3(9.6, 9.0, 13.4)},
		"head_s": 4.0, "dark_mps": 22.0, "cogs": 32, "calm_s": 2.5,
		"crew": [
			{"at": 2, "stand": Vector2(-160, 95), "kinds": ["lamp_swarm", "lamp_swarm", "lamp_swarm"]},
			{"at": 4, "stand": Vector2(-56, 168), "kinds": ["lamp_swarm", "lamp_swarm", "lamp_swarm", "lamp_swarm"]},
		],
		"finds": [{"share": 0.5, "rarities": ["uncommon"]}, {"share": 1.0, "rarities": ["rare"]}],
	},
}
# A lamp counts from this far under its foot to this far over it.
const LAMP_BELOW := 14.0
const LAMP_ABOVE := 45.0
const LAND_NEAR := 24.0
const END_NEAR := 12.0
const CREW_SIDE := 3.0
const DROP_UP := 1.0
# So wide the way is cleared round each lamp.
const CLEAR_M := 40.0
# Under this name the ride keeps new crews away.
const HOLDS := "home_ride"
const GATES := "gates"
# The two poles of the lift stand this far from its middle.
const LIFT_WIDE_M := 9.0
# The throw lets go this far before the chute, and is aimed this far off its face: in flight it sinks under its line.
const CATCH_BEFORE_M := 3.0
const CATCH_OFF := 3.5
const KICK_DEG := 12.0
const KICK_M := 14.0
const KICK_HALF_M := 9.0
# A ball that is in no throw and not on the chute for so long has missed the ride. The lift waits again.
const MISSED_S := 1.5
# One piece of the ground rises after the other. The throw takes six seconds.
const RISE_AFTER_S := 0.5
const DUST_M := 13.0
# The ball is this far away when the big things at the end are put there.
const BURST_FAR_M := 120.0
# Whoever looks at their place all the time gets them when the ball passes this lamp, up on the bank: from there they are small.
const BURST_LAST_LAMP := 1

# Under this name the park remembers that the ride was taken.
const TAKEN := "home_ride"
# The throw is past its top when the ball is this far under it.
const TOP_M := 1.0

signal ended(passed: int, of: int)
# Ground and lamps are there. presentation/ride_look.gd draws them.
signal set_up

var _ctx
var _row := {}
var _road: Route
var _lamps: Array[RideLamp] = []
var _grounds: Array[RisenGround] = []
var _wall: RisenGround
var _over_lift := RideLamp.new()
var _lift := Vector3.INF
var _open := false
# The Warden is beaten: it opens as soon as the park's lift is there.
var _due := false
var _rolling := false
var _clock := 0.0
var _calm := -1.0
var _cleared := false
var _missed := 0.0
# The throw is past its top.
var _falls := false
var _top := -INF
var _called := {}
# How many of the big things at the end stand there, and their model, loaded ahead of the throw.
var _bursts := 0
var _burst_model: Resource
var _was := Vector3.INF


static func row_of(park: String) -> Dictionary:
	return ROWS.get(park, {})


func setup(ctx_ref, row: Dictionary) -> void:
	name = "HomeRide"
	top_level = true
	_ctx = ctx_ref
	_row = row
	_road = Route.new(_way())
	_build_ground()
	_burst_model = load("res://assets/models/%s.glb" % row.burst.model)
	for i in row.lamps.size():
		_lamps.append(_hang(row.lamps[i], i))
	add_child(_over_lift)
	set_up.emit()
	_ctx.events.beacon_unsealed.connect(func(_stage: int) -> void: _due = true; open())
	# After Continue the Warden stays beaten and nobody says so again: the gates are simply open.
	_ctx.events.flow_changed.connect(func(state: String) -> void: _due = _due or state == GATES)


# The whole way on the map: down the chute, round the bank and home.
func _way() -> PackedVector2Array:
	var slide: Dictionary = _row.slide
	var out := PackedVector2Array([slide.foot - slide.way.normalized() * _slide_m(), slide.foot])
	for p in RideBank.bend(_row.wall):
		out.append(p)
	out.append_array(PackedVector2Array(_row.road))
	return out


func _slide_m() -> float:
	var a := deg_to_rad(_row.slide.deg)
	return sin(a) * float(_row.slide.radius) + cos(a) * float(_row.slide.lead_m)


func _build_ground() -> void:
	var slide: Dictionary = _row.slide
	_add_deck(slide.foot, slide.way.normalized(), slide.level,
			SweptDeck.bend(0.0, slide.radius, deg_to_rad(slide.deg), slide.lead_m, true, slide.tail_m), slide.half_m, 0.5)
	var wall := RideBank.new()
	wall.build(_row.wall, _ctx.terrain.height)
	_wall = _lay(wall)
	for lip: Vector2 in _row.kicks:
		var way := _road.tangent(_road.project(lip).x)
		var from := lip - way * KICK_M
		_add_deck(from, way, _ctx.terrain.height(from.x, from.y),
				SweptDeck.bend(0.0, KICK_M / sin(deg_to_rad(KICK_DEG)), deg_to_rad(KICK_DEG), 0.0, false), KICK_HALF_M, 1.0)


func _add_deck(from: Vector2, way: Vector2, level: float, profile: PackedVector2Array, half_m: float, back_run: float) -> void:
	var deck := SweptDeck.new()
	deck.build(from, way, level, profile, half_m, back_run, _ctx.terrain.height)
	_lay(deck)


func _lay(ground: Node3D) -> RisenGround:
	var risen := RisenGround.new()
	add_child(risen)
	risen.hold(ground, _ctx.player.shown_position)
	_grounds.append(risen)
	risen.stirred.connect(func(places: Array[Vector3]) -> void:
		_ctx.events.world_fact.emit("lift_weighed", places[places.size() / 2])
		_dust(places))
	risen.stood.connect(func(at: Vector3) -> void:
		_ctx.events.world_fact.emit("lift_weighed", at)
		_dust(risen.feet()))
	return risen


func _dust(places: Array[Vector3]) -> void:
	for at in places:
		_ctx.root.world.steam_cloud(_ground(Vector2(at.x, at.z)), DUST_M)


# One at a time, and only where nobody sees it appear. They give way to any ball from the start.
func _bring_burst(ball: Vector3) -> void:
	var burst: Dictionary = _row.burst
	if not _cleared or _bursts >= burst.at.size() or Vector2(ball.x, ball.z).distance_to(burst.at[_bursts]) < BURST_FAR_M:
		return
	var at: Vector3 = _ground(burst.at[_bursts]) + Vector3.UP * burst.size.y * 0.5
	var late := _rolling and _road.project(Vector2(ball.x, ball.z)).x > _lamps[BURST_LAST_LAMP].along_m
	if not late and _seen(at, burst.size):
		return
	var id := "%s_%d" % [burst.id, _bursts]
	_ctx.destructibles.add_piece({"id": id, "tier": 4, "family": "scrap", "dust_kind": "iron", "size": burst.size, "yaw_deg": burst.yaw_deg,
		"at": at, "model": burst.model, "finish": burst.finish})
	_ctx.destructibles.loosen(id, true)
	_bursts += 1


# Would something of this size be in the picture there, with nothing solid before it?
func _seen(at: Vector3, size: Vector3) -> bool:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return false
	var reach := size.length() * 0.5
	if eye.get_frustum().any(func(side: Plane) -> bool: return side.distance_to(at) > reach):
		return false
	var space := get_world_3d().direct_space_state
	var aside := eye.global_basis.x * maxf(size.x, size.z) * 0.5
	var up := Vector3.UP * size.y * 0.5
	return [at, at + up, at + up + aside, at + up - aside, at + aside, at - aside].any(func(point: Vector3) -> bool:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye.global_position, point, 1)).is_empty())


func _hang(row: Dictionary, i: int) -> RideLamp:
	var along := _road.project(row.at).x
	var lamp := RideLamp.new()
	add_child(lamp)
	var foot := _ground(row.at)
	if row.has("on_wall"):
		foot.y += float(_row.wall.height_m)
	lamp.setup(i, foot, _road.tangent(along), along, row, _ctx.destructibles, _ctx.terrain.height)
	return lamp


func open() -> void:
	if _open or _ctx.root.get("world") == null:
		return
	if _ctx.given.taken(TAKEN):
		_due = false
		return
	_lift = _ctx.root.world.aim_lift(String(_row.lift), catch_at(), _flat(_row.slide.way.normalized()))
	_open = _lift != Vector3.INF
	if not _open:
		return
	_due = false
	_over_lift.setup(_lamps.size(), _lift, _row.slide.way.normalized(), 0.0, {"wide": LIFT_WIDE_M}, _ctx.destructibles, _ctx.terrain.height)
	_over_lift.light(RideLamp.WAITS)
	_show()


# Where the throw lets go: before the chute, on the line of its upper end.
func catch_at() -> Vector3:
	var slide: Dictionary = _row.slide
	var a := deg_to_rad(slide.deg)
	var lead := float(slide.lead_m) + CATCH_BEFORE_M
	var at: Vector2 = slide.foot + slide.way.normalized() * (-sin(a) * float(slide.radius) - cos(a) * lead + sin(a) * CATCH_OFF)
	return Vector3(at.x, float(slide.level) + (1.0 - cos(a)) * float(slide.radius) + sin(a) * lead + cos(a) * CATCH_OFF, at.y)


# Is the lift still waiting for a ball?
func waits() -> bool:
	return _open and not _rolling


func rolling() -> bool:
	return _rolling


# What presentation/ride_look.gd draws.
func grounds() -> Array[RisenGround]:
	return _grounds


func all_lamps() -> Array[RideLamp]:
	var out := _lamps.duplicate()
	out.append(_over_lift)
	return out


# From the throw until the find is paid. Meanwhile no other goal calls the player.
func under_way() -> bool:
	return _open and _cleared


func speed() -> float:
	return _ctx.player.body().linear_velocity.length()


func lift_at() -> Vector3:
	return _lift


func passed() -> int:
	return _lamps.filter(func(lamp: RideLamp) -> bool: return lamp.taken).size()


func lamps() -> int:
	return _lamps.size()


func lamp_at(i: int) -> Vector3:
	return _ground(_row.lamps[i].at)


# The lamp to make for now, from the top of the throw on. INF when none burns any more, or the ball still climbs.
func next_at() -> Vector3:
	var i := _next()
	return _lamps[i].head_at() if (_rolling or _falls) and i >= 0 else Vector3.INF


func end_at() -> Vector3:
	return _ground(_road.at(_road.total))


# A point on the way this far ahead of a ball, for whoever wants to follow it.
func ahead_of(ball: Vector3, metres: float) -> Vector3:
	return _ground(_road.at(_road.project(Vector2(ball.x, ball.z)).x + metres))


func _physics_process(delta: float) -> void:
	if _due:
		open()
	if not _open:
		return
	var ball: Vector3 = _ctx.player.shown_position()
	_bring_burst(ball)
	if not _rolling:
		_watch_throw(ball, delta)
		_show()
		return
	_clock += delta
	if _calm >= 0.0:
		_calm += delta
		if _calm >= float(_row.calm_s):
			_finish(ball)
		return
	var dark := dark_m()
	for i in _lamps.size():
		var lamp := _lamps[i]
		if not lamp.taken and lamp.along_m > dark and _was.is_finite() and lamp.crossed(_was, ball, LAMP_BELOW, LAMP_ABOVE):
			_pass(i)
	_was = ball
	_show()
	if _lamps[-1].taken or dark > _lamps[-1].along_m or Vector2(ball.x, ball.z).distance_to(_road.at(_road.total)) < END_NEAR:
		_calm = 0.0


func _watch_throw(ball: Vector3, delta: float) -> void:
	if ball.distance_to(catch_at()) < LAND_NEAR:
		_start(ball)
	elif _ctx.root.world.carries_ball():
		_missed = 0.0
		if not _cleared:
			_clear_road()
		_top = maxf(_top, ball.y)
		_falls = _falls or ball.y < _top - TOP_M
	elif _cleared:
		_missed += delta
		if _missed > MISSED_S:
			_hold(false)


# How far down the way the lamps are out.
func dark_m() -> float:
	return (_clock - float(_row.head_s)) * float(_row.dark_mps)


# Whoever stands on the way when the ball is thrown goes off, and no more come until the ride is over: something heavy
# there would stop the ball.
func _clear_road() -> void:
	_hold(true)
	if _ctx.flow.gate != null and _ctx.flow.gate.has_method("send_off"):
		for i in _lamps.size():
			_ctx.flow.gate.send_off(lamp_at(i), CLEAR_M)


func _hold(on: bool) -> void:
	_cleared = on
	_falls = false
	_top = -INF
	_ctx.root.world.director.hold_crews(HOLDS, on)
	_ctx.root.world.activities.hush_signs(on)
	for i in _grounds.size():
		if on:
			_grounds[i].rise(RISE_AFTER_S * i)
		else:
			_grounds[i].sink()


func _exit_tree() -> void:
	if _cleared:
		_hold(false)


func _start(ball: Vector3) -> void:
	_rolling = true
	_was = ball
	if not _cleared:
		_clear_road()
	# The way belongs to the player: machines on it can be hit, and nobody strikes until the ride is over.
	if _ctx.spawner.has_method("hold_blows_while"):
		_ctx.spawner.hold_blows_while(rolling)
	_ctx.root.world.aim_lift(String(_row.lift), Vector3.ZERO, Vector3.ZERO)
	_over_lift.light(RideLamp.OUT)


func _pass(i: int) -> void:
	_lamps[i].taken = true
	_ctx.run.add_cogs(int(_row.cogs))
	_ctx.root.world.activities.cheer(_lamps[i].head_at())
	for group in _row.crew:
		if int(group.at) <= i and not _called.has(group.at):
			_called[group.at] = true
			_call_crew(group)


func _call_crew(group: Dictionary) -> void:
	if not _ctx.can_spawn():
		return
	var side := _road.tangent(_road.project(group.stand).x).orthogonal()
	var kinds: Array = group.kinds
	for k in kinds.size():
		var spot: Vector2 = group.stand + side * CREW_SIDE * (float(k) - (kinds.size() - 1) * 0.5)
		PackMuster.send(_ctx.spawner, {"kind": kinds[k]}, _ctx.terrain.drop_point(spot.x, spot.y, DROP_UP))


func _finish(ball: Vector3) -> void:
	_open = false
	_rolling = false
	_ctx.given.take(TAKEN)
	_hold(false)
	for lamp in _lamps:
		lamp.light(RideLamp.OUT)
	var best := {}
	for find in _row.finds:
		if passed() >= ceili(float(find.share) * lamps()):
			best = find
	if not best.is_empty():
		_ctx.root.world.activities.pay_find("home_ride", ball, best.rarities)
	ended.emit(passed(), lamps())


func _next() -> int:
	var dark := dark_m() if _rolling else -1.0
	for i in _lamps.size():
		if not _lamps[i].taken and _lamps[i].along_m > dark:
			return i
	return -1


func _show() -> void:
	var dark := dark_m() if _rolling else -1.0
	var next := _next()
	for i in _lamps.size():
		var burns := not _lamps[i].taken and _lamps[i].along_m > dark
		_lamps[i].visible = not _row.lamps[i].has("on_wall") or _wall.stands()
		# Amber is the goal. Before the throw that is the gates, and the ride only waits.
		_lamps[i].light(RideLamp.NEXT if i == next and _cleared else (RideLamp.WAITS if burns else RideLamp.OUT))


func _ground(at: Vector2) -> Vector3:
	return Vector3(at.x, _ctx.terrain.height(at.x, at.y), at.y)


static func _flat(way: Vector2) -> Vector3:
	return Vector3(way.x, 0.0, way.y)
