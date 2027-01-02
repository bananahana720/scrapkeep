extends "res://src/combat/ultimate.gd"

const Sticky := preload("res://src/combat/sticky.gd")
const CombatHost := preload("res://src/combat/combat_host.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameContext := preload("res://src/core/context.gd")
const Devices := preload("res://src/core/devices.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")

const IDS := ["windhover", "air_raid", "minelayer"]
const MUZZLE := 1.25
const STUFF_REACH := 0.8
const CABLE_SPEED := 60.0
const CABLE_DAMAGE := 28.0
const CABLE_RADIUS := 4.0
const BODY_FUSE := 2.0
const WALL_FUSE := 6.0
const HOVER_HEIGHT := 14.0
const HOVER_RADIUS := 15.0
const MINE_CAP := Devices.KEST_MINE_CAP
const MINE_FUSE := Devices.ROWS[Devices.KEST_MINE]["lifetime"]
const MINE_REACH := 2.0
const NOTES := [62, 57, 53]
const LOG_CAP := 2048

var payloads
var cable := {}
var _loaded_cable := false
var _cable_burst := false
var _cast := {}
var _groups: Array = []
var _heavy := {}
var _mines: Array = []
var _rolls: Array = []
var roll_log: Array = []
var volley_log: Array = []
var _half_clock := 0.0
var _total_beat := 0
var _encored := false
var _banked_speed := 0.0
var _exit_heading := Vector3.FORWARD
var _landed_at := -INF
var _last_throw := -INF
var _cards_pending := {}
var _last_discovery_frame := -1
var rocket_left := 0.0
var rocket_cooldown_scale := 1.0
var trace_left := 0.0
var last_trace: Dictionary = {}
var _trace_cleared := true


static func line_row(combat_ref) -> Dictionary:
	return {"on_body": func(body: Node3D, fraction: float, mult: float): combat_ref.ultimate.cable_body(body, fraction, mult),
		"on_world": func(at: Vector3, fraction: float, mult: float): combat_ref.ultimate.cable_world(at, fraction, mult),
		"geometry": func(fraction: float): return combat_ref.ultimate.cable_geometry(fraction)}


func setup(ctx_ref, combat_ref) -> void:
	super.setup(ctx_ref, combat_ref)
	register_kest()


func register_kest() -> void:
	payloads = Sticky.new()
	payloads.name = "KestPayloads"
	add_child(payloads)
	for id in IDS:
		register(id, {"tech": tech, "peak": peak, "landing": landing})
	ctx.events.line_skill_loaded.connect(func(id: String, _seconds: float):
		if id == "cable_charge":
			_loaded_cable = true)
	ctx.events.line_skill_expired.connect(func(id: String):
		if id == "cable_charge":
			_loaded_cable = false)
	ctx.events.line_skill_fired.connect(func(id: String, _body: Node3D, at: Vector3, _on: String):
		if id == "cable_charge":
			_queue_discover("kest_cable_charge", at, "loaded_line" if cable.get("_loaded", false) else ""))
	ctx.events.ultimate_landed.connect(func(id: String, at: Vector3, _hits: int, _damage: float):
		if id == "windhover":
			_queue_discover("kest_windhover", at, "set_piece"))
	ctx.events.line_state_changed.connect(func(state: String, _body: Node3D, _at: Vector3, _cause: String):
		if state in ["let_go", "broke"]:
			_end_cable())
	ctx.events.harpoon_smashed.connect(func(_body: Node3D, _at: Vector3, _speed: float): _end_cable())
	ctx.events.rocket_jumped.connect(func(at: Vector3, _speed: float):
		if _cable_burst:
			_queue_discover("kest_blast_vault", at))
	ctx.events.synergy_discovered.connect(func(_id: String, _category: String, _first: bool):
		_last_discovery_frame = Engine.get_physics_frames())
	ctx.events.world_entered.connect(homecoming)
	ctx.events.stage_content_cleared.connect(func(_reason: String): clear_payloads())
	ctx.events.run_ended.connect(func(_won: bool): clear_payloads())
	ctx.events.player_died.connect(clear_payloads)
	ctx.events.run_started.connect(func(_class_id: String):
		clear_payloads()
		_cards_pending = {})


static func targets_for_class(heft_class: int) -> int:
	return 4 if heft_class >= 4 else 3


static func minis_per_throw(heft_class: int) -> int:
	return targets_for_class(heft_class)


func volley_targets() -> int:
	if _ult_id() not in IDS:
		return super.volley_targets()
	return targets_for_class(_heft_index() + 1) + int(_knob("ult_volley", 0))


func homecoming(world: int) -> void:
	if world == 3 and ctx.run.class_def != null and ctx.run.class_def.id == "demolitions_caster":
		_queue_discover("kest_homecoming", ctx.player.ball_position())


func _queue_discover(id: String, at: Vector3, framework := "") -> void:
	if not combat.discovered.has(id) and not _cards_pending.has(id):
		_cards_pending[id] = {"at": at, "frame": Engine.get_physics_frames(), "framework": framework}


func flush_discoveries() -> void:
	var frame := Engine.get_physics_frames()
	if frame <= _last_discovery_frame:
		return
	for id in _cards_pending.keys():
		var row: Dictionary = _cards_pending[id]
		if frame <= int(row["frame"]) or (row["framework"] != "" and not ctx.codex.known(row["framework"])):
			continue
		_cards_pending.erase(id)
		combat.discover(id, row["at"])
		break


func clear_payloads() -> void:
	if payloads != null:
		for charge in payloads.charges:
			combat.devices.remove(int(charge.get("device_id", 0)))
		payloads.clear()
	cable = {}
	_loaded_cable = false
	_groups = []
	_heavy = {}
	_mines = []
	_rolls = []
	roll_log.clear()
	volley_log.clear()
	_cast = {}
	ctx.player.indicator.clear("kest_caught")
	ctx.player.indicator.clear("kest_cable")


func cable_body(body: Node3D, _fraction: float, _mult: float) -> void:
	_cable(ctx.player.kit.anchor, body)


func cable_world(at: Vector3, _fraction: float, _mult: float) -> void:
	_cable(at, null)


func _cable(at: Vector3, rider: Node3D) -> void:
	_end_cable()
	var loaded := _loaded_cable
	_loaded_cable = false
	var travel: float = 0.0 if loaded else ctx.player.ball_position().distance_to(at) / CABLE_SPEED
	cable = payloads.drop(ctx.player.ball_position() if travel > 0.0 else at,
		CABLE_DAMAGE, CABLE_RADIUS, INF, INF)
	cable["_source"] = "line"
	cable["_loaded"] = loaded
	cable["_cable"] = true
	cable["_travel"] = travel
	cable["_duration"] = travel
	cable["_anchor"] = at
	cable["_body"] = rider
	cable["_start"] = ctx.player.ball_position()
	cable["_fuse"] = BODY_FUSE if rider != null else WALL_FUSE
	_sound("cable_kest_fizz", false, pow(2.0, float(maxi(ctx.player.chain.combo - 1, 0)) / 12.0))
	if travel <= 0.0:
		_set_cable()
	if rider == null:
		ctx.player.refresh_air_draw()
		if at.y > ctx.player.ball_position().y + 1.0:
			ctx.player.apply_spire_vault(at)
	combat.refresh_kest_fuse_trace()
	ctx.player.indicator.set_shape("kest_cable", cable_geometry(1.0))


func _set_cable() -> void:
	cable["pos"] = cable["_anchor"]
	cable["rider"] = cable["_body"]
	cable["damage"] = CABLE_DAMAGE * ctx.player.chain.multiplier()
	cable["born"] = combat.sim_clock()
	cable["fuse"] = cable["_fuse"]
	cable["_set"] = true
	_sound("cable_kest_set")


func cable_geometry(_fraction: float) -> Dictionary:
	var at: Vector3 = ctx.player.kit.anchor if ctx.player.kit.hooked else ctx.player.ball_position()
	return ctx.player.yours({"kind": "ring", "centre": at, "radius": CABLE_RADIUS, "fill": 1.0})


func _end_cable() -> void:
	if cable.is_empty():
		return
	var c := cable
	var was_world: bool = c.get("_body") == null
	var anchor_pt: Vector3 = c.get("_anchor", Vector3.ZERO)
	cable = {}
	ctx.player.indicator.clear("kest_cable")
	var rocket_before: float = combat.rocket_left()
	if payloads.charges.has(c):
		if not c.get("_set", false):
			c["pos"] = c["_anchor"]
			c["damage"] = CABLE_DAMAGE * ctx.player.chain.multiplier()
		_detonate_payload(_take_payload(c))
	if was_world and ctx != null and ctx.player != null:
		ctx.player.refresh_air_draw()
		if combat.rocket_left() <= rocket_before and not ctx.player.state.grounded:
			ctx.player.apply_spire_vault(anchor_pt)


func plan(ball: Vector3, aim: Dictionary, paths: Array = []) -> Dictionary:
	var id := _ult_id()
	if id not in IDS:
		return super.plan(ball, aim, paths)
	var p := super.plan(ball, aim, paths)
	if ctx.player.kit.hooked and id != "minelayer":
		p["path"] = "arc"
		p["to"] = ctx.player.kit.anchor
		p["target"] = ctx.player.kit.anchor_body if ctx.player.kit.on_body else null
		var seconds := round_flight(ball.distance_to(p["to"]), _beat_now())
		var count := _beats_in(seconds, _beat_now())
		var each := seconds / count
		count += int(_knob("ult_beats", 0))
		p["beats"] = count
		p["flight"] = count * each
		p["seconds"] = windup_seconds() + p["flight"]
		p["legs"] = [{"mode": "arc", "to": p["to"], "beats": count, "seconds": count * each, "strike": true}]
	if id == "windhover" and p["path"] != "hop":
		var b: Vector3 = p["to"]
		var h := b + Vector3.UP * HOVER_HEIGHT
		var each := float(p["flight"]) / int(p["beats"])
		var arc_beats := maxi(1, int(p["beats"]) - 1)
		p["path"] = "arc"
		p["hover"] = h
		p["legs"] = [{"mode": "arc", "to": h, "beats": arc_beats, "seconds": arc_beats * each, "strike": false},
			{"mode": "hold", "to": h, "beats": 2, "seconds": 2 * each, "strike": false},
			{"mode": "line", "to": b, "beats": 1, "seconds": each, "strike": true}]
		p["beats"] = arc_beats + 3
		p["flight"] = (arc_beats + 3) * each
		p["seconds"] = windup_seconds() + p["flight"]
	return p


func start(p: Dictionary) -> void:
	if _ult_id() not in IDS:
		super.start(p)
		return
	if not meter.full() or p.is_empty():
		return
	_groups = []
	_heavy = {}
	_mines = []
	_cast = {"id": _ult_id(), "targets": {}, "landed": false, "posture": {}}
	_total_beat = 0
	_encored = false
	_banked_speed = ctx.player.planar_velocity().length()
	var heading: Vector3 = p["to"] - p["from"]
	heading.y = 0.0
	_exit_heading = heading.normalized() if heading.length() > 0.01 else Vector3.FORWARD
	super.start(p)
	_cast["posture"] = _posture_spent
	_hold_cloak()


func _carrier(from: Vector3, leg: Dictionary) -> RideRail:
	if String(leg["mode"]) != "hold":
		return super._carrier(from, leg)
	var hold := leg.duplicate()
	hold["mode"] = "line"
	return super._carrier(from, hold)


func _begin_flight() -> void:
	super._begin_flight()
	_half_clock = 0.0


func _fly(delta: float) -> void:
	if _id not in IDS:
		super._fly(delta)
		return
	var player = ctx.player
	var ball: Vector3 = player.ball_position()
	if _leg_time > 0.1 and ball.distance_to(_expected) > BLOCKED:
		_land(ball)
		return
	_leg_time += delta
	_beat_clock += delta
	_half_clock += delta
	var leg: Dictionary = _plan["legs"][_leg]
	if _id == "minelayer":
		while _half_clock >= _beat_len * 0.5:
			_half_clock -= _beat_len * 0.5
			_drop_mines(ball, HEFT_MULT[_heft_index()])
	while _beat_clock >= _beat_len and _beat < _beats:
		_beat_clock -= _beat_len
		_beat += 1
		_total_beat += 1
		if _id != "windhover" or String(leg["mode"]) != "line":
			_volley()
		var peak_now: bool = String(leg["mode"]) == "hold" if _id == "windhover" and _plan.has("hover") else _beat >= ceili(_beats / 2.0)
		if not _peaked and peak_now:
			_peaked = true
			_peak(ball)
	var v = _ride.step(delta)
	if v == null:
		_land(_ride.target)
		return
	var side := Vector3(-_ride.heading.z, 0.0, _ride.heading.x)
	var want: float = clampf(_offset + float(player.intent.move.x) * STEER_SPEED * delta, -CORRIDOR, CORRIDOR)
	var steer: float = (want - _offset) / delta if delta > 0.0 else 0.0
	_offset = want
	_expected = _ride.point_at(_ride.time) + side * _offset
	player.end_smash()
	player.set_velocity_now(v + side * steer, "ultimate")


func _land(at: Vector3) -> void:
	if _id not in IDS:
		super._land(at)
		return
	var legs: Array = _plan["legs"]
	var leg: Dictionary = legs[_leg]
	_leg += 1
	if bool(leg.get("strike", true)):
		_strike(at)
		if _leg == legs.size() and not _encored and bool(_knob("ult_encore", false)):
			var next = _encore_target(at)
			if next != null:
				_encored = true
				var mode := "line" if _id == "minelayer" else "arc"
				legs.append({"mode": mode, "to": next, "beats": 4, "seconds": 4 * _beat_len, "strike": true})
	if _leg < legs.size():
		ctx.player.body().global_position = at
		_offset = 0.0
		_begin_flight()
		return
	_ride = null
	ctx.player.set_velocity_now(_exit_heading * _banked_speed, "ultimate")
	_phase = RECOVER
	_left = RECOVER_SECONDS
	ctx.run.set_meta("ultimate_record", _record)
	combat.cloak_left = Weapons.CLOAK_SECONDS
	ctx.player.kit.cloaked = true
	_landed_at = _clock


func _draw_path(p: Dictionary) -> void:
	if _ult_id() not in IDS:
		super._draw_path(p)
		return
	var from: Vector3 = p["from"]
	for leg in p["legs"]:
		var ride = _carrier(from, leg)
		if String(leg["mode"]) == "hold":
			combat.effects.ring(leg["to"], 1.0, Palette.ARC)
		else:
			for i in 16:
				combat.effects.arc(ride.point_at(ride.flight * i / 16.0), ride.point_at(ride.flight * (i + 1) / 16.0), Palette.ARC)
		from = leg["to"]
	combat.effects.ring(p["to"], landing_radius() + (1.0 if _ult_id() == "windhover" else 0.0), Palette.ARC)


func tech(_beat_number: int, ball: Vector3, aim: Vector3, heft_mult: float) -> int:
	_last_throw = _clock
	if _id == "minelayer":
		return 0
	if _id == "air_raid":
		var spot := _throw_point(ball)
		var group: Array = []
		var count := minis_per_throw(_heft_index() + 1) + int(_knob("ult_volley", 0))
		for i in count:
			var angle := TAU * i / count
			group.append(_drop(spot + Vector3(cos(angle), 0.0, sin(angle)) * 3.0, 12.0 * heft_mult, 2.5))
		_groups.append(group)
		_sound("raid_kest_tick")
		return 0
	var picks: Array = []
	var b: Vector3 = _plan["to"]
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or enemy.is_dead() or enemy.global_position.distance_to(b) > HOVER_RADIUS:
			continue
		var to: Vector3 = enemy.global_position - ball
		var bias := 0.0 if aim.length() > 0.01 and to.length() > 0.01 and aim.angle_to(to) <= deg_to_rad(VOLLEY_BIAS_DEG) else 100.0
		picks.append([bias + to.length(), enemy])
	picks.sort_custom(func(a, other): return a[0] < other[0])
	var targets: Array = picks.slice(0, volley_targets())
	if targets.is_empty():
		_shell(ball, b, heft_mult)
	for pick in targets:
		_shell(ball, pick[1].global_position, heft_mult)
	if volley_log.size() >= LOG_CAP:
		volley_log.pop_front()
	volley_log.append({"beat": _total_beat, "targets": targets.size(), "centre": b})
	_sound("tick_kest_%d" % NOTES[posmod(_total_beat - 1, NOTES.size())])
	return 0


func _shell(ball: Vector3, at: Vector3, mult: float) -> void:
	var charge: Dictionary = payloads.throw(ball, at, 12.0 * mult, 3.0, 0.6, false, Sticky.CONTACT_REACH, combat.sim_clock())
	_tag(charge)
	combat.effects.ring(at, 3.0, ClassDef.KEST_COLOR)


func _throw_point(ball: Vector3) -> Vector3:
	var track: Vector3 = combat.floor_at(ball)
	var aim = _ground_hit(_live_aim(), ARC_REACH[_heft_index()])
	if aim == null:
		return track
	var flat: Vector3 = aim - track
	flat.y = 0.0
	return combat.floor_at(track + flat.limit_length(12.0))


func _tag(charge: Dictionary) -> void:
	charge["_source"] = "ultimate"
	charge["_kest_cast"] = _cast
	charge["proc_coeff"] = 0.25


func _drop(at: Vector3, damage: float, radius: float) -> Dictionary:
	var kind := Devices.KEST_MINE if _id == "minelayer" else Devices.KEST_RAID
	var placed: Dictionary = combat.devices.deploy(kind, at)
	for id in placed["evicted"]:
		for old in payloads.charges.duplicate():
			if int(old.get("device_id", 0)) != int(id):
				continue
			if kind == Devices.KEST_MINE:
				_detonate_payload(_take_payload(old))
			else:
				_take_payload(old)
	if int(placed["id"]) == 0:
		return {}
	var c: Dictionary = payloads.drop(at, damage, radius, INF, INF, MINE_REACH, combat.sim_clock())
	c["device_id"] = int(placed["id"])
	var node: Node3D = c["node"]
	node.tree_exiting.connect(func():
		combat.devices.remove(int(c["device_id"]))
		payloads.charges.erase(c))
	_tag(c)
	c["_inert"] = true
	return c


func _drop_mines(ball: Vector3, mult: float) -> void:
	var count := 2 if int(_knob("ult_volley", 0)) > 0 else 1
	for i in count:
		var at: Vector3 = combat.floor_at(ball) + Vector3(1.5 * (i - 0.5) if count == 2 else 0.0, 0.0, 0.0)
		_mines.append(_drop(at, 10.0 * mult, 2.5))
		_bound_mines()
	_sound("raid_kest_tick")


func _bound_mines() -> void:
	_mines = _mines.filter(func(c): return payloads.charges.has(c))
	while _mines.size() > MINE_CAP:
		var oldest: Dictionary = _mines.pop_front()
		oldest["_inert"] = false
		_detonate_payload(_take_payload(oldest))


func peak(at: Vector3) -> void:
	_hold_cloak()
	combat.effects.ring(at, 3.0, ClassDef.KEST_COLOR)
	combat.effects.shockwave(at + Vector3.UP * 0.2, 3.0, ClassDef.KEST_COLOR)
	if _id != "windhover":
		_heavy = _drop(_throw_point(at) if _id == "air_raid" else combat.floor_at(at), 30.0 * HEFT_MULT[_heft_index()], 5.0)
		if _id == "minelayer":
			_mines.append(_heavy)
			_bound_mines()


func landing(at: Vector3, heft_mult: float, chain_mult: float) -> Array:
	var radius := landing_radius() + (1.0 if _id == "windhover" else 0.0)
	var damage := LANDING_DAMAGE * heft_mult * chain_mult * (1.25 if _id == "windhover" else 1.0)
	var hits := 0
	var dealt := 0.0
	_cast["landed"] = true
	combat.effects.ring(at, radius, ClassDef.KEST_COLOR)
	combat.effects.shockwave(at + Vector3.UP * 0.15, radius, ClassDef.KEST_COLOR)
	ctx.break_props(at, radius, "ultimate")
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or enemy.is_dead() or enemy.global_position.distance_to(at) > radius:
			continue
		_note_target(enemy, _cast)
		dealt += combat.apply_ult_hit(enemy, "ultimate", damage, at, true)
		hits += 1
	if _id == "minelayer":
		for c in _mines:
			if payloads.charges.has(c) and c.get("_inert", false):
				c["_inert"] = false
				c["arm"] = 0.0
				c["fuse"] = MINE_FUSE
	if _id == "air_raid":
		if payloads.charges.has(_heavy):
			_heavy["_inert"] = false
			_detonate_payload(_take_payload(_heavy))
		var eighth := _beat_len * 0.5
		var first := (floorf(RECOVER_SECONDS / eighth) + 1.0) * eighth
		for i in _groups.size():
			_rolls.append({"at": _clock + first + i * eighth, "group": _groups[_groups.size() - i - 1], "index": _groups.size() - i - 1})
		_groups = []
	_check_grant(_cast, at)
	return [hits, dealt]


func _note_target(enemy: Node3D, cast: Dictionary) -> void:
	if cast.is_empty():
		return
	cast["targets"][enemy.get_instance_id()] = true
	_check_grant(cast, enemy.global_position)


func _check_grant(cast: Dictionary, at: Vector3) -> void:
	if cast.get("id", "") == "windhover" and cast.get("landed", false) and cast["targets"].size() >= 8 and ctx.codex.known("set_piece"):
		_queue_discover("kest_tick_tick_boom", at, "set_piece")


func blast_hit(charge: Dictionary, enemy: Node3D, damage: float, at: Vector3) -> float:
	var cast: Dictionary = charge["_kest_cast"]
	_note_target(enemy, cast)
	var held := _posture_spent
	_posture_spent = cast["posture"]
	var dealt: float = combat.apply_ult_hit(enemy, "sticky", damage, at, false)
	_posture_spent = held
	if cast == _cast:
		_record["volley_hits"] = int(_record.get("volley_hits", 0)) + 1
		_record["damage"] = float(_record.get("damage", 0.0)) + dealt
	return dealt


func _detonate_payload(charge: Dictionary) -> void:
	_cable_burst = charge.get("_cable", false) and charge.get("_body") == null
	combat.detonate_charge(charge)
	_cable_burst = false
	if charge.get("_cable", false):
		cable = {}
		ctx.player.indicator.clear("kest_cable")
		_sound("cable_kest_blast")


func _hold_cloak() -> void:
	combat.start_cloak()
	combat.cloak_left = INF
	ctx.player.kit.cloaked = true


func _end(reason: String, refunded: bool) -> void:
	if _id in IDS:
		for c in payloads.charges.duplicate():
			if c.get("_inert", false):
				_take_payload(c)
		_groups = []
		_mines = []
		combat.cloak_left = Weapons.CLOAK_SECONDS
	super._end(reason, refunded)


func step(delta: float) -> void:
	if payloads != null:
		flush_discoveries()
		if ctx.flow.in_play():
			_step_payloads(delta)
		var gauge = ctx.player.abilities.gauge("special")
		if gauge == null or not gauge.charging:
			ctx.player.indicator.clear("kest_caught")
	super.step(delta)


func _step_payloads(delta: float) -> void:
	if cable.is_empty() and _rolls.is_empty() and payloads.is_idle() \
			and not (_id == "windhover" and _cast.get("landed", false)):
		return
	if not cable.is_empty() and payloads.charges.has(cable):
		if not ctx.player.kit.hooked:
			_end_cable()
		elif not cable.get("_set", false):
			cable["_travel"] = maxf(0.0, float(cable["_travel"]) - delta)
			cable["pos"] = (cable["_start"] as Vector3).lerp(cable["_anchor"], 1.0 - float(cable["_travel"]) / maxf(0.0001, cable["_duration"]))
			if float(cable["_travel"]) <= 0.00001:
				_set_cable()
	for roll in _rolls.duplicate():
		if _clock + delta < float(roll["at"]) - 0.00001:
			continue
		for c in roll["group"]:
			if payloads.charges.has(c):
				c["_inert"] = false
				_detonate_payload(_take_payload(c))
		if roll_log.size() >= LOG_CAP:
			roll_log.pop_front()
		roll_log.append({"at": roll["at"], "index": roll["index"]})
		var audio = ctx.root.presentation.audio if ctx.root.get("presentation") != null else null
		if audio != null:
			audio.kest_roll(NOTES[posmod(roll_log.size() - 1, NOTES.size())])
		_rolls.erase(roll)
	if not payloads.is_idle():
		for c in payloads.step(delta, _space(), get_tree().get_nodes_in_group("enemy")):
			combat.devices.remove(int(c.get("device_id", 0)))
			_detonate_payload(c)
	if _id == "windhover" and _cast.get("landed", false):
		_check_grant(_cast, ctx.player.ball_position())


func caught_charges() -> Array:
	return payloads.charges if payloads != null else []


func take_charge(c: Dictionary) -> Dictionary:
	if c == cable:
		cable = {}
		ctx.player.indicator.clear("kest_cable")
	return _take_payload(c)


func _take_payload(charge: Dictionary) -> Dictionary:
	combat.devices.remove(int(charge.get("device_id", 0)))
	return payloads.take(charge)


func kest_cage_state() -> Dictionary:
	var riding := active() and _id in IDS
	var ready := meter.full()
	var gliding: bool = ctx.player.kit.gliding
	var bands := volley_targets()
	var age := _clock - _last_throw
	var recovering := _clock - _landed_at
	var loaded: bool = not combat.line_load().is_empty() and not ready and not riding
	var glow := 1.0 if riding else (0.8 + 0.2 * sin(_clock * TAU) if ready else (1.0 if FlashGuard.blink(posmod(int(_clock * 4.0), 2) == 0) else 0.0) if loaded else 0.2)
	if ctx.player.kit.cloaked and not riding:
		glow = 0.0
	return {"heft_class": _heft_index() + 1, "vent_angle": PI * 0.5 if gliding or riding else (PI / 6.0 if ready else 0.0),
		"fuse_glow": glow, "fuse_boost": ready or riding,
		"fuse_blink": loaded, "smoke": ctx.player.kit.cloaked,
		"mortar_pitch": PI / 4.0 if riding else (PI / 9.0 if ready else 0.0),
		"mortar_recoil": 0.08 * maxf(0.0, 1.0 - age / 0.12), "satchel_bands": bands,
		"lit_count": maxi(0, bands - posmod(_total_beat, bands)) if riding else (bands if ready else roundi(bands * clampf(recovering / 0.4, 0.0, 1.0)) if recovering < 0.4 else 0)}


func _sound(sound: String, grid := true, pitch := 1.0) -> void:
	var audio = ctx.root.presentation.audio if ctx.root.get("presentation") != null else null
	if audio == null:
		return
	var kind := "line_skill_fired" if sound.begins_with("cable_") else "ultimate_peak"
	audio.kest_cue(kind, sound, "beat" if grid else "now", pitch)


func tick_rocket(delta: float) -> void:
	rocket_left = maxf(0.0, rocket_left - delta)


func reset_trace() -> void:
	trace_left = 0.0
	last_trace = {}
	_trace_cleared = true


func refresh_fuse_trace(seconds := Weapons.KEST_FUSE_TRACE_HOLD_S) -> void:
	trace_left = maxf(trace_left, maxf(seconds, 0.0))


func step_fuse_trace(delta: float, is_kest: bool, scan_fn: Callable) -> void:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	if not is_kest:
		trace_left = 0.0
		if not _trace_cleared:
			_trace_cleared = true
			last_trace = {}
			var hfx_c: Node = c.hero_fx()
			if hfx_c != null:
				hfx_c.call("clear_kest_fuse_trace")
		return
	trace_left = maxf(0.0, trace_left - delta)
	var abilities: AbilityState = gctx.player.abilities
	var wg: AbilityState.Gauge = abilities.gauge(AbilityState.WEAPON)
	var drawing: bool = (wg != null and wg.charging) or bool(gctx.player.air_draw_active)
	if not drawing and trace_left <= 0.0:
		if not _trace_cleared:
			_trace_cleared = true
			var hfx_c: Node = c.hero_fx()
			if hfx_c != null:
				hfx_c.call("clear_kest_fuse_trace")
		return
	_trace_cleared = false
	last_trace = scan_fn.call()
	var hfx: Node = c.hero_fx()
	if hfx != null:
		hfx.call("set_kest_fuse_trace", last_trace)


func step_sticky_weapon(intent: Intent, delta: float, shots: Array = []) -> void:
	var gctx: GameContext = ctx
	var abilities: AbilityState = gctx.player.abilities
	var gauge: AbilityState.Gauge = abilities.gauge(AbilityState.WEAPON)
	if gauge == null:
		return
	var p: Pattern = _lob_pattern()
	if p != null and p.trigger == Pattern.TRIGGER_LOB_SNAP:
		_step_lob_snap(abilities, gauge, p, intent, delta, shots)
		return
	if not gauge.charging and (intent.fire_pressed or intent.fire_held) and abilities.ready(AbilityState.WEAPON):
		gauge.begin()
	var ind: Indicator = gctx.player.indicator
	if not gauge.charging:
		ind.clear("weapon")
		ind.clear("landing")
		return
	if not gauge.step(delta, intent.fire_held):
		_draw_throw(_throw_landing(gauge.fraction()))
		return
	var drop_info := _throw_landing(gauge.fired_fraction)
	_draw_throw(drop_info)
	if _cancel_if_blocked(abilities, drop_info):
		return
	var _spent := abilities.spend(AbilityState.WEAPON)
	throw_sticky(drop_info["point"])


func _step_lob_snap(abilities: AbilityState, gauge: AbilityState.Gauge, p: Pattern, intent: Intent, delta: float, shots: Array) -> void:
	if _handle_lob_snap_shots(abilities, gauge, shots):
		return
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var snap: Dictionary = c.weapon_driver.state_snapshot()
	var snap_locked: bool = bool(snap.get("snap_locked", false))
	var can_open: bool = abilities.ready(AbilityState.WEAPON) and not snap_locked \
		and (p.floor_s <= 0.601 or float(snap.get("cooldown", 0.0)) <= 0.0)
	var want_open: bool = intent.fire_pressed or (intent.fire_held and not snap_locked) or bool(snap.get("buffered", false))
	if not gauge.charging and want_open and can_open:
		c.weapon_driver.consume_buffer()
		gauge.begin()
	c.weapon_driver.set_lob_charging(gauge.charging)
	var ind: Indicator = gctx.player.indicator
	if not gauge.charging:
		ind.clear("weapon")
		ind.clear("landing")
		return
	var held_before: float = gauge.held
	var primer_hot: bool = bool(snap.get("primer_hot", false))
	if not gauge.step(delta, intent.fire_held):
		c.weapon_driver.set_lob_charging(gauge.charging)
		_draw_throw(_throw_landing(gauge.fraction(), gauge.held), gauge.fraction(), primer_hot)
		return
	c.weapon_driver.set_lob_charging(false)
	var drop_info := _throw_landing(gauge.fired_fraction, held_before)
	_draw_throw(drop_info, gauge.fired_fraction, primer_hot)
	if _cancel_if_blocked(abilities, drop_info):
		return
	var _spent := abilities.spend(AbilityState.WEAPON)
	var tok: int = c.weapon_driver.commit_lob_throw(1.0, primer_hot, not gctx.player.state.on_floor())
	throw_sticky(drop_info["point"], tok, bool(drop_info.get("tail_drop", false)), gauge.fired_fraction, primer_hot)


func _handle_lob_snap_shots(abilities: AbilityState, gauge: AbilityState.Gauge, shots: Array) -> bool:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var ind: Indicator = gctx.player.indicator
	var st: Sticky = c.sticky_host()
	for shot: Dictionary in shots:
		var skind := String(shot.get("kind", ""))
		if skind == WeaponDriver.SHOT_SNAP or skind == WeaponDriver.SHOT_SNAP_AIRBURST:
			if gauge.charging:
				var _cancelled := gauge.cancel()
			ind.clear("weapon")
			ind.clear("landing")
			var tok: int = int(shot.get("token", 0))
			var targets: Array[Dictionary] = []
			for charge_item: Dictionary in st.live():
				if tok <= 0 or int(charge_item.get("snap_token", 0)) == tok:
					targets.append(charge_item)
			for charge_item: Dictionary in targets:
				detonate(st.take(charge_item), true, shot)
			return true
		if skind == WeaponDriver.SHOT_MISFIRE:
			if gauge.charging:
				var _cancelled := gauge.cancel()
			c.weapon_driver.set_lob_charging(false)
			ind.clear("weapon")
			ind.clear("landing")
			var _spent := abilities.spend(AbilityState.WEAPON)
			var dud_land := _throw_landing(0.0, 0.0)
			throw_sticky(dud_land["point"], 0, true, 0.0, false, float(shot.get("damage_mult", 0.70)))
			return true
	return false


func _cancel_if_blocked(abilities: AbilityState, drop_info: Dictionary) -> bool:
	var gctx: GameContext = ctx
	var ind: Indicator = gctx.player.indicator
	if bool(drop_info["blocked"]):
		ind.collapse("weapon")
		ind.collapse("landing")
		gctx.events.gauge_cancelled.emit(abilities.id_of(AbilityState.WEAPON), "blocked")
		return true
	ind.clear("weapon")
	ind.clear("landing")
	return false


func _throw_origin() -> Vector3:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	return gctx.player.ball_position() + c.flat_aim() * MUZZLE + Vector3.UP * 0.6


func _lob_pattern() -> Pattern:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var abilities: AbilityState = gctx.player.abilities
	return c.pattern_of(String(abilities.cap(AbilityState.WEAPON, "pattern", abilities.id_of(AbilityState.WEAPON))))


func _throw_landing(f: float, held_s := -1.0) -> Dictionary:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var p: Pattern = _lob_pattern()
	var tail_drop := false
	var flat: Vector3
	if p != null and p.trigger == Pattern.TRIGGER_LOB_SNAP:
		var hold_time := held_s if held_s >= 0.0 else f * Weapons.STICKY_CHARGE_MAX
		var ride: bool = bool(c.knob("blast_ride"))
		if hold_time < (Weapons.RIDE_TAP_S if ride else Weapons.STICKY_TAIL_HOLD_S):
			tail_drop = true
			var pv: Vector3 = gctx.player.planar_velocity()
			var tail_dir: Vector3 = -pv.normalized() if pv.length() > 0.5 else -c.flat_aim()
			flat = gctx.player.ball_position() + tail_dir * Weapons.STICKY_TAIL_OFFSET
			if ride:
				return {"point": flat + Vector3.DOWN * 0.6, "blocked": false, "tail_drop": true}
		else:
			var reach := AbilityState.Gauge.scaled(f, 0.0, p.range_m * gctx.tuning.mod("weapon_range"))
			flat = gctx.player.ball_position() + c.flat_aim() * reach
	else:
		var reach := AbilityState.Gauge.scaled(f, Weapons.STICKY_THROW_MIN, p.range_m * gctx.tuning.mod("weapon_range"))
		flat = gctx.player.ball_position() + c.flat_aim() * reach
	var space: PhysicsDirectSpaceState3D = gctx.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(flat + Vector3.UP * 30.0, flat + Vector3.DOWN * 60.0, 1))
	if hit.is_empty():
		return {"point": flat + Vector3.DOWN * 0.9, "blocked": true, "tail_drop": tail_drop}
	return {"point": hit["position"], "blocked": false, "tail_drop": tail_drop}


