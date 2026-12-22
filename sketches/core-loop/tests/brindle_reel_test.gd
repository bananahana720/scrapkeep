extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const DT := 1.0 / 90.0
const RAM_FORCE := 150.0

var _game
var _boss
var _combat
var _failures := 0
var _reels := 0
var _commits: Array = []
var _cues: Array = []
var _boss_phases: Array = []
var _fight_phases: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _above() -> void:
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)


func _hit(target, kind: String, force: float) -> void:
	_above()
	_combat.strike(target, kind, force)
	await physics_frame


func _advance(seconds: float) -> void:
	for _i in int(ceil(seconds / DT)):
		_above()
		_boss.advance(DT)


func _stagger_by_rams(hull) -> int:
	var rams := 0
	while not _boss.staggered() and rams < 8:
		await _hit(hull, "ram", RAM_FORCE)
		rams += 1
	return rams


# Two openings can scratch him. The machine still has to finish the phase.
func _break_chunk(hull) -> void:
	await _stagger_by_rams(hull)
	await _hit(hull, "ram", RAM_FORCE)
	_advance(BossPosture.STAGGER_SECONDS + 0.1)
	await _stagger_by_rams(hull)
	var phase: int = _boss.phase
	await _hit(hull, "ram", RAM_FORCE)
	_report("hull cannot take the machine's chunk", phase == _boss.phase, str(_boss.phase))
	for i in _boss.works.QUOTAS[phase] - _boss.works.hits:
		_boss.works.score(_boss.phase, _boss.ship.global_position)
	_boss.advance(DT)
	await physics_frame


func _reel_pickups() -> Array:
	return _boss.pickups_left().filter(func(p): return p["source"] == "reel")


func _reel_points() -> float:
	return float(_game.player.abilities.meter.sources.get("reel", 0.0))


func _check_reprise_preview() -> void:
	_boss.jump_to_phase(2)
	var cue_idx := _cues.size()
	var commit_idx := _commits.size()
	var lead_at := -1.0
	var lead_warn := -1.0
	var cue_at := -1.0
	var preview_seen := false
	var preview_harmless := true
	var preview_band := Vector2.ZERO
	var preview_duration := 0.0
	var reprise_commit_at := -1.0
	var reprise_band := Vector2.ZERO
	var preview_after_commit := true
	var park: Vector3 = _boss.arena.point_at(0.0, 42.0, 1.0)
	for _i in int(ceil(18.0 / DT)):
		Harness.put_ball(_game, park)
		_boss.advance(DT)
		while commit_idx < _commits.size():
			var row: Dictionary = _commits[commit_idx]
			commit_idx += 1
			# Crates fly between the rings. Only a ring leads or answers a ring.
			if not String(row["id"]).begins_with("slag_ring_"):
				continue
			if lead_at < 0.0:
				lead_at = float(row["at"])
				lead_warn = float(row["warn"])
			elif reprise_commit_at < 0.0:
				reprise_commit_at = float(row["at"])
				for h in _boss.active_hazards():
					if h.cued:
						reprise_band = Vector2(h.r_in, h.r_out)
						break
				preview_after_commit = _boss.reprise_preview() != null
		while cue_idx < _cues.size():
			var c: Dictionary = _cues[cue_idx]
			cue_idx += 1
			if cue_at < 0.0 and String(c["id"]).begins_with("slag_ring_"):
				cue_at = float(c["at"])
		var p = _boss.reprise_preview()
		if p != null:
			preview_seen = true
			preview_duration += DT
			preview_band = Vector2(p.r_in, p.r_out)
			var desc: Dictionary = p.descriptor()
			var roles: Array = Threat.marks(desc, false).map(func(m): return String(m["role"]))
			var ok_harmless: bool = p.color == Palette.SAND and not p.is_hostile() \
				and not p.is_in_group(Threat.GROUP) and not (p in _boss.active_hazards()) \
				and roles.all(func(r): return r.begins_with("outline"))
			preview_harmless = preview_harmless and ok_harmless
		if reprise_commit_at >= 0.0:
			break
	var expected_commit := lead_at + lead_warn + Rules.SLAG_LIVE
	var timing_ok: bool = cue_at > 0.0 and reprise_commit_at > 0.0 \
		and absf(reprise_commit_at - cue_at - FightPhases.CUE_LEAD) <= DT * 2.0 \
		and absf(reprise_commit_at - expected_commit) <= DT * 2.0
	var duration_ok: bool = absf(preview_duration - FightPhases.CUE_LEAD) <= DT * 3.0
	_report("W1-105 reprise slag ring previews its exact band in harmless style for the whole sound cue",
		preview_seen and preview_harmless and preview_band == reprise_band and duration_ok and not preview_after_commit and timing_ok,
		"seen %s, harmless %s, preview band %s vs committed %s, shown %.3f s (CUE_LEAD %.2f), cleared %s, commit delta %.3f s"
			% [preview_seen, preview_harmless, preview_band, reprise_band, preview_duration, FightPhases.CUE_LEAD,
				not preview_after_commit, reprise_commit_at - expected_commit])


