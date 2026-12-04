extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")
const ActiveBase := preload("res://src/combat/actives/active_base.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Combat := preload("res://src/combat/combat.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const OrbitalSatellites := preload("res://src/combat/orbital_satellites.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Warden := preload("res://src/combat/warden.gd")
const COMBAT_PATH := "res://src/combat/combat.gd"
const COMBAT_REACH_LEFT: Array[String] = []
const DECL := SourceScan.DECLARATION
const RETIRED := "_(nearest_list|heat|post_consumable_buff|clear_buff|synergy_context|shot_bits|floor_at|discover)(?![A-Za-z0-9_])"
const APPLY_POSTURE := "(?<![A-Za-z0-9_])_apply_posture(?![A-Za-z0-9_])"
const POSTURE_FIGHT := "(?:\\bfight\\(\\)|\\bcall\\(\"fight\"\\))\\s*[!=]=\\s*\"posture\""
const PRIVATE_PROBE := "has_method\\(\\s*\"(_[A-Za-z0-9_]*)\""
const SCAN_ROOTS := ["res://src", "res://tests", "res://tools"]
const CONTACT_DECL := "(?:const|var)\\s+CONTACT_KINDS\\b"
const CONTACT_READ := "(\\w+|[)\\]])\\.CONTACT_KINDS\\b"
const CONTACT_KIND := "&?[\"'](?:ram|stomp|slam)[\"']"
const CONTACT_LITERAL := "\\[\\s*" + CONTACT_KIND + "\\s*,\\s*" + CONTACT_KIND + "\\s*,\\s*" + CONTACT_KIND + "\\s*,?\\s*\\]" \
	+ "|(?:[!=]=\\s*" + CONTACT_KIND + "[^\\n]*?(?:\\bor\\b|\\band\\b|\\|\\||&&)[^\\n]*?){2}[!=]=\\s*" + CONTACT_KIND
const CONTACT_NAME := "[\"']CONTACT_KINDS[\"']"
const SPECIAL_EMIT := "(?<![A-Za-z0-9_])(?:(?:special_tell|Signal\\(\\s*[^,\\n]+,\\s*&?[\"']special_tell[\"']\\s*\\))\\s*\\.\\s*emit\\s*\\(" \
	+ "|(?:emit_signal\\s*\\(|call(?:v|_deferred)?\\s*\\(\\s*&?[\"']emit_signal[\"']\\s*,\\s*\\[?)\\s*&?[\"']special_tell[\"']\\s*,)\\s*\"?([A-Za-z0-9_.]*)"
const PRIVATE_PROBES_LEFT := ["combat.gd:_knocked_speed",
	"flail.gd:_clear_telegraph", "flail.gd:_end_attack",
	"rivet_kit.gd:_on_slammed", "roster_dig.gd:_parts"]
const ULTIMATE_REACH := "(?<![A-Za-z0-9_])(?:ultimate|ult)\\._[A-Za-z]" \
	+ "|\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\b[^=\\n]*=\\s*(?:[A-Za-z_][A-Za-z0-9_]*\\.)*(?:ultimate|ult)\\b(?!\\s*[.(\\[])" \
	+ "[\\s\\S]*?(?<![A-Za-z0-9_])\\1\\._[A-Za-z]"


class RadiusDummy:
	extends Node3D
	var radius := 1.4


class PlatedDummy:
	extends Node3D
	var kind := "chaser"
	var plating := 30.0

	func plating_now() -> float:
		return plating

	func plating_for(hit: String, _part: String) -> float:
		return 12.0 if hit == "torch" else plating


class BossPieceDummy:
	extends Node3D
	var kind := "brindle_hull"
	var fights := "posture"

	func fight() -> String:
		return fights


func _combat_decl_owners(t, pattern: String) -> Array:
	return SourceScan.matching(t, ["res://src/combat"], pattern).map(
		func(p: String) -> String: return p.trim_prefix("res://src/combat/"))


func run(t) -> void:
	var bad_base := []
	for id in ActiveDefs.ROWS:
		var script: GDScript = ActiveDefs.ROWS[id]["kind"]
		if script.get_base_script() != ActiveBase:
			bad_base.append(id)
	t.eq("every active script extends ActiveBase", bad_base, [])
	t.eq("only ActiveBase and the rack declare the shared active helpers",
		SourceScan.matching(t, ["res://src/combat/actives"], DECL + "func (_pattern|_girth|_aim|setup)\\("),
		["res://src/combat/actives/active_base.gd", "res://src/combat/actives/active_rack.gd"])

	var bare := Node3D.new()
	var sized := RadiusDummy.new()
	t.near("enemy_girth uses explicit 0.6 fallback", ActiveBase.enemy_girth(bare, 0.6), 0.6)
	t.near("enemy_girth uses explicit 1.0 fallback", ActiveBase.enemy_girth(bare, 1.0), 1.0)
	t.near("enemy_girth reads radius when present", ActiveBase.enemy_girth(sized, 0.6), 1.4)
	bare.free()
	sized.free()

	t.eq("hazard_stripe has one owner in src/combat",
		_combat_decl_owners(t, DECL + "func hazard_stripe\\("), ["threat_grammar.gd"])
	t.eq("_fill has one owner in src/combat",
		_combat_decl_owners(t, DECL + "func _fill\\("), ["enemy.gd"])
	t.eq("_absorb lives only on counter.gd",
		_combat_decl_owners(t, DECL + "var _absorb\\b"), ["counter.gd"])
	t.eq("drill_crew and plated_brute inherit Counter.take_damage",
		_combat_decl_owners(t, DECL + "func take_damage\\(").filter(
			func(p: String) -> bool: return p in ["counter.gd", "drill_crew.gd", "plated_brute.gd"]), ["counter.gd"])
	t.eq("warden_mind shares Warden.parse_point",
		_combat_decl_owners(t, DECL + "func (_point|parse_point)\\(").filter(
			func(p: String) -> bool: return p != "actives/glass_lance.gd"), ["warden.gd"])
	_caught(t, "the declaration checks count static, annotated and indented forms", DECL + "(?:func|var) (_fill|_absorb)\\b",
		["static func _fill(", "@export var _absorb := 0", "\tfunc _fill(", "@warning_ignore(\"unused\") static func _fill("])

	t.eq("parse_point passes Vector3 through", Warden.parse_point(Vector3(1.0, 2.0, 3.0)), Vector3(1.0, 2.0, 3.0))
	t.eq("parse_point converts 3-number array", Warden.parse_point([1, 2.5, -3]), Vector3(1.0, 2.5, -3.0))
	t.eq("parse_point rejects short array", Warden.parse_point([1, 2]), null)
	t.eq("parse_point rejects non-numeric array", Warden.parse_point([1, "x", 3]), null)

	Threat.reset_for_tests()
	var mat := Threat.Painter.hazard_stripe()
	t.check("Threat.Painter.hazard_stripe caches triplanar stripe material",
		mat != null and mat == Threat.Painter.hazard_stripe()
		and mat.albedo_texture == Threat.Painter.stripe_texture()
		and mat.uv1_triplanar and mat.uv1_scale.is_equal_approx(Vector3.ONE * sqrt(2.0)) and is_equal_approx(mat.roughness, 0.6))
	Threat.reset_for_tests()
	t.check("Threat.reset_for_tests clears hazard_stripe cache", Threat.Painter.hazard_stripe() != mat)
	Threat.reset_for_tests()

	t.eq("no src file outside ultimate.gd reaches into ultimate._*, directly or through a local bound to it",
		SourceScan.matching(t, ["res://src"], ULTIMATE_REACH).filter(
			func(p: String) -> bool: return p != "res://src/combat/ultimate.gd"), [])
	_caught(t, "the ultimate reach check sees a direct reach and a local bound to the ultimate", ULTIMATE_REACH,
		["combat.ultimate._arm()", "var u = combat.ultimate\n\tu._arm()", "var held: Node = ult\n\tif held._live:",
			"var u := combat.ultimate if combat != null else null\n\tu._arm()"])
	t.eq("combat.gd declares none of the retired pass-through names",
		SourceScan.captures(t, ["res://src/combat"], DECL + "(?:func|var|const)\\s+" + RETIRED).has(COMBAT_PATH), false)
	t.eq("no src file names a retired combat._* pass-through, called or not",
		SourceScan.matching(t, ["res://src"], "combat\\." + RETIRED), [])
	_caught(t, "the retired-name checks see a static declaration and a bare reach", DECL + "(?:func|var|const)\\s+" + RETIRED,
		["static func _heat() -> void:", "@onready var _shot_bits := 0"])
	_caught(t, "the retired-name reach check sees a call and a bare read", "combat\\." + RETIRED,
		["combat._discover(id)", "var f := combat._floor_at"])
	t.eq("only the listed src files reach into combat._* or spawner._*",
		SourceScan.matching(t, ["res://src"], "(?<![A-Za-z0-9_])_?(combat|spawner)\\._[a-z]").filter(
			func(p: String) -> bool: return p != COMBAT_PATH), COMBAT_REACH_LEFT)
	t.eq("no presentation file reads enemy _atk directly", SourceScan.matching(t, ["res://src/presentation"], "\"_atk\""), [])

	t.eq("only ActiveBase and swarm_remnant read get(\"radius\") in src/combat",
		_combat_decl_owners(t, "get\\(\"radius\"\\)"), ["actives/active_base.gd", "swarm_remnant.gd"])

	t.eq("overdrive_for has one owner in src/combat",
		_combat_decl_owners(t, DECL + "func (_relic_overdrive|_overdrive_for|overdrive_for)\\("), ["relic_swaps.gd"])
	t.eq("part_synergy_info has one owner in src/combat",
		_combat_decl_owners(t, DECL + "func (_part_synergy_info|_part_info|part_synergy_info)\\("), ["orbital_satellites.gd"])

	var foe = Enemy.new()
	t.eq("Enemy.attack_state is empty at rest", foe.attack_state(), {})
	foe._atk = {"phase": "windup", "progress": 0.4, "tele": null}
	var st: Dictionary = foe.attack_state()
	t.eq("Enemy.attack_state exposes phase", st["phase"], "windup")
	t.near("Enemy.attack_state exposes progress", float(st["progress"]), 0.4)
	foe.free()

	t.eq("OrbitalSatellites.part_synergy_info returns empty for unknown part",
		OrbitalSatellites.part_synergy_info("__no_such_part__"), {})

	_plating_after_shred(t)
	_warden_questions(t)
	_attack_budget_sites(t)
	_contact_kinds_home(t)
	_special_tells(t)


func _special_tells(t) -> void:
	var emits := []
	var found := SourceScan.captures(t, ["res://src"], SPECIAL_EMIT)
	for path in found:
		for row in found[path]:
			emits.append("%s:%s" % [path.trim_prefix("res://src/"), row[1]])
	emits.sort()
	t.eq("in src only the Linker emits its own special cue, and no behaviour emits the tell past SpecialCues.tell",
		emits, ["combat/linker.gd:cut", "combat/special_cues.gd:TELL"])
	_caught(t, "the special-cue emit check sees a tell and a spaced emit", SPECIAL_EMIT,
		["special_tell" + ".emit(\"tell\")", "\t\tspecial_tell" + ".emit( \"tell\")"])
	_caught(t, "the special-cue emit check sees an emit_signal by name, an emit of a name, a Signal emit and an emit_signal by call, callv and call_deferred", SPECIAL_EMIT,
		["\tenemy.emit_signal(\"special_" + "tell\", TELL)", "special_tell" + ".emit(TELL)",
			"emit_signal(&\"special_" + "tell\", \"tell\")", "Signal(enemy, &\"special_" + "tell\").emit(TELL)",
			"enemy.call(\"emit_signal\", \"special_" + "tell\", \"tell\")",
			"enemy.callv(\"emit_signal\", [\"special_" + "tell\", \"tell\"])",
			"call_deferred(&\"emit_signal\", \"special_" + "tell\", TELL)"])


func _contact_kinds_home(t) -> void:
	t.eq("only BossAttacks and the Warden declare a contact-kind list",
		SourceScan.matching(t, SCAN_ROOTS, DECL + CONTACT_DECL),
		["res://src/combat/boss_attacks.gd", "res://src/combat/warden.gd"])
	_caught(t, "the contact-kind declaration check sees a top-level and an inner-class list", DECL + CONTACT_DECL,
		["const " + "CONTACT_KINDS := [\"stomp\", \"ram\", \"slam\"]", "\tconst " + "CONTACT_KINDS := Combat.VERBS"])
	_caught(t, "the contact-kind declaration check sees a var and a static var", DECL + CONTACT_DECL,
		["var " + "CONTACT_KINDS := []", "static var " + "CONTACT_KINDS := [\"ram\"]"])
	var readers := {}
	var reads := SourceScan.captures(t, SCAN_ROOTS, CONTACT_READ)
	for path in reads:
		for row in reads[path]:
			readers[row[1]] = true
	var owners := readers.keys()
	owners.sort()
	t.eq("every contact-kind read goes through BossAttacks", owners, ["BossAttacks"])
	_caught(t, "the contact-kind read check sees a read off an object, a nested object and a call", CONTACT_READ,
		["kind in combat.CONTACT_" + "KINDS", "ctx.spawner.CONTACT_" + "KINDS", "_spawner().CONTACT_" + "KINDS"])
	t.eq("no file reads the contact kinds by name", SourceScan.matching(t, SCAN_ROOTS, CONTACT_NAME), [])
	_caught(t, "the contact-kind name-read check sees a string, a spaced string and a StringName", CONTACT_NAME,
		["enemy.get(\"CONTACT_" + "KINDS\")", "get( \"CONTACT_" + "KINDS\" )", "enemy.get(&\"CONTACT_" + "KINDS\")"])
	_caught(t, "the contact-kind name-read check sees a get with a default, a subscript, a constant-map read, a has and single quotes", CONTACT_NAME,
		["enemy.get(\"CONTACT_" + "KINDS\", [])", "spawner[\"CONTACT_" + "KINDS\"]",
			"(BossAttacks as Script).get_script_constant_map()[&\"CONTACT_" + "KINDS\"]",
			"enemy.has(\"CONTACT_" + "KINDS\")", "get('CONTACT_" + "KINDS')"])
	var literals := {}
	var written := SourceScan.captures(t, ["res://src"], CONTACT_LITERAL)
	for path in written:
		literals[path.trim_prefix("res://src/")] = written[path].size()
	t.eq("in src the three contact kinds are written out once each in BossAttacks, the hot-wire rule, Redline and the companion's assist charge",
		literals, {"build/hotwire_rules.gd": 1, "combat/boss_attacks.gd": 1, "combat/redline.gd": 1, "core/companion.gd": 1})
	_caught(t, "the contact-kind literal check sees a spaced list and a packed list in any order", CONTACT_LITERAL,
		["kind in [\"ram\", \"stomp\", \"slam\"]", "[\"slam\",\"ram\",\"stomp\"]"])
	_caught(t, "the contact-kind literal check sees a single-quoted, a StringName and a multi-line trailing-comma list", CONTACT_LITERAL,
		["['slam', 'ram', " + "'stomp']", "[&\"ram\", &\"stomp\", " + "&\"slam\"]",
			"const KINDS := [\n\t\"ram\",\n\t\"stomp\",\n\t" + "\"slam\",\n]"])
	_caught(t, "the contact-kind literal check sees an or, a || and a != chain of all three kinds", CONTACT_LITERAL,
		["if kind == \"ram\" or kind == \"stomp\" or " + "kind == \"slam\":",
			"kind == &\"ram\" || kind == 'stomp' || " + "kind == \"slam\"",
			"k != \"ram\" and k != \"stomp\" and " + "k != \"slam\""])


func _attack_budget_sites(t) -> void:
	var counter_src := SourceScan.text(t, "res://src/combat/counter.gd")
	t.check("counter asks the budget before it warns", counter_src.contains("AttackBudget.ask(self)"))
	t.check("counter releases its slot when the attack ends", counter_src.contains("AttackBudget.release(self)"))
	var chaser_src := SourceScan.text(t, "res://src/combat/chaser.gd")
	t.check("chaser asks and releases", chaser_src.contains("AttackBudget.ask(self)") and chaser_src.contains("AttackBudget.release(self)"))
	for path in ["res://src/combat/warden.gd", "res://src/core/boss_posture.gd"]:
		var src := SourceScan.text(t, path)
		t.check("%s is exempt" % path.get_file(), not src.contains("AttackBudget") and not src.contains("counter.gd"),
			"names neither the budget nor counter.gd")


func _caught(t, label: String, pattern: String, planted: Array) -> void:
	t.eq(label, planted.filter(func(text: String) -> bool: return SourceScan.search(t, text, pattern).is_empty()), [])


func _warden_questions(t) -> void:
	t.eq("only the Warden and the boss name _apply_posture under src",
		SourceScan.matching(t, ["res://src"], APPLY_POSTURE), ["res://src/boss/boss.gd", "res://src/combat/warden.gd"])
	_caught(t, "the _apply_posture check sees a call and a probe", APPLY_POSTURE,
		["\ttarget._apply_posture(result)", "enemy.has_method(\"_apply_posture\")"])

	var copies := {}
	var fight_tests := SourceScan.captures(t, ["res://src/combat"], POSTURE_FIGHT)
	for path in fight_tests:
		if path != "res://src/combat/warden_look.gd":
			copies[path.trim_prefix("res://src/combat/")] = fight_tests[path].size()
	t.eq("in src/combat outside warden_look.gd only combat.fights_posture writes the posture-fight test", copies, {"combat.gd": 1})
	_caught(t, "the posture-fight check sees a call, a call by name and a negated test", POSTURE_FIGHT,
		["if enemy.fight() == \"posture\":", "enemy.call(\"fight\") == \"posture\"", "victim.fight() != \"posture\""])

	var probes := []
	var found := SourceScan.captures(t, ["res://src/combat"], PRIVATE_PROBE)
	for path in found:
		for row in found[path]:
			probes.append("%s:%s" % [path.trim_prefix("res://src/combat/"), row[1]])
	probes.sort()
	t.eq("the has_method probes of a private name left in src/combat are exactly these", probes, PRIVATE_PROBES_LEFT)
	_caught(t, "the private-probe check sees a probe of a private name", PRIVATE_PROBE,
		["enemy.has_method(\"_apply_posture\")", "enemy.has_method( \"_stagger\")"])

	var combat = Combat.new()
	var warden := Warden.new()
	var piece := BossPieceDummy.new()
	var chaser := PlatedDummy.new()
	t.check("the boss-piece stand-in fights on posture as a BossTarget does", combat.fights_posture(piece))
	t.eq("combat.is_warden answers for a Warden, a boss piece and a chaser",
		[combat.is_warden(warden), combat.is_warden(piece), combat.is_warden(chaser)], [true, false, false])
	t.eq("combat.warden_or_boss_piece answers for a Warden, a boss piece and a chaser",
		[combat.warden_or_boss_piece(warden), combat.warden_or_boss_piece(piece), combat.warden_or_boss_piece(chaser)],
		[true, true, false])
	var plated_piece := BossPieceDummy.new()
	plated_piece.kind = "brindle_arm"
	plated_piece.fights = "plating"
	t.eq("a boss piece that fights on plating is a boss piece and does not fight on posture",
		[combat.warden_or_boss_piece(plated_piece), combat.fights_posture(plated_piece)], [true, false])
	for node in [warden, piece, plated_piece, chaser, combat]:
		node.free()


func _plating_after_shred(t) -> void:
	var combat = Combat.new()
	var plated := PlatedDummy.new()
	var bare := Node3D.new()
	var warden := PlatedDummy.new()
	warden.kind = "warden"
	var stripped := PlatedDummy.new()
	stripped.plating = 0.0
	combat.add_shred(plated, 100.0)
	t.near("plating after shred takes the landed shred off the plating the hit meets",
		combat.plating_after_shred(plated, "ram", ""), 28.3)
	t.near("plating after shred reads the plating for the hit's kind", combat.plating_after_shred(plated, "torch", ""), 10.3)
	combat.shred_full_plating(plated)
	t.near("a full-plating shred strips all the plating the enemy shows", combat.shred_of(plated), 30.0)
	t.near("plating after a full shred floors at zero", combat.plating_after_shred(plated, "ram", ""), 0.0)
	t.near("an enemy without plating_for meets no plating", combat.plating_after_shred(bare, "ram", ""), 0.0)
	combat.shred_full_plating(warden)
	combat.shred_full_plating(stripped)
	t.eq("a full-plating shred skips a Warden and a bare plate", [combat.shred_of(warden), combat.shred_of(stripped)], [0.0, 0.0])
	for node in [plated, bare, warden, stripped, combat]:
		node.free()