static func sticky_ballistic_opts_from(origin: Vector3, feel: WeaponFeelProfile, drop_at: Vector3, frac: float, primer_hot: bool) -> Dictionary:
	var pace := lerpf(feel.sticky_speed_range.x, feel.sticky_speed_range.y, clampf(frac, 0.0, 1.0)) * (1.25 if primer_hot else 1.0)
	var flight := clampf(origin.distance_to(drop_at) / pace, 0.2, 1.4)
	var vel := (drop_at - origin) / flight + Vector3.UP * (0.5 * float(feel.gravity_mps2) * flight)
	return {
		"velocity": vel, "gravity": float(feel.gravity_mps2), "bounces": int(feel.skip_bounces),
		"restitution": float(feel.sticky_restitution), "stick_normal_y": float(feel.sticky_stick_normal_y),
		"bank_bonus_mult": float(feel.sticky_bank_bonus_mult), "primer_hot": primer_hot,
		"flight": flight, "max_flight": 2.4,
	}


func _draw_throw(drop_info: Dictionary, frac := -1.0, primer_hot := false) -> void:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var at: Vector3 = drop_info["point"]
	var blocked: bool = bool(drop_info["blocked"])
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(Weapons.STICKY_CHARGE)
	var origin := _throw_origin()
	var pts: PackedVector3Array
	if feel != null and bool(feel.recoil_ballistics_enabled) and not bool(drop_info.get("tail_drop", false)) and frac >= 0.0:
		var bopts := sticky_ballistic_opts_from(origin, feel, at, frac, primer_hot)
		pts = Sticky.arc_points_ballistic(origin, bopts["velocity"], float(bopts["flight"]), float(bopts["gravity"]))
	else:
		pts = Sticky.arc_points(origin, at)
	var ind: Indicator = gctx.player.indicator
	ind.set_shape("weapon", gctx.player.yours({"kind": "arc", "points": pts, "blocked": blocked}))
	ind.set_shape("landing", gctx.player.yours({"kind": "ring", "centre": at,
		"radius": _lob_pattern().bolt_radius * c.mass_radius_scale(), "blocked": blocked}))


