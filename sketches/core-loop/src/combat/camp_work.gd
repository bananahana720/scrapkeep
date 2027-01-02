extends Node3D

# A pack at its nest before it has noticed the ball: somebody at work. One of
# these stands at each nest and moves everybody on its little stage. It lets go
# of them one after the other, the way a nudge goes through a crew.
const Acts := preload("res://src/combat/camp_acts.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Roster := preload("res://src/combat/roster.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const GroundBlot := preload("res://src/combat/ground_blot.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlaceBus := preload("res://src/core/place_bus.gd")

const SOUND := "res://assets/audio/foley/%s.wav"
const DRAWN_M := 170.0
# From here on what is only drawn moves once for each picture, however many steps lie between two.
const STEPPED_M := 45.0
const OVERHEARD_M := 55.0
const LOOK_EVERY_S := 0.1
# What gives the ball away, as a share of the row's own `alert` distance.
const BEHIND := 0.55
const ABOVE := 0.45
const ABOVE_M := 5.0
const QUIET := 0.7
const QUIET_SPEED := 9.0
const LOUD_SPEED := 19.0
const TOUCHING_M := 8.0
const SLAM_M := 40.0
# The start they get, then the turn towards the ball, then they are off.
const START_S := 0.22
const START_UP := 0.42
const TURN_S := 0.5
const TOLD_S := 0.3
const TOLD_MOST_S := 1.1
const FALL := 24.0
# They arrive by crane. From where it sets them down they roll to their places.
const PLACES_S := 0.6
const TIDY_S := 9.0
# A race down a slope keeps the ball company: a little ahead of it, never slower
# than the first number, never faster than the second.
const RUN_SPEED := Vector2(12.0, 46.0)
const RUN_AHEAD_M := 9.0
# They keep ahead of a ball beside their track. One that steers onto it catches them.
const RUN_CLEAR_M := Vector2(5.0, 12.0)
const RUN_PUSH := 24.0
const LEAP_UP := 1.6
const RACE_PAYS := 2
const RACE_KEG_UP := 7.0
const TUMBLE_S := 0.95
const TUMBLE_M := 9.0
const TUMBLE_UP := 1.8
# Falling off a barrel: it wobbles, goes over backwards, and is up again.
const WOBBLE_S := 0.42
const WOBBLE := 0.42
const WOBBLES := 2.0
const SPILL_S := 1.05
const SPILL_M := 2.6
const SPILL_UP := 0.9
# The barrel leaves from under it at this speed, slower and slower.
const KEG_ROLLS := 9.0
const KEG_SLOWS := 1.6
const KEG_TURNS_S := 0.3
const KEG_RADIUS := 0.62
const BLOT_GONE_M := 4.0
# The act can only be taken back in this short while, or somebody would jump.
const UNTIL_S := 0.2
const DROP_OUT := 2.2
const KICK_NEAR_M := 0.7
const REST_M := 0.4

const GROUP := "camp_work"

static var _streams := {}

var _player
var _terrain
var _events: Node
var _pack: Array[Dictionary] = []
var _acts: Array[Dictionary] = []
var _props: Array[Dictionary] = []
var _clock := 0.0
var _look := 0.0
var _picture := -1
var _overheard := false
# A pack sent after the ball only stops for a moment. One that lives here waits.
var _patience := INF
# A row of POSTS: how near the ball may come, and how the scene ends.
var _post := {}
var _left := -1.0
var _sound: AudioStreamPlayer3D
var _run := {}
var _run_speed := 0.0
var _travel := 0.0
var _leap := 0.0


static func _reset() -> void:
	_streams.clear()


# Called with the stage, so that no file is read while the ball rolls.
static func warm() -> void:
	for kind in Roster.ROWS:
		var row: Dictionary = Roster.ROWS[kind].get("work", {})
		if row.has("sound") and not _streams.has(row.sound):
			_streams[row.sound] = load(SOUND % row.sound)


static func clear(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		node.queue_free()


# Puts a freshly delivered pack to work. Null when none of them has a trade, or
# the ball is so near that it would see them arrive.
static func gather(pack: Array, parent: Node3D, player, terrain, events: Node, facing: Vector3, patience := INF, at := Vector2.INF, post := {}) -> Node3D:
	var able := pack.filter(func(enemy) -> bool: return is_instance_valid(enemy) and enemy.can_work())
	if able.is_empty() or not able.any(func(enemy) -> bool: return Roster.row(enemy.kind).has("work")):
		return null
	var node = new()
	node.name = "CampWork"
	node._player = player
	node._terrain = terrain
	node._events = events
	node._patience = patience
	node._post = post
	parent.add_child(node)
	node.add_to_group(GROUP)
	if is_instance_valid(events) and events.has_signal("slammed"):
		events.slammed.connect(node.heard_slam.unbind(2))
	var middle := Vector3.ZERO
	for enemy in able:
		middle += enemy.global_position / able.size()
	if at != Vector2.INF:
		middle = Vector3(at.x, 0.0, at.y)
	node.global_position = Vector3(middle.x, terrain.height(middle.x, middle.z), middle.z)
	node.rotation.y = atan2(-facing.x, -facing.z)
	node._cast(able)
	return node


# Where a scene goes that came down at `middle`. In a lane the ball rolls straight
# at it and hides it, so there it moves to the side, and on past what stands there.
static func beside_the_lane(lanes: Array, middle: Vector2, ball: Vector2) -> Vector2:
	for lane in lanes:
		var way: Vector2 = (lane.to - lane.from).normalized()
		var along: float = (middle - lane.from).dot(way)
		if along < 0.0 or along > lane.from.distance_to(lane.to) or absf((middle - lane.from).cross(way)) >= float(lane.wide):
			continue
		var onward: bool = (middle - ball).dot(way) > 0.0
		for span in lane.taken:
			if along > span[0] and along < span[1]:
				along = span[1] if onward else span[0]
		return lane.from + way * along + lane.aside
	return middle


# A race with a start and an end in the world. The row says who, from where, to
# where, and how far before the start line the ball sets it off.
static func line_up(row: Dictionary, pack: Array, parent: Node3D, player, terrain, events: Node) -> Node3D:
	var way: Vector2 = (row.to - row.from).normalized()
	var node = new()
	node.name = "CampRace"
	node._player = player
	node._terrain = terrain
	node._events = events
	parent.add_child(node)
	node.add_to_group(GROUP)
	node.global_position = Vector3(row.from.x, terrain.height(row.from.x, row.from.y), row.from.y)
	node.rotation.y = atan2(-way.x, -way.y)
	node._run = {"way": Vector3(way.x, 0.0, way.y), "from": node.global_position, "length": row.from.distance_to(row.to), "starts_m": row.starts_m, "on": false}
	var act: Dictionary = Acts.ACTS[row.waits]
	var stage := {"act": act, "at": Vector3.ZERO, "beat": -1, "kind": pack[0].kind, "size": 1.0}
	node._acts.append(stage)
	for i in pack.size():
		node._join(pack[i], stage, act.cast[i % act.cast.size()], false, Vector3.ZERO, 0.0)
	for prop in act.props:
		node._place(prop, stage)
	node._run.act = row.act
	node._add_sound(row.sound)
	node._play(0.0)
	node._move_props()
	return node


func racing() -> bool:
	return _run.get("on", false)


func _race(ball: Vector3, delta: float) -> void:
	var to_ball: Vector3 = ball - _run.from
	var along: float = to_ball.dot(_run.way)
	var pace: float = _player.planar_velocity().dot(_run.way)
	if not _run.on:
		if along > -float(_run.starts_m) and pace > QUIET_SPEED * 0.5:
			_go()
		return
	_leap += delta
	if _leap < PLACES_S * 0.5:
		return
	var aside: float = (to_ball - _run.way * along).slide(Vector3.UP).length()
	var ahead := lerpf(-RUN_AHEAD_M, RUN_AHEAD_M, smoothstep(RUN_CLEAR_M.x, RUN_CLEAR_M.y, aside))
	var want := clampf(pace + (along + ahead - _travel) * 0.8, RUN_SPEED.x, RUN_SPEED.y)
	_run_speed = move_toward(_run_speed, want, RUN_PUSH * delta)
	_travel += _run_speed * delta
	global_position = _run.from + _run.way * _travel
	_run_down(ball)
	if _travel >= float(_run.length):
		var still := _pack.filter(func(hand: Dictionary) -> bool: return is_instance_valid(hand.enemy) and hand.woken < 0.0)
		# Whoever is behind when it ends does not get off, but falls off.
		still.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a.enemy.global_position.dot(_run.way) < b.enemy.global_position.dot(_run.way))
		for i in still.size():
			still[i].tumbles = i == 0
			still[i].enemy.notice("seen")


# A ball that takes the barrel away brings its rider down right in front of it,
# and then meets it like any other machine.
func _run_down(ball: Vector3) -> void:
	var push: Vector3 = _player.planar_velocity()
	if push.length() < QUIET_SPEED:
		return
	for hand in _pack.duplicate():
		if not is_instance_valid(hand.enemy) or hand.woken >= 0.0 or hand.seat >= _props.size() or _props[hand.seat].loose:
			continue
		var keg: Dictionary = _props[hand.seat]
		var gap: Vector3 = keg.view.global_position - ball
		if gap.slide(Vector3.UP).length() > Tuning.RADIUS + KEG_RADIUS * float(keg.size) + 0.2 or absf(gap.y) > 3.0:
			continue
		var enemy = hand.enemy
		enemy.notice("hit")
		_pack.erase(hand)
		var spot: Vector3 = ball + push.normalized() * (Tuning.RADIUS + enemy.radius + 0.3)
		enemy.global_transform = Transform3D(Basis(Vector3.UP, hand.yaw), Vector3(spot.x, _terrain.height(spot.x, spot.z) + enemy.half_height, spot.z))
		enemy.end_work()


func _go() -> void:
	_run.on = true
	_clock = 0.0
	var act: Dictionary = Acts.ACTS[_run.act]
	var stage: Dictionary = _acts[0]
	stage.act = act
	stage.beat = -1
	for i in _pack.size():
		_pack[i].track = act.cast[i % act.cast.size()]
		if is_instance_valid(_pack[i].enemy):
			_pack[i].from = _pack[i].enemy.global_position
	var row := 0
	for prop in _props:
		if prop.row.get("stays", false):
			_set_loose(prop, Vector3.ZERO)
			continue
		prop.keys = act.props[row].keys
		row += 1
	_overheard = true
	_say("pack_work", stage)


# Everybody of one trade plays one act. Who has none joins the first act as its
# second hand, or stands by.
func _cast(able: Array) -> void:
	var trades := {}
	var idle := []
	for enemy in able:
		var row: Dictionary = Roster.row(enemy.kind).get("work", {})
		if row.is_empty() or not Acts.ACTS.has(row.act):
			idle.append(enemy)
		elif trades.has(row.act):
			trades[row.act].append(enemy)
		else:
			trades[row.act] = [enemy]
	var slot := 0
	for act_name in trades:
		var players: Array = trades[act_name]
		var act: Dictionary = Acts.ACTS[act_name]
		while players.size() < act.cast.size() and not idle.is_empty():
			players.append(idle.pop_front())
		var row: Dictionary = Roster.row(players[0].kind).work
		var stage := {"act": act, "at": Vector3(13.0 * (float(slot) - (trades.size() - 1) * 0.5), 0.0, 0.0), "beat": -1, "kind": players[0].kind, "size": _size_for(act, players)}
		_acts.append(stage)
		var tracks := Acts.cast_of(act, players.size())
		for i in players.size():
			var stands := i >= tracks.size()
			_join(players[i], stage, Acts.BYSTANDER if stands else tracks[i], stands,
				Vector3(3.2 * (i - tracks.size()) - 3.0, 0.0, 5.6) if stands else Vector3.ZERO, float(row.alert))
		for prop in act.props:
			_place(prop, stage)
		slot += 1
	for i in idle.size():
		_join(idle[i], _acts[0], Acts.BYSTANDER, true, Vector3(3.4 * i - 4.0, 0.0, 6.4), 32.0)
	_add_sound(Roster.row(_acts[0].kind).work.get("sound", ""))
	_play(0.0)
	_move_props()


# The leader of a pack is bigger than its crew, and so are its tools.
static func _size_for(act: Dictionary, players: Array) -> float:
	if not act.has("built_for"):
		return 1.0
	var tallest := 0.0
	for enemy in players:
		tallest = maxf(tallest, enemy.half_height)
	return tallest / float(act.built_for)


func _add_sound(trade: String) -> void:
	_sound = AudioStreamPlayer3D.new()
	_sound.name = "WorkSound"
	_sound.stream = _streams.get(trade)
	_sound.bus = PlaceBus.LANE
	_sound.volume_db = -12.0
	_sound.unit_size = 30.0
	_sound.max_distance = DRAWN_M
	add_child(_sound)


func _join(enemy: Enemy, stage: Dictionary, track, stands: bool, offset: Vector3, alert: float) -> void:
	_pack.append({"enemy": enemy, "stage": stage, "track": track, "stands": stands, "offset": offset, "alert": alert,
		"cause": "", "tell": INF, "woken": -1.0, "yaw": 0.0, "tumbles": false, "spills": false, "seat": _pack.size(), "from": enemy.global_position,
		"front": enemy.front_yaw(),
		# A body longer than the act was made for keeps its nose out of what it works at.
		"stands_off": Roster.row(enemy.kind).get("work", {}).get("stands_off_m", 0.0)})
	if not stands and not stage.has("lead"):
		stage.lead = _pack[-1]
	enemy.start_work(self)


func _place(prop: Dictionary, stage: Dictionary) -> void:
	var view := MeshInstance3D.new()
	view.name = String(prop.mesh).capitalize()
	view.mesh = PropMeshes.cached_mesh("camp/" + prop.mesh, _build.bind(prop.mesh))
	view.material_override = EnemyModelKit.shared_archetype_material("wreck_shell", {
		"use_vertex_color": true, "metallic": 0.14, "roughness": 0.5, "tex_scale": 0.7})
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = DRAWN_M
	add_child(view)
	_props.append({"view": view, "blot": GroundBlot.under(view) if prop.has("blot") else null, "rolls": Vector3.ZERO, "row": prop, "keys": prop.keys, "stage": stage, "size": float(prop.get("size", 1.0)) * float(stage.size), "flying": Vector3.ZERO, "loose": false})


func working(enemy) -> bool:
	return _pack.any(func(hand: Dictionary) -> bool: return hand.enemy == enemy and hand.woken < 0.0)


# Still moved by the scene: at work, or on its way out of it.
func works_on(enemy) -> bool:
	return _pack.any(func(hand: Dictionary) -> bool: return hand.enemy == enemy)


# This one noticed. The others hear it from their neighbour, nearest first.
func wake(enemy, cause: String) -> void:
	for hand in _pack:
		if hand.enemy == enemy and hand.woken < 0.0:
			hand.woken = 0.0
			hand.cause = cause
			hand.yaw = enemy.rotation.y
			if racing():
				_let_roll(hand)
				if cause == "hit":
					_off_the_barrel(hand)
			elif cause in ["seen", "heard"] and _post.get("ends", "") == "spill" and _on_the_barrel(hand):
				_spill(hand)
			_drop(hand.stage)
			enemy.noticed.emit(cause)
			if cause != "told":
				_tell_from(enemy)
			return


# The first of the cast, while it stands up there.
func _on_the_barrel(hand: Dictionary) -> bool:
	return hand.seat == 0 and not _props.is_empty() and not _props[0].loose \
		and hand.enemy.global_position.y - hand.enemy.half_height > _props[0].view.global_position.y


# It sees the ball, and that is where the balance goes. The barrel comes to meet the ball.
func _spill(hand: Dictionary) -> void:
	hand.spills = true
	hand.from = hand.enemy.global_position
	hand.away = (hand.from - _player.shown_position()).slide(Vector3.UP).normalized()


# What only the work held up comes down once nobody is working.
func _drop(stage: Dictionary) -> void:
	for prop in _props:
		if prop.loose or prop.stage != stage or not prop.row.get("falls", false) or not is_instance_valid(prop.view):
			continue
		var at: Vector3 = prop.view.global_position
		if at.y < _terrain.height(at.x, at.z):
			continue
		var out: Vector3 = (at - to_global(stage.at)).slide(Vector3.UP)
		_set_loose(prop, (out.normalized() if out.length() > 0.3 else global_basis.x) * DROP_OUT + Vector3.DOWN)


# From here on it is no longer carried along when the scene moves.
func _set_loose(prop: Dictionary, flying: Vector3) -> void:
	prop.loose = true
	prop.flying = flying
	if is_instance_valid(prop.view):
		prop.view.top_level = true


# Whoever jumps off leaves the barrel to roll on by itself.
func _let_roll(hand: Dictionary) -> void:
	var keg: int = hand.seat
	if keg < _props.size() and not _props[keg].loose:
		_set_loose(_props[keg], _run.way * _run_speed + Vector3.UP * 2.0)


# One blow is enough up there, it pays double, and the barrel goes with the ball.
func _off_the_barrel(hand: Dictionary) -> void:
	hand.enemy.hp = minf(hand.enemy.hp, 1.0)
	hand.enemy.scrap_value *= RACE_PAYS
	if hand.seat < _props.size():
		_props[hand.seat].flying = _player.planar_velocity() * 1.15 + Vector3.UP * RACE_KEG_UP


func _tell_from(enemy) -> void:
	var from: Vector3 = enemy.global_position
	var asleep := _pack.filter(func(hand: Dictionary) -> bool: return hand.woken < 0.0 and is_instance_valid(hand.enemy))
	asleep.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.enemy.global_position.distance_squared_to(from) < b.enemy.global_position.distance_squared_to(from))
	var step := minf(TOLD_S, TOLD_MOST_S / maxf(1.0, asleep.size()))
	for i in asleep.size():
		asleep[i].tell = minf(asleep[i].tell, _clock + step * (i + 1))


