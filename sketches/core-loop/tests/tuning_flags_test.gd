extends SceneTree
# guards: src/world/interact.gd _on_stage_cleared
# guards: src/ui/hud.gd _sync_glyphs
# guards: src/build/called_shot.gd call_shot

const Tuning := preload("res://src/movement/tuning.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# The launch flags: one table (Tuning.FLAGS) and one parse pass (Tuning.apply_args). Every
# flag has a valid and an invalid value here; a flag dropped from the table fails the
# EXPECTED list below, and one added without a row here fails the last check.

# flag -> [tuning key, valid value, invalid value, when]. Numbers have no invalid option.
const EXPECTED := {
	"marked-hull": ["marked_hull", "on", "bogus", "launch"],
	"carry-core": ["carry_core", "on", "bogus", "launch"],
	"scrap": ["scrap_mode", "armor", "bogus", "start"],
	"wear": ["wear", "on", "bogus", "start"],
	"route-seed": ["route_seed", "7", "seven", "start"],
	"start-mass": ["start_mass", "200", "heavy", "start"],
	"music": ["music", "ace", "bogus", "launch"],
	"breath": ["breath", "gentle", "bogus", "launch"],
	"warden-form": ["warden_form", "loop", "bogus", "launch"],
	"drop-room": ["drop_room", "duck", "bogus", "launch"],
	"fight-mix": ["fight_mix", "old", "bogus", "launch"],
	"set-director": ["set_director", "on", "bogus", "launch"],
	"deck": ["deck", "festival", "bogus", "launch"],
	"discovery": ["discovery", "cards", "bogus", "launch"],
	"telegraph": ["telegraph", "haze", "bogus", "launch"],
	"ball-look": ["ball_look", "cutaway", "bogus", "launch"],
	"world-one-builds": ["world_one_builds", "on", "bogus", "launch"],
	"pole-flail": ["pole_flail", "on", "bogus", "launch"],
	"hotwire-shell": ["hotwire_shell", "on", "bogus", "launch"],
	"hotwire-tread": ["hotwire_tread", "on", "bogus", "launch"],
	"companion-stub": ["companion_stub", "on", "bogus", "launch"],
	"actives": ["actives", "on", "bogus", "launch"],
	"profile": ["profile", "sitting", "bogus", "launch"],
	"grip": ["grip", "off", "bogus", "launch"],
	"steer-at-speed": ["steer_at_speed", "off", "bogus", "launch"],
	"steer-look": ["steer_look", "0.5", "half", "launch"],
	"heat": ["heat", "on", "bogus", "launch"],
	"overtime": ["overtime", "on", "bogus", "launch"],
	"called-shot": ["called_shot", "on", "bogus", "launch"],
	"stocktake": ["stocktake", "on", "bogus", "launch"],
	"posts": ["posts", "on", "bogus", "launch"],
	"approach": ["approach", "on", "bogus", "launch"],
	"final-world": ["final_world", "1", "bogus", "launch"],
}

# The lab's winners are the shipping defaults: a bare Tuning reports each one.
const DEFAULTS := {"scrap_mode": "armor", "wear": "on", "music": "ace", "warden_form": "form", "discovery": "cards", "telegraph": "lamp", "fight_mix": "room",
	"world_one_builds": "on", "hotwire_shell": "on", "hotwire_tread": "on", "grip": "on", "steer_at_speed": "on",
	"heat": "on", "posts": "on", "overtime": "on", "approach": "on", "set_director": "on",
	"called_shot": "off", "carry_core": "on", "marked_hull": "off"}

var _failures := 0


func _initialize() -> void:
	for flag in EXPECTED:
		_flag(flag, EXPECTED[flag])
	var t := Tuning.new()
	var before := _snapshot(t)
	var applied := t.apply_args(PackedStringArray(["--nonsense=1", "--path", "x", "--loop", "--loop=drop", "--gun=full", "--=drop", "-loop=drop", "loop=drop"]))
	_check("unknown ignored", applied.is_empty() and _snapshot(t) == before, "unknown flags and malformed args change nothing: %s" % [applied])
	var all := PackedStringArray()
	for flag in EXPECTED:
		all.append("--%s=%s" % [flag, EXPECTED[flag][1]])
	var one := Tuning.new()
	var everything := one.apply_args(all)
	var every_ok: bool = everything.size() == EXPECTED.size()
	for flag in EXPECTED:
		every_ok = every_ok and _holds(one, flag, EXPECTED[flag])
	_check("one pass", every_ok, "all %d flags in one apply_args: %s" % [EXPECTED.size(), everything])
	var start := Tuning.new()
	var launch := Tuning.new()
	var started := start.apply_args(all, "start")
	var launched := launch.apply_args(all, "launch")
	var phases_ok: bool = true
	for flag in EXPECTED:
		phases_ok = phases_ok and started.has(flag) == (EXPECTED[flag][3] == "start") and launched.has(flag) == (EXPECTED[flag][3] == "launch")
	_check("phases", phases_ok and Tuning.new().apply_args(all, "launch").size() == launched.size(),
		"start applies %s; launch applies %s; a second launch pass applies the same flags" % [started.keys(), launched.keys()])
	_check("table matches", Tuning.FLAGS.size() == EXPECTED.size() and _same_keys(Tuning.FLAGS, EXPECTED),
		"Tuning.FLAGS has %d rows, this test covers %d" % [Tuning.FLAGS.size(), EXPECTED.size()])
	_check("haze name", Threat.TELEGRAPH_FLAG == "telegraph" and Tuning.FLAGS.has(Threat.TELEGRAPH_FLAG)
		and Tuning.FLAGS[Threat.TELEGRAPH_FLAG][0] == Tuning.TELEGRAPH_KEY and Tuning.new().options_of(Tuning.TELEGRAPH_KEY).has("haze"),
		"Painter.haze_on() reads --%s=haze, a row in the table" % Threat.TELEGRAPH_FLAG)
	var bare := Tuning.new()
	var off_default: Array = []
	for key in DEFAULTS:
		if bare.option(key) != DEFAULTS[key]:
			off_default.append("%s=%s" % [key, bare.option(key)])
	_check("winning defaults", off_default.is_empty() and bare.armor() and bare.wear_on() and bare.world_one(),
		"a bare Tuning reports all %d winners; off default: %s" % [DEFAULTS.size(), off_default])
	var sit := Tuning.new()
	sit.apply_args(PackedStringArray(["--profile=sitting"]))
	var sit_on: bool = sit.sitting() and sit.option("heat") == "on" and sit.option("overtime") == "on" \
		and sit.option("marked_hull") == "on" and sit.option("carry_core") == "on" and sit.option("called_shot") == "off" \
		and sit.final_world() == 0
	var sit_w1 := Tuning.new()
	sit_w1.apply_args(PackedStringArray(["--profile=sitting", "--final-world=1"]))
	var plain := Tuning.new()
	plain.apply_args(PackedStringArray(["--heat=watch"]))
	_check("sitting set", sit_on and sit_w1.final_world() == 1 and plain.option("overtime") == "on" and plain.option("heat") == "watch" \
		and plain.option("carry_core") == "on" and plain.final_world() == 0,
		"--profile=sitting turns on %s (full-alpha final_world 0 unless --final-world=1); carry defaults on" % [Tuning.SITTING_SET])
	var earned := Tuning.new()
	earned.apply_args(PackedStringArray(["--profile=sitting-earned"]))
	_check("earned sitting set (W1-78)", earned.sitting_earned() and not earned.sitting() and earned.option("heat") == "on" \
		and earned.option("carry_core") == "on" and not sit.sitting_earned(),
		"--profile=sitting-earned turns the sitting's loops on and opens nothing in advance")
	var viking := Tuning.new()
	var viking_applied := viking.apply_args(PackedStringArray(["--deck=viking"]))
	_check("--deck=viking", viking_applied.get("deck") == "viking" and viking.option(Tuning.DECK_KEY) == "viking" and bare.option(Tuning.DECK_KEY) == "off",
		"valid viking -> %s, default stays off" % [viking_applied])
	print("tuning_flags_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)


func _flag(flag: String, row: Array) -> void:
	var row_in_table: Array = Tuning.FLAGS.get(flag, [])
	var t := Tuning.new()
	var default_value := t.base(row[0])
	var applied := t.apply_args(PackedStringArray(["--%s=%s" % [flag, row[1]]]))
	var valid_ok: bool = not row_in_table.is_empty() and row_in_table[0] == row[0] and row_in_table[2] == row[3] and applied.get(flag) == row[1] and _holds(t, flag, row)
	var bad := Tuning.new()
	var refused := bad.apply_args(PackedStringArray(["--%s=%s" % [flag, row[2]]]))
	var invalid_ok: bool = refused.is_empty() and bad.base(row[0]) == default_value
	_check("--" + flag, valid_ok and invalid_ok, "valid %s -> %s, invalid %s refused %s" % [row[1], applied, row[2], invalid_ok])


func _holds(t, flag: String, row: Array) -> bool:
	if Tuning.FLAGS.get(flag, [])[1] == "number":
		return t.base(row[0]) == float(row[1])
	return t.option(row[0]) == row[1]


func _snapshot(t) -> Dictionary:
	var out := {}
	for spec in Tuning.SPECS:
		out[spec["key"]] = t.base(spec["key"])
	return out


func _same_keys(a: Dictionary, b: Dictionary) -> bool:
	for key in a:
		if not b.has(key):
			return false
	return true


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])
