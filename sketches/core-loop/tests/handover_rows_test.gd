extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Arena := preload("res://src/boss/arena.gd")

const PARK_DIR := "res://src/world/park"
const HEADING_MAX_DEG := 30.0
const RAIL_TURN_MAX_DEG := 45.0
const SPEED_MIN := 0.8
const AHEAD_MAX_DEG := 45.0
const CHECKS := ["kind", "heading", "speed", "ahead"]

const OWED := {
}

var t := T.new("handover_rows_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dam := ParkMap.new("%s/park_dam.json" % PARK_DIR)
	var flume := ParkMap.new("%s/park_flume.json" % PARK_DIR)
	var dam_rows := dam.handover()
	var flume_rows := flume.handover()
	var bowl_rows := Arena.handover()
	if not t.check("dam and flume declare a hand-over", not dam_rows.is_empty() and not flume_rows.is_empty(), "atlas, exit and arrives rows load through the schema"):
		quit(t.verdict())
		return
	t.check("one exit and one arrival per stage", dam_rows.has("exit") and dam_rows.has("arrives") and flume_rows.has("exit") and flume_rows.has("arrives") and bowl_rows.has("arrives"), "dam, flume, bowl")
	t.check("the bowl hangs ahead of the exit", str(bowl_rows["atlas"].get("over", "")) == "exit", str(bowl_rows["atlas"]))
	var centre := Arena.centre_ahead(flume_rows["exit"])
	var bowl_origin := to_atlas(centre, flume_rows["atlas"])
	var half := float(flume.park["size_m"]) * 0.5
	t.check("the bowl fits ahead of the flume's exit without being pulled inward", absf(centre.x) + Arena.BANK_R + Arena.WALL_THICK + 2.0 <= half and absf(centre.y) + Arena.BANK_R + Arena.WALL_THICK + 2.0 <= half, "centre %s" % centre)
	var bowl_atlas := {"origin": bowl_origin, "heading_deg": float(bowl_rows["atlas"]["heading_deg"])}
	_seam("dam_to_flume", dam_rows["exit"], dam_rows["atlas"], flume_rows["arrives"], flume_rows["atlas"])
	_seam("flume_to_bowl", flume_rows["exit"], flume_rows["atlas"], bowl_rows["arrives"], bowl_atlas)
	_planted()
	quit(t.verdict())


static func to_atlas(p: Vector2, atlas: Dictionary) -> Vector2:
	var a := deg_to_rad(float(atlas["heading_deg"]))
	return Vector2(atlas["origin"]) + Vector2(p.x * cos(a) + p.y * sin(a), -p.x * sin(a) + p.y * cos(a))


static func yaw_dir(yaw_deg: float) -> Vector2:
	return Vector2(sin(deg_to_rad(yaw_deg)), cos(deg_to_rad(yaw_deg)))


static func measure(exit_row: Dictionary, exit_atlas: Dictionary, arrive_row: Dictionary, arrive_atlas: Dictionary) -> Dictionary:
	var exit_at := to_atlas(exit_row["at"], exit_atlas)
	var arrive_at := to_atlas(arrive_row["at"], arrive_atlas)
	var exit_yaw := float(exit_row["heading_deg"]) + float(exit_atlas["heading_deg"])
	var arrive_yaw := float(arrive_row["heading_deg"]) + float(arrive_atlas["heading_deg"])
	var exit_dir := yaw_dir(exit_yaw)
	return {
		"kind": 1.0 if ParkSchema.HANDOVER_PAIRS.get(str(exit_row["kind"]), "") == str(arrive_row["kind"]) else 0.0,
		"heading": absf(rad_to_deg(exit_dir.angle_to(yaw_dir(arrive_yaw)))),
		"speed": float(arrive_row["speed_cruise"]) / float(exit_row["speed_cruise"]),
		"ahead": absf(rad_to_deg(exit_dir.angle_to(arrive_at - exit_at))),
	}


static func heading_max(exit_kind: String) -> float:
	return RAIL_TURN_MAX_DEG if exit_kind == "launch" else HEADING_MAX_DEG


static func meets(check: String, value: float, exit_kind: String) -> bool:
	match check:
		"kind":
			return value >= 1.0
		"heading":
			return value <= heading_max(exit_kind)
		"speed":
			return value >= SPEED_MIN
		"ahead":
			return value <= AHEAD_MAX_DEG
	return false


static func line_of(check: String, exit_kind: String) -> String:
	match check:
		"kind":
			return "pair"
		"heading":
			return "<=%.0f" % heading_max(exit_kind)
		"speed":
			return ">=%.2f" % SPEED_MIN
	return "<=%.0f" % AHEAD_MAX_DEG


func _seam(seam: String, exit_row: Dictionary, exit_atlas: Dictionary, arrive_row: Dictionary, arrive_atlas: Dictionary) -> void:
	var m := measure(exit_row, exit_atlas, arrive_row, arrive_atlas)
	for check in CHECKS:
		var key := "%s %s" % [seam, check]
		var ok := meets(check, m[check], str(exit_row["kind"]))
		var owed := OWED.has(key)
		var status := "PASS" if ok else ("OWED" if owed else "FAIL")
		print("HANDOVER %s %s %.1f pass %s %s" % [seam, check, m[check], line_of(check, str(exit_row["kind"])), status])
		if owed:
			t.check("%s OWED still under its line (prune the entry when it meets it)" % key, not ok, "%.1f, expected about %.1f: %s" % [m[check], float(OWED[key]["value"]), OWED[key]["why"]])
			t.check("%s OWED reading is the one recorded" % key, absf(m[check] - float(OWED[key]["value"])) < 1.0, "%.1f vs %.1f" % [m[check], float(OWED[key]["value"])])
		else:
			t.check("%s meets its line %s" % [key, line_of(check, str(exit_row["kind"]))], ok, "%.1f" % m[check])


func _planted() -> void:
	var atlas := {"origin": Vector2.ZERO, "heading_deg": 0.0}
	var exit_row := {"kind": "launch", "at": Vector2(0.0, 0.0), "heading_deg": 0.0, "speed_cruise": 1.0}
	var clean := {"kind": "land", "at": Vector2(0.0, 100.0), "heading_deg": 0.0, "speed_cruise": 1.0}
	var base := measure(exit_row, atlas, clean, atlas)
	var all_pass := true
	for check in CHECKS:
		all_pass = all_pass and meets(check, base[check], str(exit_row["kind"]))
	t.check("control: a clean seam meets all four lines", all_pass, str(base))
	t.check("planted: a 40 degree turn passes on a launch's rail and fails off one", meets("heading", 40.0, "launch") and not meets("heading", 40.0, "gate"), "launch <=%.0f, other <=%.0f" % [heading_max("launch"), heading_max("gate")])
	var bent := {
		"kind": {"kind": "slide"},
		"heading": {"heading_deg": 90.0},
		"speed": {"speed_cruise": 0.5},
		"ahead": {"at": Vector2(0.0, -100.0)},
	}
	for planted in bent:
		var row := clean.duplicate()
		row.merge(bent[planted], true)
		var m := measure(exit_row, atlas, row, atlas)
		var failed := []
		for check in CHECKS:
			if not meets(check, m[check], str(exit_row["kind"])):
				failed.append(check)
		print("PLANTED %s failed %s" % [planted, str(failed)])
		t.check("planted: %s fails its own check and no other" % planted, failed == [planted], str(failed))
