# smoke: timeout=300s
# slow: all four phases of three bosses, each until each has shown two big blows
# guards: src/boss/big_blow.gd due marked cost longer sound
# guards: src/boss/boss.gd _marked_hit _told _commit_crane _commit_slag _commit_charge _commit_rush _step_vents
# guards: src/boss/waking.gd _commit_blow _catch _hurt src/boss/waking_floors.gd _mark _stray_slab
# guards: src/boss/mind.gd _on_count _commit_hand _step_loose _lay _step_attacks
extends SceneTree
# Each of the first three bosses has one big blow. At least three ordinary marks lie before each, also over a phase
# change. It warns longer than any ordinary blow of its phase, its mark says "big" to the floor light and a gong
# is asked for. It costs what every blow did before, any other its boss's share of that. On the hardest tier no blow costs
# the weakest pilot all health.
#
# Evidence limit: each boss is stepped by hand, 30 times a second, and the ball is put on its spot every tick, standing in the marks or beside
# them. Phases are jumped to. What the second rim looks like and whether the gong is heard in the mix is not checked,
# only that the light and the audio are asked. Costs are measured on a ball with so much health that RunState's cap on
# one blow (GROWN_BLOW_SHARE) leaves them alone: with little health that cap brings a big and an ordinary one together. Left out: a reeling boss, the climb's own slabs, the Mind's clap.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const Brindle := preload("res://tests/doubles/boss_harness.gd")
const Module := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

# Coarse, for speed. The Mind asks the engine how long a step is, so the engine is set to the same.
const STEPS := 30
const STEP_S := 1.0 / STEPS
const PLENTY := 100000.0
const LONGEST_S := 90.0
const BRINDLE_SPOTS := [12.0, 20.0, 48.0, 48.0]
const WAKING_SPOT := Vector3(4.0, 0.0, 14.0)
const HUB := Vector3(-3.0, 0.0, 0.0)
const MIND_R := 12.0
# The rule's own numbers, not read from the game: a changed constant has to turn this red.
const LEAST_BETWEEN := 3
const COMMON := {"Brindle": 0.74, "Waking": 0.7, "Mind": 0.9}
# How long before a mark strikes a ball that gets away has left it.
const AWAY_S := 0.1


# One mark as it lay on the floor.
class Mark extends RefCounted:
	var id := ""
	var phase := 0
	var big := false
	var told := false
	var lit := false
	var gong := false
	var warn := 0.0
	var since := 0.0
	var took := -1.0


class Hit extends RefCounted:
	var source := ""
	var amount := 0.0
	var phase := 0
	# The marks that lay live on the ball. Empty for the broom, which has no mark of its own.
	var big: Array[bool] = []


var _t := T.new(_suite_name())
var _game: Game
var _boss: Node
var _who := ""
var _marks: Array[Mark] = []
var _seen := {}
var _hits: Array[Hit] = []
var _landed := {}
var _cues := 0
var _stands := Vector3.ZERO
var _leaves_s := AWAY_S


func _suite_name() -> String:
	return "boss_big_blow_test"


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	Engine.physics_ticks_per_second = STEPS
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	_game.ctx.calm = true
	Brindle.start_run(_game)
	_game.events.player_hit.connect(_hit)
	for world: int in [1, 2, 3]:
		await _fight(world)
	_game.free()
	quit(_t.verdict())


func _fight(world: int) -> void:
	_who = ["Brindle", "Waking", "Mind"][world - 1]
	_marks.clear()
	_seen.clear()
	_hits.clear()
	_game.run.run_tier = RunTier.BASE
	if world == 1:
		Brindle.enter(_game, Vector3.RIGHT * 18.0)
		_boss = _game.boss
	else:
		Module.enter_world(_game, world)
		_boss = Module.module(_game, world)
	# So much that the most a blow may take of full health never cuts one short.
	_game.run.set_max_hp(PLENTY)
	for phase: int in [1, 2, 3, 4]:
		await _to_phase(phase)
		_watch(phase, true)
		_watch(phase, false)
		_judge_phase(phase)
	_judge_order()
	_judge_cost()
	_hardest()


func _to_phase(phase: int) -> void:
	_boss.set_physics_process(true)
	if _boss.phase != phase:
		_boss.jump_to_phase(phase)
	await physics_frame
	if _who == "Waking":
		# It counts on a ball that has come down to this floor.
		_game.player.reset_to(_on_floor(WAKING_SPOT), Vector3.ZERO)
		for i in 90:
			await physics_frame
			if i > 20 and not _boss.falling():
				break
	_boss.set_physics_process(false)
	_note_marks()