# Dead, or called away.
func leave(enemy) -> void:
	_pack = _pack.filter(func(hand: Dictionary) -> bool: return hand.enemy != enemy)


func _first_awake(cause: String) -> void:
	for hand in _pack:
		if hand.woken < 0.0 and is_instance_valid(hand.enemy):
			hand.enemy.notice(cause)
			return


func heard_slam(at: Vector3) -> void:
	for hand in _pack:
		if hand.woken < 0.0 and is_instance_valid(hand.enemy) and hand.enemy.global_position.distance_to(at) < SLAM_M:
			hand.enemy.notice("heard")
			return


func _physics_process(delta: float) -> void:
	_clock += delta
	var ball: Vector3 = _player.shown_position()
	if not _run.is_empty() and not _pack.is_empty():
		_race(ball, delta)
	var away := global_position.distance_to(ball)
	_look -= delta
	if _look <= 0.0 and _run.is_empty():
		_look = LOOK_EVERY_S
		if _clock > _patience:
			_patience = INF
			_first_awake("heard")
		_watch(ball)
	for hand in _pack.duplicate():
		if not is_instance_valid(hand.enemy):
			_pack.erase(hand)
		elif hand.woken >= 0.0:
			_startle(hand, ball, delta)
		elif _clock >= hand.tell:
			hand.enemy.notice("told")
	var fresh := away < STEPPED_M or racing() or _picture != Engine.get_process_frames()
	if away < DRAWN_M:
		_keep_up()
		_play(delta)
		if fresh:
			_picture = Engine.get_process_frames()
			_move_props()
	_kick(ball, delta)
	if fresh and away < DRAWN_M:
		_lay_blots()
	if _pack.is_empty():
		_pack_up(delta, away)


