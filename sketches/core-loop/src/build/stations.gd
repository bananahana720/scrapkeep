extends RefCounted

const Parts := preload("res://src/build/parts.gd")
const Items := preload("res://src/build/items.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const RingRows := preload("res://src/core/ring_rows.gd")

const PREVIEW_RANGE := 22.0
const SHELF_EXTENSION := 8.0
const PREVIEW_HYSTERESIS := 3.0
const RANGE := 12.0
const HYSTERESIS := 2.0
const CELL_INDEX := -1
const REPAIR_SHARE := RingRows.STATION_REPAIR_SHARE
const PREMIUM_MULTIPLIER := 1

var REPAIR: int:
	get:
		return repair_price()
var RECAST: int:
	get:
		return recast_price()
var SCRAP: int:
	get:
		return scrap_credit()

const GIVEN := "stations"
var game
var run
var station := ""
var vent := false
var connected := false
var repaired := false
var draft_done := false
var rerolls := 0
var preview := ""
var _key := ""
var stock := {}
var _selected := {}
var _fuel := ""
var cell_selected: bool:
	get:
		return preview != "" and _selected.get(_key, 0) == CELL_INDEX
var pick: String:
	get:
		var ids: Array = stock.get(_key, [])
		return "" if preview == "" or ids.is_empty() or cell_selected else ids[_selected[_key]]
var revision: int:
	get:
		return hash([run.stage, _key, pick, cell().get("part_id", "") if cell_selected else "", fuel(), run.parts, run.cogs, rerolls, draft_done,
			_recast, game.build.makers.racked_id(), is_instance_valid(_scrapped_at)])
var _site: Node3D
var _scrapped_at: Node3D
# The place of _scrapped_at in a run that was continued, until the place itself is found.
var _scrapped_key := ""
var _recast := false
var _cell_bought := false
var _rng := RandomNumberGenerator.new()


func _init(host) -> void:
	game = host
	run = game.run
	game.events.run_started.connect(func(_id: String): connected = false)
	game.events.stage_entered.connect(_enter)
	game.ctx.given.keep(GIVEN, _now)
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
	_key = ""
	preview = ""
	stock.clear()
	_selected.clear()
	_fuel = ""
	_rng.seed = hash([game.flow.run_key(), stage, "salvage"])
	_scrapped_key = ""
	_stand_as_left(game.ctx.given.kept(GIVEN))


func _now() -> Dictionary:
	return {"recast": _recast, "cell": _cell_bought, "repaired": repaired, "draft": draft_done, "rerolls": rerolls, "stock": stock.duplicate(true),
		"scrapped": str(_scrapped_at.global_position) if is_instance_valid(_scrapped_at) else _scrapped_key}


func _stand_as_left(left: Variant) -> void:
	if not left is Dictionary:
		return
	_recast = bool(left.get("recast", false))
	_cell_bought = bool(left.get("cell", false))
	repaired = bool(left.get("repaired", false))
	draft_done = bool(left.get("draft", false))
	rerolls = int(left.get("rerolls", 0))
	_scrapped_key = String(left.get("scrapped", ""))
	var laid_out: Variant = left.get("stock")
	if laid_out is Dictionary:
		for key in laid_out:
			if laid_out[key] is Array and laid_out[key].all(func(id): return id is String and Parts.def(id) != null):
				stock[key] = laid_out[key].duplicate()
				_selected[key] = 0


func _return_leaves() -> void:
	game.progress.return_leaves(game.player.shown_position())


func step() -> void:
	if not game.flow.in_stage() or not run.alive() or game.flow.state_name() == "launch":
		station = ""
		preview = ""
		vent = false
		_site = null
		return
	var ball: Vector3 = game.player.shown_position()
	var beacon = game.flow.beacon
	var offset: Vector3 = ball - beacon.global_position
	vent = Vector2(offset.x, offset.z).length() <= beacon.radius + (HYSTERESIS if vent else 0.0)
	if _fight_on():
		station = ""
		preview = ""
		_site = null
		return
	var reach := PREVIEW_RANGE + (SHELF_EXTENSION if game.progress.shelf_preview_unlocked() else 0.0)
	var gate_distance := INF
	for offer in game.build.gates.offers if game.build.gates.visible else []:
		gate_distance = minf(gate_distance, ball.distance_to(offer.at))
	var site_distance := INF
	var next_site: Node3D
	if game.world.activities != null:
		for site in game.world.activities.sites:
			if not is_instance_valid(site) or not site.is_inside_tree():
				continue
			if _scrapped_key != "" and str(site.global_position) == _scrapped_key:
				_scrapped_at = site
				_scrapped_key = ""
			var distance := ball.distance_to(site.global_position)
			if distance <= reach + (PREVIEW_HYSTERESIS if site == _site else 0.0) and distance < site_distance:
				next_site = site
				site_distance = distance
	var gate_near := gate_distance <= RANGE + (HYSTERESIS if station == "Draft" else 0.0)
	var site_near := site_distance <= RANGE + (HYSTERESIS if station == "Salvage" and next_site == _site else 0.0)
	var gate_seen := gate_distance <= reach + (PREVIEW_HYSTERESIS if preview == "Draft" else 0.0)
	if gate_near and game.ctx.stages.is_world_last(run.stage):
		vent = true
	if gate_near or (gate_seen and not site_near and gate_distance <= site_distance):
		next_site = null
		preview = "Draft"
		station = preview if gate_near else ""
	else:
		preview = "Salvage" if next_site != null else ""
		if site_near and (station != "Salvage" or _site != next_site):
			connected = true
			_return_leaves()
		station = preview if site_near else ""
	_site = next_site
	_key = str(_site.global_position) if _site != null else preview
	if preview != "" and not stock.has(_key) and not run.override_on("shops_and_crates_shut"):
		_roll_part()
	if preview == "Salvage" and _recast and not cell_selected and not cell().is_empty():
		_selected[_key] = CELL_INDEX
	elif cell_selected and cell().is_empty():
		_selected[_key] = 0


func _roll_part() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([game.flow.run_key(), run.stage, _key, rerolls if preview == "Draft" else 0])
	var ids := Parts.roll_for_stage(rng, ["rare"], run.class_id(), run.parts, 3, run.stage, run.parts)
	var target: String = game.build.maker_target()
	var focused: bool = run.override_on("maker_focused_shelves")
	if target == "" and focused:
		target = game.progress.pinned_maker()
	var pool := Parts.offer_pool(run.class_id(), ["common", "rare"])
	var matches := pool.filter(func(id): return target != "" and Parts.maker_of(id) == target and id not in run.parts)
	if not matches.is_empty():
		var wanted: String = matches[rng.randi_range(0, matches.size() - 1)]
		ids.erase(wanted)
		ids.insert(0 if focused else mini(1, ids.size()), wanted)
	for id in pool:
		if ids.size() >= 3:
			break
		if id not in ids and not Parts.stacked_out(id, run.parts):
			ids.append(id)
	stock[_key] = ids.slice(0, 3)
	_selected[_key] = 0


func drop_withheld() -> void:
	for key in stock:
		stock[key] = Parts.without_withheld(stock[key], run.class_id(), run.parts, hash([run.run_seed, run.stage, key]))


func _fuels() -> Array:
	var ids := []
	for id in run.parts:
		if id != pick and id not in ids and id not in Items.CELLS and Fabricators.can_scrap(id, run):
			ids.append(id)
	return ids


func fuel() -> String:
	if preview != "Salvage" or is_instance_valid(_scrapped_at) or not part_available():
		return ""
	var ids := _fuels()
	if _fuel not in ids:
		_fuel = ids.front() if not ids.is_empty() else ""
	return _fuel


func select_fuel(part_id_or_step) -> bool:
	if preview != "Salvage" or is_instance_valid(_scrapped_at):
		return false
	var ids := _fuels()
	var index: int = part_id_or_step if part_id_or_step is int else ids.find(part_id_or_step)
	if index < 0 or index >= ids.size():
		return false
	_fuel = ids[index]
	return true


func select_offer(index: int) -> bool:
	if index < 0 or index >= stock.get(_key, []).size():
		return false
	_selected[_key] = index
	return true


func repair_price() -> int:
	return RingRows.repair_price(run.stage if run != null else 1, REPAIR_SHARE)


func recast_price() -> int:
	return RingRows.recast_price(run.stage if run != null else 1, 1)


func scrap_credit() -> int:
	return RingRows.scrap_credit(run.stage if run != null else 1, 1)


func _price(id: String) -> int:
	var st: int = run.stage if run != null else 1
	if preview == "Salvage":
		return recast_price() if is_instance_valid(_scrapped_at) else recast_price() - scrap_credit()
	return PREMIUM_MULTIPLIER * Fabricators.price(id, st)


func offers() -> Array:
	var rows := []
	if preview == "" or run.override_on("shops_and_crates_shut") or (draft_done if preview == "Draft" else _recast):
		return rows
	var payment := fuel()
	for id in stock.get(_key, []):
		rows.append({"part_id": id, "net_cogs": -_price(id), "selected": id == pick,
			"change": game.build.preview_change(payment, id), "revision": revision})
	return rows


func commit(quoted_revision: int) -> bool:
	if not _exchange(quoted_revision):
		return false
	game.events.world_fact.emit("fabricator_used", game.player.shown_position())
	return true


func _exchange(quoted_revision: int) -> bool:
	step()
	if quoted_revision != revision or station == "" or run.override_on("shops_and_crates_shut"):
		return false
	if cell_selected:
		return take("cell")
	if not part_available():
		return false
	if station == "Draft" or _site == _scrapped_at:
		return take("part")
	var id := fuel()
	var cost := _price(pick)
	if id == "" or id == pick or run.cogs < cost or not run.remove_part(id):
		return false
	_recast = true
	run.spend_cogs(cost)
	game.build.recompute()
	run.add_part(pick, "station")
	return true


func reroll_price() -> int:
	if rerolls == 0 and game.progress.has_extra_reroll():
		return 0
	var prices := Fabricators.COG_PRICES
	return roundi(prices.reroll_base * pow(prices.reroll_growth, rerolls))


func cell() -> Dictionary:
	if preview == "" or (draft_done if preview == "Draft" else _cell_bought) or run.override_on("shops_and_crates_shut"):
		return {}
	for offer in game.build.shop.charge_offers():
		if offer.can:
			return offer
	return {}


func part_available() -> bool:
	return pick != "" and not Parts.stacked_out(pick, run.parts) and not (draft_done if preview == "Draft" else _recast)


func price() -> int:
	var st: int = run.stage if run != null else 1
	if station == "Salvage":
		return recast_price() if _site == _scrapped_at else -1
	return PREMIUM_MULTIPLIER * Fabricators.price(pick, st)


# Nobody buys while a Warden fight is on: it is sealed from the first blow until it is broken.
func _fight_on() -> bool:
	return game.flow.engaged() and game.flow.sealed


func can_repair() -> bool:
	return vent and not _fight_on() and not repaired and run.hp < run.max_hp


func take(choice: String) -> bool:
	if not game.flow.in_stage() or not run.alive():
		return false
	match choice:
		"carry":
			return station == "Draft" and game.build.shop.stow_core().ok
		"repair":
			if not can_repair() or not run.spend_cogs(repair_price()):
				return false
			run.heal(run.max_hp * REPAIR_SHARE)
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
		"next":
			var count: int = stock.get(_key, []).size()
			if preview == "" or count == 0 or (draft_done if preview == "Draft" else _recast):
				return false
			var next: int = _selected[_key] + 1
			if next == count and not cell().is_empty():
				_selected[_key] = CELL_INDEX
				return true
			return select_offer(next % count)
		"fuel":
			var ids := _fuels()
			return not ids.is_empty() and select_fuel((ids.find(fuel()) + 1) % ids.size())
		"rig":
			return station == "Salvage" and game.build.field_rig.cycle_recipe()
		"scrap":
			var id := fuel()
			var net := recast_price() - scrap_credit()
			if station != "Salvage" or id == "" or id == pick or run.cogs < net or not run.remove_part(id):
				return false
			game.build.recompute()
			run.add_cogs(scrap_credit())
			_scrapped_at = _site
		"cell":
			var offer := cell()
			if station == "" or offer.is_empty() or not run.spend_cogs(offer.price):
				return false
			if cell_selected:
				_selected[_key] = 0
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
	game.events.world_fact.emit("forge_sold", game.player.shown_position())
	return true
