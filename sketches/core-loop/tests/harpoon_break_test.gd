extends "res://tests/harpoon_line_test.gd"

const Grip := preload("res://src/movement/grip.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

# A harpoon smash never does less than a plain straight ram at its speed: from BREAK_SPEED it breaks
# every light machine at any health, and below it the smash has only its own damage.
# A drill crew's plate takes the first full hit whole, so the smash after it is the one that breaks. A
# smash goes past a burrower that is still under the ground.
# PLANT --plant-stands -> [chaser breaks to a smash at 26.0 m/s]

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
			if hit["buried"]:
				_check("%s under the ground is out of reach of a smash at %.1f m/s" % [kind, speed], not hit["landed"] and hit["took"] == 0.0,
					"smash landed %s, took %.0f" % [hit["landed"], hit["took"]])
				continue
			if hit["plated"]:
				_check("%s's plate takes the smash at %.1f m/s" % [kind, speed], hit["popped"] and not hit["first_broke"],
					"plate gone %s, broken %s" % [hit["popped"], hit["first_broke"]])
			_check("%s breaks to a smash at %.1f m/s" % [kind, speed], hit["landed"] and hit["broken"],
				"smash landed %s at %.1f m/s, broken %s" % [hit["landed"], _smash_speed, hit["broken"]])
	_check("light machines were met", light >= SPEEDS.size() * 3, "%d smashes on light machines" % light)
	var slow := await _smash_into("chaser", UNDER)
	_check("a smash under the limit has only its own damage", slow["landed"] and not slow["broken"] and slow["took"] > 0.0,
		"smash landed %s at %.1f m/s, took %.0f, broken %s" % [slow["landed"], _smash_speed, slow["took"], slow["broken"]])
	_clear_field()
	for kind in kinds:
		Roster.ROWS[kind].erase("outlasts_fast_ram")
	print("harpoon_break_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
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
	if "--plant-stands" in OS.get_cmdline_user_args():
		Roster.ROWS[kind]["outlasts_fast_ram"] = true
	var plates := int(enemy.get("plates")) if enemy.get("plates") != null else 0
	var buried: bool = enemy.get("hidden") == true
	var popped := false
	var first_broke := false
	if plates > 0:
		await _haul(enemy, _point(0, 0, 1.4))
		first_broke = _broken(enemy)
		if not first_broke:
			popped = enemy.plates < plates
			enemy.hp = HEALTH
			_place(_point(0, 0, 1.4))
			_player.abilities.refill()
			await _sim(1.2)
	_smash_speed = 0.0
	_counts["harpoon_smashed"] = 0
	if not first_broke:
		await _haul(enemy, _point(0, 0, 1.4))
	var broken := _broken(enemy)
	return {"light": true, "buried": buried, "plated": plates > 0, "popped": popped, "first_broke": first_broke,
		"landed": _counts["harpoon_smashed"] == 1, "broken": broken,
		"took": HEALTH - enemy.hp if not broken else HEALTH}


func _broken(enemy) -> bool:
	return not is_instance_valid(enemy) or enemy.is_dead()