# While the ball is on its way here the act starts over before it is told to the end.
func _keep_up() -> void:
	if not _post.has("until") or not _busy(_acts[0]) or _player.planar_velocity().length() < QUIET_SPEED:
		return
	var stage: Dictionary = _acts[0]
	var loop: float = stage.act.loop
	var t := fposmod(_clock, loop)
	if t >= float(_post.until) and t < float(_post.until) + UNTIL_S:
		_clock += loop - t
		stage.beat = floori((_clock - float(stage.act.beat)) / loop)


# One look a tenth of a second is plenty for somebody who is busy.
func _watch(ball: Vector3) -> void:
	var speed: float = _player.planar_velocity().length()
	var near := INF
	for hand in _pack:
		if hand.woken >= 0.0 or not is_instance_valid(hand.enemy):
			continue
		var to: Vector3 = ball - hand.enemy.global_position
		var far := to.length()
		near = minf(near, far)
		if _post.has("alert"):
			# One sees it. The others hear it from that one.
			if far < float(_post.alert) and not _pack.any(func(other: Dictionary) -> bool: return other.woken >= 0.0):
				_first_awake("seen")
				return
			continue
		var reach: float = hand.alert
		var ahead: float = _front(hand).dot(to / maxf(0.01, far))
		var loud := speed > LOUD_SPEED
		if ahead < 0.1 and not loud:
			reach *= BEHIND
		if to.y > ABOVE_M and to.y > far * 0.3:
			reach *= ABOVE
		if speed < QUIET_SPEED:
			reach *= QUIET
		if far < maxf(TOUCHING_M, reach):
			hand.enemy.notice("heard" if ahead < 0.1 else "seen")
			return
	if near < OVERHEARD_M and not _overheard:
		_overheard = true
		_say("pack_idle", _acts[0])