func throw_sticky(drop_at: Vector3, snap_token := 0, tail_drop := false, frac := 0.5, primer_hot := false, dmg_mult := 1.0) -> void:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var st: Sticky = c.sticky_host()
	var devs: Devices = c.devices_host()
	var p: Pattern = _lob_pattern()
	var abilities: AbilityState = gctx.player.abilities
	var ability_lob: int = int(abilities.cap(AbilityState.WEAPON, "lob", 1))
	var count: int = maxi(ability_lob, p.count if p != null else 1)
	var origin := _throw_origin()
	var crit: bool = c.cloak_left > 0.0
	var damage: float = p.damage * c.damage_mod(Weapons.STICKY_CHARGE) * c.cloak_shot() * dmg_mult
	var ring: float = p.bolt_radius * c.mass_radius_scale()
	var radius: float = ring * (Weapons.RAIN_RADIUS if ability_lob > 1 else 1.0)
	if ability_lob > 1:
		damage *= Weapons.RAIN_DAMAGE / float(ability_lob)
	var live_cap: int = p.max_live if (p != null and p.max_live > 0) else int(c.knob("sticky_max_live"))
	if st.waits:
		live_cap = Sticky.WAIT_LIVE
	devs.set_cap(Devices.STICKY, live_cap if st.waits else live_cap * count)
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(Weapons.STICKY_CHARGE)
	var use_bal := feel != null and bool(feel.recoil_ballistics_enabled) and not tail_drop
	var eff_win: Vector2 = c.weapon_driver.state_snapshot().get("window_range", p.window_s if p != null else Vector2.ZERO)
	var scatter_r: float = ring if ability_lob > 1 else minf(ring * 0.55, 1.4)
	_spawn_sticky_volley(origin, drop_at, count, scatter_r, damage, radius, crit, snap_token, tail_drop, frac, primer_hot, p, feel, use_bal, eff_win)
	if feel != null and bool(feel.recoil_ballistics_enabled):
		var aim_fwd: Vector3 = gctx.aim_forward()
		var throw_dir: Vector3 = aim_fwd.normalized() if aim_fwd.length_squared() > 0.01 else c.flat_aim()
		var _kick := c.apply_weapon_recoil(feel, throw_dir, {"kind": WeaponDriver.SHOT_THROW, "primer_hot": primer_hot})
	c.volleys += 1
	c.last_shot = {"weapon_id": Weapons.STICKY_CHARGE, "from": origin, "to": drop_at, "point": drop_at,
		"blocked": false, "bolts": count, "volley": c.volleys, "radius": radius, "tail_drop": tail_drop,
		"primer_hot": primer_hot, "misfire": dmg_mult < 0.99}
	refresh_fuse_trace()
	gctx.events.shot_fired.emit(Weapons.STICKY_CHARGE, origin, drop_at)


