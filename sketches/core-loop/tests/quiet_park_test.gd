# smoke: timeout=120s
# PLANT --plant-near -> [a cache that skips far balls answers as one that looks at every ball]
# PLANT --plant-forget -> [a blink from far before the front to behind it opens the cache]
# PLANT --plant-reach -> [no touch is missed]
# PLANT --plant-paint -> [the lantern shows each state]
# PLANT --plant-rim -> [the lift's rim and needle follow up and down]
extends SceneTree
# guards: src/world/activities.gd _far_from_cache _pass_cache_by _watch_wall
# guards: src/world/boost_lock.gd step
# guards: src/world/shoved.gd _init step
# guards: src/world/bet_crate.gd _sync_state_visuals _paint_lantern _lantern_pulse
# guards: src/world/contraptions.gd _close_rim _needle

# What an empty park leaves out changes no answer: each part is held against one that leaves nothing out, or against the
# sum done here by hand.

const Activities := preload("res://src/world/activities.gd")
const BetCrate := preload("res://src/world/bet_crate.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")
const Shoved := preload("res://src/world/shoved.gd")
const SteamCycle := preload("res://src/world/steam_cycle.gd")
const T := preload("res://tests/support/t.gd")


# As much of the game as the parts under test ask for: it is its own player, run, ground and so on.
class Park extends Object:
	@warning_ignore_start("unused_signal")
	signal world_fact(fact: String, at: Vector3)
	signal verb_failed(verb: String, why: String, at: Vector3)
	signal bet_resolved(id: String, won: bool, stake: int, at: Vector3)
	@warning_ignore_restore("unused_signal")
	var root := Node3D.new()
	var player: Park = self
	var events := self
	var flow := self
	var terrain := self
	var tuning := self
	var stages := self
	var state := self
	var kit := self
	var run := self
	var spawner: Node = null
	var calm := true
	var stage := 1
	var bonus_cores := 0
	var part_on_its_way_s := 0.0
	var sprinting := false
	var ball := Vector3.ZERO
	var velocity := Vector3.ZERO
	var dice := RandomNumberGenerator.new()

	func in_stage() -> bool: return true
	func world_of(_stage: int) -> int: return 1
	func f(_name: String) -> float: return 14.0
	func drop_point(x: float, z: float, up: float) -> Vector3: return Vector3(x, up, z)
	func height(_x: float, _z: float) -> float: return 0.0
	func ball_position() -> Vector3: return ball
	func planar_velocity() -> Vector3: return Vector3(velocity.x, 0.0, velocity.z)
	func add_part(_id: String, _source: String) -> void: pass
	func add_core(_source: String, _at: Vector3) -> void: pass
	func burn_cores() -> void: pass
	func fired(_device: Node) -> void: pass
	func luck(_id: String) -> RandomNumberGenerator: return dice


# Three caches on one spot: for a boost, for a ram, and an open one with its part still there. A wall that would break is
# only counted, so the next ball finds it shut.
class Caches extends Activities:
	var skips := false
	var skipped := 0
	var opened := 0

	func stand(park: Park) -> void:
		ctx = park
		set_physics_process(false)
		for spec: Dictionary in [{"bar": BOOST_BAR, "through": true}, {}, {}]:
			sites.append(_build_site("cracked_cache", Vector2.ZERO, spec))
		sites[2].done = true

	func lay_part() -> void:
		if sites[2].pickup == null:
			sites[2].pickup_taken = false
			var open: Node3D = sites[2]
			_lay_pickup(open, open.to_global(Vector3(0.0, 1.0, -PEDESTAL_BACK)))

	func lock_of() -> BoostLock:
		var first: Node3D = sites[0]
		return first.get(&"lock")

	func look(delta: float) -> Array:
		_physics_process(delta)
		var first: Node3D = sites[0]
		var lock := lock_of()
		var walls: Dictionary = first.get(&"gate_layers")
		return [opened, int(lock.swinging()), int(sites[2].pickup == null), lock.armed(), lock.counts(), first.get(&"gate_down"), walls.size()]

	func _far_from_cache(s: Node3D, ball: Vector3) -> bool:
		var far := skips and super(s, ball)
		skipped += int(far)
		return far

	func _break_wall(_s: Node3D) -> void:
		opened += 1

	func _paid(_s: Node3D, part: String) -> String:
		return part

	func pay_scrap(_s: Node3D, _at: Vector3) -> void:
		pass


