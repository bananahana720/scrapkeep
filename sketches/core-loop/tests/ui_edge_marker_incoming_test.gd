extends SceneTree

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")

# Rule (PF-16): an event announced with a lead and a place points the edge marker at that place,
# in the warning colour with the event glyph, for as long as the event is still coming. The lead
# running out does not drop it, since the director can hold an announced event for clear ground.
# It goes when the event starts or ends, or the stage, its content or the run resets (through the
# bus). In view the place wears brackets instead of the edge chevron (W1-04), so the target is a
# mark. The weather, the flood and a squall have no one place (Vector3.INF) and get none; nor does
# an event with no lead.

var _t := preload("res://tests/support/t.gd").new("ui_edge_marker_incoming_test")


class Fight extends Node3D:
	var to = null

	func where_now():
		return to


class Flow:
	var warden
	var gate = null
	var sealed := true

	func state_name() -> String:
		return "beacon"


class Run:
	var flow := Flow.new()
	var beacon = null
	var world = null


func _initialize() -> void:
	var m = EdgeMarkers.new()
	var at := Vector3(40.0, 3.0, -12.0)
	m.note_incoming("dome_lightning", 6.0, at)
	m.note_incoming("monsoon_buildup", 20.0, Vector3.INF)
	m.note_incoming("dawn_still", 0.0, Vector3(1.0, 0.0, 1.0))
	var shown: Array = m.incoming_targets()
	_t.eq("only the placed event with a lead is marked", shown.size(), 1)
	if shown.size() == 1:
		_t.check("it points at the published place", shown[0]["at"] == at, str(shown[0]))
		_t.check("in the warning colour", EdgeMarkers.marker_color(shown[0]) == Palette.HAZARD, str(EdgeMarkers.marker_color(shown[0])))
		_t.eq("with the event glyph", shown[0]["icon"], "obj_event")
		_t.check("and brackets on the place once it is in view", shown[0].get("mark", false) and String(shown[0].get("tag", "")) == "", str(shown[0]))
	m.step_incoming(5.9)
	_t.eq("still up inside its lead", m.incoming_targets().size(), 1)
	m.step_incoming(0.2)
	_t.eq("still up once the lead has run out: the event may be waiting for clear ground", m.incoming_targets().size(), 1)
	m.step_incoming(5.0)
	_t.eq("and after a long wait", m.incoming_targets().size(), 1)
	m.note_incoming("bench_dropship", 4.0, at)
	_t.eq("a second placed event is marked beside the first", m.incoming_targets().size(), 2)
	m.note_incoming("bench_dropship", 4.0, Vector3.INF)
	_t.eq("a re-announcement with no place clears only that event", m.incoming_targets().size(), 1)
	m.note_incoming("dome_lightning", 0.0, at)
	_t.eq("and one with no lead clears the other", m.incoming_targets().size(), 0)
	_t.check("the announcement colour is the hazard role", EventKinds.color("event_announced") == Palette.HAZARD)
	m.free()
	_bus_clears()
	_incoming_has_no_clock()
	_arrow_slide_stays_on_the_edge()
	_through_a_hold()
	_ring_offer_goes_with_its_lead()
	# A node has a place in the world only once the tree runs.
	await process_frame
	_a_fight_with_a_place_to_go()
	quit(_t.verdict())


func _ring_offer_goes_with_its_lead() -> void:
	var m = EdgeMarkers.new()
	var ring := Vector3(12.0, 0.0, -4.0)
	for id in EventDirector.PARTICIPATORY:
		m.note_incoming(id, EventDirector.OFFER_LEAD, ring)
	m.note_incoming("plunge_pool_flood", 3.0, Vector3(5.0, 0.0, 5.0))
	_t.eq("each ring offer is marked beside a held danger", m.incoming_targets().size(), EventDirector.PARTICIPATORY.size() + 1)
	_t.eq("only the danger counts as held", m.held_ids(), ["plunge_pool_flood"])
	m.step_incoming(EventDirector.OFFER_LEAD - 0.1)
	_t.eq("the offers stay marked inside their lead", m.incoming_targets().size(), EventDirector.PARTICIPATORY.size() + 1)
	m.step_incoming(0.2)
	_t.eq("an offer the player has not started loses its mark when its lead ends", m._incoming.keys(), ["plunge_pool_flood"])
	m.step_incoming(600.0)
	_t.eq("the held danger keeps its mark through the same wait", m.incoming_targets().size(), 1)
	_t.eq("and is still the one held", m.held_ids(), ["plunge_pool_flood"])
	m.note_incoming("surge_run", EventDirector.OFFER_LEAD, ring)
	m.step_incoming(1.0)
	m.note_incoming("surge_run", EventDirector.OFFER_LEAD, ring)
	m.step_incoming(EventDirector.OFFER_LEAD - 0.5)
	_t.check("a fresh offer starts a fresh lead", m._incoming.has("surge_run"), str(m._incoming.keys()))
	m.free()