# Until a big mark has come down, and where the ball stands in them also until a big and an ordinary one have hit it.
func _watch(phase: int, stands: bool) -> void:
	var from := _marks.size()
	var hits_from := _hits.size()
	for i in roundi(LONGEST_S / STEP_S):
		_tick(stands)
		if _boss.phase != phase:
			break
		var new_marks := _marks.slice(from)
		if new_marks.filter(func(m: Mark) -> bool: return m.big and m.took >= 0.0).is_empty():
			continue
		var costs := _hits.slice(hits_from)
		if not stands or (costs.any(func(h: Hit) -> bool: return h.big == [true]) and costs.any(func(h: Hit) -> bool: return h.big == [false])):
			break


func _tick(stands: bool) -> void:
	var before := _hits.size()
	var spot := _spot()
	if not stands:
		spot = _beside(spot)
	_game.player.reset_to(spot, Vector3.ZERO)
	_game.run.heal(PLENTY)
	_game.run.advance(STEP_S)
	_landed.clear()
	for m: Node3D in _lying():
		_landed[m] = _struck_already(m)
	if _who == "Brindle":
		_boss.advance(STEP_S)
	else:
		_boss._physics_process(STEP_S)
	if _who == "Waking" and _boss.phase == 2 and _hits.size() > before:
		_boss.floors.slab_due = true
	_note_marks()


func _spot() -> Vector3:
	match _who:
		"Brindle":
			return _boss.arena.point_at(0.0, BRINDLE_SPOTS[_boss.phase - 1], _game.tuning.RADIUS)
		"Waking":
			return _before_the_arm() if _boss.phase == 3 else _on_floor(WAKING_SPOT)
	# The machine walks, and the last glove strikes only before it.
	if _boss.attacks.is_empty():
		_stands = _boss.warden.global_position + _boss.gloves.facing * MIND_R
	return _boss.drop_point(_stands.x, _stands.z, _game.tuning.RADIUS)


# In the middle only a slab comes, under the arm only the arm: by turns, so that both hit.
func _before_the_arm() -> Vector3:
	if _hits.size() % 3 == 1:
		return _on_floor(Vector3.BACK.rotated(Vector3.UP, _boss.floors.broom) * 14.0)
	return _on_floor(HUB)


func _on_floor(at: Vector3) -> Vector3:
	var spot: Vector3 = _boss.arena_center() + at
	spot.y = _boss.ground_height_at(spot) + _game.tuning.RADIUS
	return spot


# The nearest turn round the middle where nothing that burns or is about to lies.
func _beside(spot: Vector3) -> Vector3:
	var near := _lying().filter(func(m: Node3D) -> bool: return m.seconds_until_live() < _leaves_s)
	if near.is_empty():
		return spot
	var middle: Vector3 = _boss.arena.global_position if _who == "Brindle" else _boss.arena_center() if _who == "Waking" else _boss.warden.global_position
	for share: float in [1.0, 0.6, 1.4]:
		for turn in 12:
			var at := middle + ((spot - middle) * Vector3(1, 0, 1)).rotated(Vector3.UP, TAU * turn / 12.0) * share
			if _who == "Brindle":
				at = _boss.arena.point_at(_boss.arena.angle_of(at), _boss.arena.radius_of(at), _game.tuning.RADIUS)
			elif _who == "Waking":
				at = _on_floor(at - middle)
			else:
				at = _boss.drop_point(at.x, at.z, _game.tuning.RADIUS)
			if not near.any(func(m: Node3D) -> bool: return m.will_burn(at)):
				return at
	return spot


# His marked blows that lie now. The broom's strips announce its arm, not a blow.
func _lying() -> Array[Node3D]:
	var all: Array = []
	if _who == "Brindle":
		all = _boss.hazards
	elif _who == "Waking":
		all = [_boss.blow()]
	else:
		for attack: Dictionary in _boss.attacks:
			all.append(attack["hazards"][0])
	var out: Array[Node3D] = []
	for m: Variant in all:
		if is_instance_valid(m) and not m.is_done():
			out.append(m)
	return out


func _note_marks() -> void:
	var cues: Array = _game.audio().cues_since(_cues)
	_cues = _game.audio().cue_log_total
	var gong := cues.any(func(cue: Array) -> bool: return cue[1] == BigBlow.SOUND)
	for node in _lying():
		var mark: Mark = _seen.get(node.get_instance_id())
		if mark == null:
			mark = Mark.new()
			mark.id = node.attack_id
			mark.phase = _boss.phase
			mark.big = node.big
			mark.told = node.descriptor().has("big")
			mark.lit = node.light().get_instance_shader_parameter("big") == true
			mark.gong = gong
			mark.since = _boss.clock
			_seen[node.get_instance_id()] = mark
			_marks.append(mark)
		mark.warn = node.warn_seconds
		if mark.took < 0.0 and node.is_live():
			mark.took = _boss.clock - mark.since