var _t := T.new("quiet_park_test")
var _dice := RandomNumberGenerator.new()
var _dt := 1.0 / Engine.physics_ticks_per_second


func _initialize() -> void:
	PlantLines.lay({
		"--plant-near": ["res://src/world/activities.gd", "FAR_M + velocity.length() * FAR_S", "2.0"],
		"--plant-forget": ["res://src/world/activities.gd", "		s.was_ahead = s.to_local(s.far_ball).z - front_z\n", ""],
		"--plant-reach": ["res://src/world/shoved.gd", "_reach_m * _reach_m", "_reach_m * _reach_m * 0.25"],
		"--plant-paint": ["res://src/world/bet_crate.gd", "if st != _lamp_state:", "if _lamp_state == \"\":"],
		"--plant-rim": ["res://src/world/contraptions.gd", "if shut == l[\"shut\"]:", "if shut <= l[\"shut\"]:"],
	})
	_run.call_deferred()


func _run() -> void:
	_dice.seed = 7
	var park := Park.new()
	park.dice.seed = 7
	root.add_child(park.root)
	_caches(park)
	_shoves()
	_lantern(park)
	_lift()
	park.root.free()
	park.free()
	quit(_t.verdict())


func _caches(park: Park) -> void:
	var both: Array[Caches] = [Caches.new(), Caches.new()]
	for one in both:
		root.add_child(one)
		one.stand(park)
	both[0].skips = true
	# A planted fault loads the script again, so its own types are not named here.
	var site: Node3D = both[0].sites[0]
	var wrong := []
	var seen := [0, 0, 0]
	var unheard := 0
	for i in 500:
		# From anywhere round the bound, most of them at the cache, and some put down right at it.
		var speed: float = [0.0, 4.0, 14.0, 30.0, 60.0, 120.0][i % 6]
		var away := (Activities.FAR_M + speed * Activities.FAR_S) * _dice.randf_range(0.3, 1.3) if i % 4 != 0 else _dice.randf_range(0.0, 12.0)
		var side := _dice.randf() * TAU if i % 5 == 0 else _dice.randf_range(-0.3, 0.3) + PI * float(i % 3 == 0)
		var from := site.to_global(Vector3.BACK.rotated(Vector3.UP, side) * away) + Vector3.UP * _dice.randf_range(0.5, 9.0)
		park.velocity = from.direction_to(site.to_global(Vector3(_dice.randf_range(-8.0, 8.0), 1.0, -4.0))) * speed
		park.sprinting = i % 7 == 0
		var boost_at := _dice.randi_range(0, 90)
		for one in both:
			one.lay_part()
			# It comes from far off, beside the lane. No blink is as long as from a cache to the bound.
			park.ball = site.to_global(Vector3(300.0, 0.0, 300.0 if i % 8 == 0 else -300.0))
			var _came := one.look(_dt)
		park.ball = from
		for tick in mini(120, int((away + 20.0) / maxf(speed, 8.0) / _dt)):
			var quick := both[0].look(_dt)
			var full := both[1].look(_dt)
			if quick != full:
				wrong.append("%s at %.0f m/s: %s, not %s" % [site.to_local(park.ball), speed, quick, full])
			for k in 3:
				seen[k] = maxi(seen[k], full[k])
			if tick == boost_at:
				for one in both:
					one.lock_of().boost()
				unheard += int(both[0].lock_of().asks(park.ball, park.velocity) and not both[0].lock_of().armed())
			park.ball += park.velocity * _dt
	var _ok1 := _t.check("a cache that skips far balls answers as one that looks at every ball", wrong.is_empty(), "%d wrong, first %s" % [wrong.size(), wrong.slice(0, 1)])
	var _ok2 := _t.check("balls were skipped, walls opened, locks rattled, parts taken", both[0].skipped > 1000 and seen.min() > 0, "%d skipped, %s" % [both[0].skipped, seen])
	var _ok3 := _t.check("a boost counts wherever the lock asks for it", unheard == 0, "%d did not" % unheard)
	# Asked and boosted, seen on the other side, far off for a while, then in one step behind the front.
	park.sprinting = true
	for row: Array in [[-12.0, 60.0, 1, "before the front to behind it opens the cache"], [10.0, -60.0, 0, "behind the cache to inside it opens nothing"]]:
		var before := 0
		for z: float in [10.0, row[0], row[1], row[1], row[1], -3.0]:
			park.ball = site.to_global(Vector3(0.0, 1.0, z))
			park.velocity = -site.global_basis.z * 5.0
			before = both[0].opened
			var _seen := both[0].look(_dt)
			both[0].lock_of().boost()
		var _ok4 := _t.check("a blink from far %s" % row[3], both[0].lock_of().armed() and both[0].opened - before == row[2], "opened %d" % (both[0].opened - before))
	# Out of reach behind it in the one step after it stood before the front.
	var through: int = both[0].opened
	for z: float in [12.0, 3.0, -60.0]:
		park.ball = site.to_global(Vector3(0.0, 1.0, z))
		through = both[0].opened
		var _seen := both[0].look(_dt)
		both[0].lock_of().boost()
	var _ok5 := _t.check("a jump right through to far behind it opens the cache", both[0].opened - through == 1, "opened %d" % (both[0].opened - through))
	for one in both:
		one.free()


