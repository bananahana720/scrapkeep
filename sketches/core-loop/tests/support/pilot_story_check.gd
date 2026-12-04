extends RefCounted

const PilotStory := preload("res://src/core/pilot_story.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const WordBudget := preload("res://src/core/word_budget.gd")

const TITLE_WORDS := 3
const PAYOFF_NAME_WORDS := 4
const CALL_WORD_CAP := 12
const EXCHANGE_WORD_CAP := 14
const STAGE_MEMO_WORD_CAP := 8
const LOSS_MEMO_WORD_CAP := 14
const NOTE_WORDS := 40
const BANNED_SUBSTRINGS := ["!", "\u2014", "\u2013", "...", "\u2026", "\u00b7", "\u2018", "\u2019", "\u201c", "\u201d"]
const BANNED_WORDS := [
	"class", "classes", "epic", "powerful", "unleash", "unleashes", "master", "legendary",
	"salvage", "foes", "miniboss", "grapple", "rebound", "rebounds", "stockpile", "stockpiles",
	"stockpiled", "mats", "mixtapes", "tunes", "badge", "badges", "remix",
]
const BANNED_PHRASES := ["scrap mass", "set piece", "q becomes", "hands back", "give back", "gives back", "latch on", "restart run", "run again", "the gauge", "radio song"]


static func validate(class_ids: Array, signal_names: Array, speaker_ids: Array) -> Array[String]:
	return validate_tables(
		PilotStory.CHAPTERS, PilotStory.PAIRS, PilotStory.PATCH_TRAIL, PilotStory.FOREMAN_AXES,
		LoreRows.WORLD_CALLS, LoreRows.CAMP_EXCHANGES, LoreRows.CAMP_QUIPS_BY_CHAPTER,
		class_ids, signal_names, speaker_ids
	)


static func validate_tables(
	chapters: Array, pairs: Dictionary, patch_trail: Dictionary, foreman_axes: Dictionary,
	world_calls: Array, camp_exchanges: Array, camp_quips_by_chapter: Dictionary,
	class_ids: Array, signal_names: Array, speaker_ids: Array
) -> Array[String]:
	var problems: Array[String] = []
	if "patch" in class_ids:
		problems.append("patch must not be in ClassDef class_ids")
	if chapters.size() != PilotStory.CAST_ORDER.size() * PilotStory.CHAPTERS_PER_CAST:
		problems.append("chapters: expected %d, got %d" % [PilotStory.CAST_ORDER.size() * PilotStory.CHAPTERS_PER_CAST, chapters.size()])
	var ch_ids := {}
	var per_cast := {}
	for cid in PilotStory.CAST_ORDER:
		per_cast[cid] = []
	for row in chapters:
		var id := String(row.get("id", ""))
		var cast := String(row.get("cast", ""))
		var num := int(row.get("num", 0))
		if id == "" or ch_ids.has(id):
			problems.append("chapter: missing or duplicate id %s" % id)
		ch_ids[id] = true
		if not cast in PilotStory.CAST_ORDER:
			problems.append("chapter %s: unknown cast %s" % [id, cast])
		else:
			if cast != "moss" and cast != "patch" and not cast in class_ids:
				problems.append("chapter %s: pilot cast %s not in class_ids" % [id, cast])
			(per_cast[cast] as Array).append(num)
		if id != "%s.ch%d" % [cast, num]:
			problems.append("chapter %s: id does not match <cast>.ch<num>" % id)
		if num < 1 or num > PilotStory.CHAPTERS_PER_CAST:
			problems.append("chapter %s: num %d out of range" % [id, num])
		var world := int(row.get("world", 0))
		if world < 1 or world > 3:
			problems.append("chapter %s: world %d out of 1..3" % [id, world])
		var is_tally := cast == "tally"
		_check_text(problems, "chapter %s title" % id, String(row.get("title", "")), TITLE_WORDS, is_tally)
		_check_text(problems, "chapter %s note" % id, String(row.get("note", "")), NOTE_WORDS, is_tally)
		if (row.get("accepts", []) as Array).is_empty():
			problems.append("chapter %s: empty accepts" % id)
		if id == "patch.ch1" and not bool(row.get("hidden", false)):
			problems.append("chapter patch.ch1: must have hidden: true")
		elif id != "patch.ch1" and bool(row.get("hidden", false)):
			problems.append("chapter %s: only patch.ch1 may be hidden" % id)
	for cid in PilotStory.CAST_ORDER:
		var nums: Array = per_cast[cid]
		nums.sort()
		if nums != [1, 2, 3, 4, 5]:
			problems.append("cast %s: chapters %s != [1, 2, 3, 4, 5]" % [cid, str(nums)])

	var expected_pairs := {}
	for i in PilotStory.PILOT_CAST.size():
		for j in range(i + 1, PilotStory.PILOT_CAST.size()):
			expected_pairs[PilotStory.pair_id(PilotStory.PILOT_CAST[i], PilotStory.PILOT_CAST[j])] = true
	if pairs.size() != expected_pairs.size():
		problems.append("pairs: expected %d pairs, got %d" % [expected_pairs.size(), pairs.size()])
	for ep in expected_pairs:
		if not pairs.has(ep):
			problems.append("pairs: missing pair %s" % ep)
	for pid in pairs:
		var pair: Dictionary = pairs[pid]
		var pilots: Array = pair.get("pilots", [])
		if pilots.size() != 2 or String(pilots[0]) == String(pilots[1]):
			problems.append("pair %s: invalid or self pair %s" % [pid, str(pilots)])
			continue
		var canon := PilotStory.pair_id(String(pilots[0]), String(pilots[1]))
		if canon != String(pid):
			problems.append("pair %s: key mismatch canonical %s" % [pid, canon])
		for p in pilots:
			if not String(p) in class_ids:
				problems.append("pair %s: pilot %s not in class_ids" % [pid, str(p)])
		var spark: Array = pair.get("spark", [])
		if spark.size() != 2:
			problems.append("pair %s: spark must have 2 lines" % pid)
		for line in spark:
			var sp := String((line as Dictionary).get("speaker", ""))
			if not sp in speaker_ids:
				problems.append("pair %s spark: unknown speaker %s" % [pid, sp])
			_check_text(problems, "pair %s spark" % pid, String((line as Dictionary).get("text", "")), EXCHANGE_WORD_CAP, sp == "tally")
		var field: Dictionary = pair.get("field", {})
		var sig := String(field.get("on", ""))
		if not sig in signal_names:
			problems.append("pair %s field: unknown signal %s" % [pid, sig])
		var variants: Dictionary = field.get("variants", {})
		for p in pilots:
			var p_str := String(p)
			if not variants.has(p_str):
				problems.append("pair %s field: missing variant for flying %s" % [pid, p_str])
				continue
			var other := String(pilots[0] if String(pilots[1]) == p_str else pilots[1])
			var other_tok := String(PilotStory.SHORT_TOKENS.get(other, ""))
			for vline in variants[p_str]:
				_check_text(problems, "pair %s field (%s)" % [pid, p_str], String(vline), CALL_WORD_CAP, other_tok == "tally")
		var payoff: Dictionary = pair.get("payoff", {})
		var pname := String(payoff.get("name", ""))
		_check_text(problems, "pair %s payoff name" % pid, pname, PAYOFF_NAME_WORDS, false)
		if pname.contains(":"):
			problems.append("pair %s payoff name: must not contain colon" % pid)
		var plines: Array = payoff.get("lines", [])
		if plines.size() != 2:
			problems.append("pair %s payoff: must have 2 lines" % pid)
		for line in plines:
			var sp := String((line as Dictionary).get("speaker", ""))
			if not sp in speaker_ids:
				problems.append("pair %s payoff: unknown speaker %s" % [pid, sp])
			_check_text(problems, "pair %s payoff" % pid, String((line as Dictionary).get("text", "")), EXCHANGE_WORD_CAP, sp == "tally")
		_check_text(problems, "pair %s codex_text" % pid, String(payoff.get("codex_text", "")), NOTE_WORDS, "tally" in pilots)
		_check_text(problems, "pair %s margin_note" % pid, String(payoff.get("margin_note", "")), EXCHANGE_WORD_CAP, "tally" in pilots)
		if String(payoff.get("links_to", "")) == "":
			problems.append("pair %s payoff: missing links_to" % pid)

	if patch_trail.size() != 6:
		problems.append("patch_trail: expected 6 nodes, got %d" % patch_trail.size())
	for w in [1, 2, 3]:
		var rid := "patch.rogue.w%d" % w
		var wid := "patch.wire.w%d" % w
		if not patch_trail.has(rid) or not patch_trail.has(wid):
			problems.append("patch_trail: missing world %d pair" % w)
			continue
		var rnode: Dictionary = patch_trail[rid]
		var wnode: Dictionary = patch_trail[wid]
		if String(rnode.get("reveals", "")) != wid:
			problems.append("patch_trail %s: must reveal %s" % [rid, wid])
		if String(wnode.get("requires", "")) != rid:
			problems.append("patch_trail %s: must require %s" % [wid, rid])
		if (wnode.get("spots", []) as Array).size() < 2:
			problems.append("patch_trail %s: needs at least 2 seeded spots" % wid)
		for nid in [rid, wid]:
			var n: Dictionary = patch_trail[nid]
			_check_text(problems, "patch %s log" % nid, String(n.get("log", "")), NOTE_WORDS, false)
			for cline in n.get("call", []):
				_check_text(problems, "patch %s call" % nid, String(cline), CALL_WORD_CAP, false)

	if foreman_axes.size() != PilotStory.FOREMAN_AXIS_ORDER.size():
		problems.append("foreman_axes: expected %d axes, got %d" % [PilotStory.FOREMAN_AXIS_ORDER.size(), foreman_axes.size()])
	for axis in PilotStory.FOREMAN_AXIS_ORDER:
		if not foreman_axes.has(axis):
			problems.append("foreman_axes: missing axis %s" % axis)
			continue
		var arow: Dictionary = foreman_axes[axis]
		var smemos: Array = arow.get("stage_memos", [])
		var lmemos: Array = arow.get("loss_memos", [])
		var clines: Array = arow.get("crown_lines", [])
		if smemos.is_empty() or lmemos.is_empty() or clines.is_empty():
			problems.append("foreman_axes %s: missing stage/loss/crown lines" % axis)
		for m in smemos:
			_check_text(problems, "foreman %s stage_memo" % axis, String(m), STAGE_MEMO_WORD_CAP, false)
		for m in lmemos:
			_check_text(problems, "foreman %s loss_memo" % axis, String(m), LOSS_MEMO_WORD_CAP, false)
		for m in clines:
			_check_text(problems, "foreman %s crown_line" % axis, String(m), CALL_WORD_CAP, false)

	if world_calls.size() < 13:
		problems.append("world_calls: expected at least 13 rows, got %d" % world_calls.size())
	var wc_ids := {}
	for row in world_calls:
		var cid := String(row.get("id", ""))
		if cid == "" or wc_ids.has(cid):
			problems.append("world_calls: missing or duplicate id %s" % cid)
		wc_ids[cid] = true
		var sp := String(row.get("speaker", ""))
		if not sp in speaker_ids:
			problems.append("world_calls %s: unknown speaker %s" % [cid, sp])
		var sig := String(row.get("on", ""))
		if not sig in signal_names:
			problems.append("world_calls %s: unknown signal %s" % [cid, sig])
		var lines: Array = row.get("text", []) if row.get("text") is Array else [row.get("text", "")]
		for line in lines:
			_check_text(problems, "world_calls %s" % cid, String(line), CALL_WORD_CAP, sp == "tally")

	var ex_ids := {}
	for ex in camp_exchanges:
		var eid := String(ex.get("id", ""))
		if eid == "" or ex_ids.has(eid):
			problems.append("camp_exchanges: missing or duplicate id %s" % eid)
		ex_ids[eid] = true
		for line in ex.get("lines", []):
			var sp := String((line as Dictionary).get("speaker", ""))
			if not sp in speaker_ids:
				problems.append("camp_exchanges %s: unknown speaker %s" % [eid, sp])
			_check_text(problems, "camp_exchanges %s" % eid, String((line as Dictionary).get("text", "")), EXCHANGE_WORD_CAP, sp == "tally")

	for pilot in camp_quips_by_chapter:
		if not String(pilot) in class_ids:
			problems.append("camp_quips_by_chapter: unknown pilot %s" % str(pilot))
		var tiers: Dictionary = camp_quips_by_chapter[pilot]
		for tier in tiers:
			for line in tiers[tier]:
				_check_text(problems, "camp_quips_by_chapter %s ch%s" % [pilot, str(tier)], String(line), CALL_WORD_CAP, String(pilot) == "tally")

	return problems


static func _check_text(problems: Array[String], label: String, text: String, max_words: int, forbid_paid: bool) -> void:
	var words := WordBudget.words_in(text)
	if words < 1 or words > max_words:
		problems.append("%s: %d words (cap %d): %s" % [label, words, max_words, text])
	for sub in BANNED_SUBSTRINGS:
		if text.contains(sub):
			problems.append("%s: banned token '%s'" % [label, sub])
	var lower := text.to_lower()
	for phrase in BANNED_PHRASES:
		if lower.contains(phrase):
			problems.append("%s: banned phrase '%s'" % [label, phrase])
	for raw_tok in lower.split(" ", false):
		var tok := strip_punct(raw_tok)
		if tok in BANNED_WORDS:
			problems.append("%s: banned word '%s'" % [label, tok])
		if forbid_paid and tok == "paid":
			problems.append("%s: forbidden PAID token in Tally copy" % label)


static func strip_punct(token: String) -> String:
	var s := token
	while s.length() > 0 and not _is_alnum(s.unicode_at(0)):
		s = s.substr(1)
	while s.length() > 0 and not _is_alnum(s.unicode_at(s.length() - 1)):
		s = s.substr(0, s.length() - 1)
	return s


static func _is_alnum(c: int) -> bool:
	return (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
