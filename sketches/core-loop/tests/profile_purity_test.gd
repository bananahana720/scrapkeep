extends SceneTree

const Achievements := preload("res://src/core/achievements.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")
const SourceScan := preload("res://tests/support/source_scan.gd")

const DIRS := ["src/movement", "src/combat", "src/build", "src/world", "src/boss"]
const CONTEXT_NAME := "\\w*(?:ctx(?:_ref)?|[Cc]ontext|game)"
const PATTERN := "\\b(" + CONTEXT_NAME + "\\.(profile|progress|achievements|cosmetics)|Profile|Progress|Achievements|Cosmetics)\\b|\\b(profile|progress|achievements|cosmetics)\\.gd\\b|\\b" + CONTEXT_NAME + "(\\.get\\(|\\[)\\s*[\"'](profile|progress|achievements|cosmetics)[\"']"
const FIELD_LEFT := "(?m)^\\s*(?!ctx\\.)[A-Za-z_]\\w*(?:\\.[A-Za-z_]\\w*)+\\s*=\\s*"
const FIELD_PATTERN := FIELD_LEFT + "(?:[A-Za-z_]\\w*\\.)*" + CONTEXT_NAME + "\\.(?:profile|progress|achievements|cosmetics)\\s*(?:#.*)?$"
const GAME_FIELD_PATTERN := FIELD_LEFT + "(?:self\\.)?progress\\s*(?:#.*)?$"

var _t := T.new("profile_purity_test")


func _initialize() -> void:
	var re := RegEx.create_from_string(PATTERN)
	_t.check("scan self-check: a planted ctx.profile read is caught", _hits(re, "var x = ctx.profile.has_pilot(id)\n").size() == 1, "planted line")
	_t.check("scan self-check: a planted preload is caught", _hits(re, "const P := preload(\"res://src/core/profile.gd\")\n").size() == 1, "planted preload")
	_t.check("scan self-check: a planted context read by string is caught", _hits(re, "var p = ctx.get(\"profile\")\n").size() == 1, "planted ctx.get")
	_t.check("scan self-check: a planted context index is caught", _hits(re, "var p = _ctx[\"progress\"]\n").size() == 1, "planted ctx[]")
	_t.check("scan self-check: a planted ctx.progress call is caught", _hits(re, "fleet.ctx.progress.settle(id)\n").size() == 1, "planted ctx.progress")
	_t.check("scan self-check: a planted ctx_ref.profile read is caught", _hits(re, "var p = ctx_ref.profile.has_pilot(id)\n").size() == 1, "planted ctx_ref")
	_t.check("scan self-check: a planted ctx_ref read by string is caught", _hits(re, "var p = ctx_ref.get(\"progress\")\n").size() == 1, "planted ctx_ref.get")
	_t.check("scan self-check: a planted run_context.profile read is caught", _hits(re, "var p = run_context.profile.has_pilot(id)\n").size() == 1, "planted run_context")
	_t.check("scan self-check: a planted _game.progress read is caught", _hits(re, "var leaves = _game.progress.leaves_returned()\n").size() == 1, "planted _game")
	_t.check("scan self-check: a planted context read by string is caught under any context name", _hits(re, "var p = state.context.get(\"achievements\")\n").size() == 1, "planted context.get")
	_t.check("scan self-check: camera profiles and progress variables pass", _hits(re, "var profile := PROFILES[k]\nvar progress := 0.5\nentry.progress = progress\nvar t = ctx.get(\"tuning\")\nvar t = context.get(\"clock_tier\")\n").is_empty(), "bare words")
	var field_re := RegEx.create_from_string(FIELD_PATTERN)
	_t.check("field self-check: a planted field filled with the profile is caught", _hits(field_re, "\t\thub.camp_store = ctx.profile\n").size() == 1, "planted field")
	_t.check("field self-check: a trailing comment and every context name are caught", _hits(field_re, "\t\thub.camp_store = ctx.profile # note\n\thub.camp_store = _game.progress\n\thub.camp_store = ctx_ref.profile\n\thub.camp_store = run_context.profile\n").size() == 4, "planted fields")
	_t.check("field self-check: the context's own fields and a handed object pass", _hits(field_re, "ctx.profile = Profile.new(path)\nctx.progress = progress\nhub.camp_records = CampRecords.new(ctx.profile)\n").is_empty(), "context and handed object")
	_t.eq("P2-4 no script fills a field with the profile layer", SourceScan.matching(_t, ["res://src"], FIELD_PATTERN), [])
	var game_field_re := RegEx.create_from_string(GAME_FIELD_PATTERN)
	_t.check("game field self-check: a field filled from game.gd's progress member is caught", _hits(game_field_re, "\thub.camp_progress = progress\n\thub.camp_progress = self.progress # note\n").size() == 2, "planted game fields")
	_t.check("game field self-check: the context's own field and a handed bound method pass", _hits(game_field_re, "ctx.progress = progress\n\tworld.activities.settle = progress.settle\n").is_empty(), "context and bound method")
	_t.eq("P2-4 game.gd fills no field with its progress member", _hits(game_field_re, SourceScan.text(_t, "res://src/game.gd")), [])
	var sources := SourceScan.sources(_t, DIRS.map(func(dir: String) -> String: return "res://" + dir))
	for path in sources:
		var hits := _hits(re, sources[path])
		_t.check("P2-4 %s has no profile-layer reference" % path, hits.is_empty(), "hits %s" % [hits])
	_t.check("P2-4 the scan saw files", sources.size() > 20, "%d files" % sources.size())
	var pilots: Array = []
	for def in ClassDef.all():
		pilots.append(def.id)
	var problems := Achievements.validate(Achievements.ROWS, Achievements.bus_signals(), pilots, Cosmetics.ids())
	_t.check("P2-4 Achievements.validate finds no problems", problems.is_empty(), "problems %s" % [problems])
	quit(_t.verdict())


func _hits(re: RegEx, text: String) -> Array:
	var out: Array = []
	var n := 0
	for line in text.split("\n"):
		n += 1
		if re.search(line) != null:
			out.append("%d: %s" % [n, line.strip_edges()])
	return out