func _say(signal_name: String, stage: Dictionary) -> void:
	if is_instance_valid(_events) and _events.has_signal(signal_name):
		_events.emit_signal(signal_name, stage.kind, to_global(stage.at))


func _play(delta: float) -> void:
	for stage in _acts:
		var act: Dictionary = stage.act
		var beat := floori((_clock - float(act.beat)) / float(act.loop))
		if beat > stage.beat and delta > 0.0:
			stage.beat = beat
			if _pack.any(func(hand: Dictionary) -> bool: return hand.stage == stage and hand.woken < 0.0):
				if _sound.stream != null:
					_sound.play()
				if _overheard:
					_say("pack_work", stage)
	for hand in _pack:
		if hand.woken >= 0.0 or not is_instance_valid(hand.enemy):
			continue
		var act: Dictionary = hand.stage.act
		var pose := Acts.pose(hand.track, _clock, 0.0 if hand.stands else float(act.loop), act.get("smooth", false))
		var place: Vector3 = pose[0] * (1.0 if hand.stands else float(hand.stage.size))
		if not hand.stands:
			place += place.slide(Vector3.UP).normalized() * float(hand.stands_off)
		var spot := to_global(hand.stage.at + hand.offset + place * Vector3(1.0, 0.0, 1.0))
		spot.y = _terrain.height(spot.x, spot.z) + hand.enemy.half_height + place.y
		var turn: Vector3 = pose[1]
		if _clock < PLACES_S:
			spot = hand.from.lerp(spot, smoothstep(0.0, 1.0, _clock / PLACES_S))
			if racing():
				spot.y += LEAP_UP * sin(PI * _clock / PLACES_S)
		var pose_at := Transform3D(Basis(Vector3.UP, rotation.y) * Basis.from_euler(turn) * Basis(Vector3.UP, hand.front), spot)
		if racing():
			hand.enemy.place_in_scene(pose_at)
		else:
			hand.enemy.global_transform = pose_at


