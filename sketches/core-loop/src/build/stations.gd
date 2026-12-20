extends RefCounted

const Parts := preload("res://src/build/parts.gd")
const Items := preload("res://src/build/items.gd")
const Fabricators := preload("res://src/build/fabricators.gd")

const RANGE := 12.0
const HYSTERESIS := 2.0
const REPAIR := 15
const RECAST := 40
const SCRAP := 20
const PREMIUM_MULTIPLIER := 6

var game
var run
var station := ""
var vent := false
var connected := false
var repaired := false
var draft_done := false
var rerolls := 0
var _picks := {}
var pick: String:
	get:
		return _picks.get(station, "")
var _site: Node3D
var _scrapped_at: Node3D
var _recast := false
var _cell_bought := false
var _rng := RandomNumberGenerator.new()


func _init(host) -> void:
	game = host
	run = game.run
	game.events.run_started.connect(func(_id: String): connected = false)
	game.events.stage_entered.connect(_enter)
	game.events.boss_defeated.connect(func():
		if connected:
			_return_leaves.call_deferred())


func _enter(stage: int, _retry: bool) -> void:
	station = ""
	_site = null
	_scrapped_at = null
	_recast = false
	_cell_bought = false
	vent = false
	repaired = false
	draft_done = false
	rerolls = 0
	_picks.clear()
	_rng.seed = hash([game.flow.run_key(), stage, "salvage"])


func _return_leaves() -> void:
	game.progress.return_leaves(game.player.shown_position())


func step() -> void:
	if not game.flow.in_stage() or not run.alive() or game.flow.state_name() == "launch":
		station = ""
		vent = false
		_site = null
		return
	var ball: Vector3 = game.player.shown_position()
	var beacon = game.flow.beacon
	var offset: Vector3 = ball - beacon.global_position
	var gates = game.build.gates
	var near_gate: bool = gates.offers.any(func(offer):
		return ball.distance_to(offer.at) <= RANGE + (HYSTERESIS if station == "Draft" else 0.0))
	vent = Vector2(offset.x, offset.z).length() <= beacon.radius + (HYSTERESIS if vent else 0.0)
	if near_gate and game.ctx.stages.is_world_last(run.stage):
		vent = true
	var next_site: Node3D
	if not near_gate and game.world.activities != null:
		for site in game.world.activities.sites:
			if not is_instance_valid(site) or not site.is_inside_tree():
				continue
			if ball.distance_to(site.global_position) <= RANGE + (HYSTERESIS if site == _site else 0.0):
				next_site = site
				break
	if next_site != null and next_site != _site:
		connected = true
		_return_leaves()
	_site = next_site
	station = "Draft" if near_gate else ("Salvage" if _site != null else "")
	if station != "" and not _picks.has(station) and not run.override_on("shops_and_crates_shut"):
		_roll_part()


func _roll_part() -> void:
	var offers := Parts.roll_for_stage(_rng, ["rare"], run.class_id(), run.parts, 3, run.stage)
	_picks[station] = ""
	for id in offers:
		if Fabricators.tier_of(id) >= 2 and not Parts.stacked_out(id, run.parts):
			_picks[station] = id
			if Parts.completed_by(id, run.parts) != "":
				break


func reroll_price() -> int:
	var prices := Fabricators.COG_PRICES
	return roundi(prices.reroll_base * pow(prices.reroll_growth, rerolls))


func cell() -> Dictionary:
	if station == "" or (draft_done if station == "Draft" else _cell_bought) or run.override_on("shops_and_crates_shut"):
		return {}
	for offer in game.build.shop.charge_offers():
		if offer.can:
			return offer
	return {}


func fuel() -> String:
	if station != "Salvage" or run.cogs + SCRAP < RECAST or is_instance_valid(_scrapped_at) or not part_available():
		return ""
	var counts := Parts.maker_counts(run.parts)
	var loose := ""
	for id in run.parts:
		if Items.CELLS.has(id) or not Fabricators.can_scrap(id, run) or id == pick:
			continue
		if run.parts.count(id) > 1:
			return id
		if counts.get(Parts.maker_of(id), 0) < 2 and Fabricators.tier_of(id) == 1:
			loose = id
	return loose


func part_available() -> bool:
	return pick != "" and not Parts.stacked_out(pick, run.parts) and not (draft_done if station == "Draft" else _recast)


func price() -> int:
	if station == "Salvage":
		return RECAST if _site == _scrapped_at else -1
	return PREMIUM_MULTIPLIER * Fabricators.price(pick, Parts.priced_count(run.parts))


func can_repair() -> bool:
	return vent and not repaired and run.hp < run.max_hp


func take(choice: String) -> bool:
	if not game.flow.in_stage() or not run.alive():
		return false
	match choice:
		"carry":
			return station == "Draft" and game.build.shop.stow_core().ok
		"repair":
			if not can_repair() or not run.spend_cogs(REPAIR):
				return false
			run.heal(run.max_hp * 0.35)
			repaired = true
		"reroll":
			var cost := reroll_price()
			if station != "Draft" or run.cogs < cost:
				return false
			var gates = game.build.gates
			if gates.reroll_offers(_rng, run.class_id(), run.parts) == 0:
				return false
			run.spend_cogs(cost)
			rerolls += 1
			if not draft_done and not run.override_on("shops_and_crates_shut"):
				_roll_part()
			game.events.reward_offered.emit(gates.offers)
		"scrap":
			var id := fuel()
			if id == "" or not run.remove_part(id):
				return false
			game.build.recompute()
			run.add_cogs(SCRAP)
			_scrapped_at = _site
		"cell":
			var offer := cell()
			if offer.is_empty() or not run.spend_cogs(offer.price):
				return false
			run.add_part(offer.part_id, "station")
			if station == "Draft":
				draft_done = true
			else:
				_cell_bought = true
		"part":
			if station == "" or not part_available() or price() < 0 or not run.spend_cogs(price()):
				return false
			run.add_part(pick, "station")
			if station == "Draft":
				draft_done = true
			else:
				_recast = true
		_:
			return false
	return true
