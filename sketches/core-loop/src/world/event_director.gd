extends RefCounted

const FloodCycle := preload("res://src/world/flood_cycle.gd")
const DustSquall := preload("res://src/world/dust_squall.gd")
const SurgeRun := preload("res://src/world/surge_run.gd")
const HoldRelay := preload("res://src/world/hold_relay.gd")
const ScrapStampede := preload("res://src/world/scrap_stampede.gd")
const TerrainEvent := preload("res://src/world/terrain_event.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkEvents := preload("res://src/core/park_events.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const NaturalFootprint := preload("res://src/world/events/natural_footprint.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")


signal site_changed(action: String, state: Dictionary, at: Vector3)


enum { WAITING, ANNOUNCED, ARMED, LIVE, COOLDOWN, DONE }
enum { SQUALL_CALM, SQUALL_WARNING, SQUALL_LIVE }

const PHASE_NAMES := ["waiting", "announced", "armed", "live", "cooldown", "done"]
const PARTICIPATORY := ["scrap_stampede", "surge_run", "hold_the_relay"]
const OFFER_LEAD := 4.0
const FIRST_OFFER := Vector2(6.0, 10.0)
const OFFER_GAP := Vector2(16.0, 24.0)
const RETRY_COOLDOWN := 12.0
# What a banner calls a park event, by the sign its telegraph draws. A sign with no entry has
# nothing on the ground to point at, so it arrives with its sound and marks and no words.
const CALLS := {
	"flood_rising": "Flood", "sluice_siren": "Flood", "drain_gurgle": "Low water",
	"lightning_charge": "Lightning", "lightning_mark": "Lightning", "impact_incoming": "Strike",
	"fleet_inbound": "Dropship", "zipline_inbound": "Raiders",
	"boiler_pressure": "Boiler blast", "reactor_overload": "Reactor blast",
	"cave_in_crumble": "Rim collapse", "trestle_groan": "Collapse", "ground_slump": "Landslip",
	"crust_crack": "Cave-in", "cage_rising": "Cage",
}
const SQUALL_LEAD := 6.0
const SQUALL_SECONDS := 16.0
const SQUALL_FIRST := Vector2(25.0, 45.0)
const SQUALL_GAP := Vector2(50.0, 80.0)
const FLOOD_FIRST := Vector2(30.0, 50.0)
const FLOOD_DRY := Vector2(45.0, 65.0)
const SURGE_MINIBOSS_THREAT := 2.0
const SURGE_MINIBOSS_AT := 0.5
const PROGRESS_STEP := 0.01
const PARK_QUIET_S := 20.0
const PARK_TRAVEL_S := 2.0
const PARK_CORRIDOR_M := 8.0
const LINE_SQUARE_M := 32.0
const PARK_BAR_S := 240.0 / 172.0
const PARK_GROUND_CAP := 2
const PARK_FAMILY_CAP := 1
const PARK_CLOCK_SLACK_S := 0.00000001
const PARK_FLOOD_HOLD_CAP_S := 2.0
# A warned event waits this long past its time for the ball to leave the place, then it is called off
# and may come again after PARK_RETRY_S.
const PARK_WAIT_CAP_S := 6.0
const PARK_RETRY_S := 30.0
# A Warden fight is this wide. Inside it the park's own clock starts nothing; a player who runs
# further than this from an awake Warden gets the park back.
const PARK_FIGHT_M := 200.0
const PARK_LAND_FACTS := {
	"ground_slump": "ground_slump_landed",
	"flood_rising": "flood_landed", "fleet_inbound": "fleet_landed",
	"cage_rising": "cage_landed", "zipline_inbound": "zipline_landed",
	"ancient_stirring": "ancient_erupted", "boiler_pressure": "boiler_landed",
	"lightning_charge": "lightning_landed",
	"cave_in_crumble": "cave_in_swap", "impact_incoming": "impact_swap",
	"crust_crack": "crust_crack_landed", "drain_gurgle": "drain_landed", "trestle_groan": "trestle_landed",
	"lightning_mark": "lightning_mark_landed", "reactor_overload": "reactor_landed",
	"sluice_siren": "sluice_landed",
}

var rng := RandomNumberGenerator.new()
var stage_time := 0.0
var flood: FloodCycle
var squall: DustSquall
var offers: Array[Dictionary] = []
var terrain: Array = []

var _squall_phase := SQUALL_CALM
var _squall_timer := 0.0
var _squall_gap := Vector2.ZERO
var _park := {}
var _park_states: Array[Dictionary] = []
var _park_sites := {}
var _park_pilot_lines: Array = []
# Which pieces of the lines lie near a square of the ground, as pairs of ends, by square.
var _line_squares: Dictionary[Vector2i, PackedVector2Array] = {}
var _park_families := {}
var _park_height: Callable
var _park_tier := 0
var _park_entry_tier := -1
var _park_break_pending := false
var _park_quiet_until := -INF
var _park_opening := ""
var _park_next_s := 0.0
var _park_gap_s := Vector2i.ZERO
var _park_fight := false


# The colour of an event that does nothing to the ball, or null: only danger is red, on the floor and at the screen edge.
func harmless_tone(id: String) -> Variant:
	for row in _park.get("event_rows", []):
		if row["id"] == id:
			var sign: Dictionary = EventKinds.world_row(row.get("telegraph", {}).get("form", ""))
			return sign.color if sign.get("harmless", false) else null
	return null


func _init(seed_value: int, def: Dictionary, map, cruise: float, height: Callable) -> void:
	rng.seed = seed_value
	var park: Variant = map.get("park")
	if typeof(park) == TYPE_DICTIONARY and not (park as Dictionary).is_empty():
		var mix: Dictionary = ParkDefs.EVENT_RHYTHMS.get(def.get("map", ""), {})
		var alternate := bool(def.get("alternate_opening", posmod(seed_value, 2) == 0))
		var opening := String(mix.get("alternate" if alternate else "opening", ""))
		_build_park(park, height, mix, opening, String(def.get("map", "")))
		return
	var mix: Dictionary = def.get("event_mix", {})
	if mix.is_empty():
		return
	if mix.has("flood") and not bool(map.basin.is_empty()):
		var w: float = maxf(0.1, mix["flood"])
		flood = FloodCycle.new()
		flood.first_dry = rng.randf_range(FLOOD_FIRST.x, FLOOD_FIRST.y) / w
		flood.dry_seconds = rng.randf_range(FLOOD_DRY.x, FLOOD_DRY.y) / w
	if mix.has("dust_squall"):
		var w: float = maxf(0.1, mix["dust_squall"])
		var angle := rng.randf() * TAU
		squall = DustSquall.new(Vector2(cos(angle), sin(angle)))
		_squall_gap = SQUALL_GAP / w
		_squall_timer = rng.randf_range(SQUALL_FIRST.x, SQUALL_FIRST.y) / w
	_build_offers(mix, def.get("threat", 1.0), map, cruise, height)
	_build_terrain(mix, map, cruise, height)


func _build_terrain(mix: Dictionary, map, cruise: float, height: Callable) -> void:
	if typeof(map.get("terrain_sites")) == TYPE_NIL:
		return
	for id in ["cave_in", "impact"]:
		if not mix.has(id) or not bool(map.terrain_sites.has(id)):
			continue
		var site: Dictionary = map.terrain_sites[id]
		var first: Vector2 = site.get("first", Vector2(30.0, 60.0))
		var at := rng.randf_range(first.x, first.y) / maxf(0.1, mix[id])
		terrain.append(TerrainEvent.new(id, site, at, cruise, height))


func terrain_event(id: String) -> Variant:
	for t in terrain:
		if t.id == id:
			return t
	return null


func _build_offers(mix: Dictionary, threat: float, map, cruise: float, height: Callable) -> void:
	var weighted := []
	for id in PARTICIPATORY:
		if not bool(map.sites.has(id)):
			continue
		var weight := -1.0
		if mix.has(id):
			weight = mix[id]
		elif (map.unique_events as Array).has(id):
			weight = 1.0
		if weight <= 0.0:
			continue
		weighted.append([weight + rng.randf() * 0.3, id])
	weighted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var at := rng.randf_range(FIRST_OFFER.x, FIRST_OFFER.y)
	for entry in weighted:
		var id: String = entry[1]
		var model = _model(id, map.sites[id], threat, cruise, height)
		offers.append({"id": id, "model": model, "phase": WAITING, "timer": at, "miniboss_sent": false})
		at += rng.randf_range(OFFER_GAP.x, OFFER_GAP.y)


static func _model(id: String, site: Dictionary, threat: float, cruise: float, height: Callable) -> Variant:
	match id:
		"surge_run":
			var run = SurgeRun.new(site, cruise)
			if threat >= SURGE_MINIBOSS_THREAT:
				run.miniboss_at = SURGE_MINIBOSS_AT
			return run
		"hold_the_relay":
			var relay: Vector2 = site["relay"]
			return HoldRelay.new(site, float(height.call(relay.x, relay.y)))
		_:
			return ScrapStampede.new(site, cruise, height)


func advance(delta: float, ball: Vector3, velocity: Vector3, context: Dictionary = {}) -> Array:
	stage_time += delta
	var facts := []
	if not _park.is_empty():
		_advance_park(delta, ball, velocity, context, facts)
		return facts
	_advance_flood(delta, facts)
	_advance_squall(delta, facts, ball, context.get("field", null))
	for offer in offers:
		_advance_offer(offer, delta, ball, velocity, facts)
	for t in terrain:
		facts.append_array(t.advance(delta, ball, velocity))
	return facts


func _advance_flood(delta: float, facts: Array) -> void:
	if flood == null:
		return
	var before := flood.phase
	flood.advance(delta)
	if flood.phase == before:
		return
	match flood.phase:
		FloodCycle.WARNING:
			facts.append({"kind": "announced", "id": "flood", "seconds": flood.seconds_to_flood()})
		FloodCycle.RISING:
			facts.append({"kind": "started", "id": "flood"})
		FloodCycle.FALLING:
			facts.append({"kind": "ended", "id": "flood", "outcome": "passed"})
		FloodCycle.DRY, FloodCycle.HIGH:
			pass


func _advance_squall(delta: float, facts: Array, ball: Vector3 = Vector3.ZERO, field = null) -> void:
	if squall == null:
		return
	match _squall_phase:
		SQUALL_CALM:
			_squall_timer -= delta
			if _squall_timer <= 0.0:
				_squall_phase = SQUALL_WARNING
				_squall_timer = SQUALL_LEAD
				facts.append({"kind": "announced", "id": squall.id, "seconds": SQUALL_LEAD})
		SQUALL_WARNING:
			_squall_timer -= delta
			if _squall_timer <= 0.0:
				_squall_phase = SQUALL_LIVE
				if field != null:
					squall.bind_field(field)
				squall.begin(SQUALL_SECONDS)
				facts.append({"kind": "started", "id": squall.id})
		SQUALL_LIVE:
			if squall.step_field(delta, ball, field):
				_squall_phase = SQUALL_CALM
				_squall_timer = rng.randf_range(_squall_gap.x, _squall_gap.y)
				facts.append({"kind": "ended", "id": squall.id, "outcome": "passed"})


func squall_warning() -> float:
	if _squall_phase != SQUALL_WARNING:
		return 0.0
	return 1.0 - _squall_timer / SQUALL_LEAD


func _advance_offer(offer: Dictionary, delta: float, ball: Vector3, velocity: Vector3, facts: Array) -> void:
	var model = offer["model"]
	match offer["phase"]:
		WAITING, COOLDOWN:
			offer["timer"] -= delta
			if offer["timer"] <= 0.0:
				offer["phase"] = ANNOUNCED
				offer["timer"] = OFFER_LEAD
				facts.append({"kind": "announced", "id": offer["id"], "seconds": OFFER_LEAD, "at": model.ring})
		ANNOUNCED:
			offer["timer"] -= delta
			if offer["timer"] <= 0.0:
				offer["phase"] = ARMED
		ARMED:
			if Vector2(ball.x, ball.z).distance_to(model.ring) <= model.ring_radius:
				offer["phase"] = LIVE
				offer["miniboss_sent"] = false
				offer["shown_progress"] = -1.0
				model.begin()
				facts.append({"kind": "started", "id": offer["id"]})
		LIVE:
			var gate_before = model.get("next_gate")
			var outcome: String = model.step(delta, ball, velocity)
			facts.append_array(model.take_facts())
			if gate_before != null and model.next_gate > gate_before:
				var g: Vector2 = model.gates[gate_before]
				facts.append({"kind": "gate", "id": offer["id"], "at": g})
			_note_progress(offer, facts)
			if model.miniboss_at >= 0.0 and not offer["miniboss_sent"] and model.progress() >= model.miniboss_at:
				offer["miniboss_sent"] = true
				facts.append({"kind": "miniboss", "id": offer["id"], "at": _miniboss_spot(model)})
			if outcome != "":
				facts.append({"kind": "ended", "id": offer["id"], "outcome": outcome})
				if outcome == "won":
					facts.append({"kind": "milestone", "id": offer["id"], "at": model.ring})
					offer["phase"] = DONE
				else:
					offer["phase"] = COOLDOWN
					offer["timer"] = RETRY_COOLDOWN
		DONE:
			pass


func _note_progress(offer: Dictionary, facts: Array) -> void:
	var p: float = clampf(offer["model"].progress(), 0.0, 1.0)
	var shown: float = offer.get("shown_progress", -1.0)
	if shown < 0.0 or p - shown >= PROGRESS_STEP or (p >= 1.0 and shown < 1.0):
		offer["shown_progress"] = p
		facts.append({"kind": "progress", "id": offer["id"], "fraction": p})


func _miniboss_spot(model) -> Vector2:
	var zone: Array = model.miniboss_zone()
	var angle := rng.randf() * TAU
	var dist := rng.randf_range(zone[1].x, zone[1].y)
	return (zone[0] as Vector2) + Vector2(cos(angle), sin(angle)) * dist


func push(ball: Vector3, velocity: Vector3) -> Vector3:
	var total := Vector3.ZERO
	for offer in offers:
		if offer["phase"] == LIVE:
			total += offer["model"].push(ball, velocity)
	if squall != null:
		total += squall.accel()
	return never_brake(total, velocity)


static func never_brake(push_accel: Vector3, velocity: Vector3) -> Vector3:
	return DamageRule.never_brake(push_accel, velocity)


func spike() -> bool:
	for offer in offers:
		if offer["phase"] == LIVE and offer["model"].spike():
			return true
	return false


func pressure_bonus() -> float:
	var bonus := 0.0
	for offer in offers:
		if offer["phase"] == LIVE:
			bonus += 0.25
	if squall != null:
		bonus += 0.1 * squall.intensity()
	if flood != null and (flood.phase == FloodCycle.RISING or flood.phase == FloodCycle.HIGH):
		bonus += 0.1
	for t in terrain:
		if t.phase == TerrainEvent.ANNOUNCED or t.phase == TerrainEvent.HOLDING:
			bonus += 0.1
	return minf(bonus, 0.4)


func offer(id: String) -> Dictionary:
	for o in offers:
		if o["id"] == id:
			return o
	return {}


func end_all() -> Array:
	var facts := []
	if not _park.is_empty():
		for state in _park_states:
			if state.phase in [ANNOUNCED, LIVE]:
				_park_end(state, facts)
			state.phase = DONE
		return facts
	for o in offers:
		if o["phase"] == LIVE:
			o["phase"] = DONE
			facts.append({"kind": "ended", "id": o["id"], "outcome": "passed"})
	if flood != null and (flood.phase == FloodCycle.RISING or flood.phase == FloodCycle.HIGH):
		facts.append({"kind": "ended", "id": "flood", "outcome": "passed"})
	if squall != null and _squall_phase == SQUALL_LIVE:
		facts.append({"kind": "ended", "id": squall.id, "outcome": "passed"})
	for t in terrain:
		if t.phase == TerrainEvent.CHANGED:
			t.phase = TerrainEvent.DONE
			facts.append({"kind": "ended", "id": t.id, "outcome": "passed"})
	return facts


func register_family(family: String, handler: Callable) -> void:
	assert(handler.is_valid(), "event_director: invalid handler for family '%s'" % family)
	_park_families[family] = handler


func set_clock_tier(effective_tier: int) -> void:
	_park_tier = effective_tier


func pilot_lines() -> Array:
	return _park_pilot_lines


# Whether a spot lies on the way of a pilot line, PARK_CORRIDOR_M to each side of it.
func on_a_line(spot: Vector2) -> bool:
	var ends: PackedVector2Array = _line_squares.get(_line_square(spot), PackedVector2Array())
	if ends.is_empty():
		return false
	var point := {"at": [spot.x, spot.y], "size": [0.0, 0.0, 0.0], "yaw_deg": 0.0}
	for i in range(1, ends.size(), 2):
		if ParkMap.footprint_contains(point, ends[i - 1], PARK_CORRIDOR_M, ends[i]):
			return true
	return false


static func _line_square(spot: Vector2) -> Vector2i:
	return Vector2i((spot / LINE_SQUARE_M).floor())


func _square_lines() -> void:
	_line_squares.clear()
	# A little more than the test asks for, so that rounding never loses a piece at the edge of its square.
	var room := Vector2.ONE * (PARK_CORRIDOR_M + 0.1)
	for line: Array in _park_pilot_lines:
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			var from := _line_square(a.min(b) - room)
			var to := _line_square(a.max(b) + room)
			for x in range(from.x, to.x + 1):
				for y in range(from.y, to.y + 1):
					var ends: PackedVector2Array = _line_squares.get(Vector2i(x, y), PackedVector2Array())
					ends.append_array(PackedVector2Array([a, b]))
					_line_squares[Vector2i(x, y)] = ends


# Nothing new is announced for a moment. What already runs goes on.
func hold_new(seconds: float) -> void:
	_park_quiet_until = maxf(_park_quiet_until, stage_time + seconds)


func notify_warden_phase(phase: String) -> void:
	if phase == "broken":
		_park_quiet_until = stage_time + PARK_QUIET_S
		_park_break_pending = true
	for state in _park_states:
		var trigger: Dictionary = state.row.trigger
		if not _park_off(state) and trigger.get("on") == "warden_phase" and trigger.get("value") == phase:
			state.pending += 1


func notify_activity(row_id: String) -> void:
	for state in _park_states:
		var trigger: Dictionary = state.row.trigger
		if not _park_off(state) and trigger.get("on") == "activity" and trigger.get("value") == row_id:
			state.pending += 1


func trigger_event(row_id: String) -> bool:
	for state in _park_states:
		if state.row.id == row_id and not state.weather:
			# The one gate for every direct call: an off row answers only if the table gives it to a hand.
			if _park_off(state) and not state.row.get("by_hand", false):
				return false
			if state.phase in [WAITING, COOLDOWN]:
				state.pending = maxi(1, int(state.pending) + 1)
				state.called = true
				state.ready_s = stage_time
				_park_next_s = minf(_park_next_s, stage_time)
				return true
	return false


# Push a row that is called or announced back to its full warning, as if it were announced now: a wait for its place to
# come free begins anew too. False when it has begun, or was never called.
func hold_back(row_id: String) -> bool:
	for state in _park_states:
		if state.row.id == row_id and not state.weather:
			if state.phase == ANNOUNCED:
				var due := stage_time + ParkSchema.full_warning(state.row)
				state.due_s = maxf(state.due_s, _park_downbeat(due, state.context) if state.row.telegraph.on_bar else due)
				state.waited_s = 0.0
				state.holding = false
				return true
			return int(state.pending) > 0
	return false


func finish_activity(row_id: String) -> Array:
	var facts := []
	for state in _park_states:
		var trigger: Dictionary = state.row.trigger
		if trigger.get("on") == "activity" and trigger.get("value") == row_id:
			state.pending = 0
			state.called = false
			if state.phase == ANNOUNCED:
				_park_end(state, facts)
			else:
				facts.append_array(finish_row(state.row.id))
	return facts


func finish_row(id: String) -> Array:
	var facts := []
	for state in _park_states:
		if state.row.id == id and state.phase == LIVE and (state.weather or float(state.row.live_s) > 0.0) and _park_can_end(state):
			_park_end(state, facts)
	return facts


# A broken Warden cannot resume an attack. Clock and unfinished crew
# events can return after the gate clears, with a full new warning.
func _clear_gate_warnings(facts: Array) -> void:
	_park_break_pending = false
	for state in _park_states:
		var trigger: String = state.row.trigger.on
		# A row that waits for the Warden to be down is what the break asks for, not an attack of theirs.
		if trigger == "warden_phase" and state.row.trigger.value != "broken":
			state.pending = int(state.called and state.phase != ANNOUNCED)
		if state.phase != ANNOUNCED:
			continue
		_call_off(state, facts)
		if trigger != "warden_phase" or state.called:
			state.phase = WAITING
			state.ready_s = _park_quiet_until
			if trigger == "activity":
				state.pending = 1


# A Warden that wakes has the yard to itself: warnings are taken back and passing events stop.
# Water drains the way it came. Ground an event has moved stays moved, since putting it back
# would move the floor under the ball. What the Warden's own phases call is part of the fight.
func _park_stand_down(facts: Array) -> void:
	for state in _park_states:
		if state.row.trigger.on == "warden_phase":
			continue
		if state.phase == ANNOUNCED:
			_call_off(state, facts)
			state.phase = WAITING
			state.ready_s = stage_time
			if state.row.trigger.on == "activity":
				state.pending = 1
		elif state.phase == LIVE and _park_passing(state):
			if not state.weather and _park_is_flood(state.row) and state.rise_s > 0.0:
				state.draining = true
			else:
				_park_end(state, facts)


static func _park_passing(state: Dictionary) -> bool:
	if state.weather:
		return _park_front(state.row)
	return float(state.row.live_s) > 0.0 and str(state.row.effect.get("swap", "")) == "" and state.row.kind not in ["collapse", "cave_in"]


# Takes a warning back. A direct call it answered is kept until the event has begun, whoever takes the warning back:
# the clock may never call that row by itself.
func _call_off(state: Dictionary, facts: Array) -> void:
	_park_end(state, facts)
	state.holding = false
	if state.called:
		state.pending = maxi(1, int(state.pending))


# The place did not come free. The warning is taken back; what the clock did not call stays called.
func _park_give_up(state: Dictionary, facts: Array) -> void:
	_call_off(state, facts)
	state.phase = WAITING
	state.ready_s = stage_time + PARK_RETRY_S
	if state.row.trigger.on in ["warden_phase", "activity"]:
		state.pending = maxi(1, int(state.pending))


func _park_delay(id: String, span: Vector2i) -> int:
	return span.x + posmod(hash([rng.seed, id, "park_delay"]), span.y - span.x + 1)


func _build_park(park: Dictionary, height: Callable, mix: Dictionary, opening: String, map_id: String) -> void:
	_park = park.duplicate(true)
	_park_height = height
	for site in _park.get("park_rows", []):
		_park_sites[site.id] = site
	_park_switch(map_id)
	# The pace holds whether or not a row opens it. An empty opening, or one that is off, names no
	# first event: nothing waits for it and nothing comes sooner.
	if mix.has("first_s"):
		_park_next_s = _park_delay(opening, mix.first_s)
		_park_gap_s = mix.gap_s
	for row: Dictionary in _park.get("event_rows", []):
		if not _park_sites.has(row.site) or EventKinds.world_row(row.telegraph.form).is_empty() or not PARK_LAND_FACTS.has(row.telegraph.form):
			push_error("event_director: unsupported park site or form for " + str(row.id))
			continue
		if (String(row.kind) in ParkSchema.WATER_KINDS or str(row.effect.get("material")) == "water") and row.effect.has("depth_m"):
			row.effect.depth_m = minf(float(row.effect.depth_m), ParkSchema.MAX_EVENT_WATER_M)
		_park_states.append(_park_state(row, false))
		if String(row.id) == opening and String(row.trigger.on) == "clock_tier" and not bool(row.get("off", false)):
			_park_opening = row.id
	for row in _park.get("weather_rows", []):
		_park_states.append(_park_state(row, true))
	_park_read_lines()


# Marks this director's copy of the rows. A park's "events_on" names rows that run whatever the
# table says, for a test that needs one as its example.
func _park_switch(map_id: String) -> void:
	var on: Array = _park.get("events_on", [])
	for row in (_park.get("event_rows", []) as Array) + (_park.get("weather_rows", []) as Array):
		if on.has(row.id):
			continue
		if ParkEvents.OFF.get(map_id, []).has(row.id):
			row.off = true
			row.by_hand = ParkEvents.BY_HAND.get(map_id, []).has(row.id)
		elif ParkEvents.AFTER_WARDEN.get(map_id, []).has(row.id):
			row.trigger = {"on": "warden_phase", "value": "broken"}


# The player's own activity has called an event. Until it is over the clock calls no other.
func _park_called() -> bool:
	for state in _park_states:
		if state.row.trigger.get("on") == "activity" and (state.phase in [ANNOUNCED, LIVE] or state.phase == WAITING and state.pending > 0):
			return true
	return false


func _park_state(row: Dictionary, weather: bool) -> Dictionary:
	return {"row": row, "weather": weather, "phase": WAITING, "ready_s": 0.0,
		"due_s": 0.0, "holding": false, "pending": 0, "called": false, "live_elapsed_s": 0.0,
		"rise_s": 0.0, "collapse_s": 0.0, "waited_s": 0.0, "draining": false, "context": {}}


func _advance_park(delta: float, ball: Vector3, velocity: Vector3, context: Dictionary, facts: Array) -> void:
	# Correct accumulation drift only on paced timelines. A raw site's lead
	# remains a strict lower bound when the caller drives the event directly.
	var now := stage_time + (PARK_CLOCK_SLACK_S if _park_gap_s != Vector2i.ZERO else 0.0)
	_park_tier = int(context.get("clock_tier", _park_tier))
	if _park_entry_tier < 0:
		_park_entry_tier = _park_tier
	for phase in context.get("warden_phases", []):
		notify_warden_phase(phase)
	if _park_break_pending:
		_clear_gate_warnings(facts)
	_park_fight = context.has("warden_at") and ball.distance_to(context.warden_at) <= PARK_FIGHT_M
	if _park_fight:
		_park_stand_down(facts)
	var ctx := context.duplicate(false)
	ctx.merge({"clock_s": stage_time, "ball": ball, "velocity": velocity, "delta_s": delta,
		"grounded": context.get("grounded", ball.y <= float(_park_height.call(ball.x, ball.z)) + float(context.get("ball_radius_m", 1.2)))}, false)
	for state in _park_states:
		state.context = ctx
		if state.phase == LIVE:
			_park_step_live(state, delta, ball, velocity, ctx, facts)
	for state in _park_states:
		if state.phase != ANNOUNCED or now < state.due_s:
			continue
		if now < _park_quiet_until or not _park_capacity(state) or not _park_clear(state, ball, velocity, ctx) or not _park_route_safe(state):
			state.holding = true
			if now >= _park_quiet_until:
				state.waited_s += delta
				if state.waited_s >= PARK_WAIT_CAP_S - PARK_CLOCK_SLACK_S:
					_park_give_up(state, facts)
			continue
		if state.holding and not state.weather and state.row.telegraph.on_bar:
			state.due_s = _park_downbeat(stage_time, ctx)
			state.holding = false
			if now < state.due_s:
				continue
		state.phase = LIVE
		state.called = false
		state.live_elapsed_s = 0.0
		state.rise_s = 0.0
		state.waited_s = 0.0
		state.collapse_s = 0.0
		_park_hook("land", state, ctx)
		if not state.weather:
			facts.append(_park_world(state, PARK_LAND_FACTS[state.row.telegraph.form], "land"))
		facts.append(_park_fact(state, "started"))
	if now < _park_quiet_until:
		return
	var candidates := []
	var total := 0.0
	var called := _park_called()
	for state in _park_states:
		if state.phase not in [WAITING, COOLDOWN] or now < state.ready_s or not _park_triggered(state):
			continue
		if called and not state.weather and state.row.trigger.on == "clock_tier":
			continue
		var weight := _park_weight(state)
		if weight > 0.0:
			total += weight
			candidates.append([state, weight])
	# Sample between whole-second tier changes, so a one-tick difference in the
	# threat clock cannot shift the rest of the stage. Reactive calls never wait.
	if _park_gap_s != Vector2i.ZERO and stage_time + PARK_CLOCK_SLACK_S >= _park_next_s:
		_park_next_s = floor(stage_time + 0.5 + PARK_CLOCK_SLACK_S) + 0.5
	if candidates.is_empty():
		return
	var pick := rng.randf() * total
	var selected: Dictionary = candidates[-1][0]
	for candidate in candidates:
		pick -= float(candidate[1])
		if pick < 0.0:
			selected = candidate[0]
			break
	var lead := float(selected.row.lead_s) if selected.weather else ParkSchema.full_warning(selected.row)
	if selected.row.trigger.on == "clock_tier" and _park_gap_s != Vector2i.ZERO:
		_park_opening = ""
		_park_next_s = ceil(stage_time - 0.5 - PARK_CLOCK_SLACK_S) + 0.5 + _park_delay(selected.row.id, _park_gap_s)
	selected.phase = ANNOUNCED
	selected.pending = maxi(0, int(selected.pending) - 1)
	selected.holding = false
	selected.waited_s = 0.0
	selected.due_s = stage_time + lead
	if not selected.weather and selected.row.telegraph.on_bar:
		selected.due_s = _park_downbeat(selected.due_s, ctx)
	_park_hook("telegraph", selected, ctx)
	var announced := _park_fact(selected, "announced")
	announced.seconds = selected.due_s - stage_time
	facts.append(announced)
	if not selected.weather:
		facts.append(_park_world(selected, selected.row.telegraph.form, "telegraph"))


static func _park_off(state: Dictionary) -> bool:
	return bool(state.row.get("off", false))


func _park_triggered(state: Dictionary) -> bool:
	if _park_off(state) and int(state.pending) == 0:
		return false
	match state.row.trigger.on:
		"always": return true
		"clock_tier":
			if _park_fight:
				return false
			if int(state.pending) > 0:
				return true
			# Warnings already due on entry share the opening music bar.
			var tier := int(state.row.trigger.value)
			var tier_ready := _park_tier >= tier
			if state.phase == WAITING and tier_ready and _park_entry_tier >= tier:
				return true
			# A threat spike can bring the opening forward. Later warnings need
			# both their authored tier and room after the previous warning.
			var due := stage_time + PARK_CLOCK_SLACK_S >= _park_next_s
			if not _park_opening.is_empty():
				return state.row.id == _park_opening and (tier_ready or due)
			return tier_ready and due
		"warden_phase": return state.pending > 0
		"activity": return state.pending > 0 and not _park_fight
	return false


func _park_weight(state: Dictionary) -> float:
	if state.weather:
		return 1.0
	var weight := float(state.row.weight)
	for weather in _park_states:
		if weather.weather and weather.phase == LIVE:
			weight *= float(weather.row.event_odds.get(state.row.id, 1.0))
	return weight


static func _park_ground(row: Dictionary) -> bool:
	return String(row.kind) in ParkSchema.GROUND_KINDS or String(row.family) in ParkSchema.ARRIVAL_FAMILIES or str(row.effect.get("swap", "")) != ""


# An all-stage sky sets the background. Only passing fronts compete for the weather slot.
static func _park_front(row: Dictionary) -> bool:
	return row.kind != "clear" and (row.trigger.on != "always" or float(row.live_s) > 0.0)


func _park_capacity(candidate: Dictionary) -> bool:
	var ground := int(not candidate.weather and _park_ground(candidate.row))
	var family := 1
	for state in _park_states:
		if state.phase != LIVE or is_same(state, candidate):
			continue
		if candidate.weather:
			if state.weather and _park_front(state.row) and _park_front(candidate.row):
				return false
		elif not state.weather:
			var progress_s: float = state.live_elapsed_s
			if state.row.kind in ["collapse", "cave_in"]:
				progress_s = state.collapse_s
			elif state.row.kind != "drain" and (state.row.kind in ["flood_fill", "flash_flood"] or state.row.effect.get("material") == "water"):
				progress_s = state.rise_s
			var settled := float(state.row.live_s) == 0.0 and progress_s >= maxf(0.0, float(state.row.effect.get("fill_s", 0.0)))
			ground += int(_park_ground(state.row) and not settled)
			family += int(state.row.family == candidate.row.family)
	if candidate.weather:
		return true
	return ground <= PARK_GROUND_CAP and (candidate.row.family not in ParkSchema.ARRIVAL_FAMILIES or family <= PARK_FAMILY_CAP)


static func _park_downbeat(time_s: float, context: Dictionary) -> float:
	var bar := maxf(0.000001, float(context.get("bar_s", PARK_BAR_S)))
	var origin := float(context.get("bar_origin_s", 0.0))
	return origin + ceil((time_s - origin - PARK_CLOCK_SLACK_S) / bar) * bar


func _park_step_live(state: Dictionary, delta: float, ball: Vector3, velocity: Vector3, ctx: Dictionary, facts: Array) -> void:
	if state.draining:
		state.rise_s = maxf(0.0, float(state.rise_s) - delta)
		var drain_ctx := ctx.duplicate(false)
		drain_ctx.merge({"delta_s": 0.0, "rise_s": state.rise_s, "draining": true}, true)
		_park_hook("step", state, drain_ctx)
		if state.rise_s <= PARK_CLOCK_SLACK_S:
			_park_end(state, facts)
		return
	var live_s := float(state.row.live_s)
	var expired: bool = live_s > 0.0 and state.live_elapsed_s >= live_s - PARK_CLOCK_SLACK_S
	if expired and _park_can_end(state):
		_park_end(state, facts)
		return
	var dt := delta if expired or live_s <= 0.0 else minf(delta, maxf(0.0, live_s - float(state.live_elapsed_s)))
	if not expired:
		state.live_elapsed_s += dt
	if not state.weather:
		if _park_rising(state):
			if _park_in_footprint(state, ball) and not _park_hold_spent(state):
				state.waited_s += dt
				return
		elif _park_collapsing(state) and not _park_clear(state, ball, velocity, ctx):
			return
	var step_ctx := ctx.duplicate(false)
	step_ctx.delta_s = dt
	step_ctx.rise_s = state.rise_s
	_park_hook("step", state, step_ctx)
	if state.phase != LIVE:
		return
	if not state.weather:
		var fill_s := float(state.row.effect.get("fill_s", 0.0))
		if state.row.kind in ["collapse", "cave_in"]:
			state.collapse_s = _park_clock(state.collapse_s, dt, fill_s)
		if _park_rising(state):
			state.rise_s = _park_clock(state.rise_s, dt, fill_s)
	if live_s > 0.0 and state.live_elapsed_s >= live_s - PARK_CLOCK_SLACK_S and _park_can_end(state):
		_park_end(state, facts)


static func _park_clock(elapsed_s: float, dt: float, target_s: float) -> float:
	var next_s := elapsed_s + dt
	return target_s if next_s >= target_s - PARK_CLOCK_SLACK_S else next_s


static func _park_collapsing(state: Dictionary) -> bool:
	return state.row.kind in ["collapse", "cave_in"] and state.collapse_s < float(state.row.effect.get("fill_s", 0.0))


static func _park_is_flood(row: Dictionary) -> bool:
	return row.kind != "drain" and (row.kind in ["flood_fill", "flash_flood"] or row.effect.get("material") == "water")


static func _park_rising(state: Dictionary) -> bool:
	return _park_is_flood(state.row) and state.rise_s < float(state.row.effect.get("fill_s", 0.0))


func _park_half(state: Dictionary, site: Dictionary) -> Vector2:
	var half := ParkMap.footprint_half_extents(site)
	if state.row.effect.has("footprint_m"):
		var footprint = state.row.effect.footprint_m
		half = (footprint if footprint is Vector2 else Vector2(float(footprint[0]), float(footprint[1]))).abs() * 0.5
	return half


func _park_in_footprint(state: Dictionary, ball: Vector3) -> bool:
	return not state.weather and _park_is_flood(state.row) and _park_reaches(state, ball)


static func _park_hold_spent(state: Dictionary) -> bool:
	return state.phase == LIVE and float(state.waited_s) >= PARK_FLOOD_HOLD_CAP_S - PARK_CLOCK_SLACK_S and _park_rising(state)


func _park_can_end(state: Dictionary) -> bool:
	if not state.weather and state.phase == LIVE and _park_is_flood(state.row):
		return not _park_in_footprint(state, state.context.ball) and _park_route_safe(state, true)
	return _park_clear(state, state.context.ball, state.context.velocity, state.context) and _park_route_safe(state, true)


func _park_end(state: Dictionary, facts: Array) -> void:
	state.draining = false
	state.phase = DONE if not state.weather and state.row.once else COOLDOWN
	state.ready_s = stage_time + float(state.row.gap_s if state.weather else state.row.cooldown_s)
	_park_hook("end", state, state.context)
	var ended := _park_fact(state, "ended")
	ended.outcome = "passed"
	facts.append(ended)


func _park_hook(action: String, state: Dictionary, context: Dictionary) -> void:
	if not state.weather and action != "step" and site_changed.has_connections():
		site_changed.emit(action, state, _park_at(state))
	var family: String = "weather" if state.weather else state.row.family
	var handler: Callable = _park_families.get(family, Callable())
	if handler.is_valid():
		if action == "step":
			context.at = _park_at(state)
			handler.call(action, state.row, context)
		else:
			var ctx := context.duplicate(false)
			ctx.at = _park_at(state)
			handler.call(action, state.row.duplicate(true), ctx)


func _park_at(state: Dictionary) -> Vector3:
	if state.weather:
		return Vector3.ZERO
	var site: Dictionary = NaturalFootprint.resolve(state.row, _park_sites[state.row.site])
	var at := Vector2(float(site.at[0]), float(site.at[1]))
	return Vector3(at.x, float(site.y) if site.y != null else float(_park_height.call(at.x, at.y)), at.y)


func _park_fact(state: Dictionary, kind: String) -> Dictionary:
	var fact := {"kind": kind, "id": state.row.id, "family": "weather" if state.weather else state.row.family,
		"event_kind": state.row.kind, "time_s": stage_time, "landing_s": state.due_s,
		"at": _park_at(state), "row": state.row.duplicate(true)}
	if not state.weather:
		fact.route_change = state.row.route_change.duplicate(true)
	return fact


func _park_world(state: Dictionary, form: String, phase: String) -> Dictionary:
	var fact := _park_fact(state, "world")
	fact.fact = form
	fact.phase = phase
	fact.music_cue = state.row.music_cue[phase]
	return fact


# True while the park or the weather has announced something that has not come yet.
func warning() -> bool:
	return squall_warning() > 0.0 or _park_states.any(func(state: Dictionary) -> bool: return state.phase == ANNOUNCED)


# Whether the ball is in the middle of something the park is doing. Weather is everywhere and does not count.
func holds(ball: Vector3) -> bool:
	return _park_states.any(func(state: Dictionary) -> bool:
		return state.phase == LIVE and not state.weather and _park_reaches(state, ball))


func _park_reaches(state: Dictionary, ball: Vector3) -> bool:
	var site: Dictionary = NaturalFootprint.resolve(state.row, _park_sites[state.row.site])
	return ParkMap.footprint_contains(site, Vector2(ball.x, ball.z), 0.0, Vector2.INF, _park_half(state, site))


func park_states() -> Array[Dictionary]:
	return _park_states


func park_fact(state: Dictionary, kind: String) -> Dictionary:
	return _park_fact(state, kind)


func park_clear_for_cue(state: Dictionary, ball: Vector3, velocity: Vector3) -> bool:
	return not state.holding and stage_time >= _park_quiet_until and _park_capacity(state) and _park_route_safe(state) and _park_clear(state, ball, velocity, state.context)


func reset_park_families() -> void:
	_park_families = {}


func _park_clear(state: Dictionary, ball: Vector3, velocity: Vector3, context: Dictionary) -> bool:
	if state.weather:
		return true
	var site: Dictionary = NaturalFootprint.resolve(state.row, _park_sites[state.row.site])
	var half := _park_half(state, site)
	var point := Vector2(ball.x, ball.z)
	if _park_rising(state) and context.grounded and _park_in_footprint(state, ball):
		return false
	if not _park_ground(state.row):
		return true
	var end := point + Vector2(velocity.x, velocity.z) * PARK_TRAVEL_S
	var margin := maxf(0.0, float(state.row.hold_clear_m))
	if ParkMap.footprint_contains(site, point, margin, end, half):
		return false
	if state.row.family not in ParkSchema.ARRIVAL_FAMILIES or not state.row.route_change.opens.is_empty():
		return true
	if context.has("pilot_lines"):
		return _clear_of_lines(site, half, context.pilot_lines)
	# Authored corridors and landing sites are fixed for the life of the park.
	if not state.has("corridor_clear"):
		state.corridor_clear = _clear_of_lines(site, half, _park_pilot_lines)
	return state.corridor_clear


static func _clear_of_lines(site: Dictionary, half: Vector2, lines: Array) -> bool:
	for line in lines:
		for i in range(1, line.size()):
			if ParkMap.footprint_contains(site, line[i - 1], PARK_CORRIDOR_M, line[i], half):
				return false
	return true


func route_open(route_id: String) -> bool:
	return bool(_park_routes_open(_route_changes({}, false)).get(route_id, false))


func _route_changes(proposed: Dictionary, withdrawing: bool) -> Array:
	var changes := []
	for state in _park_states:
		if state.weather:
			continue
		var active: bool = not withdrawing if is_same(state, proposed) else state.phase == LIVE
		if active:
			var change: Dictionary = state.row.route_change
			if not change.opens.is_empty() or not change.closes.is_empty():
				changes.append(change)
	return changes


func _park_routes_open(changes: Array) -> Dictionary:
	var open := {}
	for route in _park.get("routes", []):
		open[route.id] = true
	for row in _park.get("event_rows", []):
		for id in row.route_change.opens:
			open[id] = false
	for change in changes:
		for id in change.opens:
			open[id] = true
	for change in changes:
		for id in change.closes:
			open[id] = false
	return open


func _park_route_safe(proposed: Dictionary, withdrawing := false) -> bool:
	var changes := _route_changes(proposed, withdrawing)
	if not proposed.has("route_inputs") or changes != proposed.route_inputs:
		proposed.route_inputs = changes
		proposed.route_clear = _landmark_reachable(_park_routes_open(changes))
	return proposed.route_clear


func _landmark_reachable(open: Dictionary) -> bool:
	var reached := {"drop_in": true}
	var pending := ["drop_in"]
	while not pending.is_empty():
		var node: String = pending.pop_back()
		for route in _park.get("routes", []):
			if route.from == node and open[route.id] and not reached.has(route.to):
				if route.to == "landmark":
					return true
				reached[route.to] = true
				pending.append(route.to)
	return false


func _park_read_lines() -> void:
	var path := "res://assets/park/%s/lines.json" % String(_park.get("map", ""))
	if not FileAccess.file_exists(path):
		return
	var read := ParkSchema.read_file(path)
	for pilot in read.data.get("pilots", {}).values():
		var points := []
		for point in pilot.get("waypoints", []):
			if point is Array:
				points.append(Vector2(float(point[0]), float(point[1])))
			elif str(point) == "drop_in":
				points.append(Vector2(float(_park.spawn.at[0]), float(_park.spawn.at[1])))
			elif str(point) == "landmark":
				points.append(Vector2(float(_park.landmark.beacon[0]), float(_park.landmark.beacon[1])))
			elif _park_sites.has(point):
				var at: Array = _park_sites[point].at
				points.append(Vector2(float(at[0]), float(at[1])))
			else:
				for activity in _park.get("activity_rows", []):
					if String(activity.id) == str(point):
						points.append(Vector2(float(activity.at[0]), float(activity.at[1])))
		_park_pilot_lines.append(points)
	_square_lines()
