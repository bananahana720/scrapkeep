extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")
const SRC: Array[String] = ["res://src"]
const ENEMY := "res://src/combat/enemy.gd"
const OWNERS: Array[String] = [
	ENEMY,
	"res://src/combat/warden.gd",
	"res://src/combat/warden_kit.gd",
	"res://src/combat/warden_look.gd",
]
const RUN_LOG := "res://src/core/run_log.gd"
const PRIVATE_DECLARED := "(?:var|func|const|signal)\\s+(_[A-Za-z0-9_]+)"
const CLOSE_CALL := "(?<![A-Za-z0-9_])_close_ultimate\\s*\\("
const REACH_LEFT := {
	"res://src/combat/tarn_claw.gd": ["_knock"],
}
const PLANTED := """	warden._look.update(delta)
	var glow: float = rec.warden._kit._seam_material.emission_energy_multiplier
	hook.find(id)._cracks.erase(crack)
	self._look = null
	super._notification(what)
	Painter._look = "haze"
	warden.look().jaws()
	warden._looks = 1
"""


static func private_names(t, owners: Array[String]) -> Array:
	var declared := SourceScan.captures(t, ["res://src/combat"], SourceScan.DECLARATION + PRIVATE_DECLARED)
	var names := {}
	for path in owners:
		for row in declared.get(path, []):
			names[row[1]] = true
	var out: Array = names.keys()
	out.sort()
	t.check("the Warden owners declare private members", not out.is_empty(), str(owners))
	return out


static func reach_pattern(t, names: Array) -> String:
	if not t.check("the reach-in pattern has private names", not names.is_empty()):
		return ""
	return "(?<![A-Za-z0-9_])(?!self\\.|super\\.)[a-z_][A-Za-z0-9_]*(?:\\([^()\\n]*\\)|\\[[^\\[\\]\\n]*\\])*(?:\\.[A-Za-z_][A-Za-z0-9_]*(?:\\([^()\\n]*\\)|\\[[^\\[\\]\\n]*\\])*)*?\\.(?=(%s)(?![A-Za-z0-9_]))" % "|".join(names)


static func outside_warden(path: String) -> bool:
	return path == ENEMY or not OWNERS.has(path)


func run(t) -> void:
	var rec := SourceScan.Recorder.new()
	t.eq("an owner list that declares nothing fails the name read",
		[private_names(rec, ["res://src/combat/no_such_owner.gd"]), rec.failed], [[], ["the Warden owners declare private members"]])
	rec = SourceScan.Recorder.new()
	t.eq("an empty name list fails before it builds a pattern",
		[reach_pattern(rec, []), rec.failed], ["", ["the reach-in pattern has private names"]])

	var names := private_names(t, OWNERS)
	t.eq("the owners' private names include the ones the dresser used to read",
		["_cracks", "_flash", "_jaws", "_kit", "_lens", "_look", "_open_node", "_seam_material", "_seams"].filter(
			func(n: String) -> bool: return not names.has(n)), [])
	var pattern := reach_pattern(t, names)
	if pattern == "":
		return
	t.eq("fixture control: the pattern reads private members through any local name and skips self, super and class names",
		SourceScan.search(t, PLANTED, pattern).map(func(m: RegExMatch) -> String: return m.get_string(1)),
		["_look", "_kit", "_seam_material", "_cracks"])

	t.eq("fixture control: only warden.gd, warden_kit.gd and warden_look.gd are exempt from the reach-in scan",
		["enemy", "warden", "warden_kit", "warden_look", "warden_mind", "warden_reactor", "warden_swarm"].filter(
			func(n: String) -> bool: return not outside_warden("res://src/combat/%s.gd" % n)),
		["warden", "warden_kit", "warden_look"])

	var reads := {}
	var found := SourceScan.captures(t, SRC, pattern)
	for path in found:
		if not outside_warden(path):
			continue
		var hit := {}
		for row in found[path]:
			hit[row[1]] = true
		var keys: Array = hit.keys()
		keys.sort()
		reads[path] = keys
	t.eq("only the listed src files outside warden.gd, warden_kit.gd and warden_look.gd read Warden, WardenLook, WardenKit or Enemy privates", reads, REACH_LEFT)

	t.eq("fixture control: the close pattern reads a private run-log call",
		SourceScan.search(t, "\tctx.run_log._close_ultimate()\n\tctx.run_log.close_ultimate()\n", CLOSE_CALL).size(), 1)
	t.eq("no src file outside run_log.gd calls _close_ultimate",
		SourceScan.matching(t, SRC, CLOSE_CALL).filter(func(p: String) -> bool: return p != RUN_LOG), [])
	t.eq("stakes.gd closes the ultimate through the run log's public call",
		SourceScan.matching(t, SRC, "run_log\\.close_ultimate\\("), ["res://src/combat/stakes.gd"])