func _spawn_sticky_volley(origin: Vector3, drop_at: Vector3, count: int, scatter_r: float, damage: float, radius: float,
		crit: bool, snap_token: int, tail_drop: bool, frac: float, primer_hot: bool,
		p: Pattern, feel: WeaponFeelProfile, use_bal: bool, eff_win: Vector2) -> void:
	var c: CombatHost = combat
	var st: Sticky = c.sticky_host()
	var devs: Devices = c.devices_host()
	var clock: float = c.clock_now()
	for i in count:
		var live: Array = st.live()
		if live.size() >= devs.cap(Devices.STICKY):
			var oldest: Dictionary = st.take(live[0])
			if not st.waits:
				detonate(oldest)
		var spot := drop_at
		if count > 1:
			var angle := TAU * float(i) / float(count)
			spot = drop_at + Vector3(cos(angle), 0.0, sin(angle)) * scatter_r
		var bopts := sticky_ballistic_opts_from(origin, feel, spot, frac, primer_hot) if use_bal else {}
		var thrown: Dictionary = st.throw(origin, spot, damage, radius, float(c.knob("sticky_fuse")), crit,
			float(c.knob("sticky_reach")), clock, float(c.knob("sticky_ride")), tail_drop, bopts)
		thrown["_source"] = "weapon"
		if snap_token > 0 and p != null and p.trigger == Pattern.TRIGGER_LOB_SNAP:
			thrown["snap_mult"] = p.window_mult
			if st.waits:
				c.weapon_driver.notify_lob_charge_gone(snap_token)
			else:
				st.set_snap_cue(thrown, eff_win, snap_token)
		if tail_drop and bool(c.knob("blast_ride")):
			detonate(st.take(thrown))


