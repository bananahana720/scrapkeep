extends "res://tests/support/stay_rig.gd"

# A place to stay that owns an event, for the tests of it: one for its rules and its warning, and one for each tick rate
# for a ball in its place and a fight beside it, so that each part is over long before the runner's limit.

const EventDirector := preload("res://src/world/event_director.gd")

# A place that owns an event, as the Pit will: the row the blast gets, with a slump of the Pit in the blast's stead.
const BLAST := {"id": "siren_crank", "hit": {"at": [-246, 70], "yaw_deg": 90, "reach_m": 3.5, "model": "world_one/overtime_sluice_wheel", "scale": 1.4},
	"event": {"id": "tailings_slump", "still_s": 3.0}, "steps": [{"find": "none"}, {"find": "rare"}, {"find": "relic"}],
	"company": [{"from_step": 2, "kind": "burrower", "count": 2, "from": [-296, 66], "every_s": 12.0},
		{"from_step": 3, "kind": "drill_crew", "count": 1, "from": [-268, 30], "every_s": 15.0}], "calls": []}


# What happens to a stay at one tick rate when its event cannot come: the ball lies in its place, or a fight is near.
func _held_up(rate: int) -> void:
	var hz := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = rate
	g.ctx.terrain.map_for(3).park["stay_rows"] = [BLAST.duplicate(true)]
	await _taken(rate)
	await _fought(rate)
	Engine.physics_ticks_per_second = hz


# The way out is taken while the rock still moves, at one tick rate.
func _walked_out(rate: int) -> void:
	var hz := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = rate
	g.ctx.terrain.map_for(3).park["stay_rows"] = [BLAST.duplicate(true)]
	await _left(rate)
	Engine.physics_ticks_per_second = hz


func _slump() -> Dictionary:
	return g.world.events.park_states().filter(func(s): return s.row.id == BLAST.event.id)[0]


# A ball that stays where the rock will fall. A hit during the wait gives the whole warning and the whole wait again;
# when the event gives up, the steps, their finds and the call are still there, and all come once the ball has gone.
func _taken(rate: int) -> void:
	await _enter(3, true)
	var place := _place()
	var slump := _slump()
	var under := _on_ground([132, 136]) + Vector3.UP * 1.5
	gained.clear()
	place.raise()
	var held := await _hold(under, rate, 16.0, func(): return slump.waited_s >= 4.0)
	t.check("the event waits while the ball is in its place at %d Hz" % rate, held > 0.0 and slump.holding and not place.is_over())
	t.check("and a hit still counts then at %d Hz" % rate, place.raise() and place.raise() and place.step == 3)
	var risk: int = g.world.director.risk_beacons
	var gave_up := await _hold(under, rate, 20.0, func(): return slump.phase != EventDirector.ANNOUNCED)
	t.check("the hit gave it the whole warning and the whole wait again at %d Hz" % rate, gave_up >= 11.9 and not place.is_over(),
		"%.2f s" % gave_up)
	t.eq("it gives up and keeps the steps, the finds, the risk and the call at %d Hz" % rate,
		[place.step, place.pot.size(), g.world.director.risk_beacons, slump.phase, slump.pending], [3, 2, risk, EventDirector.WAITING, 1])
	# Its half minute until the next try is the director's own and is timed in park_events_test.
	slump.ready_s = g.world.events.stage_time
	var clear: Vector3 = place.hit_at() + Vector3(-12, 1.5, 0)
	var began := await _hold(clear, rate, 12.0, func(): return place.is_over())
	t.check("it comes with a whole new warning once the ball has gone at %d Hz" % rate, began >= 6.0 and _finds() == 0, "%.2f s" % began)
	await _hold(clear, rate, 6.0, func(): return _finds() > 0)
	t.check("and pays what was raised at %d Hz" % rate, _finds() > 0 and place.step == 0)


