extends RefCounted


const AppShell := preload("res://src/core/app_shell.gd")
const FieldTools := preload("res://src/core/field_tools.gd")
const ShiftBoard := preload("res://src/core/shift_board.gd")
const Panels := preload("res://src/build/panels.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const OVERTIME := "overtime"
const DAM_NIGHT_SHIFT := "dam_night_shift"
const CREW_SHORT := "crew_short"
const MALPAIS_MONSOON := "malpais_monsoon"
const HIGHDRAFT_ECLIPSE := "highdraft_eclipse"

const BUILT := [OVERTIME, DAM_NIGHT_SHIFT, CREW_SHORT, MALPAIS_MONSOON, HIGHDRAFT_ECLIPSE]

const RUN_KEY := "shift_variants"
const SIGNED_KEY := "signed_shift_variant"
const OVERTIME_PAID_KEY := "overtime_panel_stage"

const DEBUT_STAT_PREFIX := "shift.variant_seen."

const DRAW_CHANCE := 0.35

const NIGHT_LOOK_ID := "dam_night"
const NIGHT_PACK_SCALE := 1.25
const NIGHT_INTERVAL_SCALE := 0.85
const NIGHT_SHIFT_CAGE_QUEST := "night_shift_salvage"
const NIGHT_SHIFT_CAGE_SCRAP := 180
const NIGHT_SHIFT_CAGE := {
	"id": "night_shift_cage",
	"site": "shelf_rise",
	"at": Vector2(-260.0, -430.0),
	"face": Vector2(1.0, 0.0),
	"quest": NIGHT_SHIFT_CAGE_QUEST,
	"pilot": "",
	"prompt": "crack the night cage",
}

const OVERTIME_WAKE_SCALE := 2.0

const CREW_SHORT_CACHE := {
	"id": "cracked_cache",
	"row": "crew_short_cache",
	"site": "toe_apron",
	"at": Vector2(36.0, 460.0),
	"face": Vector2(-1.0, -1.0),
	"pay": {"rarities": ["rare"]},
}

const MONSOON_LOOK_ID := "malpais_monsoon"
const MONSOON_PACK_SCALE := 1.2
const MONSOON_INTERVAL_SCALE := 0.88
const MONSOON_CACHES := {
	"park_pit": {
		"id": "cracked_cache",
		"row": "monsoon_pit_cache",
		"runoff": true,
		"site": "pit",
		"at": Vector2(215.0, -240.0),
		"face": Vector2(-1.0, 0.0),
		"pay": {"rarities": ["rare"]},
	},
	"park_sinkhole": {
		"id": "cracked_cache",
		"row": "monsoon_sinkhole_cache",
		"runoff": true,
		"site": "east_drift_8",
		"at": Vector2(201.2, -130.2),
		"face": Vector2(-1.0, 0.0),
		"pay": {"rarities": ["rare"]},
	},
}

const ECLIPSE_LOOK_ID := "highdraft_eclipse"
const ECLIPSE_PACK_SCALE := 1.22
const ECLIPSE_INTERVAL_SCALE := 0.85
const ECLIPSE_ELITE_SCALE := 1.15
const ECLIPSE_CACHES := {
	"park_islands": {
		"id": "cracked_cache",
		"row": "eclipse_islands_cache",
		"site": "mooring_mesa_fall",
		"at": Vector2(-282.0, 138.0),
		"face": Vector2(-1.0, 0.0),
		"pay": {"rarities": ["rare"]},
	},
	"park_crown": {
		"id": "cracked_cache",
		"row": "eclipse_crown_cache",
		"site": "storm_raft",
		"at": Vector2(288.0, -352.0),
		"face": Vector2(-1.0, 0.0),
		"pay": {"rarities": ["rare"]},
	},
}

const CARD_ROWS := {
	DAM_NIGHT_SHIFT: {"id": DAM_NIGHT_SHIFT, "word": "Night Shift", "line": "Floodlights on, fuller crew, one more cage."},
	OVERTIME: {"id": OVERTIME, "word": "Overtime", "line": "Wardens wake early and pay a panel."},
	CREW_SHORT: {"id": CREW_SHORT, "word": "Short Crew", "line": "Extra cache on the apron."},
	MALPAIS_MONSOON: {"id": MALPAIS_MONSOON, "word": "Malpais Monsoon", "line": "Storm benches, brisk crew, extra cache."},
	HIGHDRAFT_ECLIPSE: {"id": HIGHDRAFT_ECLIPSE, "word": "Highdraft Eclipse", "line": "Dim thermals, sharp patrols, rim cache."},
}

static var _forced: Variant = null
static var _cli_checked: bool = false
static var _cli_cache: Variant = null


static func force(ids: Array) -> void:
	_forced = _sanitize(ids)


static func clear_force() -> void:
	_forced = null


static func reset_for_tests() -> void:
	clear_force()
	_cli_checked = false
	_cli_cache = null


static func _forced_raw() -> Variant:
	if _forced != null:
		return _forced
	return _cli_cache if _cli_checked else _cli_forced()


static func forced() -> Variant:
	var override: Variant = _forced_raw()
	if override == null:
		return null
	return (override as Array).duplicate()


static func _cli_forced() -> Variant:
	if not _cli_checked:
		var vals := AppShell.flag_values("--shift-variant=", true)
		if vals.is_empty():
			_cli_cache = null
		else:
			var raw := vals[0].strip_edges()
			if raw == "" or raw == "none":
				_cli_cache = []
			else:
				var parts := []
				for part in raw.split(",", false):
					parts.append(part.strip_edges())
				_cli_cache = _sanitize(parts)
		_cli_checked = true
	return _cli_cache


static func _sanitize(ids: Array) -> Array:
	var out: Array = []
	for id in BUILT:
		if id in ids:
			out.append(id)
	return out


static func open_for(profile) -> Array:
	if profile == null:
		return []
	var open_all := ShiftBoard.open_seeds(profile)
	var out: Array = []
	for id in BUILT:
		if id in open_all:
			out.append(id)
		elif ShiftBoard.VARIANT_GATES.has(id) and profile.earned(String(ShiftBoard.VARIANT_GATES[id])):
			out.append(id)
	return out


static func debut_stat(id: String) -> String:
	return DEBUT_STAT_PREFIX + id


static func debut_needed(id: String, profile) -> bool:
	if profile == null or not (id in BUILT):
		return false
	return id in open_for(profile) and int(profile.stat(debut_stat(id))) < 1


static func consume_debuts(profile, bot_driven := false) -> Array:
	if bot_driven or profile == null or _forced_raw() != null:
		return []
	var out: Array = []
	for id in open_for(profile):
		if int(profile.stat(debut_stat(id))) < 1:
			profile.set_stat(debut_stat(id), 1.0)
			out.append(id)
	return out


static func resolve_run(profile, run_seed: int, debuts := [], bot_driven := false) -> Array:
	var override: Variant = _forced_raw()
	if override != null:
		return (override as Array).duplicate()
	if bot_driven or profile == null:
		return []
	var out: Array = []
	for id in open_for(profile):
		if id in debuts or debut_needed(id, profile):
			out.append(id)
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([run_seed, id, "shift_variant"])
		if rng.randf() < DRAW_CHANCE:
			out.append(id)
	return out


static func active_for(profile, run_seed: int, bot_driven := false) -> Array:
	return resolve_run(profile, run_seed, [], bot_driven)


static func attach_run(run, profile, debuts := [], bot_driven := false) -> Array:
	var active_ids := resolve_run(profile, int(run.run_seed) if run != null else 0, debuts, bot_driven)
	if run != null:
		run.extra.erase(OVERTIME_PAID_KEY)
		run.extra.erase(SIGNED_KEY)
		if not bot_driven and _forced_raw() == null:
			var contract := ShiftBoard.take_contract(profile)
			if not contract.is_empty():
				var variant: String = contract["variant"]
				run.extra[SIGNED_KEY] = variant
				FieldTools.borrow(run, profile, int(contract["world"]))
				active_ids = _sanitize(active_ids + [variant])
		if active_ids.is_empty():
			run.extra.erase(RUN_KEY)
		else:
			run.extra[RUN_KEY] = active_ids.duplicate()
	return active_ids


static func active(run) -> Array:
	var override: Variant = _forced_raw()
	if override != null:
		return (override as Array).duplicate()
	if run == null or not ("extra" in run) or not run.extra.has(RUN_KEY):
		return []
	var raw: Variant = run.extra[RUN_KEY]
	return _sanitize(raw) if raw is Array else []


static func has(run, id: String) -> bool:
	var override: Variant = _forced_raw()
	if override != null:
		return id in (override as Array)
	if run == null or not ("extra" in run) or not run.extra.has(RUN_KEY):
		return false
	var raw: Variant = run.extra[RUN_KEY]
	return raw is Array and id in raw and id in BUILT


static func look_id(run, stage: int) -> String:
	if stage == 1 and has(run, DAM_NIGHT_SHIFT):
		return NIGHT_LOOK_ID
	var world := ParkDefs.world_of(stage)
	if world == 2 and has(run, MALPAIS_MONSOON):
		return MONSOON_LOOK_ID
	if world == 3 and has(run, HIGHDRAFT_ECLIPSE):
		return ECLIPSE_LOOK_ID
	return ""


static func stage_def(def: Dictionary, run, stage: int) -> Dictionary:
	if def.is_empty():
		return def
	var world := ParkDefs.world_of(stage)
	var pack_mult := 1.0
	var interval_mult := 1.0
	var elite_mult := 1.0
	if stage == 1 and has(run, DAM_NIGHT_SHIFT):
		pack_mult *= NIGHT_PACK_SCALE
		interval_mult *= NIGHT_INTERVAL_SCALE
	if world == 2 and has(run, MALPAIS_MONSOON):
		pack_mult *= MONSOON_PACK_SCALE
		interval_mult *= MONSOON_INTERVAL_SCALE
	if world == 3 and has(run, HIGHDRAFT_ECLIPSE):
		pack_mult *= ECLIPSE_PACK_SCALE
		interval_mult *= ECLIPSE_INTERVAL_SCALE
		elite_mult *= ECLIPSE_ELITE_SCALE
	if pack_mult == 1.0 and interval_mult == 1.0 and elite_mult == 1.0:
		return def
	var out := def.duplicate(true)
	var pressure: Dictionary = out.get("pressure", {}).duplicate(true)
	pressure["pack_scale"] = float(pressure.get("pack_scale", 1.0)) * pack_mult
	pressure["interval_scale"] = float(pressure.get("interval_scale", 1.0)) * interval_mult
	if elite_mult != 1.0:
		pressure["elite_rate"] = float(pressure.get("elite_rate", 1.0)) * elite_mult
	out["pressure"] = pressure
	return out


# A distance at which a Warden wakes, as the run's shifts have it.
static func wake_reach(run, usual: float) -> float:
	return usual * OVERTIME_WAKE_SCALE if has(run, OVERTIME) else usual


# Overtime wakes a Warden from twice as far as it wakes without: around its ring, and around itself for one that
# also wakes from `own_reach` by itself. A yard's crew that goes first keeps it asleep.
static func wakes_warden(run, ring_radius: float, to_ring: float, crew_first := false, own_reach := -1.0, to_warden := INF) -> bool:
	if crew_first or not has(run, OVERTIME):
		return false
	return to_ring <= ring_radius * OVERTIME_WAKE_SCALE or to_warden <= own_reach * OVERTIME_WAKE_SCALE


static func on_stage_retry(run) -> void:
	if run == null or not ("extra" in run):
		return
	var paid_stage := int(run.extra.get(OVERTIME_PAID_KEY, 0))
	if paid_stage > 0 and paid_stage >= int(run.stage):
		run.extra.erase(OVERTIME_PAID_KEY)


static func claim_overtime_panel(run) -> String:
	if run == null or not has(run, OVERTIME):
		return ""
	var stage_now := int(run.stage)
	var paid := int(run.extra.get(OVERTIME_PAID_KEY, 0))
	if paid >= stage_now or (paid > 0 and run.extra.get(SIGNED_KEY) != OVERTIME):
		return ""
	run.extra[OVERTIME_PAID_KEY] = stage_now
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(run.run_seed), stage_now, "overtime_panel"])
	return Panels.draw(rng, String(run.class_id()))