func detonate(charge: Dictionary, is_snapped := false, snap_shot := {}) -> void:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var at: Vector3 = charge["pos"]
	var stats := _detonate_stats(charge, is_snapped, snap_shot)
	var radius: float = float(stats["radius"])
	var damage: float = float(stats["damage"])
	var knock: float = float(stats["knock"])
	var charge_src: String = String(charge["_source"]) if charge.has("_source") else "weapon"
	var on_metal := _apply_detonate_hits(charge, at, radius, damage, knock, charge_src)
	c.show_detonate_rings(at, radius, is_snapped)
	if charge_src != "item_proc":
		c.effects_host().blast(at, radius, "metal" if on_metal else c.stuff_under(at))
	gctx.break_props(at, radius, "sticky")
	gctx.events.sticky_detonated.emit(at, bool(charge["crit"]))
	if charge_src != "item_proc" and c.synergy_live("pack_relay"):
		var _relayed := c.trigger_pack_relay(at, "sticky")
	rocket_jump(at)
	c.start_cloak()
	_after_detonate_chain(charge, at, is_snapped)


func _detonate_stats(charge: Dictionary, is_snapped: bool, snap_shot: Dictionary) -> Dictionary:
	var c: CombatHost = combat
	var radius: float = float(charge["radius"])
	var damage: float = float(charge["damage"])
	var knock: float = float(Weapons.BASE[Weapons.STICKY_CHARGE]["knock"])
	if is_snapped:
		if not snap_shot.is_empty() and String(snap_shot.get("kind", "")) == WeaponDriver.SHOT_SNAP_AIRBURST:
			damage *= float(snap_shot.get("damage_mult", Weapons.STICKY_SNAP_MULT))
			radius *= float(snap_shot.get("radius_mult", Weapons.STICKY_SNAP_RADIUS_MULT))
			knock *= float(snap_shot.get("knock_mult", Weapons.STICKY_SNAP_KNOCK_MULT))
		else:
			damage *= float(charge.get("snap_mult", Weapons.STICKY_SNAP_MULT))
			radius *= Weapons.STICKY_SNAP_RADIUS_MULT
			knock *= Weapons.STICKY_SNAP_KNOCK_MULT
	if bool(c.knob("blast_ride")) and not charge.has("_kest_cast"):
		damage *= Weapons.RIDE_DAMAGE
	var clock: float = c.clock_now()
	if bool(c.knob("sticky_grow")):
		damage *= 1.0 + Weapons.GROW_PER_SECOND * minf(Weapons.GROW_MAX_SECONDS, clock - float(charge.get("born", clock)))
	if bool(charge.get("relay_overclock", false)):
		damage *= 1.55 if c.evolution_live("command_grid") else 1.35
	return {"radius": radius, "damage": damage, "knock": knock}


