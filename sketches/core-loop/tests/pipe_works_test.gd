# smoke: solo timeout=600s (about 20 drives of the Dam's powerhouse from the canal's lip)
extends SceneTree

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const Lines := preload("res://tools/support/powerhouse_lines.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's powerhouse (park_dam.json pipe_rows), driven by keyboard lines from the canal's lip
# (tools/support/powerhouse_lines.gd). Each promise is checked and then shown to fail with its
# mechanism taken away:
#  - two ways, one landing: over the roof and through the hall both leave by the west side and reach
#    the Warden; planted, a way-in door that will not break keeps the ball from the hall's exit;
#  - an overshoot of the landing is turned back toward the fight; planted, without the banked wall
#    it runs on west;
#  - the roof grate gives way under a jump and a slam and holds under a ball that only rolls over it;
#    planted, a grate that asks no weight breaks under the rolling ball;
#  - the high road is reached from the crest and leaves higher than the roof way; planted, without
#    its kick the same keys stay low;
#  - skill pays: holding forward only is the slowest way out, and a boost, the grate and the high
#    road each leave faster;
#  - the roof's water takes a ball on the roof and leaves one on the yard floor below it alone;
#  - the ball is never hidden: every face of the building carries the see-through cut; planted, a
#    plain mesh does not.
# The harpoon also cannot take the gantry's hook, which no line may hang from.

## The roof stands at 20; a way out below this left by the hall's door.
const HALL_EXIT_Y := 16.0
## Both ways come down and roll on at the Warden at least this fast.
const ROLL_MPS := 25.0
## The hall's last door throws the ball out at least this fast.
const HALL_MPS := 50.0
## What a skilled way out adds over holding forward.
const PAYS_MPS := 3.0
## How far west an overshoot may run before the wall has turned it.
const TURNED_X := -30.0
## The same spot by the hall's east wall, on the roof's water and on the yard floor under it.
const ON_ROOF := Vector3(146.0, 21.0, 498.0)
const IN_YARD := Vector3(146.0, 1.4, 498.0)

var _t := T.new("pipe_works_test")
var _game: Node
var _park: Dictionary
var _lines: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = await Drive.boot(self)
	_park = _game.ctx.terrain.map().park
	_lines = Lines.all()
	for row: Dictionary in _park["pipe_rows"]:
		_t.eq("row %s is accepted" % row["id"], PipeWorks.validate_row(row), "")
	_t.eq("a ball on the roof is in the roof's water", _game.world.pipe_works.channel_under(ON_ROOF), "spill_chute")
	_t.eq("a ball in the yard under the roof's edge is in no water", _game.world.pipe_works.channel_under(IN_YARD), "")
	var over: Dictionary = await _drive("over -3 v19")
	await _two_ways(over)
	await _overshoot()
	await _grate(over)
	await _high_road(over)
	await _skill_pays(over)
	_ball_in_sight()
	var hook: CollisionObject3D = _game.world.pipe_works.crane("gantry").hook
	_t.check("the harpoon cannot take the crane's hook", hook.collision_layer == 0
		and not hook.is_in_group(Augments.ANCHOR_GROUP) and not hook.is_in_group(Augments.WORLD_ANCHOR_GROUP))
	quit(_t.verdict())


func _drive(name: String) -> Dictionary:
	var d: Dictionary = await Drive.drive(self, _game, _lines[name])
	print(Drive.describe(name, d))
	return d


func _two_ways(over: Dictionary) -> void:
	var through: Dictionary = await _drive("through -3 v19")
	_t.check("over leaves by the roof", over.exit_mps > 0.0 and over.exit_y >= HALL_EXIT_Y, "y %.0f" % over.exit_y)
	_t.check("through leaves by the hall door", through.exit_mps > 0.0 and through.exit_y < HALL_EXIT_Y,
		"%.0f m/s at y %.0f" % [through.exit_mps, through.exit_y])
	for way: Array in [["over", over], ["through", through]]:
		_t.check("%s comes down and rolls on at the Warden" % way[0],
			way[1].warden_s > 0.0 and way[1].roll_mps >= ROLL_MPS,
			"%.1f s, rolling %.0f m/s" % [way[1].warden_s, way[1].roll_mps])
	_t.check("the hall's door throws the ball out fast", through.exit_mps >= HALL_MPS, "%.0f m/s" % through.exit_mps)
	var door := _row("destructible_rows", "hall_door_west")
	door["drop_mps"] = 999.0
	var shut: Dictionary = await _drive("through -3 v19")
	_t.check("planted: a door that will not break keeps the ball from the hall's exit",
		shut.exit_mps == 0.0 or shut.exit_y >= HALL_EXIT_Y, "%.0f m/s at y %.0f" % [shut.exit_mps, shut.exit_y])
	door.erase("drop_mps")


func _overshoot() -> void:
	var turned: float = await _westmost()
	var rows: Array = _park["pipe_rows"]
	_park["pipe_rows"] = rows.filter(func(r): return r["id"] != "return_wall")
	var bare: float = await _westmost()
	_park["pipe_rows"] = rows
	_t.check("an overshoot is turned back", turned > TURNED_X, "westmost x %.0f" % turned)
	_t.check("planted: without the banked wall it runs on", bare <= TURNED_X, "westmost x %.0f" % bare)


## A ball thrown far too fast down the landing, left alone: how far west it gets in six seconds.
func _westmost() -> float:
	_game.world.rebuild_pipe_works()
	for i in 3:
		await physics_frame
	var from := Vector3(40.0, 2.0, 563.0)
	_game.player.source.hold = {}
	_game.player.reset_to(from, Vector3(-55.0, 0.0, 9.0))
	var west := from.x
	for i in 6 * Engine.physics_ticks_per_second:
		await physics_frame
		west = minf(west, _game.player.shown_position().x)
	return west


func _grate(over: Dictionary) -> void:
	var broke: Dictionary = await _drive("skill grate")
	_t.eq("a jump and a slam break the grate", _game.ctx.destructibles.state_of("powerhouse_grate"), "shattered")
	_t.check("it drops into the hall and out", broke.exit_mps > 0.0 and broke.exit_y < HALL_EXIT_Y,
		"%.0f m/s at y %.0f" % [broke.exit_mps, broke.exit_y])
	_t.check("the grate pays over holding forward", broke.exit_mps >= over.exit_mps + PAYS_MPS,
		"%.0f against %.0f" % [broke.exit_mps, over.exit_mps])
	await _roll_over_grate()
	_t.eq("a ball only rolling over leaves it whole", _game.ctx.destructibles.state_of("powerhouse_grate"), "intact")
	var row := _row("destructible_rows", "powerhouse_grate")
	var weight: float = row["drop_mps"]
	row.erase("drop_mps")
	await _roll_over_grate()
	_t.eq("planted: a grate that asks no weight breaks under it",
		_game.ctx.destructibles.state_of("powerhouse_grate"), "shattered")
	row["drop_mps"] = weight


func _roll_over_grate() -> void:
	_game.world.rebuild_pipe_works()
	_game.world.rebuild_destructibles()
	for i in 3:
		await physics_frame
	var at: Array = _row("destructible_rows", "powerhouse_grate")["at"]
	_game.player.source.hold = {}
	_game.player.reset_to(Vector3(float(at[0]), 21.05, float(at[2]) - 12.0), Vector3(0.0, 0.0, 14.0))
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame


func _high_road(over: Dictionary) -> void:
	var high: Dictionary = await _drive("skill high")
	_t.check("the high road leaves higher than the roof way", high.exit_y >= over.exit_y + 6.0,
		"y %.0f against %.0f" % [high.exit_y, over.exit_y])
	_t.check("the high road pays over holding forward", high.exit_mps >= over.exit_mps + PAYS_MPS,
		"%.0f against %.0f" % [high.exit_mps, over.exit_mps])
	var rows: Array = _park["pipe_rows"]
	_park["pipe_rows"] = rows.filter(func(r): return r["id"] != "high_kick")
	var low: Dictionary = await _drive("skill high")
	_park["pipe_rows"] = rows
	_t.check("planted: without its kick the same keys stay low", low.exit_y < over.exit_y + 6.0, "y %.0f" % low.exit_y)


func _skill_pays(over: Dictionary) -> void:
	var boosted: Dictionary = await _drive("skill boost")
	_t.check("a boost on the bend pays over holding forward", boosted.exit_mps >= over.exit_mps + PAYS_MPS,
		"%.0f against %.0f" % [boosted.exit_mps, over.exit_mps])
	var unboosted: Dictionary = await _drive("over -3 v19")
	_t.check("planted: the same keys without the boost do not pay", unboosted.exit_mps < over.exit_mps + PAYS_MPS,
		"%.0f against %.0f" % [unboosted.exit_mps, over.exit_mps])


## Names of solid-coloured meshes under `from` that would hide the ball.
func _unmarked(from: Node) -> Array[String]:
	var out: Array[String] = []
	for view: MeshInstance3D in from.find_children("*", "MeshInstance3D", true, false):
		var paint := view.material_override as StandardMaterial3D
		if paint != null and paint.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			out.append(str(view.get_parent().name))
	return out


func _ball_in_sight() -> void:
	var bare := _unmarked(_game.world.pipe_works)
	_t.check("every face of the building cuts away between eye and ball", bare.is_empty(), ", ".join(bare.slice(0, 5)))
	var plain := Node3D.new()
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	view.material_override = StandardMaterial3D.new()
	plain.add_child(view)
	_t.check("planted: a plain mesh does not", not _unmarked(plain).is_empty())
	plain.free()


func _row(table: String, id: String) -> Dictionary:
	for row: Dictionary in _park[table]:
		if row["id"] == id:
			return row
	return {}