# The tools they work with.
func _move_props() -> void:
	for prop in _props:
		if prop.loose or not is_instance_valid(prop.view) or not (racing() or _busy(prop.stage)):
			continue
		var pose := Acts.pose(prop.keys, _clock, float(prop.stage.act.loop))
		var place: Vector3 = pose[0] * float(prop.stage.size)
		var spot := to_global(prop.stage.at + place * Vector3(1.0, 0.0, 1.0))
		spot.y = _terrain.height(spot.x, spot.z) + place.y
		if _held(prop):
			spot = _hangs_at(prop)
		var turn := Basis.from_euler(pose[1])
		if prop.row.get("spins", false):
			turn = turn * Basis(Vector3.RIGHT, -_travel / (KEG_RADIUS * prop.size))
		prop.view.global_transform = Transform3D(Basis(Vector3.UP, rotation.y) * turn * Basis.from_scale(Vector3.ONE * prop.size), spot)


# Which way it looks. Some bodies are built with their front on the other side.
func _front(hand: Dictionary) -> Vector3:
	return hand.enemy.global_basis.z * (1.0 if hand.front > 0.0 else -1.0)


func _held(prop: Dictionary) -> bool:
	if not prop.row.has("held") or not is_instance_valid(prop.stage.lead.enemy) or _clock < PLACES_S:
		return false
	var t := fposmod(_clock, float(prop.stage.act.loop))
	return prop.row.held.when.any(func(span: Array) -> bool: return t >= span[0] and t <= span[1])


func _hangs_at(prop: Dictionary) -> Vector3:
	var hand: Dictionary = prop.stage.lead
	var at: Array = prop.row.held.at
	var arm := Basis(Vector3.UP, hand.front) * Vector3(at[0], at[1], at[2]) * float(prop.stage.size)
	return hand.enemy.global_position + hand.enemy.global_basis * arm + Vector3.DOWN * float(prop.row.held.below) * float(prop.stage.size)


# As soon as one of them has noticed, the tools of that act stay as they are.
func _busy(stage: Dictionary) -> bool:
	return _pack.any(func(hand: Dictionary) -> bool: return hand.stage == stage) \
		and not _pack.any(func(hand: Dictionary) -> bool: return hand.stage == stage and hand.woken >= 0.0)


# A start, a turn towards the ball, and then it belongs to itself again.
func _startle(hand: Dictionary, ball: Vector3, delta: float) -> void:
	if hand.tumbles:
		_tumble(hand, delta)
		return
	if hand.spills:
		_fall_off(hand, delta)
		return
	hand.woken += delta
	var enemy = hand.enemy
	var to: Vector3 = ball - enemy.global_position
	var t := clampf(hand.woken / TURN_S, 0.0, 1.0)
	var hop := sin(PI * clampf(hand.woken / START_S, 0.0, 1.0)) * START_UP
	var last := sin(PI * clampf((hand.woken - delta) / START_S, 0.0, 1.0)) * START_UP
	enemy.global_position.y += hop - last
	enemy.global_basis = Basis(Vector3.UP, lerp_angle(hand.yaw, atan2(-to.x, -to.z) + hand.front, smoothstep(0.3, 1.0, t)))
	if t >= 1.0:
		_pack.erase(hand)
		enemy.end_work()