# A fight close to the Warden before the warning ends holds the event back. The Warden's fall then pays the stay, once,
# and the way still opens after it.
func _fought(rate: int) -> void:
	await _enter(3, true)
	var place := _place()
	var slump := _slump()
	var map = g.ctx.terrain.map()
	# Beside the Warden and outside its ring: inside it the fight has begun, and then no event is announced at all.
	var near := _on_ground([map.beacon.x, map.beacon.y - map.reach_m - 15.0]) + Vector3.UP * 1.5
	for i in 3:
		place.raise()
	var told := await _hold(near, rate, 3.0, func(): return slump.phase == EventDirector.ANNOUNCED)
	t.check("three hits and the event is announced at %d Hz" % rate, told >= 0.0 and place.step == 3,
		"%.2f s, step %d, phase %d, in the fight %s" % [told, place.step, slump.phase, g.flow.engaged()])
	g.events.enemy_struck.emit(g.flow.warden, "ram", 1.0)
	await _hold(near, rate, 8.0, func(): return place.is_over())
	t.eq("the fight holds it back, and the steps, the finds and the call stay at %d Hz" % rate,
		[place.is_over(), place.step, place.pot.size(), slump.phase, slump.pending], [false, 3, 2, EventDirector.WAITING, 1])
	gained.clear()
	g.flow.unseal()
	var paid := _finds()
	t.check("the Warden's fall pays it at %d Hz" % rate, paid > 0, str(gained))
	t.eq("then the stay is over at %d Hz" % rate, [place.step, place.pot.size(), g.world.director.risk_beacons, place.raise()], [0, 0, 0, false])
	var clear: Vector3 = place.hit_at() + Vector3(-12, 1.5, 0)
	var after := await _hold(clear, rate, 32.0, func(): return slump.phase == EventDirector.LIVE)
	t.check("the way still opens, after the quiet, at %d Hz" % rate, after >= EventDirector.PARK_QUIET_S, "%.2f s" % after)
	await _hold(clear, rate, 4.0, func(): return false)
	t.eq("and pays nothing more at %d Hz" % rate, _finds(), paid)


# The event has begun, the Warden falls and the way out is taken, all before the rock lies still. The pot is paid on
# leaving, once, with the panel in hand, and not to anyone who has to do the stage again.
func _left(rate: int) -> void:
	await _siren(rate, 3)
	gained.clear()
	g.flow.unseal()
	t.eq("the Warden's fall does not pay a stay whose rock still moves at %d Hz" % rate, _finds(), 0)
	var panels: int = g.run.panels.size()
	g.events.reward_chosen.emit("")
	var paid := _finds()
	t.check("whoever leaves then is paid on leaving at %d Hz" % rate, paid > 0 and g.run.panels.size() == panels + 1, "%s, %d panels" % [gained, g.run.panels.size() - panels])
	for i in 4 * rate:
		await physics_frame
	t.check("and only once at %d Hz" % rate, _finds() == paid and g.run.stage == 4, "%d, stage %d" % [_finds(), g.run.stage])
	await _siren(rate, 3)
	gained.clear()
	await _enter(3, true)
	for i in 4 * rate:
		await physics_frame
	t.eq("a retry is no leaving at %d Hz" % rate, _finds(), 0)


# Start the event, hit again every 4 s until that many hits are in, and time it to its start.
# It starts on the first bar of the music after the whole warning since the last hit. Where the bars lie when the test
# begins to count is chance, so the wait itself may differ by up to a bar. That it is this bar may not.
func _siren(rate: int, hits: int) -> Dictionary:
	await _enter(3, true)
	var place := _place()
	var slump := _slump()
	var began: float = g.world.events.stage_time
	var due := -1.0
	var at: Vector3 = place.hit_at() + Vector3(-12, 1.5, 0)
	g.player.reset_to(at, Vector3.ZERO)
	place.raise()
	var ticks := 0
	while not place.is_over() and ticks < rate * 40:
		await physics_frame
		ticks += 1
		if due < 0.0 and slump.phase == EventDirector.ANNOUNCED:
			due = _bar_after_warning(slump) - began
		if ticks % (4 * rate) == 0 and place.step < hits:
			place.raise()
			due = _bar_after_warning(slump) - began
	var took := float(ticks) / rate
	return {"took": took, "due": due, "on_the_bar": due > 0.0 and took > due - 0.001 and took < due + 1.5 / rate}


func _bar_after_warning(slump: Dictionary) -> float:
	var bar: float = slump.context.bar_s
	var first: float = slump.context.bar_origin_s
	return first + ceilf((g.world.events.stage_time + 6.0 - first) / bar - 0.000001) * bar