func _apply_detonate_hits(charge: Dictionary, at: Vector3, radius: float, damage: float, knock: float, charge_src: String) -> bool:
	var c: CombatHost = combat
	var on_metal := false
	var reach := radius * (1.0 + AbilityState.FORGIVENESS)
	var candidates: Array = c.spatial_hash.query_line(at, at, reach) if c.spatial_hash.size() > 0 else c.enemies_pool()
	var clock: float = c.clock_now()
	for enemy: Node3D in candidates:
		if bool(enemy.call("is_dead")):
			continue
		var gap := Footprint.body_gap(enemy, at, c.hull_of(enemy))
		if gap > reach:
			continue
		var dealt := damage
		if float(enemy.get("plating") if enemy.get("plating") != null else 0.0) > 0.0:
			dealt *= float(c.knob("sticky_breach"))
		on_metal = on_metal or gap < STUFF_REACH
		if c.enemy_ledger.is_marked(enemy.get_instance_id(), clock):
			dealt *= Weapons.MARK_BONUS
		if charge.has("_kest_cast"):
			var _bh := blast_hit(charge, enemy, dealt, at)
		else:
			c.hit_target(enemy, "sticky", dealt, enemy.global_position - at, knock, "", charge_src)
	return on_metal


func _after_detonate_chain(charge: Dictionary, at: Vector3, is_snapped: bool) -> void:
	var c: CombatHost = combat
	var st: Sticky = c.sticky_host()
	var tok: int = int(charge.get("snap_token", 0))
	if tok > 0 and not is_snapped:
		var still_live := false
		for other: Dictionary in st.charges:
			if int(other.get("snap_token", 0)) == tok:
				still_live = true
				break
		if not still_live:
			c.weapon_driver.notify_lob_charge_gone(tok)
	var chain_r := float(c.knob("sticky_chain"))
	if chain_r <= 0.0:
		return
	var live: Array = st.charges.duplicate()
	live.append_array(caught_charges())
	for other: Dictionary in live:
		var inert: bool = bool(other["_inert"]) if other.has("_inert") else false
		if inert or (not st.charges.has(other) and not caught_charges().has(other)):
			continue
		var other_pos: Vector3 = other["pos"]
		if other_pos.distance_to(at) <= chain_r:
			detonate(st.take(other) if st.charges.has(other) else take_charge(other))