func _fall_off(hand: Dictionary, delta: float) -> void:
	var enemy = hand.enemy
	hand.woken += delta
	var away: Vector3 = hand.away
	# It turns round to look, and leans further each time it wobbles.
	var looks := lerp_angle(hand.yaw, atan2(away.x, away.z) + hand.front, smoothstep(0.0, 0.2, hand.woken))
	var shaky := clampf(hand.woken / WOBBLE_S, 0.0, 1.0)
	var t := clampf((hand.woken - WOBBLE_S) / (SPILL_S - WOBBLE_S), 0.0, 1.0)
	var keg: Dictionary = _props[0]
	if t > 0.0 and not keg.loose:
		_set_loose(keg, Vector3.ZERO)
		keg.rolls = -away * KEG_ROLLS
		keg.turned = 0.0
		keg.lay = keg.view.global_basis.orthonormalized()
	var spot: Vector3 = hand.from + away * SPILL_M * (1.0 - (1.0 - t) * (1.0 - t))
	var ground: float = _terrain.height(spot.x, spot.z) + enemy.half_height
	spot.y = maxf(ground, lerpf(hand.from.y, ground, t * t) + sin(PI * t) * SPILL_UP)
	var tips := sin(TAU * WOBBLES * shaky) * WOBBLE * shaky * (1.0 - t)
	enemy.place_in_scene(Transform3D(Basis(away, tips) * Basis(Vector3.UP.cross(away), TAU * smoothstep(0.0, 1.0, t)) * Basis(Vector3.UP, looks), spot))
	if t >= 1.0:
		_pack.erase(hand)
		enemy.end_work()


# On along the ground by itself until it has no way left. Whatever is hit by the ball flies.
func _roll_on(prop: Dictionary, ball: Vector3, delta: float) -> void:
	var view: MeshInstance3D = prop.view
	var way: Vector3 = prop.rolls.normalized()
	var push: Vector3 = _player.planar_velocity()
	var gap := view.global_position - ball
	if gap.slide(Vector3.UP).length() < Tuning.RADIUS + KEG_RADIUS * float(prop.size) and absf(gap.y) < 3.0 and push.length() > 3.0:
		prop.rolls = Vector3.ZERO
		prop.erase("lay")
		prop.flying = push * 0.9 + Vector3.UP * (3.0 + push.length() * 0.18)
		return
	var speed := maxf(0.0, prop.rolls.length() - KEG_SLOWS * delta)
	prop.rolls = way * speed
	prop.turned += speed * delta / (KEG_RADIUS * float(prop.size))
	prop.rolled = prop.get("rolled", 0.0) + delta
	var at: Vector3 = view.global_position + prop.rolls * delta
	at.y = _terrain.height(at.x, at.z) + KEG_RADIUS * float(prop.size)
	var across := Basis(Vector3.UP.cross(way), Vector3.UP, way)
	var lie: Basis = (prop.lay as Basis).slerp(across, smoothstep(0.0, KEG_TURNS_S, prop.rolled))
	view.global_transform = Transform3D(Basis(Vector3.UP.cross(way), prop.turned) * lie * Basis.from_scale(Vector3.ONE * prop.size), at)


# Whatever has a dark patch under it keeps it, wherever it goes.
func _lay_blots() -> void:
	for prop in _props:
		if prop.blot == null or not is_instance_valid(prop.view):
			continue
		var view: MeshInstance3D = prop.view
		# Under one that has not moved it lies right already.
		if prop.get("laid") == view.global_transform:
			continue
		prop.laid = view.global_transform
		var at := view.global_position
		var ground: float = _terrain.height(at.x, at.z)
		var low := view.global_transform * view.get_aabb()
		var long: Vector3 = view.global_basis.x.slide(Vector3.UP)
		GroundBlot.lay(prop.blot, Vector3(at.x, ground, at.z), _slope(at), (prop.row.blot as Vector2) * float(prop.size),
			atan2(-long.z, long.x) if long.length() > 0.2 else 0.0, (low.position.y - ground) / BLOT_GONE_M)


func _slope(at: Vector3) -> Vector3:
	return Vector3(_terrain.height(at.x - 0.5, at.z) - _terrain.height(at.x + 0.5, at.z), 1.0,
		_terrain.height(at.x, at.z - 0.5) - _terrain.height(at.x, at.z + 0.5)).normalized()


# Head over heels off its barrel and on along the slope, and up again.
func _tumble(hand: Dictionary, delta: float) -> void:
	var enemy = hand.enemy
	if hand.woken == 0.0:
		hand.from = enemy.global_position
	hand.woken += delta
	var t := clampf(hand.woken / TUMBLE_S, 0.0, 1.0)
	var spot: Vector3 = hand.from + _run.way * TUMBLE_M * (1.0 - (1.0 - t) * (1.0 - t))
	var ground: float = _terrain.height(spot.x, spot.z) + enemy.half_height
	spot.y = maxf(ground, lerpf(hand.from.y, ground, t * t) + sin(PI * t) * TUMBLE_UP)
	enemy.place_in_scene(Transform3D(Basis(Vector3.UP, hand.yaw) * Basis(Vector3.RIGHT, -TAU * smoothstep(0.0, 1.0, t)), spot))
	if t >= 1.0:
		_pack.erase(hand)
		enemy.end_work()


