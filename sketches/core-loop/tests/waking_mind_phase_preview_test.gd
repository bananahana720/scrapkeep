extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# FX-24: Waking and Mind share FightPhases phase transitions. The Mind shows its next phase with the room itself and
# marks nothing in the beat. The Waking shows harmless Palette.SAND preview marks in phases 2 and 3, matching Brindle's contract (no threat group, no
# active_hazards() membership, no telegraph event, no damage, cleared at beat end).

const DT := 1.0 / 90.0

var _t := T.new("waking_mind_phase_preview_test")
var _game
var _telegraphs: Array = []


func _initialize() -> void:
	ChallengeDials.reset()
	_framework()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _framework() -> void:
	_t.check("FX-24: ChallengeDials defines waking and mind transition_mult",
		ChallengeDials.DEFAULTS.has("waking.transition_mult") and ChallengeDials.DEFAULTS.has("mind.transition_mult"))
	for id in ["waking"]:
		for p in [2, 3]:
			var row: Dictionary = FightPhases.preview_row(id, p)
			var desc: Dictionary = FightPhases.preview_descriptor(id, p, Vector3.ZERO, Vector3.FORWARD, 36.0)
			_t.check("FX-24: FightPhases defines %s phase %d preview row and descriptor" % [id, p],
				not row.is_empty() and not desc.is_empty() and desc.get("tone") == Palette.SAND,
				"row=%s desc=%s" % [row, desc])


func _advance_boss(boss, seconds: float, ball: Vector3) -> void:
	for _i in int(ceil(seconds / DT)):
		_game.player.reset_to(ball, Vector3.ZERO)
		boss._physics_process(DT)


func _check_rescue(boss, world: int) -> void:
	var player = _game.player
	var original: Callable = player.set_piece_phase
	var edge: Vector3 = boss.pad.global_position + Vector3.RIGHT * 180.0
	var probes := [edge]
	if world == 2:
		probes.append(boss.pad.global_position + Vector3.DOWN * 15.0)
	for point in probes:
		player.set_piece_phase = func(): return "flight"
		_advance_boss(boss, DT, point)
		_t.check("world %d leaves a scripted flight alone" % world, player.ball_position().is_equal_approx(point))
		player.set_piece_phase = original
		_advance_boss(boss, DT, point)
		_t.check("world %d handles a stray ball after landing" % world, player.shown_position().is_equal_approx(point) == (world == 2))
	player.reset_to(boss.rescue_point())


func _outline_marks(preview) -> Dictionary:
	var roles := []
	var tris := 0
	for m in Threat.marks(preview.descriptor(), false):
		roles.append(String(m["role"]))
		if String(m["role"]).begins_with("outline"):
			tris += (m["tris"] as PackedVector3Array).size()
	return {"roles": roles, "tris": tris}


func _check_boss_beats(world: int, expected: Array) -> void:
	Harness.enter_world(_game, world)
	var boss = Harness.module(_game, world)
	await physics_frame
	_check_rescue(boss, world)
	_t.check("world %d opening phase has no preview" % world, boss.preview() == null)
	var hud_phases = _game.hud.arena_phases()
	_t.check("world %d HUD binds FightPhases" % world, hud_phases != null and hud_phases.fight_id == expected[0]["boss"])
	for spec in expected:
		var next: int = spec["phase"]
		var form: String = spec["form"]
		var id: String = spec["id"]
		_telegraphs.clear()
		var hp_before: float = _game.run.hp
		boss.jump_to_phase(next)
		var preview = boss.preview()
		var shown: bool = preview != null and preview.attack_id == id and preview.color == Palette.SAND
		var harmless: bool = shown and not preview.is_hostile() and not preview.is_in_group(Threat.GROUP) and not preview in boss.active_hazards()
		var desc: Dictionary = preview.descriptor() if shown else {}
		var marks: Dictionary = _outline_marks(preview) if shown else {"roles": [], "tris": 0}
		_t.check("%s phase %d previews %s in Palette.SAND outline" % [spec["boss"], next, id],
			shown and desc.get("form", "") == form and int(marks["tris"]) > 0
			and (marks["roles"] as Array).all(func(r): return String(r).begins_with("outline")),
			"shown=%s form=%s marks=%s" % [shown, desc.get("form", ""), marks])
		_t.check("%s phase %d preview is harmless" % [spec["boss"], next], harmless,
			"hostile=%s group=%s hazards=%s" % [preview.is_hostile() if shown else "?",
				preview.is_in_group(Threat.GROUP) if shown else "?", (preview in boss.active_hazards()) if shown else "?"])
		var ball: Vector3 = boss.rescue_point()
		var beat: float = preview.warn_seconds if shown else FightPhases.TRANSITION_SECONDS
		_advance_boss(boss, beat - 0.1, ball)
		var mid = boss.preview()
		var in_beat := _telegraphs.duplicate()
		var hp_beat: float = _game.run.hp
		_advance_boss(boss, 0.25, ball)
		_t.check("%s phase %d preview lasts transition beat and clears after" % [spec["boss"], next],
			mid != null and boss.preview() == null, "mid=%s after=%s" % [mid != null, boss.preview() != null])
		_t.check("%s phase %d beat commits no attacks and deals zero damage" % [spec["boss"], next],
			in_beat.is_empty() and hp_beat == hp_before,
			"telegraphs=%s hp=%.1f->%.1f" % [in_beat, hp_before, hp_beat])
	boss.exit_arena()
	await physics_frame


func _mind_beats() -> void:
	Harness.enter_world(_game, 3)
	var boss = Harness.module(_game, 3)
	await physics_frame
	_check_rescue(boss, 3)
	for next in [2, 3, 4]:
		_telegraphs.clear()
		var hp_before: float = _game.run.hp
		boss.jump_to_phase(next)
		_advance_boss(boss, FightPhases.TRANSITION_SECONDS - 0.1, boss.rescue_point())
		_t.check("mind phase %d beat shows no mark, commits no attacks and deals zero damage" % next,
			boss.attacks.is_empty() and _telegraphs.is_empty() and _game.run.hp == hp_before,
			"telegraphs=%s hp=%.1f->%.1f" % [_telegraphs, hp_before, _game.run.hp])
		_advance_boss(boss, 0.25, boss.rescue_point())
	boss.exit_arena()
	await physics_frame


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.ctx.events.boss_attack_telegraphed.connect(func(id: String, _s: float): _telegraphs.append(id))
	Harness.boot(_game)
	_game.run.max_hp = 100000.0
	_game.run.hp = 100000.0
	await _check_boss_beats(2, [
		{"boss": "waking", "phase": 2, "form": "radial", "id": "preview_repair"},
		{"boss": "waking", "phase": 3, "form": "radial", "id": "preview_broom"},
	])
	await _mind_beats()
	ChallengeDials.reset()
	_game.free()
	quit(_t.verdict())