# A fresh crate for each ball: it answers exactly when the ball will be in one of its blocks.
func _shoves() -> void:
	var wrong := []
	var touches := 0
	for i in 20000:
		var turn := _dice.randf() * TAU
		var foot := Vector3(_dice.randf_range(-50.0, 50.0), 0.0, _dice.randf_range(-50.0, 50.0))
		var thing := Shoved.new(foot, turn, BetCrate.BLOCKS, func(_a: Vector3, _b: Vector3) -> bool: return true, func(_x: float, _z: float) -> float: return 0.0)
		var velocity := Vector3.RIGHT.rotated(Vector3.UP, _dice.randf() * TAU) * _dice.randf_range(0.0, 90.0)
		var off := Vector3.RIGHT.rotated(Vector3.UP, _dice.randf() * TAU) * _dice.randf_range(0.0, 3.5) + Vector3.UP * _dice.randf_range(0.5, 6.5)
		var ball := foot + off - velocity * _dt
		var local := off.rotated(Vector3.UP, -turn)
		var gap := INF
		for block: Dictionary in BetCrate.BLOCKS.slice(int(thing.over_lid(ball))):
			var half: Vector2 = block["half"]
			gap = minf(gap, local.distance_to(local.clamp(Vector3(-half.x, block["low"], -half.y), Vector3(half.x, block["high"], half.y))))
		touches += int(gap < 1.0)
		if absf(gap - 1.0) > 0.001 and (thing.step(_dt, ball, velocity) > 0.0) != (gap < 1.0):
			wrong.append("%s off, %.3f m from a block" % [off, gap])
	var _ok6 := _t.check("no touch is missed", wrong.is_empty() and touches > 1000, "%d wrong, %d touches, first %s" % [wrong.size(), touches, wrong.slice(0, 1)])