func _kick(ball: Vector3, delta: float) -> void:
	for prop in _props:
		if not is_instance_valid(prop.view) or not prop.row.get("kick", false):
			continue
		var view: MeshInstance3D = prop.view
		if prop.rolls != Vector3.ZERO:
			_roll_on(prop, ball, delta)
			continue
		# A barrel that has rolled out still stands in the way of the next ball.
		if not prop.loose or prop.has("lay"):
			var gap := view.global_position - ball
			var push: Vector3 = _player.planar_velocity()
			if Vector2(gap.x, gap.z).length() > Tuning.RADIUS + float(prop.row.get("wide", KICK_NEAR_M)) * float(prop.stage.size) or absf(gap.y) > 3.0 or push.length() < 3.0:
				continue
			_set_loose(prop, push * 0.9 + Vector3.UP * (3.0 + push.length() * 0.18))
			prop.erase("lay")
			_drop(prop.stage)
		if prop.flying == Vector3.ZERO:
			continue
		prop.flying.y -= FALL * delta
		view.global_position += prop.flying * delta
		view.global_rotate(Vector3.UP.cross(prop.flying).normalized() if absf(prop.flying.x) + absf(prop.flying.z) > 0.1 else Vector3.RIGHT, prop.flying.length() * 0.6 * delta)
		var ground: float = _terrain.height(view.global_position.x, view.global_position.z) + float(prop.row.get("rest", REST_M)) * float(prop.stage.size)
		if view.global_position.y < ground:
			view.global_position.y = ground
			prop.flying = Vector3(prop.flying.x * 0.6, -prop.flying.y * 0.35, prop.flying.z * 0.6)
			if prop.flying.length() < 1.5:
				prop.flying = Vector3.ZERO


# Nobody is left. What they used lies about until the ball has gone by.
func _pack_up(delta: float, away: float) -> void:
	_left = maxf(0.0, _left) + delta
	if _left > TIDY_S or away > DRAWN_M:
		queue_free()


