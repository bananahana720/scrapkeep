extends SceneTree
# Start:  godot --headless --audio-driver Dummy --path sketches/core-loop -s res://tools/brindle_follow_up.gd   (on the Mac through macrun)
# Plays Brindle's phase 3 for 60 s of fight time in twelve ways: ball still, circling or turning back, at 20, 30, 40 and 47 m from the middle.
# Prints one HOOK line per way: all charges, how many of them were cued follow-ups, first charges that ended on the floor, hits.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
var g
var b
var hits := 0
var tick_s := 1.0 / Engine.physics_ticks_per_second

func _initialize() -> void:
	g = Game.new()
	g.test_mode = true
	root.add_child(g)
	_run()

func _run() -> void:
	while g.flow == null:
		await physics_frame
	await physics_frame
	g.player.source = Intent.Scripted.new()
	Harness.start_run(g)
	g.run.max_hp = 1.0e6
	g.run.hp = 1.0e6
	g.ctx.events.player_hit.connect(func(_a, s): hits += int(String(s) == "brindle_charge"))
	for way in ["still", "circle", "dodge"]:
		for radius in [20.0, 30.0, 40.0, 47.0]:
			_ride(way, radius)
	g.free()
	quit(0)

# A lane that ends in the wall is drawn CHARGE_REACH + LIP_REACH longer than the run itself.
func _into_wall(h) -> bool:
	var run: float = (h.live_seconds - 0.2) * Rules.CHARGE_SPEED
	return h.length - Requisition.HULL.z * 0.5 - run > 1.0

func _ride(way: String, radius: float) -> void:
	Harness.enter(g, Vector3.RIGHT * 18.0)
	b = g.boss
	b.set_physics_process(false)
	b.jump_to_phase(3)
	var seen := {}
	var short_run := 0
	var cued := 0
	var before := hits
	var angle := 0.7
	var dir := 1.0
	var turned := {}
	for i in roundi(60.0 / tick_s):
		if b.phase != 3 or b.state != b.FIGHT:
			Harness.enter(g, Vector3.RIGHT * 18.0)
			b = g.boss
			b.set_physics_process(false)
			b.jump_to_phase(3)
		if way != "still":
			angle += dir * 14.0 / radius * tick_s
		Harness.put_ball(g, b.arena.point_at(angle, radius, 1.0))
		g.player.state.velocity = Vector3.ZERO if way == "still" else b.arena.tangent(angle) * 14.0 * dir
		g.run.advance(tick_s)
		g.run.heal(1000.0)
		for h in b.hazards:
			if not is_instance_valid(h) or h.attack_id != "charge" or h.is_done():
				continue
			var id: int = h.get_instance_id()
			if not seen.has(id):
				seen[id] = true
				cued += int(h.cued)
			if way == "dodge" and not h.aiming() and not turned.has(id):
				turned[id] = true
				dir = -dir
			if h.is_live() and not seen.has("live%d" % id):
				seen["live%d" % id] = true
				short_run += int(not h.cued and not _into_wall(h))
		b.advance(tick_s)
	var all := 0
	for k in seen:
		all += int(k is int)
	print("HOOK %s r=%.0f: %d charges, %d of them cued follow-ups, %d first charges that end on the floor, %d hits" % [way, radius, all, cued, short_run, hits - before])
