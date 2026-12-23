extends "res://tests/harpoon_line_test.gd"

const Grip := preload("res://src/movement/grip.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

# A harpoon smash never does less than a plain straight ram at its speed: from BREAK_SPEED it breaks
# every light machine at any health, and below it the smash has only its own damage.

# A hair over the limit: a haul may lose a little to the ground before it lands.
const SPEEDS := [PlayerBall.BREAK_SPEED + 0.5, 26.0, 30.0]
const UNDER := 18.0
const HEALTH := 1.0e6


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.ctx.spawner
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _sim(0.6)
	_game.run.set_max_hp(99999.0)
	_game.build.dropper.scale = 0.0
	_origin = FLAT_SHELF
	_bus()
	_pilot("sable")
	var kinds := Roster.ROWS.keys()
	kinds.sort()
	var light := 0
	for kind in kinds:
		if kind in Grip.NEVER_FLAIL or String(Roster.ROWS[kind].get("chassis", "")) == "heavy":
			continue
		for speed in SPEEDS:
			var hit := await _smash_into(kind, speed)
			if not hit["light"]:
				break
			light += 1
			_check("%s breaks to a smash at %.1f m/s" % [kind, speed], hit["landed"] and hit["broken"],
				"smash landed %s at %.1f m/s, broken %s" % [hit["landed"], _smash_speed, hit["broken"]])
	_check("light machines were met", light >= SPEEDS.size() * 3, "%d smashes on light machines" % light)
	var slow := await _smash_into("chaser", UNDER)
	_check("a smash under the limit has only its own damage", slow["landed"] and not slow["broken"] and slow["took"] > 0.0,
		"smash landed %s at %.1f m/s, took %.0f, broken %s" % [slow["landed"], _smash_speed, slow["took"], slow["broken"]])
	quit(0 if _failures == 0 else 1)


func _smash_into(kind: String, speed: float) -> Dictionary:
	_clear_field()
	_player.kit.drop_line("reset")
	_player.kit.rewind_left = 0.0
	_player.chain.reset()
	_player.abilities.refill()
	_game.tuning.set_value("harpoon_smash_speed", speed)
	_place(_point(0, 0, 1.4))
	await _sim(0.2)
	var enemy: Node3D = _spawn(kind, _point(0, -22, 1.5))
	await _sim(0.2)
	if not Grip.light(enemy):
		return {"light": false}
	enemy.hp = HEALTH
	_smash_speed = 0.0
	_counts["harpoon_smashed"] = 0
	await _haul(enemy, _point(0, 0, 1.4))
	var broken: bool = not is_instance_valid(enemy) or enemy.is_dead()
	return {"light": true, "landed": _counts["harpoon_smashed"] == 1, "broken": broken,
		"took": HEALTH - enemy.hp if not broken else HEALTH}