static func _build(mesh: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match mesh:
		"barrel":
			_barrel(st, Transform3D.IDENTITY)
		"keg":
			_barrel(st, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.85, 0, 0)))
		"chequers":
			for i in 12:
				for j in 2:
					_box(st, Vector3(i - 5.5, 0.05, j - 0.5), Vector3(0.98, 0.1, 0.98), Palette.LEDGER_CREAM if (i + j) % 2 == 0 else Palette.CHARCOAL)
		"prop":
			_cyl(st, Vector3(0, 1.75, 0), 0.24, 0.24, 3.3, Palette.SANDSTONE)
			_box(st, Vector3(0, 0.1, 0), Vector3(1.0, 0.2, 1.0), Palette.CHARCOAL)
			_box(st, Vector3(0, 3.45, 0), Vector3(1.5, 0.24, 0.9), Palette.COPPER)
			_cyl(st, Vector3(0, 1.1, 0), 0.33, 0.33, 0.2, Palette.BRASS)
			_cyl(st, Vector3(0, 2.5, 0), 0.33, 0.33, 0.2, Palette.BRASS)
		"plumb":
			_box(st, Vector3(0, 1.75, 0), Vector3(0.05, 3.1, 0.05), Palette.LEDGER_CREAM)
			_cyl(st, Vector3(0, 0.35, 0), 0.02, 0.2, 0.42, Palette.BRASS)
			_box(st, Vector3(0, 3.3, 0.4), Vector3(0.1, 0.1, 0.95), Palette.CHARCOAL)
		"crate":
			_box(st, Vector3.ZERO, Vector3(1.24, 1.24, 1.24), Palette.SANDSTONE)
			for side in [-1.0, 1.0]:
				for end in [-1.0, 1.0]:
					_box(st, Vector3(side * 0.6, 0, end * 0.6), Vector3(0.2, 1.4, 0.2), Palette.COPPER)
					_box(st, Vector3(side * 0.6, end * 0.6, 0), Vector3(0.18, 0.18, 1.3), Palette.COPPER)
					_box(st, Vector3(0, side * 0.6, end * 0.6), Vector3(1.3, 0.18, 0.18), Palette.COPPER)
		"drain":
			_cyl(st, Vector3(0, 0.03, 0), 1.25, 1.25, 0.08, Palette.CHARCOAL)
			for turn in 10:
				var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 10.0)
				st.set_color(Palette.SAND.srgb_to_linear())
				PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.8, 0.22, 0.26), 0.03, 0.5, Transform3D(Basis(Vector3.UP, TAU * turn / 10.0), way * 1.3 + Vector3.UP * 0.1))
		"fishline":
			_box(st, Vector3(0, -1.3, 0), Vector3(0.06, 2.6, 0.06), Palette.LEDGER_CREAM)
			_cyl(st, Vector3(0, -2.55, 0), 0.16, 0.16, 0.22, Palette.COPPER)
			_box(st, Vector3(0, -2.8, 0), Vector3(0.12, 0.4, 0.12), Palette.STEEL)
			_box(st, Vector3(0, -2.98, -0.18), Vector3(0.12, 0.12, 0.42), Palette.STEEL)
			_box(st, Vector3(0, -2.86, -0.36), Vector3(0.1, 0.3, 0.1), Palette.STEEL)
		"tin":
			_tin(st, Transform3D.IDENTITY)
		"tins":
			for tin in [[-0.62, 0.36, 0.0, 0.0], [0.2, 0.36, 0.45, 0.6], [0.35, 0.36, -0.5, 1.9], [-0.1, 0.95, 0.0, 1.2]]:
				_tin(st, Transform3D(Basis(Vector3.UP, tin[3]) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(tin[0], tin[1], tin[2])))
		"doorway":
			for side in [-1.0, 1.0]:
				_box(st, Vector3(side * 2.6, 2.4, 0), Vector3(0.5, 4.8, 0.6), Palette.OLD_VERDIGRIS)
				_box(st, Vector3(side * 2.6, 0.12, 0), Vector3(0.8, 0.24, 1.1), Palette.CHARCOAL)
			_box(st, Vector3(0, 5.0, 0), Vector3(6.2, 0.6, 0.7), Palette.OLD_VERDIGRIS)
			_box(st, Vector3(0, 0.05, 0), Vector3(4.8, 0.1, 1.2), Palette.SAND)
			_box(st, Vector3(0, 5.55, 0), Vector3(0.7, 0.5, 0.5), Palette.SODIUM)
		"junk":
			_box(st, Vector3(0, -0.2, 0), Vector3(1.5, 0.22, 1.1), Palette.RUST)
			st.set_color(Palette.STEEL.srgb_to_linear())
			PropMeshes.bevel_cyl(st, Vector3.ZERO, 0.2, 0.2, 1.9, 10, 0.03, 0.5, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.1, 0.2)))
			_cyl(st, Vector3(-0.2, 0.3, -0.15), 0.5, 0.5, 0.2, Palette.BRASS)
			_cyl(st, Vector3(-0.2, 0.45, -0.15), 0.2, 0.2, 0.2, Palette.CHARCOAL)
		"line":
			_box(st, Vector3(0, 4.05, 0), Vector3(7.4, 0.07, 0.07), Palette.SAND)
			for side in [-1.0, 1.0]:
				_cyl(st, Vector3(side * 3.7, 2.05, 0), 0.13, 0.11, 4.1, Palette.CHARCOAL)
				_box(st, Vector3(side * 3.7, 0.08, 0), Vector3(0.9, 0.16, 0.9), Palette.RUST)
		"lantern":
			_box(st, Vector3(0, 0.72, 0), Vector3(0.05, 0.75, 0.05), Palette.SAND)
			_cyl(st, Vector3(0, 0.36, 0), 0.34, 0.1, 0.2, Palette.CHARCOAL)
			_cyl(st, Vector3(0, 0.0, 0), 0.3, 0.3, 0.52, Palette.SODIUM)
			_cyl(st, Vector3(0, -0.32, 0), 0.36, 0.36, 0.14, Palette.CHARCOAL)
		_:
			_box(st, Vector3.ZERO, Vector3(0.9, 0.05, 0.6), Palette.LEDGER_CREAM)
			_box(st, Vector3(0.3, 0.04, 0.1), Vector3(0.35, 0.05, 0.5), Palette.VERDIGRIS)
	st.index()
	return st.commit()


static func _tin(st: SurfaceTool, xf: Transform3D) -> void:
	for row in [[0.0, 0.34, 0.8, Palette.STEEL], [0.0, 0.352, 0.42, Palette.RUST], [0.4, 0.37, 0.08, Palette.CHARCOAL], [-0.4, 0.37, 0.08, Palette.CHARCOAL]]:
		st.set_color((row[3] as Color).srgb_to_linear())
		PropMeshes.bevel_cyl(st, Vector3(0, row[0], 0), row[1], row[1], row[2], 12, 0.02, 0.5, xf)


static func _barrel(st: SurfaceTool, xf: Transform3D) -> void:
	for row in [[0.85, KEG_RADIUS, 1.7, Palette.RUST], [0.2, 0.68, 0.14, Palette.CHARCOAL], [0.85, 0.68, 0.14, Palette.CHARCOAL], [1.5, 0.68, 0.14, Palette.CHARCOAL],
			[1.72, 0.5, 0.06, Palette.SAND], [-0.02, 0.5, 0.06, Palette.SAND]]:
		st.set_color((row[3] as Color).srgb_to_linear())
		PropMeshes.bevel_cyl(st, Vector3(0, row[0], 0), row[1], row[1], row[2], 12, 0.03, 0.5, xf)
	# A stripe down its side shows that it rolls.
	for turn in [0.0, PI]:
		st.set_color(Palette.SAND.srgb_to_linear())
		PropMeshes.bevel_box(st, Vector3(0, 0.85, 0.64), Vector3(0.34, 1.5, 0.08), 0.02, 0.5, xf * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, tint: Color) -> void:
	st.set_color(tint.srgb_to_linear())
	PropMeshes.bevel_box(st, Vector3.ZERO, size, 0.03, 0.5, Transform3D(Basis.IDENTITY, at))


static func _cyl(st: SurfaceTool, at: Vector3, lower: float, upper: float, height: float, tint: Color) -> void:
	st.set_color(tint.srgb_to_linear())
	PropMeshes.bevel_cyl(st, at, lower, upper, height, 12, 0.03)