func _lantern(park: Park) -> void:
	var crate := BetCrate.new()
	root.add_child(crate)
	crate.ctx = park
	crate.system = park
	park.player = null
	crate.build()
	var lamp: ShaderMaterial = (crate.find_child("BetStatusLantern", true, false) as MeshInstance3D).material_override
	# Paint, glow and energy of each state while nothing pulses. A dark lamp may keep any glow.
	var looks := {"armed": [Palette.ARC, Palette.ARC, 1.2], "cooling": [Palette.SAND.darkened(0.25), Palette.AMBER, 0.35], "active": [Palette.AMBER, Palette.AMBER, 2.4],
		"spent_won": [Palette.ARC, Palette.ARC, 0.75], "spent_lost": [Palette.CHARCOAL, null, 0.0]}
	var wrong := []
	var seen := {}
	var calm := MotionPrefs.reduced_motion
	for _turn in 12:
		crate.spent = false
		for step in 130:
			park.bonus_cores = int(step % 20 >= 10)
			if step == 35:
				var _held := crate.fire()
			# Every second tick pulses, so the energy has to come back within a state too.
			MotionPrefs.reduced_motion = step % 2 == 1
			crate.tick(_dt)
			var shown := crate.visual_state()
			var now := [lamp.get_shader_parameter("paint"), lamp.get_shader_parameter("glow"), lamp.get_shader_parameter("energy")]
			seen[shown] = true
			if step % 2 == 1 and (now[0] != looks[shown][0] or looks[shown][1] not in [null, now[1]] or not is_equal_approx(now[2], looks[shown][2])):
				wrong.append("%s: %s" % [shown, now])
	MotionPrefs.reduced_motion = calm
	var _ok7 := _t.check("the lantern shows each state", wrong.is_empty() and seen.size() == looks.size(), "%d wrong, first %s, seen %s" % [wrong.size(), wrong.slice(0, 1), seen.keys()])
	crate.free()


# A ball leaves the plate before it goes up, then twice after.
func _lift() -> void:
	var map := Gorge.new()
	map.contraptions = [{"kind": "lift", "id": "lift", "at": Vector2.ZERO, "radius": 4.5, "rise": 13.0, "charge": 3.2, "offset": 0.0}]
	var works := Contraptions.new()
	root.add_child(works)
	works.setup(map, func(x: float, z: float, _up: float) -> Vector3: return Vector3(x, 0.0, z), 14.0, 26.0)
	var lift: Dictionary = works.lifts[0]
	var cycle: SteamCycle = lift["cycle"]
	var body: Node3D = lift["body"]
	var needle: Node3D = lift["needle"]
	var marks: Array = lift["closers"]
	var wrong := []
	var ends := []
	for rests_s: float in [0.3, 1.0, 1.0]:
		var shut := 0
		var most := 0
		for i in int(6.0 / _dt):
			var ball := Vector3(0.0, body.position.y + 1.5, 0.0) if i * _dt < rests_s else Vector3(40.0, 1.0, 0.0)
			var _facts := works.step(_dt, ball, Vector3.ZERO, null, false)
			var hold := cycle.gauge()
			if cycle.phase in [SteamCycle.CHARGING, SteamCycle.READY]:
				hold = clampf(float(lift["rested"]) / float(lift["weigh"]["rest_s"]), 0.0, 1.0)
			shut = marks.filter(func(mark: Node3D) -> bool: return mark.visible).size()
			most = maxi(most, shut)
			var points: float = needle.rotation.z
			if shut != int(hold * marks.size() + 0.001) or not is_equal_approx(points, lerpf(2.1, -2.1, hold)):
				wrong.append("%.2f s: %d marks, needle %.2f for %.2f" % [i * _dt, shut, points, hold])
		ends.append([most, shut])
	var _ok8 := _t.check("the lift's rim and needle follow up and down", wrong.is_empty() and ends[0][0] in range(1, marks.size()) and ends[1] == [marks.size(), 0] and ends[2] == ends[1],
		"%d wrong, first %s, most and last %s" % [wrong.size(), wrong.slice(0, 1), ends])
	works.free()