func _bus_clears() -> void:
	var bus := GameEvents.new()
	var m = EdgeMarkers.new()
	m.setup({"events": bus})
	var at := Vector3(8.0, 0.0, 8.0)
	bus.event_announced.emit("dome_lightning", 2.0, at)
	m.step_incoming(5.0)
	_t.eq("a 2 s lead stepped 5 s with no start is still marked", m.incoming_targets().size(), 1)
	if m.incoming_targets().size() == 1:
		_t.check("at the published place", m.incoming_targets()[0]["at"] == at)
	bus.event_started.emit("dome_lightning")
	_t.eq("event_started removes it", m.incoming_targets().size(), 0)
	bus.event_announced.emit("dome_lightning", 2.0, at)
	bus.event_ended.emit("dome_lightning", "passed")
	_t.eq("event_ended removes it", m.incoming_targets().size(), 0)
	bus.event_announced.emit("dome_lightning", 2.0, at)
	bus.event_started.emit("another_event")
	_t.eq("another event's start leaves it", m.incoming_targets().size(), 1)
	bus.stage_entered.emit(2, false)
	_t.eq("stage_entered clears it", m.incoming_targets().size(), 0)
	bus.event_announced.emit("dome_lightning", 2.0, at)
	bus.run_started.emit("any_class")
	_t.eq("run_started clears it", m.incoming_targets().size(), 0)
	bus.event_announced.emit("dome_lightning", 2.0, at)
	bus.stage_content_cleared.emit("arena")
	_t.eq("stage_content_cleared clears it", m.incoming_targets().size(), 0)
	m.free()
	bus.free()


# The real director on the dam map with the ball standing in the flood pool's footprint: the event
# is announced, cannot land while the ball is inside, and lands once the ball walks clear. The
# marker is fed the director's own facts directly, without the bus or world.gd's place filter.
func _through_a_hold() -> void:
	var id := "plunge_pool_flood"
	var park := ParkMap.new("res://src/world/park/park_dam.json")
	_t.check("the dam map loads", park.ok)
	if not park.ok:
		return
	var row: Dictionary = park.park.event_rows.filter(func(r): return r.id == id).front()
	var site: Dictionary = park.park.park_rows.filter(func(r): return r.id == row.site).front()
	park.park.event_rows = [row]
	park.park.weather_rows = []
	var inside := Vector2(float(site.at[0]), float(site.at[1]))
	var clear := inside + Vector2(ParkMap.footprint_half_extents(site).x + float(row.hold_clear_m) + 10.0, 0.0)
	var director := EventDirector.new(823, {}, park, 14.0, func(_x: float, _z: float) -> float: return 0.0)
	var m = EdgeMarkers.new()
	var due := -1.0
	var started := false
	var held_with_marker := 0
	var point := inside
	for tick in 700:
		if started:
			break
		if due > 0.0 and director.stage_time > due + 20.0:
			point = clear
		for fact in director.advance(0.1, Vector3(point.x, 1.2, point.y), Vector3.ZERO, {"clock_tier": 1, "grounded": true}):
			if fact.id != id:
				continue
			match fact.kind:
				"announced":
					due = fact.landing_s
					m.note_incoming(id, fact.seconds, fact.at)
				"started":
					started = true
		m.step_incoming(0.1)
		if due > 0.0 and director.stage_time > due + 2.0 and not started and m.incoming_targets().size() == 1:
			held_with_marker += 1
	_t.check("the event was announced", due > 0.0)
	_t.check("the director held it past its due time with the marker up", held_with_marker > 100, str(held_with_marker))
	_t.check("and it landed once the ball was clear", started)
	m.free()


# An incoming entry is only its place: no countdown field sits beside it, and it stands through any wait.
func _incoming_has_no_clock() -> void:
	var m = EdgeMarkers.new()
	m.note_incoming("held_flood", 3.0, Vector3(5.0, 0.0, 5.0))
	_t.check("an incoming entry keeps only its place", m._incoming["held_flood"].keys() == ["at"], str(m._incoming["held_flood"]))
	m.step_incoming(60.0)
	_t.eq("and stands through a long wait", m.incoming_targets().size(), 1)
	m.free()


# The held spot from last frame can sit past the viewport's end when the view changes: the arrow
# never slides off the edge, whether a clear spot exists or not.
func _arrow_slide_stays_on_the_edge() -> void:
	var view := Rect2(0.0, 0.0, 1000.0, 600.0)
	var tip := Vector2(20.0, 0.0)
	var dir := Vector2.UP
	var span := 24.0
	var low := -tip.x
	var near_sign: Array[Rect2] = [Rect2(0.0, 0.0, 60.0, 60.0)]
	var slid := EdgeMarkers.arrow_slide(view, tip, dir, span, near_sign, -100.0)
	_t.check("a held spot past the edge's start is not kept when home is blocked", slid >= low, str(slid))
	var wall: Array[Rect2] = [Rect2(-50.0, -50.0, 1200.0, 200.0)]
	var stuck := EdgeMarkers.arrow_slide(view, tip, dir, span, wall, -100.0)
	_t.check("with no clear spot it stays on the edge at its nearest end", stuck >= low and stuck <= 980.0, str(stuck))
	var far := EdgeMarkers.arrow_slide(view, tip, dir, span, wall, 5000.0)
	_t.check("and a held spot past the far end is clamped to it", far <= 980.0, str(far))


# The arrow and the goal line never send the ball to two places.
func _a_fight_with_a_place_to_go() -> void:
	var m = EdgeMarkers.new()
	var run := Run.new()
	var warden := Fight.new()
	root.add_child(warden)
	warden.position = Vector3(9.0, 30.0, 9.0)
	run.flow.warden = warden
	m.game = run
	m.engaged = true
	_t.eq("(premise) the Warden stands where it was put", warden.global_position, Vector3(9.0, 30.0, 9.0))
	_t.eq("a plain Warden is no place to go, its head at the edge points at it", m.targets(), [])
	warden.to = Vector3(39.0, 0.0, 447.0)
	_t.eq("a fight with a place to go is marked over it", m.targets().map(func(target): return target["at"]), [warden.to + Vector3.UP * EdgeMarkers.WHERE_LIFT_M])
	warden.to = Vector3.INF
	_t.eq("and nowhere while it has none", m.targets(), [])
	warden.free()
	m.free()
