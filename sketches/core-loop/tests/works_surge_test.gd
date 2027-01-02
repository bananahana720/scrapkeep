extends SceneTree

const T := preload("res://tests/support/t.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Gorge := preload("res://src/world/map_gorge.gd")

# Live contraption and dead-kind eviction guard (replaces retired works sluice_valve tests;
# preserves the single 60 Hz DT + physics_frame until sketch-lint L15 baseline is pruned).

const DT := 1.0 / 60.0
const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_crown", "park_spire", "park_kilns", "park_track"]

var t := T.new("works_surge_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await physics_frame
	_check_dead_kinds_evicted()
	_check_schema_rejects_retired_kinds()
	_check_preserved_sluice_sfx_and_fairness()
	_check_live_contraptions_step_and_reset()
	quit(t.verdict())


func _check_dead_kinds_evicted() -> void:
	var retired := ["sluice_valve", "cinder"]
	var hits: Array[String] = []
	for park_id: String in PARKS:
		var path := "res://src/world/park/%s.json" % park_id
		if not FileAccess.file_exists(path):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (data is Dictionary):
			continue
		for row: Dictionary in (data as Dictionary).get("contraption_rows", []):
			var kind := String(row.get("kind", ""))
			var style := String(row.get("style", ""))
			if kind in retired or style == "steam_lift":
				hits.append("%s:%s:%s" % [park_id, kind, style])
	t.check("all shipping parks contain zero retired contraption kinds", hits.is_empty(), str(hits))


func _check_schema_rejects_retired_kinds() -> void:
	t.check("ParkSchema excludes sluice_valve and cinder from CONTRAPTION_KINDS",
		not ("sluice_valve" in ParkSchema.CONTRAPTION_KINDS) and not ("cinder" in ParkSchema.CONTRAPTION_KINDS))
	t.check("ParkSchema excludes sluice_valve and cinder from CONTRAPTION_KEYS",
		not ParkSchema.CONTRAPTION_KEYS.has("sluice_valve") and not ParkSchema.CONTRAPTION_KEYS.has("cinder"))


func _check_preserved_sluice_sfx_and_fairness() -> void:
	var rows: Dictionary = EventKinds.WORLD_ROWS
	t.check("sluice_warning and sluice_open remain registered for live pump/winch cues",
		rows.has("sluice_warning") and rows.has("sluice_open"))
	t.check("sluice_valve_warning and sluice_valve_open SFX remain playable",
		SfxBank.has_recipe("sluice_valve_warning") and SfxBank.has_recipe("sluice_valve_open"))
	var fairness_path := ProjectSettings.globalize_path("res://../../scripts/challenge/fairness.json")
	if FileAccess.file_exists(fairness_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(fairness_path))
		t.check("fairness.json still records works_surge for NeutralWorks",
			parsed is Dictionary and str(parsed).contains("works_surge"))


func _check_live_contraptions_step_and_reset() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var map := Gorge.new()
	map.contraptions = [
		{"kind": "valve", "id": "live_v", "at": Vector2(0.0, 0.0),
			"door": {"at": Vector2(0.0, 12.0), "size": Vector3(8.0, 5.0, 1.0), "turn": 0.0}},
		{"kind": "launcher", "id": "live_l", "style": "geyser", "at": Vector2(20.0, 0.0),
			"radius": 3.5, "target": Vector3(20.0, 15.0, 40.0), "floor": 18.0, "min_flight": 2.0, "charge": 2.0},
	]
	var c := Contraptions.new()
	holder.add_child(c)
	c.setup(map, func(x: float, z: float, lift := 0.0) -> Vector3: return Vector3(x, lift, z), 14.0, 26.0)
	var facts: Array = c.step(DT, Vector3(0.0, 1.6, 0.0), Vector3(16.0, 0.0, 0.0), null, false)
	t.check("live valve opens and emits facts on ram",
		c.valve_open("live_v") and not facts.is_empty())
	c.reset()
	t.check("reset closes live valve cleanly", not c.valve_open("live_v"))
	if c.has_method("step_typed"):
		var frame: Object = c.call("step_typed", DT, Vector3(0.0, 1.6, 0.0), Vector3(16.0, 0.0, 0.0), null, false)
		var effects: Array = frame.get("effects")
		t.check("step_typed publishes typed effects when valve opens",
			c.valve_open("live_v") and not effects.is_empty())
		c.reset()
	holder.free()
