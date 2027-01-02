# smoke: fixed-fps=60 timeout=60s
extends SceneTree
# guards: src/build/build.gd overtime_shapes overtime_changed overtime_paid _settle_overtime _overtime_look _overtime_part _overtime_active
# guards: src/combat/actives/active_offers.gd shape_of
# guards: src/combat/actives/torch_show.gd mesh _flame

# What the bell's hoops show is what its pot pays, in the real build:
#   (a) one, two and three rings pay the panel, the part and the better part with a core that were drawn, whatever the
#       run has picked up since;
#   (b) a part that has become one too many since is swapped for another, never for the better part that hangs beside it;
#       so is a relic whose slot another one has taken since;
#   (c) what was drawn in another stage is not paid;
#   (d) a run without scrap is shown nothing and paid nothing;
#   (e) the third ring pays the active item that hung in its hoop, or none where none did, and fewer rings never pay
#       one. One that came into the pilot's hands since is swapped for another that is not there. Every active has a
#       shape of its own to hang, and the torch burns;
#   (f) once a prize that was shown has come to the pilot elsewhere, the build tells the new shapes, once a change, and
#       the pot pays exactly those. It tells nothing while nothing changed, in another stage or after the payment.

const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const ActiveOffers := preload("res://src/combat/actives/active_offers.gd")
const Build := preload("res://src/build/build.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const MakerBonuses := preload("res://src/build/maker_bonuses.gd")
const Parts := preload("res://src/build/parts.gd")
const RunState := preload("res://src/core/run_state.gd")
const Relics := preload("res://src/build/relics.gd")
const RunClock := preload("res://src/build/run_clock.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Synergies := preload("res://src/build/synergies.gd")
const T := preload("res://tests/support/t.gd")

const DRAWS := 8
const MOST := 50
# A swap hits on the part beside it only now and then, so it takes many draws to see it.
const SWAPS := 400
const RELICS := 60
const ACTIVES := 40

class Flow:
	var run: RunState

	func stage() -> int:
		return run.stage

	func run_key() -> int:
		return 0


# The active slot: what is in the pilot's hands, and what a pot put there.
class Rack:
	var active_id := ""
	var hand: Array[String] = []
	var taken: Array[String] = []

	func enabled() -> bool:
		return true

	func rows() -> Dictionary:
		return ActiveDefs.ROWS

	func held() -> Array:
		return hand

	func take(id: String, _at: Vector3) -> bool:
		taken.append(ActiveOffers.active_of(id))
		return true


class Spawner:
	extends Node
	var actives := Rack.new()


class Ball:
	extends Node
	var tree: Variant = null

	func ball_position() -> Vector3:
		return Vector3.ZERO


# What the build asks of the game while it draws and pays a pot.
class Ctx:
	var rng := RandomNumberGenerator.new()
	var events := GameEvents.new()
	var run := RunState.new(events, 1)
	var flow := Flow.new()
	var player: Node = null
	var spawner: Node = null


var _t := T.new("overtime_prize_test")
var _build: Build
var _run: RunState
var _racks: HookRacks
var _clock: RunClock
var _got_parts: Array[String] = []
var _surplus := 0
# Only while the active slot is tried. The other checks run without one.
var _rack: Rack


func _initialize() -> void:
	if not _t.refused:
		_play.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access")
func _play() -> void:
	Synergies.table = StageDefs
	var ctx := Ctx.new()
	ctx.rng.seed = 7
	ctx.flow.run = ctx.run
	_run = ctx.run
	var pilot := ClassDef.new()
	pilot.id = "runner_gunner"
	_run.class_def = pilot
	_build = Build.new()
	_build.ctx = ctx
	_clock = RunClock.new()
	_build.clock = _clock
	_racks = HookRacks.new()
	root.add_child(_racks)
	_racks.setup(ctx)
	_build.racks = _racks
	var ground := ScrapField.new()
	root.add_child(ground)
	ground.setup()
	_build.scrap = ground
	ctx.events.part_gained.connect(func(id: String, source: String) -> void:
		if source == "overtime":
			_got_parts.append(id))
	ctx.events.part_surplus.connect(func(_id: String, _cogs: int) -> void: _surplus += 1)
	_as_shown()
	_one_too_many()
	_beside()
	_slot_taken()
	_other_stage()
	_changed_part()
	_changed_relic()
	_changed_elsewhere()
	_scrapless()
	_actives(ctx)
	Synergies.table = null
	_build.free()
	ctx.events.free()
	quit(_t.verdict())


# Pays for so many rings. What came of it, as the shapes the hoops would show.
func _pay(rings: int) -> Array[Array]:
	_got_parts.clear()
	_surplus = 0
	if _rack != null:
		_rack.taken.clear()
	var cores := _run.bonus_cores
	var before := _plates()
	_build.overtime_paid(Vector3(0.0, 2.0, 0.0), rings)
	var paid: Array[Array] = [_plates().slice(before.size())]
	for id in _got_parts:
		paid.append([_racks.hung_mesh(id)])
	if _run.bonus_cores > cores:
		paid[-1].append(_racks.hung_mesh("core"))
	return paid


# The panels on the ground, the newest last.
func _plates() -> Array[Mesh]:
	var plates: Array[Mesh] = []
	for node: Node in _build.scrap.get_children():
		var item := node as MeshInstance3D
		if item != null and item.visible:
			plates.append(item.mesh)
	return plates


# Something the run picks up between the offer and the pot, so that a new draw would fall out otherwise.
func _pick_up(nth: int) -> void:
	var common := Parts.offer_pool(_run.class_id(), ["common", "rare"])
	for i in 4:
		_run.parts.append(String(common[(nth * 4 + i) % common.size()]))


func _as_shown() -> void:
	for nth in DRAWS:
		for rings: int in [1, 2, 3]:
			_run.parts.clear()
			var shown := _build.overtime_shapes()
			_pick_up(nth)
			_t.check("(a) draw %d: %d rings pay what hung in the hoops" % [nth + 1, rings], _pay(rings) == shown.slice(0, rings) and _surplus == 0,
				"got %s" % [_got_parts])


func _one_too_many() -> void:
	var swapped := 0
	for nth in DRAWS:
		_run.parts.clear()
		var shown := _build.overtime_shapes()
		var full := _looking_like(shown[1][0])
		_fill(full)
		_pay(2)
		# Some parts never become too many.
		if full.is_empty() or not full.all(func(id: String) -> bool: return Parts.stacked_out(id, _run.parts)):
			continue
		swapped += 1
		_t.check("(b) draw %d: a part too many is swapped for another" % (nth + 1),
			_got_parts.size() == 1 and _got_parts[0] not in full and _surplus == 0, "full %s, got %s" % [full, _got_parts])
	_t.check("(b) some were too many", swapped > 0, str(swapped))


# The rare parts that hang on a hook in this shape.
func _looking_like(shape: Mesh) -> Array:
	return Parts.offer_pool(_run.class_id(), ["rare"]).filter(func(id: String) -> bool: return _racks.hung_mesh(id) == shape)


func _fill(ids: Array) -> void:
	for id: String in ids:
		for i in MOST:
			if not Parts.stacked_out(id, _run.parts):
				_run.parts.append(id)


func _beside() -> void:
	var swapped := 0
	var taken: Array[String] = []
	for nth in SWAPS:
		_run.parts.clear()
		var shown := _build.overtime_shapes()
		_fill(_looking_like(shown[1][0]))
		_pay(3)
		if shown[1][0] == shown[2][0] or _got_parts.is_empty() or _racks.hung_mesh(_got_parts[0]) == shown[1][0]:
			continue
		swapped += 1
		if _racks.hung_mesh(_got_parts[0]) == shown[2][0]:
			taken.append(_got_parts[0])
	_t.check("(b) a swap never takes the third prize", swapped > SWAPS * 0.5 and taken.is_empty(), "%d swaps, taken %s" % [swapped, taken])


# Relics that take the slot of the one that hangs in this shape.
func _rivals(shape: Mesh) -> Array[String]:
	var others: Array[String] = []
	var relics := Relics.eligible(_run.class_id(), {}, null, 0, true)
	for id: String in relics:
		if _racks.hung_mesh(Relics.part_of(id)) != shape:
			continue
		for other: String in relics:
			if other != id and Relics.slot_of(other) == Relics.slot_of(id) and not Relics.slot_taken(Relics.part_of(other), others):
				others.append(Relics.part_of(other))
	return others


func _slot_taken() -> void:
	var tried := 0
	var idle: Array[String] = []
	for nth in RELICS:
		_run.parts.clear()
		var shown := _build.overtime_shapes()
		var others := _rivals(shown[2][0])
		_run.parts.append_array(others)
		_pay(3)
		if others.is_empty():
			continue
		tried += 1
		if _got_parts.size() != 2 or _surplus > 0 or _got_parts.any(func(id: String) -> bool: return Relics.slot_taken(id, others)):
			idle.append("%s beside %s" % [_got_parts, others])
	_t.check("(b) a relic whose slot is taken is swapped too", tried > 0 and idle.is_empty(), "%d of %d wrong: %s" % [idle.size(), tried, idle.slice(0, 2)])


# Has the run hold so many of the second prize that it would no longer help. Whether that can be.
func _outgrow(shown: Array[Array]) -> bool:
	var full := _looking_like(shown[1][0])
	_fill(full)
	return not full.is_empty() and shown[1][0] != shown[2][0] and full.all(func(id: String) -> bool: return Parts.stacked_out(id, _run.parts))


func _changed_part() -> void:
	var once := 0
	var twice := 0
	for nth in DRAWS:
		_run.parts.clear()
		var shown := _build.overtime_shapes()
		_t.eq("(f) draw %d: nothing new while nothing changed" % (nth + 1), _build.overtime_changed(), [])
		if not _outgrow(shown):
			_pay(3)
			continue
		once += 1
		var now := _build.overtime_changed()
		_t.check("(f) draw %d: a part too many changes its hoop alone" % (nth + 1),
			now.size() == 3 and now[0] == shown[0] and now[1] != shown[1] and now[2] == shown[2], str(now))
		_t.eq("(f) draw %d: and is told once" % (nth + 1), _build.overtime_changed(), [])
		if now.size() == 3 and _outgrow(now):
			twice += 1
			var then := _build.overtime_changed()
			_t.check("(f) draw %d: a second change is told too" % (nth + 1),
				then.size() == 3 and then[0] == now[0] and then[1] != now[1] and then[2] == now[2], str(then))
			now = then
		else:
			# Some that look like it may have become too many.
			var then := _build.overtime_changed()
			now = now if then.is_empty() else then
		_t.check("(f) draw %d: the pot pays what hangs there now" % (nth + 1), _pay(3) == now and _surplus == 0, "got %s" % [_got_parts])
		_outgrow(shown)
		_t.eq("(f) draw %d: nothing new after the payment" % (nth + 1), _build.overtime_changed(), [])
	_t.check("(f) some changed once and some twice", once > 0 and twice > 0, "%d, %d" % [once, twice])


func _changed_relic() -> void:
	var tried := 0
	var wrong: Array[String] = []
	for nth in RELICS:
		_run.parts.clear()
		var shown := _build.overtime_shapes()
		var others := _rivals(shown[2][0])
		_run.parts.append_array(others)
		var now := _build.overtime_changed()
		var paid := _pay(3)
		if others.is_empty():
			continue
		tried += 1
		if now.size() != 3 or now.slice(0, 2) != shown.slice(0, 2) or now[2] == shown[2] or paid != now or _surplus > 0:
			wrong.append("%s beside %s" % [_got_parts, others])
	_t.check("(f) a relic whose slot is taken changes its hoop, and the pot pays that", tried > 0 and wrong.is_empty(),
		"%d of %d wrong: %s" % [wrong.size(), tried, wrong.slice(0, 2)])


func _changed_elsewhere() -> void:
	var home := _run.stage
	var tried := 0
	for nth in DRAWS:
		_run.parts.clear()
		if _outgrow(_build.overtime_shapes()):
			tried += 1
			_run.stage = home + 2
			_t.eq("(f) draw %d: nothing new in another stage" % (nth + 1), _build.overtime_changed(), [])
			_run.stage = home
			_t.eq("(f) draw %d: but in its own" % (nth + 1), _build.overtime_changed().size(), 3)
		_pay(1)
	_t.check("(f) some were tried in another stage", tried > 0, str(tried))


func _scrapless() -> void:
	_run.parts.clear()
	_clock.modifiers[RunClock.SCRAPLESS] = true
	_t.eq("(d) without scrap nothing is shown", _build.overtime_shapes(), [])
	_t.eq("(d) and nothing is paid", _pay(3), [[]])
	_clock.modifiers.clear()


func _other_stage() -> void:
	var home := _run.stage
	var unlike := 0
	for nth in DRAWS:
		_run.parts.clear()
		_run.stage = home + 2
		var here := _build.overtime_shapes().slice(0, 2)
		_run.stage = home
		var there := _build.overtime_shapes().slice(0, 2)
		_run.stage = home + 2
		unlike += int(here != there)
		_t.check("(c) draw %d: another stage's pot pays its own" % (nth + 1), _pay(2) == here, "got %s" % [_got_parts])
		_run.stage = home
	_t.check("(c) and the two stages draw differently", 2 * unlike > DRAWS, "%d of %d" % [unlike, DRAWS])


func _actives(ctx: Ctx) -> void:
	var spawner := Spawner.new()
	var ball := Ball.new()
	ctx.spawner = spawner
	ctx.player = ball
	_rack = spawner.actives
	_build.makers = MakerBonuses.new(_build)
	_every_shape()
	_active_as_shown()
	_active_held()
	_changed_active()
	_rack = null
	ctx.spawner = null
	ctx.player = null
	_build.makers = null
	spawner.free()
	ball.free()


func _every_shape() -> void:
	var shapes: Array[Mesh] = []
	for id: String in ActiveDefs.ROWS:
		var shape := ActiveOffers.shape_of(id) if ActiveOffers.SHAPES.has(id) else null
		_t.check("(e) %s has a shape of its own" % id, shape != null and shape.get_surface_count() > 0 and shape not in shapes)
		shapes.append(shape)
	_burns()


# The flame can be seen through at its rim, is white within and burns out of the narrow end, beyond all that is solid.
func _burns() -> void:
	var torch := ActiveOffers.shape_of("cutting_torch")
	var solid := AABB()
	var flame := AABB()
	var rim := 0
	var white := 0
	var edged := 0
	for i in torch.get_surface_count():
		var arrays := torch.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var box := AABB(points[0], Vector3.ZERO)
		for point in points:
			box = box.expand(point)
		if arrays[Mesh.ARRAY_COLOR] == null:
			solid = solid.merge(box) if solid.has_volume() else box
			continue
		flame = box
		for tint: Color in arrays[Mesh.ARRAY_COLOR]:
			rim += int(tint.a < 0.02 and tint.b > tint.r)
			white += int(tint.a > 0.9 and tint.r > 0.95)
			edged += int(tint.a >= 0.99)
	_t.check("(e) the torch hangs lit, its flame white within and soft at the rim", rim > 0 and white > 0, "%d, %d" % [rim, white])
	_t.check("(e) no part of the flame gets a dark edge", edged == 0, str(edged))
	_t.check("(e) the flame is slim and burns beyond the tip", flame.position.z < solid.position.z - 0.3 and flame.size.z < solid.size.z * 0.4, "%s, %s" % [flame, solid])


# The active whose shape hangs in the third hoop, or nothing.
func _active_in(shown: Array[Array]) -> String:
	for id: String in ActiveDefs.ROWS:
		if ActiveOffers.shape_of(id) in shown[2]:
			return id
	return ""


func _active_as_shown() -> void:
	var with := 0
	var wrong: Array[String] = []
	for nth in ACTIVES:
		for rings: int in [1, 2, 3]:
			_run.parts.clear()
			var shown := _build.overtime_shapes()
			var active := _active_in(shown)
			_pick_up(nth)
			_pay(rings)
			var due: Array[String] = []
			if rings == 3 and active != "":
				due.append(active)
				with += 1
			if _rack.taken != due:
				wrong.append("draw %d, %d rings: %s for %s" % [nth + 1, rings, _rack.taken, due])
	_t.check("(e) a pot pays the active that hung there, with the third ring alone", wrong.is_empty(), "%d wrong: %s" % [wrong.size(), wrong.slice(0, 3)])
	_t.check("(e) some third rings show one and some do not", with > 0 and with < ACTIVES, "%d of %d" % [with, ACTIVES])


func _active_held() -> void:
	var ids: Array[String] = []
	ids.assign(ActiveDefs.ROWS.keys())
	var tried := 0
	var wrong: Array[String] = []
	for nth in ACTIVES:
		_run.parts.clear()
		_rack.hand.clear()
		var active := _active_in(_build.overtime_shapes())
		if active == "":
			# The next pot draws otherwise.
			_pay(3)
			continue
		tried += 1
		# In turn: that one and another, and all but one.
		var other := ids[(ids.find(active) + 1 + nth % (ids.size() - 1)) % ids.size()]
		_rack.hand.assign([active, other] if tried % 2 == 1 else ids.filter(func(id: String) -> bool: return id != other))
		_pay(3)
		if _rack.taken.size() != 1 or _rack.taken[0] in _rack.hand:
			wrong.append("%s with %s in hand" % [_rack.taken, _rack.hand])
	_rack.hand.clear()
	_t.check("(e) an active held since is swapped for one that is not", tried > 1 and wrong.is_empty(), "%d of %d wrong: %s" % [wrong.size(), tried, wrong.slice(0, 2)])


func _changed_active() -> void:
	var tried := 0
	var wrong: Array[String] = []
	for nth in ACTIVES:
		_run.parts.clear()
		_rack.hand.clear()
		var shown := _build.overtime_shapes()
		# Twice in a row what hangs there comes into the pilot's hands.
		for turn in 2:
			var active := _active_in(shown)
			if active == "":
				break
			tried += 1
			_rack.hand.append(active)
			var now := _build.overtime_changed()
			if now.size() != 3 or now.slice(0, 2) != shown.slice(0, 2) or now[2].slice(0, 2) != shown[2].slice(0, 2) \
					or _active_in(now) in ["", active] or _active_in(now) in _rack.hand or not _build.overtime_changed().is_empty():
				wrong.append("draw %d, change %d: %s with %s in hand" % [nth + 1, turn + 1, now, _rack.hand])
				break
			shown = now
		var paid := _pay(3)
		for id in _rack.taken:
			paid[-1].append(ActiveOffers.shape_of(id))
		if paid != shown:
			wrong.append("draw %d pays %s, %s" % [nth + 1, _got_parts, _rack.taken])
	_rack.hand.clear()
	_t.check("(f) an active held since changes in its hoop, twice too, and the pot pays that", tried > 1 and wrong.is_empty(),
		"%d wrong of %d: %s" % [wrong.size(), tried, wrong.slice(0, 2)])
