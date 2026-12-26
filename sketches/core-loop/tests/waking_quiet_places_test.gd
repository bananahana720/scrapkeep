extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-slab -> [no place on the first three floors is left alone for long]

# How long a ball can stand still on the first three floors of the Waking before something comes for it: in the middle,
# on the ring of the plates and at the rim, forty seconds each. A warning counts, and so does a hit. On the third floor the broom passing over it counts too.
# No slab of the third floor falls where a strip of the broom is lit.
# Evidence limit: a ball that brakes and stays. One that nobody steers can coast ahead of the broom's arm on the third
# floor, and then up to 12 seconds go by before the arm catches it. An open floor is left out: it calls with its bell and its lit rings.

const QUIET := 10.0
const STANDS := 40

var last := 0.0
var longest := 0.0
var came := 0
var asked := 0
var crossed := 0


func _judge() -> void:
	game.events.boss_attack_telegraphed.connect(func(_id: String, _seconds: float) -> void: _came())
	game.events.player_hit.connect(func(_amount: float, _source: String) -> void: _came())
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
			hands.hold = {"brake_held": true}
			came = 0
			longest = 0.0
			last = boss.clock
			var side := 0.0
			for i in STANDS * Engine.physics_ticks_per_second:
				if T.plant_active("--plant-no-slab"):
					f.stray = -INF
				await physics_frame
				if floor_number == 3 and f.debris_left > 0.0:
					_ask_strips()
				if floor_number == 3:
					var here := _rel() * Vector3(1, 0, 1)
					var now := angle_difference(f.broom, atan2(here.x, here.z))
					if side * now < 0.0 and absf(now) < 0.5 and here.length() > Floors.BROOM_IN and here.length() < Floors.BROOM_OUT:
						_came()
					side = now
			longest = maxf(longest, boss.clock - last)
			print("quiet: floor %d, %s: %d warnings and blows in %d s, longest without one %.1f s" % [floor_number, place[0], came, STANDS, longest])
			if longest > QUIET:
				quiet.append("floor %d, %s: %.1f s" % [floor_number, place[0], longest])
	print("quiet: slab and strips lit together, asked %d times, %d on the same ground" % [asked, crossed])
	t.check("no slab falls where a strip of the broom is lit", (asked > 100 or T.plant_active("--plant-no-slab")) and crossed == 0, "%d of %d" % [crossed, asked])
	t.check("no place on the first three floors is left alone for long", quiet.is_empty(), "; ".join(quiet))


func _came() -> void:
	came += 1
	longest = maxf(longest, boss.clock - last)
	last = boss.clock


# Eight places on the edge of the slab's mark and its middle, asked of every other mark.
func _ask_strips() -> void:
	var own = boss.blow()
	if own == null:
		return
	asked += 1
	var met := false
	for i in 9:
		var at: Vector3 = own.centre + (Vector3.BACK.rotated(Vector3.UP, i * TAU / 8.0) * (Floors.CLIMB_REACH - 0.1) if i < 8 else Vector3.ZERO)
		at.y = boss.ground_height_at(at) + 1.0
		met = met or boss.active_hazards().any(func(mark) -> bool: return mark != own and mark.contains(at))
	crossed += int(met)