func rocket_jump(at: Vector3) -> void:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var player: PlayerBall = gctx.player
	var abilities: AbilityState = player.abilities
	if not bool(abilities.cap(AbilityState.MOVEMENT, "rocket", false)) or rocket_left > 0.0:
		return
	if not player.intent.jump_held and not bool(c.knob("rocket_auto")):
		return
	var away: Vector3 = player.ball_position() - at
	var reach := away.length()
	if reach > Weapons.ROCKET_REACH:
		return
	if bool(c.knob("blast_ride")):
		_ride_blast(at)
		return
	var dir := ((away.normalized() if reach > 0.01 else Vector3.ZERO) + Vector3.UP).normalized()
	var speed := AbilityState.Gauge.scaled(1.0 - reach / Weapons.ROCKET_REACH, Weapons.ROCKET_MIN, Weapons.ROCKET_MAX)
	var v: Vector3 = player.state.velocity
	var gain := maxf(0.0, speed - v.dot(dir))
	player.add_external_accel(dir * gain / get_physics_process_delta_time())
	rocket_left = AbilityState.floored(Weapons.ROCKET_COOLDOWN, rocket_cooldown_scale)
	gctx.events.rocket_jumped.emit(at, speed)


func _ride_blast(at: Vector3) -> void:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	var player: PlayerBall = gctx.player
	var v: Vector3 = player.state.velocity
	var flat: Vector3 = player.planar_velocity()
	var way: Vector3 = flat.normalized() if flat.length() > 1.0 else c.flat_aim()
	var dir := (way + Vector3.UP * Weapons.RIDE_LIFT).normalized()
	var along := v.dot(dir)
	var speed := maxf(along, minf(Augments.LAUNCH_CEILING, maxf(Weapons.ROCKET_MIN, along + Weapons.RIDE_PUSH)))
	player.add_external_accel(dir * (speed - along) / get_physics_process_delta_time())
	player.keep_chain()
	rocket_left = AbilityState.floored(Weapons.RIDE_COOLDOWN, rocket_cooldown_scale)
	gctx.events.rocket_jumped.emit(at, speed)


