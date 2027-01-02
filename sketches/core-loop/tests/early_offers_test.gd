# smoke: fixed-fps=90
extends SceneTree

# A part that can't do anything yet is not offered in the first two parks, and comes back in the third.
# PLANT --plant-too-soon -> [pylon_engineer: nothing that waits is offered in parks 1 and 2], [runner_gunner: nothing that waits is offered in parks 1 and 2], [remembered_cannon: nothing that waits is offered in parks 1 and 2]

const T := preload("res://tests/support/t.gd")
const Parts := preload("res://src/build/parts.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const StartPicks := preload("res://src/core/start_picks.gd")

const ALL := ["common", "uncommon", "rare"]
const PILOTS := ["pylon_engineer", "runner_gunner", "remembered_cannon"]
const WAITS := ["par_chip", "load_dividend", "last_word"]
const CANNON_WAITS := ["spiral_wave", "cross_split", "chain_arc", "fan_spread", "helix_drill", "halo_rig"]
const ROLLS := 300

var t := T.new("early_offers_test")
var _run := Run.new()


class Run extends RefCounted:
	var events := self
	var parts: Array = []
	var stage := 1
	var hunts_met := {}

	func selected_run_tier() -> int:
		return 0


func _initialize() -> void:
	if t.refused:
		return
	Parts.reset_for_tests()
	var before: Script = Parts.Synergies.table
	Parts.Synergies.table = ParkDefs
	for seam: String in ["spawner.fan_spread", "spawner.helix_drill"]:
		Parts.seams[seam] = true
	Parts.bind_run(_run)
	for pilot: String in PILOTS:
		_offers(pilot)
	_starts()
	Parts.Synergies.table = before
	Parts.reset_for_tests()
	# It names itself as its own signals, which would keep it alive past the end.
	_run.events = null
	quit(t.verdict())


func _expect(label: String, ok: bool, detail: String) -> void:
	var _passed := t.check(label, ok, detail)


func _waiting(pilot: String) -> Array:
	return WAITS + (CANNON_WAITS if pilot == "remembered_cannon" else [])


func _offers(pilot: String) -> void:
	var early := []
	var patterns := 0
	for stage: int in [1, 2]:
		_run.stage = 3 if T.plant_active("--plant-too-soon") else stage
		early.append_array(Parts.offer_pool(pilot, ALL).filter(func(id: String) -> bool: return id in _waiting(pilot)))
		for i in ROLLS:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([pilot, stage, i])
			var picks: Array = Parts.roll_gate(rng, Parts.gate_rarities(0, stage), pilot, [], 2, stage)
			picks = Parts.floor_gate(rng, picks, pilot, [], {}, 2)
			patterns += int(stage == 2 and picks.any(func(id: String) -> bool: return id in Parts.PATTERN_PARTS))
			picks += Parts.roll_high_impact(rng, Parts.source_rarities("vault", stage), pilot, [], 1, [], {}, stage)
			early.append_array(picks.filter(func(id: String) -> bool: return id in _waiting(pilot)))
			if picks.size() != 3:
				early.append("only %d offered" % picks.size())
	_expect("%s: nothing that waits is offered in parks 1 and 2" % pilot, early.is_empty(), str(early.slice(0, 6)))
	_expect("%s: the second gate shows a new shot shape only where the gun has one" % pilot,
		patterns == (0 if pilot == "remembered_cannon" else ROLLS), "%d of %d" % [patterns, ROLLS])
	_run.stage = 3
	var pool: Array = Parts.offer_pool(pilot, ALL)
	var gone := _waiting(pilot).filter(func(id: String) -> bool: return id not in pool)
	_expect("%s: from park 3 on they are offered" % pilot, gone.is_empty(), "missing %s" % [gone])


func _starts() -> void:
	_run.stage = 1
	for pilot: String in PILOTS:
		var dead := StartPicks.ids_for(pilot).filter(func(id: String) -> bool: return Parts.has(id) and Parts.too_early(id, pilot))
		_expect("%s: the first choice holds no part that waits" % pilot, dead.is_empty(), str(dead))
