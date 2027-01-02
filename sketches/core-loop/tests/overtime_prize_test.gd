# smoke: fixed-fps=60 timeout=60s
extends SceneTree
# guards: src/build/build.gd overtime_shapes overtime_paid _overtime_part

# What the bell's hoops show is what its pot pays, in the real build:
#   (a) one, two and three rings pay the panel, the part and the better part with a core that were drawn, whatever the
#       run has picked up since;
#   (b) a part that has become one too many since is swapped for another, never for the better part that hangs beside it;
#       so is a relic whose slot another one has taken since;
#   (c) what was drawn in another stage is not paid;
#   (d) a run without scrap is shown nothing and paid nothing.

const Build := preload("res://src/build/build.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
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

class Flow:
	var run: RunState

	func stage() -> int:
		return run.stage

	func run_key() -> int:
		return 0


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
	_scrapless()
	Synergies.table = null
	_build.free()
	ctx.events.free()
	quit(_t.verdict())


# Pays for so many rings. What came of it, as the shapes the hoops would show.
func _pay(rings: int) -> Array[Array]:
	_got_parts.clear()
	_surplus = 0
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


func _slot_taken() -> void:
	var tried := 0
	var idle: Array[String] = []
	for nth in RELICS:
		_run.parts.clear()
		var shown := _build.overtime_shapes()
		var others: Array[String] = []
		var relics := Relics.eligible(_run.class_id(), {}, null, 0, true)
		for id: String in relics:
			if _racks.hung_mesh(Relics.part_of(id)) != shown[2][0]:
				continue
			for other: String in relics:
				if other != id and Relics.slot_of(other) == Relics.slot_of(id) and not Relics.slot_taken(Relics.part_of(other), others):
					others.append(Relics.part_of(other))
		_run.parts.append_array(others)
		_pay(3)
		if others.is_empty():
			continue
		tried += 1
		if _got_parts.size() != 2 or _surplus > 0 or _got_parts.any(func(id: String) -> bool: return Relics.slot_taken(id, others)):
			idle.append("%s beside %s" % [_got_parts, others])
	_t.check("(b) a relic whose slot is taken is swapped too", tried > 0 and idle.is_empty(), "%d of %d wrong: %s" % [idle.size(), tried, idle.slice(0, 2)])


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
