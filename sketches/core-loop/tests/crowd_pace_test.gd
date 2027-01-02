extends SceneTree
# guards: src/core/crowd_pace.gd src/ui/hud.gd _process
# smoke: solo fixed-fps=125

# From the ninth machine on the instruments are drawn anew less often, so that the picture comes sooner. With eight they
# follow every picture, and only the words and the tools are read less often. The rules of the fight change with neither.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CrowdPace := preload("res://src/core/crowd_pace.gd")
const T := preload("res://tests/support/t.gd")

const PICTURES := 60
# One picture at the pace this test is run at, and the shortest wait between two readings of the tools.
const PICTURE_S := 0.008
const READ_WAIT_S := 0.028

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration")

var _t := T.new("crowd_pace_test")
var _game: Variant
var _reads := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.world.director.paused = true
	for i in 30:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var home: Vector3 = _game.player.ball_position()
	_fill(home, CrowdPace.FROM)
	var small := await _refreshes(CrowdPace.FROM)
	_t.check("with fewer the instruments follow every picture", small == PICTURES, "%d of %d" % [small, PICTURES])
	var most := floori(PICTURES / ceilf(READ_WAIT_S / PICTURE_S)) + 1
	_t.check("but the tools are read no more often than in a crowd", _reads * 2 >= most and _reads <= most, "%d of %d, at most %d" % [_reads, PICTURES, most])
	_fill(home, CrowdPace.FROM + 1)
	var more := await _refreshes(CrowdPace.HORDE_FROM)
	_t.check("with %d they wait for every second picture at least" % (CrowdPace.FROM + 1), more > 0 and more * 2 <= PICTURES, "%d of %d" % [more, PICTURES])
	_t.check("the rules of a horde do not begin there", not _game.combat.horde_active() and not root.get_meta("horde_active", true))
	_game.free()
	quit(_t.verdict())


func _fill(home: Vector3, count: int) -> void:
	while _game.combat.spatial_hash.size() < count:
		var way := Vector3.FORWARD.rotated(Vector3.UP, _game.combat.spatial_hash.size() * 0.6)
		_game.combat.spawn_enemy("chaser", home + way * 20.0)


# The park sends some of its own meanwhile: those beyond `most` go again.
func _refreshes(most: int) -> int:
	var n := 0
	_reads = 0
	for i in PICTURES + 10:
		# They tell the reticle each time how full it is: a wrong answer stays until they next come round.
		var full := most > CrowdPace.FROM
		_game.hud.reticle.horde_active = not full
		# A reading gives the tools their colour back.
		_game.hud.ability_bar.tint = Color.TRANSPARENT
		await process_frame
		var about: Array = _game.combat.spatial_hash.all()
		for enemy: Node in about.slice(most):
			_game.combat.spatial_hash.remove(enemy)
			enemy.queue_free()
		if i < 10:
			continue
		n += int(_game.hud.reticle.horde_active == full)
		_reads += int(_game.hud.ability_bar.tint != Color.TRANSPARENT)
	return n
