# smoke: fixed-fps=60 timeout=300s (four wins, each with the hull at another place, and up to 16 starts in each)
extends "res://tests/gate_seen_test.gd"

# Brindle's hull stays where the fight left it, so his win's two gates have to do with it at any place round the bowl.
# From sixteen starts at 30 m/s, across the bowl from 12 m out and round it from 24 m out, a ball that steers for a
# gate gets one, and the first gate it rolls through has its bar up: one that rises so near that a fast ball is
# through before it opens sends the ball round again. --hull=<n> rides that place alone.

const HULLS := 4
const HULL_CLEAR_M := 9.0


func _run() -> void:
	_t = T.new("bowl_win_gates_test")
	var only := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hull="):
			only = int(arg.trim_prefix("--hull="))
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	await _frames(2)
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(3)
	for hull in HULLS:
		if only < 0 or only == hull:
			await _round(hull)
	_t.check("a ball that steers for a gate never rolls through one that is still shut", _met_shut.is_empty(),
		"%d starts: %s" % [_met_shut.size(), "; ".join(_met_shut)])
	quit(_t.verdict())


func _round(hull: int) -> void:
	# Between the headings and off each other's quarter, so that the hull stands on, beside and off the starts.
	var arena = await _slag_bowl(TAU * (hull / float(HULLS) + hull / 16.0))
	if not is_instance_valid(arena):
		return
	var centre: Vector3 = arena.global_position
	var took: Array[String] = []
	for ring: float in BOWL_RINGS:
		for k in BOWL_HEADINGS:
			var angle := TAU * float(k) / BOWL_HEADINGS
			var at: Vector3 = arena.point_at(angle, ring)
			if Vector2(at.x - _game.boss.ship.global_position.x, at.z - _game.boss.ship.global_position.z).length() < HULL_CLEAR_M:
				continue
			var heading: Vector3 = Vector3(-sin(angle), 0.0, cos(angle)) if ring > BOWL_RINGS[0] else (centre - at) * Vector3(1.0, 0.0, 1.0)
			var s: float = await _bowl_case("hull %d, start %.0f m out at %.0f deg" % [hull, ring, rad_to_deg(angle)], arena, at, heading.normalized(), true)
			took.append("%.2f" % s if s >= 0.0 else "-")
	_row("hull %d: win to take [%s] s" % [hull, ", ".join(PackedStringArray(took))])
