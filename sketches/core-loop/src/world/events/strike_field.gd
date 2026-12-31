extends Node3D

const Relay := preload("res://src/world/events/perch_relay.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Parts := preload("res://src/world/crown_parts.gd")
const StrikeRig := preload("res://src/world/strike_rig.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Whine := preload("res://assets/audio/foley/zipline_whine.wav")

const POP_M := 10.0
const MISS_SHARE := 0.05
const SHOCK := 160.0
const CHAIN_LINKS := 6
const ARC_S := 0.36
const BROKE_S := 0.3

const HUM_UNIT_M := 30.0
const HUM_FAR_M := 170.0
const HUM_PITCH := 0.5
# The sound swells over its two seconds. A warning of one second starts where it can be heard already, and comes up
# within its first share instead of with a click.
const SWELLED_S := 0.7
const COMES_UP := 0.12
const LOST_DB := 10.0
# While the park announces the storm, the lamps of all needles blink this slowly. A lamp that stays lit has a bolt to take.
const TELL_S := 0.7

const HINGE := 0.95
const RAM_M := 2.0
const RAM_SPEED := 10.0
# A fallen needle lies as a rail until a ball would run into it. Then the ball's weight presses it into the ground,
# before they touch, and it stays there: nothing solid ever lies in the ball's way. This is how soon it is seen to come.
const PRESS_LOOK_S := 0.2
const PRESS_STEPS := 8
const SHAFT_R := 0.44
const CUP_R := 1.3
const CUP_FROM_M := 20.0
const REACH_M := SHAFT_R + Tuning.RADIUS + 0.1
# At most this much of it stands out of the ground then.
const FLUSH_M := 0.1
# A ball this high over the needle's middle that rolls along it rides on it.
const RIDES_UP_M := 0.85
const RIDES_ALONG := 0.95
# A ball thrown by a thrower the storm rests on counts as landed after this long on the ground.
const LANDED_S := 0.1

var _standing := {}
var _falling: Array[Dictionary] = []
var _lying: Array[Dictionary] = []
var relay: Relay
# The cups on the posts of a Warden who hops between them.
var _posts: Relay.Rig
var carry: Strike
var arcs: Array[Vector3] = []
var _arc_left := 0.0
# How long a bolt has held a falling Warden, where he was last, and how long the sign that a piece broke still shows.
var _held_s := 0.0
# The ball's own bolt on a Warden it tears down, two points a line, the first line from the ball. Apart from `arcs`, so that
# it takes no other bolt's time.
var hold_line: Array[Vector3] = []
var _held_at := Vector3.INF
var broke_left := 0.0
var _world
var _machines
var _voice: AudioStreamPlayer3D
# The post that waits for the bolt hums while the ball carries it.
var _hum: AudioStreamPlayer3D
# The warning on a waiting ball: the storm may hum at a mark of its own meanwhile.
var _nears: AudioStreamPlayer3D
var _contacts := {}
var bite_from := 0.0
var bite_left := 0.0
var _pops: Array[Vector3] = []
var _rests_on: Array = []
var _resting := false
var _ground_s := 0.0
var _told := 0.0


func setup(world, needles: Array, jars := [], rests_on := []) -> void:
	_world = world
	_rests_on = rests_on
	var points: Array[Vector3] = []
	for xz in needles:
		var point := Vector3(xz[0], world.terrain.height(xz[0], xz[1]), xz[1])
		points.append(point)
		var rod := StrikeRig.new()
		add_child(rod)
		rod.setup(StrikeRig.NEEDLE, point)
		_standing[point] = rod
	carry = Strike.new(points)
	carry.on_tick = _strikes_on_tick
	carry.launched.connect(_on_thrown)
	_machines = world.contraptions.get(world.ctx.flow.stage())
	if _machines != null:
		_machines.bind_strike(carry)
	var events = world.ctx.events
	events.warden_engaged.connect(_engage)
	events.enemy_struck.connect(_contact)
	events.player_died.connect(release)
	events.boss_arena_entered.connect(release)
	events.stage_cleared.connect(release.unbind(1))
	if is_instance_valid(world.ctx.destructibles):
		world.ctx.destructibles.jar_smashed.connect(_smash)
		for xz in jars:
			var at := Vector3(xz[0], world.terrain.height(xz[0], xz[1]) + 2.0, xz[1])
			_add_jar(world.ctx.destructibles, at)
	if not AppShell.headless():
		give_voices()


func give_voices() -> void:
	_voice = _loop_voice(18, 95)
	_hum = _loop_voice(HUM_UNIT_M, HUM_FAR_M)
	_nears = _loop_voice(18, 95)


# What sounds just now, by the place it comes from: "mark", "post", "ball".
func sounding() -> Array[String]:
	var list: Array[String] = []
	var voices := {"mark": _voice, "post": _hum, "ball": _nears}
	for from: String in voices:
		if voices[from] != null and voices[from].playing:
			list.append(from)
	return list


# A Warden with a relay sits in the cup of his post from the moment the park stands.
func raise_posts(warden: Dictionary) -> void:
	if not warden.get("strike_relay", false):
		return
	var feet: Array[Vector3] = []
	for at in warden.path:
		feet.append(Vector3(at[0], _world.terrain.height(at[0], at[2]), at[2]))
	_posts = Relay.Rig.new()
	add_child(_posts)
	_posts.raise_posts(feet, warden.path[0][1])


# He was beaten before the run was closed: his spire stands as the end of the fight left it.
func stand_won(rows) -> void:
	if _posts == null or relay != null:
		return
	relay = Relay.new()
	add_child(relay)
	relay.posts = _posts
	relay.stand_won(_world.terrain, rows)


func _loop_voice(unit_m: float, far_m: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	var loop := Whine.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = int(loop.mix_rate * 0.2)
	loop.loop_end = int(loop.mix_rate * (loop.get_length() - 0.2))
	voice.stream = loop
	voice.bus = "SfxWarn" if AudioServer.get_bus_index("SfxWarn") >= 0 else "SFX"
	voice.unit_size = unit_m
	voice.max_distance = far_m
	add_child(voice)
	return voice


func _add_jar(pieces, at: Vector3) -> void:
	var row := {"id": "charge_jar_%d_%d" % [at.x, at.z], "family": "charge_jar", "tier": 1,
		"at": at, "size": Vector3(2.06, 4, 2), "on_break": _pop}
	if not AppShell.headless():
		Parts.dress(row)
		var burn := Parts.model("scorch")
		burn.position.y = -1.97
		burn.scale.z = 0.22
		row.remains.add_child(burn)
	pieces.add_piece(row)


func _engage(stage: int) -> void:
	var hand = _world.ctx.flow.warden
	if not is_physics_processing() or not is_instance_valid(hand) or not hand.spec.get("strike_relay", false):
		return
	for rod: StrikeRig in _standing.values():
		rod.light(false)
	relay = Relay.new()
	add_child(relay)
	relay.bolt.connect(_relay_bolt)
	relay.called.connect(_post_calls)
	relay.fracture.connect(func(at): _world.ctx.events.world_fact.emit("crust_crack_landed", at))
	_world.ctx.events.beacon_unsealed.connect(relay.won.unbind(1))
	relay.posts = _posts
	relay.start(hand, carry, _world.terrain, _world.terrain.park_rows(stage))
	var events: GameEvents = _world.ctx.events
	var _heard := events.shot_fired.connect(relay.phrase.shot)
	var _felt := events.enemy_struck.connect(relay.rammed)
	if _world.warden_chunk_loose():
		hand.receive_strike()


# Asked before a needle starts to hum, whose choice waits for less than one tick, and again as its hum runs out.
func _strikes_on_tick(hum_s: float, step_s: float) -> bool:
	var tick = _world.ctx.get("work_tick")
	return tick == null or not tick.going() or tick.until(hum_s) < hum_s + step_s


func _relay_bolt(from: Vector3, to: Vector3) -> void:
	_arc(from, to)
	_crack(to)


func _post_calls(at: Vector3, burnt: float) -> void:
	_arc(at + Vector3.UP * Strike.HEIGHT_M, at + Vector3.UP)
	_play_at("post_call", at, 4.0, lerpf(0.9, 1.35, burnt), "bay_bell_ring")


# The bell that called breaks, and the charge fizzles out on the ball.
func _bolt_lost(ball: Vector3) -> void:
	_play_at("bolt_lost", ball, LOST_DB, 0.8, "hour_bell_cracked")
	_play_at("bolt_fizzle", ball, LOST_DB, 0.8, "jolt_layer_fizzle")


func _play_at(kind: String, at: Vector3, db: float, pitch: float, sound: String) -> void:
	var audio = _world.ctx.root.audio() if _voice != null else null
	if is_instance_valid(audio):
		audio.play_at(kind, at, db, pitch, "SFX", sound, 2)


# One more place the storm may strike, without a needle of its own.
func add_point(at: Vector3) -> void:
	carry.add(at)


# True while a ball is in the air from a thrower that asks the storm to hold back.
func resting() -> bool:
	return _resting


func _on_thrown(id: String, _source: String) -> void:
	if _rests_on.has(id):
		_resting = true
		_ground_s = 0.0


func _watch_landing(delta: float) -> void:
	if not _resting:
		return
	_ground_s = _ground_s + delta if _world.ride == null and _world.ctx.player.state.grounded else 0.0
	_resting = _ground_s < LANDED_S


# The storm is announced for so long. 0 ends it.
func tell(seconds: float) -> void:
	_told = seconds


func release() -> void:
	_resting = false
	_told = 0.0
	if relay != null:
		relay.restore()
		relay.queue_free()
		relay = null
	if _posts != null:
		_posts.queue_free()
		_posts = null
	carry.reset()
	_pops.clear()
	arcs.clear()
	hold_line.clear()
	_held_s = 0.0
	broke_left = 0.0
	_contacts.clear()
	bite_left = 0.0
	if _voice != null:
		_voice.stop()
		_hum.stop()
		_nears.stop()
	set_physics_process(false)
	visible = false


func _physics_process(delta: float) -> void:
	var ctx = _world.ctx
	if not ctx.flow.in_stage() or not ctx.run.alive():
		return
	var ball: Vector3 = ctx.player.shown_position()
	if not arcs.is_empty():
		_arc_left -= delta
		if _arc_left <= 0.0:
			arcs.clear()
	if _posts != null:
		var hand = ctx.flow.warden
		_posts.hold(hand.global_position if is_instance_valid(hand) else Vector3.INF, ball)
	bite_left = maxf(0.0, bite_left - delta)
	if not _contacts.is_empty():
		_jump_chain(ball)
	# Resolve the next ring on the following tick, outside the damage transaction.
	if not _pops.is_empty():
		var batch := _pops
		_pops = []
		for at in batch:
			_burst(at)
	_lower_rails(delta, ball)
	_press_rails(delta, ball, ctx.player.planar_velocity())
	if relay != null:
		if carry.tick_fuse(delta):
			_miss(ctx, ball)
		else:
			relay.step(delta, ball)
			_sound(ball)
		# After the step: the bolt of a delivery is the ball's own from its first picture on.
		_hold_on(delta, ball)
		return
	var rod := carry.needle()
	var live := carry.live()
	var held := carry.seconds_left() > 0.0
	_watch_landing(delta)
	if carry.step(delta, ball, ctx.player.planar_velocity(), _resting):
		_miss(ctx, ball)
		return
	if _machines != null:
		_machines.pass_on_rescue(ball, ctx.player.state.velocity, delta)
	if carry.rescue_due() and _machines != null:
		var mouth: Vector3 = _machines.rescue_thrower(ball)
		if mouth.is_finite():
			_arc(mouth + Vector3.UP * 80.0, mouth)
			_crack(mouth)
	if not held and carry.seconds_left() > 0.0:
		_arc(rod + Vector3.UP * clampf(ball.y - rod.y + 3.0, 3.0, Strike.HEIGHT_M), ball)
		_crack(ball)
	elif not live and carry.live():
		_arc(carry.needle() + Vector3.UP * 80.0, carry.needle())
		_crack(carry.needle())
	_told = maxf(0.0, _told - delta)
	_needles(ball, ctx.player.planar_velocity())
	_sound(ball)


func _needles(ball: Vector3, velocity: Vector3) -> void:
	for point: Vector3 in _standing.keys():
		var rod: StrikeRig = _standing[point]
		rod.light(fmod(_told, TELL_S) > TELL_S * 0.5 or (carry.live() and carry.needle() == point))
		if velocity.length() < RAM_SPEED or ball.distance_to(point + Vector3.UP) > RAM_M:
			continue
		_standing.erase(point)
		carry.fell(point)
		var base := point + Vector3.UP * HINGE
		var tip := base + velocity.normalized() * (Strike.HEIGHT_M - HINGE)
		tip.y = _world.terrain.height(tip.x, tip.z) + HINGE
		var along := (tip - base).normalized()
		rod.tip(along)
		_falling.append({"rod": rod, "from": base, "to": base + along * (Strike.HEIGHT_M - HINGE)})
		_crack(point)


func _lower_rails(delta: float, ball: Vector3) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var rail := _falling[i]
		if not rail.rod.fall(delta):
			continue
		var a: Vector3 = rail.from
		var b: Vector3 = rail.to
		if not rail.has("lies"):
			rail["lies"] = {"id": "needle_%d_%d" % [a.x, a.z], "kind": "rail", "from": a, "to": b, "width": 1.0, "floor": 14.0, "clear": false}
			_world.ctx.events.rail_fell.emit(rail["lies"])
		# The ball that toppled it rolls on beside it and does not count as one that comes.
		if ball.distance_to(Geometry3D.get_closest_point_to_segment(ball, a, b)) < 2.5:
			continue
		rail["lies"]["clear"] = true
		_falling.remove_at(i)
		_lying.append(rail)


func _press_rails(delta: float, ball: Vector3, velocity: Vector3) -> void:
	for i in range(_lying.size() - 1, -1, -1):
		var rail := _lying[i]
		if not rail.has("bed"):
			if not _runs_into(ball, velocity, rail.from, rail.to):
				continue
			rail["bed"] = _bed(rail.from, rail.to)
		var bed: Dictionary = rail["bed"]
		if rail.rod.press(delta, bed["drop"], bed["along"]):
			# The ride leads over the ground it lies in.
			rail["lies"]["from"] = bed["from"]
			rail["lies"]["to"] = bed["to"]
			_lying.remove_at(i)


static func _runs_into(ball: Vector3, velocity: Vector3, a: Vector3, b: Vector3) -> bool:
	var along := (b - a).normalized()
	for i in PRESS_STEPS + 1:
		var there := ball + velocity * (PRESS_LOOK_S * i / PRESS_STEPS)
		var off := there - Geometry3D.get_closest_point_to_segment(there, a, b)
		if off.length() < REACH_M:
			return off.y < RIDES_UP_M or absf(velocity.normalized().dot(along)) < RIDES_ALONG
	return false


# Where a needle that lay from `a` to `b` lies pressed in: straight, and nowhere more than FLUSH_M out of the ground.
func _bed(a: Vector3, b: Vector3) -> Dictionary:
	var length := a.distance_to(b)
	var ground_a := Vector3(a.x, _world.terrain.height(a.x, a.z), a.z)
	var ground_b := Vector3(b.x, _world.terrain.height(b.x, b.z), b.z)
	var out := 0.0
	for metre in floori(length) + 1:
		var share := metre / length
		var on := ground_a.lerp(ground_b, share)
		var top := on.y + lerpf(0.0, SHAFT_R - CUP_R, share) + (CUP_R if metre >= CUP_FROM_M else SHAFT_R)
		out = maxf(out, top - _world.terrain.height(on.x, on.z))
	var foot := ground_a + Vector3.DOWN * (out - FLUSH_M)
	var tip := ground_b + Vector3.DOWN * (out - FLUSH_M + CUP_R - SHAFT_R)
	return {"drop": a.y - foot.y, "along": (tip - foot).normalized(), "from": ground_a, "to": ground_b}


func _miss(ctx, ball: Vector3) -> void:
	_arc(ball, ball + Vector3.UP * POP_M)
	_crack(ball)
	_sound(ball)
	if relay != null and relay.active:
		_bolt_lost(ball)
		relay.expire()
		return
	var body: RigidBody3D = ctx.player.body()
	body.apply_central_impulse(Vector3.UP * body.mass * sqrt(2.0 * ctx.tuning.f("gravity") * POP_M))
	ctx.run.damage(ctx.run.max_hp * MISS_SHARE, "lightning")


# Reserve direct hits first, before the ram itself deals damage.
# A second shape on the same machine cannot take a second bite.
func _contact(enemy: Node3D, kind: String, _force: float) -> void:
	if kind not in ["ram", "stomp", "slam"] or _contacts.has(enemy.get_instance_id()):
		return
	if relay != null and enemy == _world.ctx.flow.warden:
		relay.touch_hand(_world.ctx.player.shown_position())
		return
	if enemy.get("kind") == "warden":
		if carry.spend():
			_arc(_world.ctx.player.shown_position(), enemy.global_position)
			_crack(enemy.global_position)
		return
	var before := carry.seconds_left()
	if _leap():
		if _contacts.is_empty():
			bite_from = before
		_contacts[enemy.get_instance_id()] = enemy.global_position


# On the road each machine it bites costs the bolt some of its fuse. At the summit the bolt belongs to a post:
# a crew in the way takes the shock and never the bolt.
func _leap() -> bool:
	return carry.seconds_left() > 0.0 if relay != null and relay.active else carry.jump()


func _jump_chain(ball: Vector3) -> void:
	var hits := _contacts
	_contacts = {}
	for at: Vector3 in hits.values():
		_arc(ball, at)
	var links := [0]
	HazardHits.lightning(get_tree(), func(id: int, feet: Vector3) -> bool:
		if hits.has(id):
			return true
		for at: Vector3 in hits.values():
			if at.distance_squared_to(feet) <= Strike.CHAIN_M * Strike.CHAIN_M and links[0] < CHAIN_LINKS and _leap():
				links[0] += 1
				_arc(at, feet + Vector3.UP)
				return true
		return false)
	bite_left = ARC_S
	if _voice != null:
		var audio = _world.ctx.root.audio()
		if is_instance_valid(audio):
			audio.play_at("weapon_zap", ball, 2.0, 1.3, "SFX", "weapon_zap")


func _pop(_id: String, at: Vector3) -> void:
	_pops.append(at)


func _smash(at: Vector3) -> void:
	# Only direct impacts emit jar_smashed. The other jars in the
	# chain discharge into nearby enemies without extending the fuse.
	carry.spend()
	carry.take()
	bite_left = 0.0
	_arc(at, _world.ctx.player.shown_position())


func _burst(at: Vector3) -> void:
	_arc(at, at + Vector3.UP * 8.0)
	HazardHits.strike(get_tree(), func(feet: Vector3) -> bool:
		if at.distance_squared_to(feet) > Strike.CHAIN_M * Strike.CHAIN_M:
			return false
		_arc(at, feet + Vector3.UP)
		return true, "lightning", SHOCK, 14.0, {})
	_world.ctx.destructibles.on_blast(at, Strike.CHAIN_M, "lightning", 1, 3)
	_crack(at)


func _arc(from: Vector3, to: Vector3) -> void:
	arcs.append(from)
	arcs.append(to)
	_arc_left = ARC_S


# The bolt leaps from the ball by the post to the Warden. From then on it hangs between the two until he lies and the piece
# breaks, a second later and away from the post: so that this, too, is seen to be the ball's doing.
func _hold_on(delta: float, ball: Vector3) -> void:
	broke_left = maxf(0.0, broke_left - delta)
	var at := relay.pulled() if relay != null else Vector3.INF
	hold_line.clear()
	if at.is_finite():
		if _held_s == 0.0:
			_drop_delivery()
		_held_s += delta
		_held_at = at
		hold_line.assign([ball, relay.struck(), relay.struck(), at] if _held_s < ARC_S else [ball, at])
	elif _held_s > 0.0:
		_held_s = 0.0
		broke_left = BROKE_S
	if broke_left > 0.0:
		hold_line.assign([ball, _held_at])


# The two bolts of the delivery stay where they were struck. The held one takes their place and goes along with the ball.
func _drop_delivery() -> void:
	var others: Array[Vector3] = []
	for i in range(0, arcs.size(), 2):
		if arcs[i] != relay.struck() and arcs[i + 1] != relay.struck():
			others.append(arcs[i])
			others.append(arcs[i + 1])
	arcs = others


func _crack(at: Vector3) -> void:
	_world.ctx.events.world_fact.emit("lightning_mark_landed", at)


# Where the storm is about to strike. A ball that waits in a thrower carries the mark itself, so it is never out of view.
func strikes_at(ball: Vector3) -> Vector3:
	return ball if _warns_thrower() else carry.needle()


# Whether the bolt at that mark can be taken now.
func strikes_now() -> bool:
	return carry.live() and not _warns_thrower()


func _warns_thrower() -> bool:
	return thrower_warning() >= 0.0


# How much of the warning is still to run for a ball that waits in a thrower, from 1 to 0. Below 0 there is none.
func thrower_warning() -> float:
	return _machines.storm_warning() if is_physics_processing() and relay == null and _machines != null else -1.0


func _sound(ball: Vector3) -> void:
	if _voice == null:
		return
	var holding := carry.seconds_left() > 0.0
	var post := relay.target() if holding and relay != null else Vector3.INF
	if not post.is_finite():
		_hum.stop()
	else:
		_hum.global_position = post + Vector3.UP * 3.0
		_hum.pitch_scale = HUM_PITCH
		if not _hum.playing:
			_hum.play()
	_sound_warning(ball)
	var strikes: Vector3 = carry.needle()
	if not holding and not strikes.is_finite():
		_voice.stop()
		return
	var burn := 1.0 - carry.seconds_left() / Strike.FUSE_S
	_voice.global_position = ball if holding else strikes + Vector3.UP * 3.0
	_voice.pitch_scale = lerpf(0.75, 1.85, burn) if holding else (0.7 if carry.live() else 0.48)
	_voice.volume_db = lerpf(-12, -5, burn) if holding else -3.0
	if not _voice.playing:
		_voice.play()


func _sound_warning(ball: Vector3) -> void:
	var left := thrower_warning()
	if left < 0.0:
		_nears.stop()
		return
	_nears.global_position = ball
	_nears.pitch_scale = lerpf(1.3, 0.7, left)
	_nears.volume_db = linear_to_db(clampf((1.0 - left) / COMES_UP, 0.01, 1.0))
	if not _nears.playing:
		_nears.play(SWELLED_S)
