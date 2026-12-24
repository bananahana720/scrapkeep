extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-slab -> [no place on the first three floors is left alone for long]

# How long a ball can stand still on the first three floors of the Waking before something comes for it: in the middle,
# on the ring of the plates and at the rim, forty seconds each. On the third floor the broom passing over it counts.
# Evidence limit: a ball that does nothing. An open floor is left out: it calls with its bell and its lit rings.

const QUIET := 10.0
const STANDS := 40

var last := 0.0
var longest := 0.0
var came := 0


func _judge() -> void:
	game.events.boss_attack_telegraphed.connect(func(_id: String, _seconds: float) -> void: _came())
	var quiet: Array[String] = []
	for floor_number: int in [1, 2, 3]:
		for place: Array in [["the middle", 0.0], ["the ring", 18.0], ["the rim", 31.0]]:
			boss.exit_arena()
			game.flow.in_arena = true
			boss.enter_arena(Vector3.ZERO)
			boss.jump_to_phase(floor_number)
			f = boss.floors
			for i in 3 * Engine.physics_ticks_per_second:
				await physics_frame
			var deck: Vector3 = boss.arena_center() + Vector3.RIGHT * place[1]
			ball.reset_to(Vector3(deck.x, boss.ground_height_at(deck) + 1.05, deck.z), Vector3.ZERO)
			hands.hold = {}
			came = 0
			longest = 0.0
			last = boss.clock
			var side := 0.0
			for i in STANDS * Engine.physics_ticks_per_second:
				if T.plant_active("--plant-no-slab"):
					f.stray = -INF
				await physics_frame
				if floor_number == 3:
					var here := _rel() * Vector3(1, 0, 1)
					var now := angle_difference(f.broom, atan2(here.x, here.z))
					if side * now < 0.0 and absf(now) < 0.5 and here.length() > Floors.BROOM_IN and here.length() < Floors.BROOM_OUT:
						_came()
					side = now
			longest = maxf(longest, boss.clock - last)
			print("quiet: floor %d, %s: %d blows in %d s, longest without one %.1f s" % [floor_number, place[0], came, STANDS, longest])
			if longest > QUIET:
				quiet.append("floor %d, %s: %.1f s" % [floor_number, place[0], longest])
	t.check("no place on the first three floors is left alone for long", quiet.is_empty(), "; ".join(quiet))


func _came() -> void:
	came += 1
	longest = maxf(longest, boss.clock - last)
	last = boss.clock