func on_demo_slammed(at: Vector3) -> void:
	var c: CombatHost = combat
	var gctx: GameContext = ctx
	if not bool(gctx.flow.call("in_play")):
		return
	var heading: Vector3 = gctx.player.planar_velocity()
	var turn := atan2(heading.z, heading.x) if heading.length() > 0.5 else 0.0
	var count: int = int(c.knob("mini_count"))
	var scale := clampf(gctx.player.kit.slam_landed / Weapons.DIVE_FALL, 1.0, Weapons.DIVE_MAX) if bool(c.knob("slam_fall_scale")) else 1.0
	var linger: float = float(c.knob("mini_linger"))
	var mass_scale: float = c.mass_radius_scale()
	var clock: float = c.clock_now()
	var st: Sticky = c.sticky_host()
	for i in count:
		var angle := turn + TAU * float(i) / float(count)
		var spot := at + Vector3(cos(angle), 0.0, sin(angle)) * Weapons.MINI_SPREAD * sqrt(scale)
		var slam_charge: Dictionary = st.drop(spot, Weapons.MINI_DAMAGE * scale * c.damage_mod(Weapons.STICKY_CHARGE),
			Weapons.MINI_RADIUS * sqrt(scale) * mass_scale,
			linger if linger > 0.0 else Weapons.MINI_FUSE, 0.0 if linger > 0.0 else Weapons.MINI_ARM,
			float(c.knob("sticky_reach")), clock)
		slam_charge["_source"] = "drop_or_slam"