static func loose_scrap_value(run, count: int) -> int:
	if run.extra.get(SIGNED_KEY) == HIGHDRAFT_ECLIPSE and ParkDefs.world_of(int(run.stage)) == 3 and has(run, HIGHDRAFT_ECLIPSE):
		return count * 2
	return count


static func _is_dam_stage(map_id: String, run) -> bool:
	return run != null and int(run.stage) == 1 and map_id == String(ParkDefs.of(1).get("map", ""))


static func extra_sites(map_id: String, run) -> Array:
	var out: Array = []
	if _is_dam_stage(map_id, run) and has(run, CREW_SHORT):
		out.append(CREW_SHORT_CACHE.duplicate(true))
	if run != null and ParkDefs.world_of(int(run.stage)) == 2 and has(run, MALPAIS_MONSOON) and MONSOON_CACHES.has(map_id):
		out.append(MONSOON_CACHES[map_id].duplicate(true))
	if run != null and ParkDefs.world_of(int(run.stage)) == 3 and has(run, HIGHDRAFT_ECLIPSE) and ECLIPSE_CACHES.has(map_id):
		out.append(ECLIPSE_CACHES[map_id].duplicate(true))
	return out


static func extra_cages(map_id: String, run) -> Array:
	if not _is_dam_stage(map_id, run) or not has(run, DAM_NIGHT_SHIFT):
		return []
	return [NIGHT_SHIFT_CAGE.duplicate(true)]


