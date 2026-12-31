extends RefCounted

const LockRows := preload("res://src/world/lock_rows.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")


const MIN_DRAWN := 4
const CHANCE := 0.4
const CAP := 12
const FAR_ANCHORS := 250
const EFFECTS := ["count_scale", "sight_scale", "far"]
const LOOKS := ["id", "word", "line", "fx"]
const WORLD_FX := "res://src/presentation/world_fx/world_fx.gd"
const WORLD_FX_ANCHOR := "res://src/presentation/world_fx/world_fx_anchor.gd"
const ROWS := [
	{"id": "surplus", "word": "Surplus Yard", "line": "Clerk counted twice. More pockets.", "fx": "plenty", "count_scale": 2.0},
	{"id": "lean", "word": "Lean Haul", "line": "Crew took first pick. Fewer pockets.", "fx": "scarce", "count_scale": 0.5},
	{"id": "floodlit", "word": "Floodlit", "line": "Full lamps. Beacons read far.", "sight_scale": 1.75},
	{"id": "blackout", "word": "Blackout", "line": "Save the bulbs. Beacons read near.", "fx": "hidden", "sight_scale": 0.5},
	{"id": "far_haul", "word": "Far Haul", "line": "Check the outer edges.", "far": true},
	{"id": "overstock", "word": "Overstock", "line": "Search the rim. More pockets.", "fx": "plenty", "count_scale": 1.5, "far": true},
	{"id": "audit_flare", "word": "Audit Flare", "line": "Rim lights on. Beacons read far.", "fx": "plenty", "sight_scale": 2.25, "far": true},
	{"id": "brownout", "word": "Brownout", "line": "Dim beacons. Fewer pockets.", "fx": "hidden", "count_scale": 0.5, "sight_scale": 0.7},
]
# Keep the effect on screen when the crew shares its eight-word line.
const SHORT_EFFECT := {
	"surplus": "More pockets.", "lean": "Fewer pockets.",
	"floodlit": "Beacons read far.", "blackout": "Beacons read near.",
	"far_haul": "Check outer edges.", "overstock": "More outer pockets.",
	"audit_flare": "Bright outer beacons.", "brownout": "Fewer, dimmer pockets.",
}
const OFFICE := [
	"Hook the balloon. Pick one part.",
	"Cracked walls come out of my pay.",
	"Breaks require two wheels. Nice try.",
	"Fuel saved by coasting belongs to management.",
	"Nothing to report. That is the report.",
	"Return borrowed machinery in one piece, roughly.",
	"Overhead freight has right of way.",
	"Lost tools belong to whoever finds them.",
	"Nobody signed for that dent.",
]
const NOMINAL := OFFICE + [
	LockRows.CAMP.memo, LockRows.RELAY.memo, LockRows.SURGE.memo, LockRows.AMBUSH.memo,
	LockRows.HAULER.memo, LockRows.SIGNAL.memo,
]


static func valid(row: Dictionary) -> bool:
	for key in row:
		if not key in LOOKS and not key in EFFECTS:
			return false
	return true


static func authored(map) -> int:
	return map.activity_sites.filter(func(s: Dictionary) -> bool: return s.get("extra", "") != "card_2").size()


static func base_slots(stage: int, authored: int, cap := CAP, min_drawn := MIN_DRAWN) -> int:
	var room := maxi(0, cap - authored)
	return clampi(mini(cap, stage + 2) - authored, mini(min_drawn, room), room)


static func slots(row: Dictionary, stage: int, authored: int, cap := -1, min_drawn := -1) -> int:
	var eff_cap: int = int(row.get("cap", CAP)) if cap < 0 else cap
	var eff_min: int = int(row.get("min_drawn", MIN_DRAWN)) if min_drawn < 0 else min_drawn
	var base := base_slots(stage, authored, eff_cap, eff_min)
	if base == 0 or not row.has("count_scale"):
		return base
	return clampi(ceili(base * float(row.count_scale)), 1, maxi(0, eff_cap - authored))


# A smaller park holds fewer rooms and caches than a rich shift asks for; its file says how many (outer_places).
static func slots_in(map, row: Dictionary, stage: int) -> int:
	return mini(slots(row, stage, authored(map)), int(map.park.get("outer_places", CAP)))


static func max_slots(stage: int, authored: int) -> int:
	var most := base_slots(stage, authored)
	for row in ROWS:
		most = maxi(most, slots(row, stage, authored))
	return most


# A compact park seats every room its own file names and has no outer edge to send anyone to.
static func has_far_rooms(map) -> bool:
	return map.park.get("far_rooms", true)


static func _eligible(row: Dictionary, stage: int, authored: int, far_rooms := true) -> bool:
	if base_slots(stage, authored) == 0 or (row.get("far", false) and not far_rooms):
		return false
	return not row.has("count_scale") or slots(row, stage, authored) != base_slots(stage, authored)


static func _job_memo(run_seed: int, stage: int, enabled: bool) -> String:
	if not enabled or stage < 1 or stage > ParkDefs.COUNT:
		return ""
	return LockRows.job(ParkDefs.of(stage).map, run_seed).get("memo", "")


