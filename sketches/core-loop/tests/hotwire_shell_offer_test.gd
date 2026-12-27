extends SceneTree

const Parts := preload("res://src/build/parts.gd")
const Build := preload("res://src/build/build.gd")
const Icons := preload("res://src/ui/icons.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")

# Unit V, first half: Riveted Shell's catalogue entry and its gated offer (BUILD-SYSTEMS.md, Two
# hot-wired parts). Since the pass D fold the Warden break puts it at the gates as a rare part
# (its gate card reads the row's verb); the Fit / Recycle screen and its two-row preview are gone.
#   - The entry: name, tag mass, an upside and a downside each with a known icon and at
#     most three words.
#   - The card line derives from Build's fitted-shell constants (2x armour, 25% steering).
#   - The offer leaves the part out with armour mode off (200 seeded calls with random held
#     lists) and includes it with armour mode on; nothing is offered once one is held.
#   - It never enters ids(), rows(), offer_pool() or roll() (seeds 1000-1049 digest below).
# Evidence limit: layout measured headless; how the rows look and read is unjudged.

var _failures := 0


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _initialize() -> void:
	_entry()
	_offer()
	_loot_parity()
	print("hotwire_shell_offer_test: %s" % ("PASS" if _failures == 0 else "FAIL"))
	quit(1 if _failures > 0 else 0)


func _entry() -> void:
	var row := Parts.hotwired("riveted_shell")
	_check("entry", row.get("name", "") == "Riveted Shell" and row.get("tags", []) == ["mass"],
		"name %s tags %s" % [row.get("name"), row.get("tags")])
	_check("no other id", Parts.hotwired("hot_rivets").is_empty() and Parts.hotwired("").is_empty(),
		"a catalogue id and an empty id have no hot-wired row")
	for side in ["upside", "downside"]:
		var icon: String = row[side]["icon"]
		var words := WordBudget.words_in(row[side]["words"])
		_check("field " + side, Icons.has(icon) and words >= 1 and words <= 3,
			"icon %s, \"%s\" is %d words" % [icon, row[side]["words"], words])
	var line := String(Parts.def("riveted_shell").verb)
	_check("label", line == "Double armour. Air steering −25%." and Parts.def("riveted_shell").rarity == "rare",
		"gate card line \"%s\"" % line)
	# The numbers come from the constants.
	var mult: float = Build.RIVETED_ARMOUR
	var steer := int(round((1.0 - Build.RIVETED_AIR_FACTOR) * 100.0))
	# The stored words carry placeholders, so a typed "25" or "2x" cannot pass as derived.
	var raw := Parts.hotwired("riveted_shell")
	var templated: bool = "{steer}" in raw["downside"]["words"] and "{armor" in raw["upside"]["words"] \
		and "{steer}" in raw["label"] and "{armor" in raw["label"]
	_check("templated", templated, "upside \"%s\", downside \"%s\", label \"%s\"" % [raw["upside"]["words"], raw["downside"]["words"], raw["label"]])
	_check("derived", is_equal_approx(mult, 2.0) and steer == 25 and "Double" in line and str(steer) in line,
		"multiplier %.1f (Build.RIVETED_ARMOUR), steering %d; card line \"%s\"" % [mult, steer, line])


func _offer() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pool := Parts.ids()
	var off_hits := 0
	var on_hits := 0
	var held_hits := 0
	for i in 200:
		var held: Array = []
		for _n in rng.randi_range(0, 4):
			held.append(pool[rng.randi_range(0, pool.size() - 1)])
		if "riveted_shell" in Parts.hotwire_offer(false, held):
			off_hits += 1
		if "riveted_shell" in Parts.hotwire_offer(true, held):
			on_hits += 1
		if "riveted_shell" in Parts.hotwire_offer(true, held + ["riveted_shell"]):
			held_hits += 1
	_check("armour off", off_hits == 0, "200 calls with armour mode off offered it %d times" % off_hits)
	_check("armour on", on_hits > 0, "200 calls with armour mode on offered it %d times" % on_hits)
	_check("one copy", held_hits == 0, "held already: offered %d times in 200 calls (one copy)" % held_hits)


# A digest over ids, rows, offer pools and 50 seeded rolls. The same code run on base
# 39b0f3f printed the same value until 2026-10-03, when RR1 re-pinned it on purpose (rarity
# weights 87/10/3 and the folded ids changed the fixed-seed rolls and the pool list); a hot-wired row in rows() or a pool moves it.
func _loot_parity() -> void:
	var text := "%d|%d|" % [Parts.ids().size(), Parts.rows().size()]
	text += ",".join(Parts.ids())
	for rarities in [["common"], ["rare"], ["relic"], ["common", "rare"], ["rare", "relic"]]:
		text += "|" + ",".join(Parts.offer_pool("sable", rarities))
	for seed_value in range(1000, 1050):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		text += "|" + ",".join(Parts.roll(rng, Parts.gate_rarities(seed_value % 3), "sable", [], 2))
	var digest := text.sha256_text()
	_check("loot", not "riveted_shell" in text, "riveted_shell absent from ids, rows, pools and 50 rolls")
	print("[loot digest] ids %d rows %d sha256 %s" % [Parts.ids().size(), Parts.rows().size(), digest])
	# 2026-12-10 Phase 2 re-pin: ItemGen.ELEMENTS adds "heat" and ItemGen.roll_id draws from
	# TEMPLATES.keys(), moving the non-leaning sable generated-roll slice while Parts.ids()/rows() stay at 109
	# and riveted_shell remains absent from ids, rows, pools, and all 50 rolls.
	_check("loot parity", digest == "e2f90a54c4628ec9cd2d6502be27a55d671446e06d212f042bd4cf478d97b838", "digest matches the Phase 2 ItemGen re-pin (2026-12-10: ItemGen adds heat element + TEMPLATES trigger pool, 109 ids/rows; W47-W50 pin was 84cf8b2e; W45-B2 U7 pin was 43ea16b3; U6 pin was b15787f4; W45-B1 pin was afa1d8cc; W20 pin was a7edaf46, W19 pin was afb3d540, SQ19b pin was 4f7ed07d, PC-POOL pin was 7bb9a5f9, SR9 pin was f45eadc3, GP5 pin was a443c521, RR1 pin was e65c5020)")
