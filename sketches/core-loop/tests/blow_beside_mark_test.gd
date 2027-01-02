extends "res://tests/telegraph_timing_pack_test.gd"  # old map: how far a machine hits does not depend on the ground it stands on
# smoke: solo timeout=180s fixed-fps=90
# guards: src/combat/chaser.gd _check_hit
# guards: src/combat/telegraph.gd contains

# A blow hits no farther than its mark. telegraph_timing_pack_test compares what is drawn with what the mark itself says
# it holds, so it does not notice a machine that hits without asking its mark. Here each pack kind strikes for real, once,
# at a ball that leaves for a place beside the mark as soon as it is drawn: nothing may hit it there.

# How far outside the mark the ball stands, a good deal more than its own radius.
const BESIDE_M := 2.5
const BESIDE_S := 0.75
# Their blow falls on what is thrown or flown, not on a mark of the machine's own; the test above times those.
const NO_MARK := ["lobber", "swarm_remnant"]


func _initialize() -> void:
	_test = T.new("blow_beside_mark_test")
	if not _test.refused:
		_all.call_deferred()


func _all() -> void:
	_record = load(RECORD_PATH)
	if await _boot():
		for kind: String in _pack_kinds():
			if kind in NO_MARK or _record.PLAYER_STARTED.has(_record.id_of(kind)):
				continue
			var hits := await _hits_beside(kind)
			_test.check(kind + " hits nothing beside its mark", hits == 0, "%d hits on a ball %.1f m outside it" % [hits, BESIDE_M])
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = BASE_TICKS
	_game.free()
	quit(_test.verdict())


# A place well outside what was drawn, on the far side of it from the machine.
func _beside(d: Dictionary, from: Vector3) -> Vector3:
	var centre: Vector3 = d["centre"]
	if String(d["form"]) == "lane":
		var dir: Vector3 = d["dir"]
		return centre + dir * float(d["length"]) * 0.5 + Vector3(-dir.z, 0.0, dir.x) * (float(d["half_width"]) + BESIDE_M)
	var out := (centre - from).slide(Vector3.UP)
	return centre + (out.normalized() if out.length() > 0.1 else Vector3.RIGHT) * (float(d["r_out"]) + BESIDE_M)


func _struck() -> bool:
	return _facts.any(func(fact: Dictionary) -> bool: return fact["phase"] == "strike")


# Hits on the ball from the moment it left until the blow is over, or -1 when the kind never struck.
func _hits_beside(kind: String) -> int:
	_facts.clear()
	_hits.clear()
	var enemy = _spawn(kind)
	for unit in get_nodes_in_group("enemy"):
		unit.hp = 1.0e6
		if unit.has_signal("hit_player"):
			unit.hit_player.connect(_on_hit)
	enemy.attack_phase.connect(_on_facts)
	if enemy is Counter:
		enemy.prime_attack()
	var spot := Vector3.INF
	var left := roundi(BESIDE_S / _tick)
	for f in FRAME_LIMIT:
		if spot != Vector3.INF:
			_game.player.reset_to(spot)
			left -= int(_struck())
			if left < 0 or not is_instance_valid(enemy):
				break
		elif f % 60 == 59:
			_game.player.reset_to(_ball_at)
		await physics_frame
		if spot == Vector3.INF and not _facts.is_empty():
			var fact: Dictionary = _facts.back()
			if fact["phase"] == "windup" and bool(fact["committed"]):
				var at := _beside(fact["geometry"], enemy.global_position)
				spot = _game.ctx.terrain.drop_point(at.x, at.z, 1.05)
	var hits := _hits.size() if _struck() else -1
	_clear_field()
	await physics_frame
	return hits
