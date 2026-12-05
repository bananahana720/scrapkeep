extends SceneTree

const AbilityState := preload("res://src/core/ability_state.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

const BAND_LOW := 0.25
const BAND_HIGH := 0.75
const GATE_BAND := false
const BOOST_SPECIALS := ["overdrive_blast", "point_blank"]


func _buffs() -> Array:
	var rows: Dictionary = AbilityState.ABILITIES
	return [
		{"pilot": "Rivet", "id": "overdrive_sprint", "slot": AbilityState.MOVEMENT,
			"duration": float(rows["overdrive_sprint"].get("duration", 0.0))},
		{"pilot": "Rivet", "id": "overdrive_blast", "slot": AbilityState.SPECIAL,
			"duration": Weapons.OVERDRIVE_SECONDS},
		{"pilot": "Rivet", "id": "point_blank", "slot": AbilityState.SPECIAL,
			"duration": Weapons.OVERDRIVE_SECONDS},
		{"pilot": "Kest", "id": "smoke_blink", "slot": AbilityState.MOVEMENT,
			"duration": Weapons.CLOAK_SECONDS},
	]


func _start_rule(b: Dictionary) -> String:
	var a := AbilityState.new()
	a.swap(b["slot"], b["id"])
	if not a.spend(b["slot"]):
		return "unspendable"
	a.slot(b["slot"]).active = true
	a.tick(a.cooldown_of(b["slot"]) + 0.01)
	return "activation" if a.ready(b["slot"]) else "expiry"


func _initialize() -> void:
	var t := T.new("pilot_uptime_test")
	var buffs := _buffs()
	t.check("buff table has rows", buffs.size() >= 3, "%d rows" % buffs.size())

	var tabled := {}
	for b in buffs:
		tabled[b["id"]] = true
	var must: Array = []
	for id in AbilityState.ABILITIES:
		var row: Dictionary = AbilityState.ABILITIES[id]
		if row.has("duration") or row.get("cloak", false):
			must.append(id)
	for id in must:
		t.check("buff row %s is in the uptime table" % id, tabled.has(id), "")
	for id in BOOST_SPECIALS:
		t.check("boost special %s is in the uptime table" % id, tabled.has(id), "")
		t.check("boost special %s exists in ABILITIES" % id, AbilityState.ABILITIES.has(id), "")
	t.check("the scan found the tabled buff rows", must.size() >= 2, "%d scanned" % must.size())

	print("")
	print("UPTIME  pilot  ability  duration/cooldown  uptime  cooldown starts  band")
	for b in buffs:
		var id: String = b["id"]
		t.check("%s has an ability row" % id, AbilityState.ABILITIES.has(id), "")
		if not AbilityState.ABILITIES.has(id):
			continue
		var a := AbilityState.new()
		a.swap(b["slot"], id)
		var cd: float = a.cooldown_of(b["slot"])
		var dur: float = b["duration"]
		t.check("%s duration is finite and positive" % id, is_finite(dur) and dur > 0.0, str(dur))
		t.check("%s cooldown is finite and positive" % id, is_finite(cd) and cd > 0.0, str(cd))
		if not (is_finite(dur) and is_finite(cd) and cd > 0.0):
			continue
		var start := _start_rule(b)
		t.check("%s cooldown start rule is measured" % id, start == "activation" or start == "expiry", start)
		var uptime := dur / cd if start == "activation" else dur / (dur + cd)
		var inside := uptime >= BAND_LOW and uptime <= BAND_HIGH
		print("UPTIME  %s  %s  %.2f s / %.2f s  %.1f%%  %s  %s" % [b["pilot"], id, dur, cd,
			uptime * 100.0, start, "inside 25-75" if inside else "OUTSIDE 25-75"])
		if GATE_BAND:
			t.check("%s uptime inside 25%% to 75%%" % id, inside, "%.3f" % uptime)

	var text := FileAccess.get_file_as_string("res://design-v3/PILOTS.md")
	t.check("PILOTS.md is readable", text.length() > 0, "")
	var header := ""
	var rows_md: Dictionary = {}
	for line in text.split("\n"):
		if line.begins_with("| Pilot |") and header == "":
			header = line
		for p in ["Sable", "Rivet", "Kest", "Tarn", "Tally", "The Cannon"]:
			if line.begins_with("| **%s**" % p) and not rows_md.has(p):
				rows_md[p] = line
	t.check("roster table has an Uptime column", header.contains("| Uptime "), header.substr(0, 40))
	t.eq("roster table has six pilot rows", rows_md.size(), 6)
	var col := -1
	var head_cells := header.split("|")
	for i in head_cells.size():
		if head_cells[i].strip_edges().begins_with("Uptime"):
			col = i
	for p in rows_md:
		var cells: PackedStringArray = (rows_md[p] as String).split("|")
		var cell := cells[col].strip_edges() if col > 0 and col < cells.size() else ""
		t.check("%s uptime cell is filled" % p, cell != "", cell.substr(0, 50))
		if cell != "" and not cell.begins_with("none"):
			t.check("%s uptime cell names its cooldown start" % p, cell.contains("activation") or cell.contains("expiry"), cell.substr(0, 50))
	quit(t.verdict())