static func cage_salvage_scrap(quest: String) -> int:
	return NIGHT_SHIFT_CAGE_SCRAP if quest == NIGHT_SHIFT_CAGE_QUEST else 0


static func card_rows(run, stage: int) -> Array:
	var out: Array = []
	var world := ParkDefs.world_of(stage)
	for id in active(run):
		var applies: bool = id == OVERTIME \
			or (stage == 1 and (id == DAM_NIGHT_SHIFT or id == CREW_SHORT)) \
			or (world == 2 and id == MALPAIS_MONSOON) \
			or (world == 3 and id == HIGHDRAFT_ECLIPSE)
		if applies and CARD_ROWS.has(id):
			out.append(CARD_ROWS[id])
	return out


static func board_entries(profile, sitting := false) -> Array:
	var out: Array = []
	for id in BUILT:
		var seed_row: Dictionary = ShiftBoard.SEEDS.get(id, {})
		var gate := String(seed_row.get("gate", ""))
		if gate == "" or not ShiftBoard.shown(gate, profile, sitting):
			continue
		var rung := ShiftBoard.rung(gate)
		out.append({
			"id": id,
			"kind": String(seed_row.get("kind", "")),
			"gate": gate,
			"rung_name": String(rung.get("name", gate)),
			"text": String(seed_row.get("text", "")),
			"open": ShiftBoard.stamped(gate, profile),
		})
	return out
