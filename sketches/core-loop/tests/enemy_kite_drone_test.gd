extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")
const HOVER := 6.0

var game
var t := T.new("enemy_kite_drone_test")
var ball := Vector3.ZERO
var facts := []


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	ball = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(ball)


func _spawn(height: float, rest := 0.0):
	var at := Vector3(ball.x + 9.0, 0.0, ball.z + 3.0)
	at.y = game.ctx.terrain.height(at.x, at.z) + height
	var drone = game.combat.spawn_enemy("kite_drone", at)
	drone._strafe = 1.0
	drone._rest = rest
	drone.hp = 100000.0
	facts = []
	drone.attack_phase.connect(func(f: Dictionary): facts.append(f))
	return drone


# Parks the ball each frame until the drone reaches the phase, within a frame budget.
func _until(drone, want: int, budget := 400) -> bool:
	for frame in budget:
		if drone.phase == want:
			return true
		game.player.reset_to(ball)
		await physics_frame
	return drone.phase == want


func _fast_ball(multiple: float) -> void:
	game.player.set_velocity_now(Vector3(multiple * game.player.tuning.f("cruise"), 0.0, 0.0))


# Waits for a live dive that has not landed, with the ball moving at `multiple` of cruise.
func _mid_dive(drone, multiple: float) -> bool:
	for frame in 400:
		if drone.phase == drone.Phase.LIVE and drone._t > 0.2:
			return true
		if multiple > 0.0:
			_fast_ball(multiple)
		await physics_frame
	return false


func _run() -> void:
	await _boot()

	# Hover: from 1 m up it climbs to the ball's height plus HOVER; the settle time is the first frame within 0.5 m.
	var drone = _spawn(1.0, 1000.0)
	var settled := -1
	for frame in 120:
		game.player.reset_to(ball)
		await physics_frame
		if settled < 0 and absf(drone.global_position.y - (ball.y + HOVER)) <= 0.5:
			settled = frame + 1
	var off := absf(drone.global_position.y - (ball.y + HOVER))
	t.check("KD-1 hover", settled >= 0 and settled <= 60 and off <= 1.0, "within 0.5 m of ball.y + %.1f after %d frames (%.2f s); %.3f m off after 120 frames" % [HOVER, settled, settled / 60.0, off])

	# The mark: an INSTANT ring at the ball's x,z (ball parked), then a dive that lands on it.
	game.combat.last_player_hit = {}
	drone._rest = 0.0
	var warned: bool = await _until(drone, drone.Phase.WARN)
	var first: Dictionary = facts[0] if not facts.is_empty() else {}
	var centre: Vector3 = first.get("geometry", {}).get("centre", Vector3(INF, INF, INF))
	var flat := Vector2(centre.x - ball.x, centre.z - ball.z).length()
	t.check("KD-2 mark", warned and first.get("row", "") == "E24" and first.get("phase", "") == "windup" \
		and first["geometry"]["type"] == Threat.Type.INSTANT and flat <= 0.5,
		"first fact %s %s, type %s, ring centre %.3f m from the ball in x,z" % [first.get("row", ""), first.get("phase", ""), first.get("geometry", {}).get("type", -1), flat])
	var dived: bool = await _until(drone, drone.Phase.LIVE)
	await _until(drone, drone.Phase.ROAM)
	var hit: Dictionary = game.combat.last_player_hit
	var struck := false
	for f in facts:
		struck = struck or f["phase"] == "strike"
	t.check("KD-3 dive lands", dived and drone.dives == 1 and hit.get("source", "") == "kite_drone" and struck,
		"dives %d, last_player_hit source '%s', strike fact %s" % [drone.dives, hit.get("source", ""), struck])
	drone.free()

	# A cruise-speed ball meeting the dive bats the drone back up and takes no hit.
	game.combat.last_player_hit = {}
	game.player.reset_to(ball)
	drone = _spawn(HOVER, 0.0)
	var live: bool = await _mid_dive(drone, 1.2)
	_fast_ball(1.2)
	await physics_frame
	var tier_ok: bool = game.player.speed_tier() >= 1
	var live_landed: bool = drone._landed
	game.combat._hit(drone, "ram", 1.0, Vector3.RIGHT, EventKinds.IMPACT["ram"]["knock"], "", "", "ram")
	var batted_now: int = drone.batted
	await physics_frame
	t.check("KD-4 bat", live and tier_ok and not live_landed and batted_now == 1 and drone.phase == drone.Phase.ROAM and game.combat.last_player_hit.is_empty(),
		"live %s, tier ok %s, batted %d, phase %d next tick, hit %s" % [live, tier_ok, batted_now, drone.phase, game.combat.last_player_hit])
	drone.free()

	# A slow ball takes the dive: no bat, the dive completes.
	game.combat.last_player_hit = {}
	game.player.reset_to(ball)
	drone = _spawn(HOVER, 0.0)
	live = await _mid_dive(drone, 0.0)
	_fast_ball(0.5)
	await physics_frame
	var slow_tier: int = game.player.speed_tier()
	game.combat._hit(drone, "ram", 1.0, Vector3.RIGHT, EventKinds.IMPACT["ram"]["knock"], "", "", "ram")
	var still_live: bool = drone.phase == drone.Phase.LIVE
	await _until(drone, drone.Phase.ROAM)
	t.check("KD-5 slow ball", live and slow_tier == 0 and drone.batted == 0 and still_live and drone.dives == 1 and drone._landed,
		"live %s, tier %d, batted %d, still live after the ram %s, landed %s" % [live, slow_tier, drone.batted, still_live, drone._landed])
	drone.free()

	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for swinging in [false, true]:
			await _mark_lasts(hz, swinging)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _flashes() -> int:
	return game.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node is Threat.Flash).size()


