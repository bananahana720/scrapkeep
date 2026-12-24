extends SceneTree

# smoke: fixed-fps=60
# PLANT --plant-blind -> [the four count]
# The limit on the crowd round a beacon in the real game: the world tells the director who counts, and four groups that
# never come any nearer do not keep the beacon from filling.
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Rows := preload("res://src/world/beacon_crowd_rows.gd")
const HZ := 60
const BEHIND_M := 95.0

var _t := T.new("beacon_crowd_live_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = HZ
	ParkDefs.reset(ParkDefs.PARKS, true)
	var row: Dictionary = ParkDefs.ALL.filter(func(def: Dictionary) -> bool: return Rows.ROWS.has(def.map))[0]
	var g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	while g.flow == null:
		await physics_frame
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.flow.enter_stage(row.stage, Vector3.ZERO, false)
	for _i in 10:
		await physics_frame
	g.run.set_max_hp(99999.0)
	var d = g.world.director
	if "--plant-blind" in OS.get_cmdline_user_args():
		d.beacon_crowd = {}
	var c: Vector2 = g.ctx.terrain.map().beacon
	g.player.reset_to(Vector3(c.x, g.ctx.terrain.height(c.x, c.y) + 1.2, c.y))
	var groups: int = Rows.row(row.map).groups
	for i in groups:
		_stand(g, "chaser", c + Vector2(0.0, -BEHIND_M).rotated(0.12 * (i - 1.5)), 900 + i)
	_stand(g, "lobber", c + Vector2(0.0, -BEHIND_M).rotated(0.6), 990)
	var secs := 0.0
	var most := 0
	while secs < 5.0 or (g.flow.state_name() in ["stage", "beacon"] and secs < row.beacon_seconds + 8.0):
		await physics_frame
		g.run.heal(g.run.max_hp)
		secs += 1.0 / HZ
		if g.flow.state_name() == "beacon":
			most = maxi(most, d.yard_packs.filter(func(seq: int) -> bool: return seq >= 900 and seq < 990).size())
			if d.yard_packs.has(990):
				most = -999
	_t.check("the four count", most == groups, "%d" % most)
	_t.check("the beacon fills all the same", g.flow.state_name() not in ["stage", "beacon"], "%s after %.1f s" % [g.flow.state_name(), secs])
	ParkDefs.reset()
	g.queue_free()
	for _i in 3:
		await process_frame
	quit(_t.verdict())


# A machine that stays where it is, as one of a pack.
func _stand(g, kind: String, at: Vector2, seq: int) -> void:
	var unit: Node3D = g.ctx.spawner.spawn_enemy(kind, Vector3(at.x, g.ctx.terrain.height(at.x, at.y) + 1.5, at.y))
	unit.set_meta("pack_seq", seq)
	unit.process_mode = Node.PROCESS_MODE_DISABLED
