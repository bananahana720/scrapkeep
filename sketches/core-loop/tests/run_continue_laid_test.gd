extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# What a stage lays along its lines and was not picked up is laid again after Continue, and only once: however often
# the run is continued, the field holds the same pieces worth the same. A save written before this held a second copy
# of each laid gear; it loads with its copies and gets no more.
# On the default table: its maps lay lines with gears, the launch table's lay only trails.
# PLANT --plant-second-copy -> [after Continue 1 the field holds what it held]: such a copy is written into the save before every Continue

var _t := T.new("run_continue_laid_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_laid_test")
	_run.call_deferred()


# Scrap pieces, gears, the cogs the gears hold, and what the save carries beyond what is laid again.
func _field() -> Array:
	var scrap = _c.game.build.scrap
	var saved: Array = scrap.lying().map(func(row): return "%s %s %d %d" % [row[0], row[4], roundi(row[1]), roundi(row[3])])
	saved.sort()
	return [scrap.count(), scrap.cog_count(), scrap.cog_value(), saved]


# The row the old save held for a laid gear.
func _copy_into_save(at: Vector3) -> void:
	_c.change_progress(func(doc):
		var rows: Array = doc.given.kept.get("lying", [])
		rows.append(["cogs", at.x, at.y, at.z, 2])
		doc.given.kept["lying"] = rows)


func _continue(copy_at: Vector3) -> void:
	_c.game.flow.keep_now()
	if T.plant_active("--plant-second-copy"):
		_copy_into_save(copy_at)
	_t.check("Continue goes on", await _c.again())
	await _c.built()


func _run() -> void:
	_c.table = "default"
	await _c.start(1)
	var scrap = _c.game.build.scrap
	var pieces: int = scrap.count()
	var gears: int = scrap.cog_count()
	_t.check("the stage lays scrap and gears", pieces > 0 and gears > 0, "%d pieces, %d gears" % [pieces, gears])

	# Some of a laid line is picked up, a gear among it.
	for at: Vector3 in scrap.resting_places():
		await _c.roll_to(at, 12)
		if scrap.cog_count() < gears and scrap.count() < pieces:
			break
	_t.check("some of what was laid is picked up", scrap.cog_count() < gears and scrap.count() < pieces,
		"%d of %d pieces left, %d of %d gears" % [scrap.count(), pieces, scrap.cog_count(), gears])
	_c.game.player.reset_to(_c.game.ctx.terrain.spawn_point(1) + Vector3.UP * 2.0)
	await _c.ticks(20)

	# And some things fall and are not.
	var places: Array = scrap.resting_places()
	var laid_spot: Vector3 = places[places.size() - 1]
	var aside := laid_spot + Vector3(0.0, 0.0, 40.0)
	scrap.drop(aside, 5, _c.game.build.scrap_rng)
	scrap.drop_cogs(aside, 4)
	await _c.ticks(2)

	var before := _field()
	for n in 3:
		await _continue(laid_spot)
		_t.eq("after Continue %d the field holds what it held" % (n + 1), _field(), before)

	_c.game.flow.keep_now()
	_copy_into_save(laid_spot)
	_t.check("an old save loads", await _c.again())
	await _c.built()
	var old := _field()
	_t.eq("with the second copy it held", [old[0], old[1], old[2]], [before[0], before[1] + 1, before[2] + 2])
	for n in 2:
		await _continue(laid_spot)
		_t.eq("and Continue %d makes no third" % (n + 1), _field(), old)

	_c.close()
	quit(_t.verdict())