func _struck_already(mark: Node3D) -> bool:
	if _who != "Mind":
		return false
	return _boss.attacks.any(func(attack: Dictionary) -> bool: return attack["hazards"][0] == mark and attack["landed"])


func _hit(amount: float, source: String) -> void:
	var hit := Hit.new()
	hit.source = source
	hit.amount = amount
	hit.phase = _boss.phase
	var ball: Vector3 = _game.player.shown_position()
	if source != "waking_broom":
		for m in _lying():
			if m.is_live() and m.contains(ball) and not _landed.get(m, false) and _fits(source, m.attack_id):
				hit.big.append(m.big)
	_hits.append(hit)


func _fits(source: String, id: String) -> bool:
	if _who != "Brindle":
		return true
	return id.begins_with({"crane": "crane_", "brindle_slag": "slag_", "brindle_charge": "charge"}.get(source, "crate"))


func _judge_phase(phase: int) -> void:
	var here := _marks.filter(func(m: Mark) -> bool: return m.phase == phase)
	var shortest := INF
	var longest := 0.0
	var big_ids := {}
	var ids := {}
	for m: Mark in here:
		if m.big:
			shortest = minf(shortest, minf(m.warn, m.took) if m.took >= 0.0 else m.warn)
			big_ids[m.id] = true
		else:
			longest = maxf(longest, maxf(m.warn, m.took))
			ids[m.id] = true
	print("  %s %d: %d marks, big %s, ordinary %s, clock %.0f" % [_who, phase, here.size(), big_ids.keys(), ids.keys(), _boss.clock])
	var _c1 := _t.check("%s %d: the big blow warns longer than any other" % [_who, phase], not big_ids.is_empty() and not ids.is_empty() and shortest > longest,
		"big from %.2f s, others up to %.2f s" % [shortest, longest])


func _judge_order() -> void:
	var gaps: Array[int] = []
	var common := 0
	var wrong := PackedStringArray()
	for m in _marks:
		if m.told != m.big or m.lit != m.big or m.gong != m.big:
			var _c2 := wrong.append("%s in %d: big %s, key %s, light %s, gong %s" % [m.id, m.phase, m.big, m.told, m.lit, m.gong])
		if m.big:
			gaps.append(common)
			common = 0
		else:
			common += 1
	var _c3 := _t.check("%s: at least %d ordinary blows before each big one" % [_who, LEAST_BETWEEN], gaps.size() >= 8 and gaps.min() >= LEAST_BETWEEN, str(gaps))
	var _c4 := _t.check("%s: the big mark and no other has the second rim and the gong" % _who, wrong.is_empty(), "; ".join(wrong))


func _judge_cost() -> void:
	var share: float = COMMON[_who]
	var bigs := {}
	var commons := {}
	var wrong := PackedStringArray()
	var unclear := 0
	for h in _hits:
		if h.big.size() != 1 and h.source != "waking_broom":
			unclear += 1
			continue
		var big := h.big == [true]
		(bigs if big else commons)[h.source] = true
		var before: float = _game.run.marked(ChallengeDials.damage(_who.to_lower(), 1.0, h.phase)) * ChallengeDials.blow_size()
		var want := before if big else before * share
		if absf(h.amount - want) > 0.01:
			var _c5 := wrong.append("%s in %d: %.1f, want %.1f" % [h.source, h.phase, h.amount, want])
	var seen := "big %s, ordinary %s, %d of %d hits unclear" % [bigs.keys(), commons.keys(), unclear, _hits.size()]
	var _c6 := _t.check("%s: a big and an ordinary blow both hit" % _who, not bigs.is_empty() and not commons.is_empty() and unclear * 4 <= _hits.size(), seen)
	var _c7 := _t.check("%s: a big blow costs the whole and any other %.2f of it" % [_who, share], wrong.is_empty(), "; ".join(wrong) if not wrong.is_empty() else seen)


# In his last phase on the hardest tier, with the health the weakest pilot starts with.
func _hardest() -> void:
	var weakest := INF
	for pilot: Resource in _game.flow.classes:
		weakest = minf(weakest, pilot.base_hp)
	_game.run.run_tier = RunTier.TOP
	_game.run.set_max_hp(weakest)
	var from := _hits.size()
	for i in roundi(LONGEST_S / STEP_S):
		_tick(true)
		if not _game.run.alive() or _hits.slice(from).any(func(h: Hit) -> bool: return h.big == [true]):
			break
	var costs: Array = _hits.slice(from).map(func(h: Hit) -> float: return snappedf(h.amount, 0.1))
	var big := _hits.slice(from).any(func(h: Hit) -> bool: return h.big == [true])
	var _c8 := _t.check("%s: no blow on the hardest tier costs all health" % _who, big and _game.run.alive() and costs.max() < weakest, "%s of %.0f" % [costs, weakest])