static func pick(run_seed: int, stage: int, authored: int, jobs_enabled := true, job_seed = null, far_rooms := true) -> Dictionary:
	if stage < 1:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, stage, "stage_modifier"])
	if rng.randf() >= CHANCE:
		return {}
	var offered := ROWS.filter(func(row): return _eligible(row, stage, authored, far_rooms))
	if offered.is_empty():
		return {}
	var row: Dictionary = offered[rng.randi_range(0, offered.size() - 1)].duplicate(true)
	var job := _job_memo(run_seed if job_seed == null else int(job_seed), stage, jobs_enabled)
	if job != "":
		row.line = job + " " + SHORT_EFFECT[row.id]
	return row


# What the seed rolls. The rooms are drawn with this row, and drawn with it again after loading.
static func rolled(run, terrain, stage: int, job_open := true) -> Dictionary:
	var map = _park_map(terrain, stage)
	if run == null or map == null:
		return {}
	return pick(int(run.run_seed), stage, authored(map), job_open and run.get_meta("yard_jobs_enabled", true), ParkDefs.rotation_seed(run), has_far_rooms(map))


# What the stage offers: a job that points to the outer rooms only once this run's draw has placed one where it can be done.
static func for_stage(run, terrain, stage: int, job_open := true) -> Dictionary:
	var row := rolled(run, terrain, stage, job_open)
	return {} if row.get("far", false) and not _can_be_done(row, run, stage) else row


# A job about how far signs are read can also be done at a trading place off the road, which has a sign and no loot to search.
static func _can_be_done(row: Dictionary, run, stage: int) -> bool:
	var drawn: Dictionary = run.pocket_draw_cache.get(str(stage), {})
	if row.has("sight_scale") and drawn.get("trade_off_road", false):
		return true
	var crates_shut: bool = run.override_on("shops_and_crates_shut")
	return drawn.get("sites", []).any(func(site: Dictionary) -> bool:
		return not (crates_shut and String(site.id) == "cracked_cache"))


static func _park_map(terrain, stage: int) -> Variant:
	if terrain == null or not terrain.has_method("map_for") or not "maps" in terrain:
		return null
	if stage < 1 or stage > terrain.maps.size():
		return null
	var map = terrain.map_for(stage)
	if map == null or not "park" in map or map.park.is_empty() or not "activity_sites" in map:
		return null
	return map


static func far_anchors(prepared: Dictionary) -> Array:
	var anchors: Array = prepared.get("anchors", []).duplicate()
	var line: PackedFloat32Array = prepared.from_line
	anchors.sort_custom(func(a, b): return line[a.node] > line[b.node] or (line[a.node] == line[b.node] and a.node < b.node))
	return anchors.slice(0, FAR_ANCHORS)


static func caption(row: Dictionary) -> String:
	return "" if row.is_empty() else "%s: %s" % [row.word, row.line]


static func memo(run_seed: int, stage: int, row: Dictionary, jobs_enabled := true) -> String:
	if not row.is_empty():
		return caption(row)
	var job := _job_memo(run_seed, stage, jobs_enabled)
	if job != "":
		return job
	return String(OFFICE[absi(hash([run_seed, stage, "memo"])) % OFFICE.size()])


const CURSE := {"id": "curse", "word": "Cursed Run", "line": "You shook on it. Nobody made you."}


static func card_line(run, terrain, stage: int, profile = null, pages: Array = [], job_open := true) -> String:
	var lines := []
	if run != null and run.cursed():
		lines.append(caption(CURSE))
	for row in ShiftVariants.card_rows(run, stage):
		lines.append(caption(row))
	if run != null and _park_map(terrain, stage) != null:
		var row := for_stage(run, terrain, stage, job_open)
		var adaptive := ""
		if row.is_empty() and profile != null:
			if stage == 6:
				adaptive = PilotStory.foreman_crown_line(int(run.run_seed), profile, pages, run)
			if adaptive == "":
				adaptive = PilotStory.foreman_stage_memo(int(run.run_seed), stage, profile, pages, run)
		lines.append(adaptive if adaptive != "" else memo(ParkDefs.rotation_seed(run), stage, row, job_open and run.get_meta("yard_jobs_enabled", true)))
	return "  /  ".join(lines)


static func announce(at: Vector3) -> void:
	if ResourceLoader.exists(WORLD_FX):
		load(WORLD_FX).fire("modifier_shown", at)


static func set_air(row: Dictionary) -> void:
	if not ResourceLoader.exists(WORLD_FX):
		return
	var current = load(WORLD_FX).current
	if is_instance_valid(current):
		current.set_overlay(String(row.get("fx", "")))


static func mark_far(row: Dictionary, site: Node3D) -> void:
	if row.get("far", false) and ResourceLoader.exists(WORLD_FX_ANCHOR):
		site.add_child(load(WORLD_FX_ANCHOR).make("mod_far"))