func _run_hook_brace_probe(plant: String) -> Dictionary:
	_boss._reel_plant = plant
	_boss.jump_to_phase(3)
	var ship = _boss.ship
	var anim: AnimationPlayer = BossModel.player_of(ship.model) if ship.model != null else null
	var brace_clips: Array = []
	var track := {"on": false}
	var on_anim_started := func(clip: StringName) -> void:
		if bool(track["on"]):
			brace_clips.append(String(clip))
	if anim != null:
		anim.animation_started.connect(on_anim_started)
	var centre: Vector3 = _boss.arena.global_position
	# A mast stands between him and the ball, so no lane to the wall lies on it: the only run that stops short.
	var out: Vector3 = _boss.arena.dir(deg_to_rad(_boss.arena.MAST_ANGLES[0]))
	var stand: Vector3 = centre + out * (Rules.CHARGE_STOP_R - 1.0)
	stand.y = _boss.arena.ground(stand)
	ship.move_to(stand, -out)
	var bait: Vector3 = stand - out * 28.0
	bait.y = _boss.arena.ground(bait) + Tuning.RADIUS + 0.05
	var cue_idx := _cues.size()
	var commit_idx := _commits.size()
	var lead_seen := false
	var brace_start := -1.0
	var brace_clip_played := false
	var cue_at := -1.0
	var hook_commit_at := -1.0
	var held_through_cue := true
	var cleared_on_commit := false
	for _i in int(ceil(12.0 / DT)):
		var st: String = _boss._charge.get("state", "")
		if st == _boss.CHARGE_REST:
			Harness.put_ball(_game, bait)
		elif st in [_boss.CHARGE_BRACE, _boss.CHARGE_RUN]:
			Harness.put_ball(_game, bait + Vector3.UP * 40.0)
		elif st == _boss.CHARGE_HOOK:
			Harness.put_ball(_game, bait + Vector3.UP * 40.0)
		var was_bracing: bool = ship.bracing()
		track["on"] = lead_seen and not was_bracing and hook_commit_at < 0.0
		_boss.advance(DT)
		if anim != null:
			anim.advance(DT)
		track["on"] = false
		while commit_idx < _commits.size():
			var row: Dictionary = _commits[commit_idx]
			commit_idx += 1
			# The bank can boil during the lead. Only hull warnings
			# count as a lead or a hook for the brace clock.
			if row["id"] not in ["charge", "charge_wall"]:
				continue
			if not lead_seen:
				lead_seen = true
			elif hook_commit_at < 0.0:
				hook_commit_at = float(row["at"])
				cleared_on_commit = not ship.bracing()
		while cue_idx < _cues.size():
			var c: Dictionary = _cues[cue_idx]
			cue_idx += 1
			if cue_at < 0.0 and String(c["id"]) == "charge":
				cue_at = float(c["at"])
		if lead_seen and hook_commit_at < 0.0:
			if ship.bracing() and brace_start < 0.0:
				brace_start = _boss.clock
				brace_clip_played = "charge_warn" in brace_clips \
					and (anim == null or anim.assigned_animation == &"charge_warn")
			if cue_at > 0.0 and not ship.bracing():
				held_through_cue = false
		if hook_commit_at >= 0.0:
			break
	if anim != null and anim.animation_started.is_connected(on_anim_started):
		anim.animation_started.disconnect(on_anim_started)
	_boss._reel_plant = ""
	var visible_s := (hook_commit_at - brace_start) if (brace_start >= 0.0 and hook_commit_at > 0.0) else 0.0
	return {
		"brace_start": brace_start,
		"cue_at": cue_at,
		"commit_at": hook_commit_at,
		"visible_s": visible_s,
		"before_cue": brace_start >= 0.0 and cue_at > 0.0 and brace_start < cue_at,
		"held_through_cue": held_through_cue,
		"cleared": cleared_on_commit,
		"timing_ok": cue_at > 0.0 and hook_commit_at > 0.0 and absf(hook_commit_at - cue_at - FightPhases.CUE_LEAD) <= DT * 2.0,
		"model_loaded": anim != null and anim.has_animation("charge_warn"),
		"brace_clip_played": brace_clip_played,
		"brace_clips": brace_clips,
	}


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_combat = _game.combat
	_game.ctx.spawner = _combat
	_boss = _game.boss
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.events.boss_reeled.connect(func(_at: Vector3, _scrap: int): _reels += 1)
	_game.events.boss_attack_telegraphed.connect(func(id: String, warn: float):
		_commits.append({"id": id, "warn": warn, "at": _boss.clock}))
	_game.events.attack_cued.connect(func(_fight: String, id: String, s: float):
		_cues.append({"id": id, "s": s, "at": _boss.clock}))
	_game.events.boss_phase_changed.connect(func(p: int, n: String): _boss_phases.append([p, n]))
	_game.events.fight_phase_changed.connect(func(fid: String, p: int, count: int): _fight_phases.append([fid, p, count]))
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	var hull = _boss.ship.hull
	_advance(FightPhases.TRANSITION_SECONDS + 0.05)

	# An open phase: hull hits shed nothing and pay no reel.
	await _hit(hull, "ram", RAM_FORCE)
	_advance(Rules.REEL_GAP + 0.1)
	await _hit(hull, "ram", RAM_FORCE)
	_report("an open phase does not reel", not _boss.reeling() and _reel_pickups().is_empty() and _reels == 0 and _reel_points() == 0.0,
		"reeling %s, %d reel pickups, %d reel events, %.1f reel points" % [_boss.reeling(), _reel_pickups().size(), _reels, _reel_points()])

	_boss._reel_plant = "stop"
	await _break_chunk(hull)
	_boss._reel_plant = ""
	var pending: float = _boss._next_attack - _boss.clock
	_report("an interrupted crane cannot stall the first Furnace attack", pending > 0.0 and pending < 3.0, str(pending))
	_report("the break publishes both Furnace cues without a reel", _boss.phase == 2 and not _boss.reeling()
			and _boss_phases.back() == [2, "Furnace"] and _fight_phases.back() == ["brindle", 2, 3],
			"%s %s" % [_boss_phases, _fight_phases])
	_check_reprise_preview()

	# W1-106: Scuttle's hull braces visibly >= 0.6 s before hook commit without moving commit time,
	# and removing the brace (plant) fails.
	var brace := _run_hook_brace_probe("")
	_report("W1-106 hull braces visibly >= 0.6 s before hook turn commits without moving commit time",
		brace["before_cue"] and brace["held_through_cue"] and brace["cleared"] and brace["timing_ok"]
			and float(brace["visible_s"]) >= ChallengeDials.TELL_FLOOR,
		"visible %.3f s (>= %.1f s), started before cue %s, held through cue %s, cleared on commit %s, timing ok %s"
			% [brace["visible_s"], ChallengeDials.TELL_FLOOR, brace["before_cue"], brace["held_through_cue"],
				brace["cleared"], brace["timing_ok"]])
	_report("W1-106 hook brace starts the charge_warn clip after the lead charge",
		brace["model_loaded"] and brace["brace_clip_played"],
		"model_loaded %s, charge_warn started on brace %s, clips %s"
			% [brace["model_loaded"], brace["brace_clip_played"], str(brace["brace_clips"])])
	var brace_plant := _run_hook_brace_probe("no_brace")
	_report("W1-106 planted missing hull brace fails the >= 0.6 s visibility check",
		float(brace_plant["visible_s"]) < ChallengeDials.TELL_FLOOR and not brace_plant["before_cue"],
		"planted no_brace: visible %.3f s, before_cue %s" % [brace_plant["visible_s"], brace_plant["before_cue"]])

	print("brindle_reel_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