# The mark burns until the weight lands. Mark, crack and hit end in one tick, 1.6 s after the first red.
func _mark_lasts(hz: int, swinging: bool) -> void:
	var early := T.plant_active("--plant-early-mark")
	var label := "KD-6 %d Hz, %s" % [hz, "ball on its line in the air" if swinging else "ball on the ground"]
	var kit = game.player.kit
	var at := ball + (Vector3.UP * 9.0 if swinging else Vector3.ZERO)
	game.player.reset_to(at)
	game.player.set_frozen(swinging)
	await _frames(hz)
	var drone = _spawn(at.y - ball.y + HOVER, 1000.0)
	var hit_at := [-1]
	var now := [0]
	drone.hit_player.connect(func(_amount: float, _shove: Vector3): hit_at[0] = now[0])
	await _frames(4)
	drone.next_attack = "dive"
	drone.prime_attack()
	var red_at := -1
	var gone_at := -1
	var crack_at := -1
	var slid_back := false
	var filled := 0.0
	var aerial := false
	var cracks := 0
	for tick in hz * 6:
		now[0] = tick
		game.player.reset_to(at)
		if swinging:
			kit.hooked = true
			kit.gliding = false
			kit.on_body = false
			kit.anchor = at + Vector3.UP * 12.0
			kit.rope = 12.0
		if red_at < 0:
			cracks = _flashes()
		await physics_frame
		var mark = drone.telegraph()
		if mark != null and red_at < 0:
			red_at = tick
			aerial = mark.aerial
		if mark != null:
			if early and drone.phase == drone.Phase.LIVE:
				mark.set_progress(1.0)
			slid_back = slid_back or mark.progress < filled
			filled = mark.progress
		if red_at >= 0 and gone_at < 0 and (mark == null or mark.progress >= 1.0):
			gone_at = tick
		if red_at >= 0 and crack_at < 0 and _flashes() > cracks:
			crack_at = tick
		if red_at >= 0 and drone.phase == drone.Phase.ROAM:
			break
	t.check(label + ": the mark is there until the tick of the hit", hit_at[0] > 0 and gone_at == hit_at[0] and not slid_back and aerial == swinging,
		"red at %d, mark gone at %d, hit at %d, in the air %s, slid back %s" % [red_at, gone_at, hit_at[0], aerial, slid_back])
	t.check(label + ": the crack comes with the hit", crack_at == hit_at[0], "crack at %d, hit at %d" % [crack_at, hit_at[0]])
	t.near(label + ": seconds from the first red to the hit", float(hit_at[0] - red_at) / hz, 1.6, 2.5 / hz)
	kit.hooked = false
	game.player.set_frozen(false)
	drone.free()
	await _frames(hz)
