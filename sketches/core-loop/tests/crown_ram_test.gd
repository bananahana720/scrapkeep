# smoke: solo fixed-fps=90 timeout=330s
# PLANT --plant-costly-ram -> [the ball keeps nine tenths of its speed]
extends "res://tests/warden_fall_clear_test.gd"

# The ram on the Crown's Warden where he lies, with the whole game, his real picture and solid body, and a ball that
# rolls by itself. The first ram of a fall answers in the same instant: his light is out, sparks fly away from the ball,
# and the ball bounces off with at least nine tenths of its speed 0.2 s later. It takes no piece and no health.

const RUN_UP_M := 13.0
const KEEPS := 0.9
const AFTER_S := 0.2
const DARK_BY_S := 0.35


func _init() -> void:
	_t = T.new("crown_ram_test")


func _run() -> void:
	_query.shape = _probe
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_ball_m = _game.player.tuning.RADIUS
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	var rams := 0
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_game.flow.enter_stage(CROWN, Vector3.ZERO, false)
		for i in 10:
			await physics_frame
		var warden = _game.flow.warden
		var field = _game.world.strike_field()
		for i in hz * 8:
			if field.relay != null:
				break
			_game.player.reset_to(_on_ground(Vector3(0, 0, 415)), Vector3.BACK)
			await physics_frame
		if not _t.check("the fight begins at %d Hz" % hz, field.relay != null and is_instance_valid(warden)):
			break
		if T.plant_active("--plant-costly-ram"):
			for link in field.relay.rammed.get_connections():
				field.relay.rammed.disconnect(link.callable)
		for speed: float in SPEEDS:
			rams += int(await _ram(warden, field, speed, hz))
	_t.eq("every fall was rammed", rams, 3 * SPEEDS.size())
	Engine.physics_ticks_per_second = 90
	_game.free()
	quit(_t.verdict())


func _ram(warden, field, speed: float, hz: int) -> bool:
	var label := "%d m/s, %d Hz" % [speed, hz]
	var relay = field.relay
	var mind = warden.mount_driver
	for i in hz * 25:
		if relay.source.is_finite():
			_game.player.reset_to(_on_ground(relay.source), Vector3.BACK)
			if field.carry.seconds_left() > 0.0:
				break
		await physics_frame
	var way: Vector3 = (relay.destination - SPIRE).slide(Vector3.UP).normalized().rotated(Vector3.UP, PI * 0.5)
	for i in hz * 3:
		if mind.phase == "knocked":
			break
		_game.player.reset_to(_on_ground(relay.destination - way * (Relay.FOOT - 3.0)), way * 14.0)
		await physics_frame
	var rest: Vector3 = _game.player.shown_position()
	for i in hz * 3:
		if mind.lies() and mind.phase == "climb":
			break
		_game.player.reset_to(rest)
		await physics_frame
	if not _t.check("he lies there: " + label, mind.lies(), mind.phase):
		return false
	# From the side away from the spire, where nothing else stands.
	var from: Vector3 = _flat(warden.global_position - SPIRE).normalized()
	var start: Vector3 = _flat(warden.global_position) + from * RUN_UP_M
	_t.check("he asks for the ram: " + label, warden.ram_counts())
	var pieces: int = warden.chunks_left()
	var hp: float = warden.hp
	var hurt := []
	var note := func(_amount: float, source: String) -> void: hurt.append(source)
	_game.events.player_hit.connect(note)
	_game.player.reset_to(_on_ground(start), -from * speed)
	var before := speed
	var hit := false
	for i in hz * 3:
		if mind.drained:
			hit = true
			break
		before = _game.player.planar_velocity().length()
		await physics_frame
	var dark: bool = warden.gone_dark()
	var sparks: Array = relay.find_children("Sparks", "CPUParticles3D", true, false) + field.find_children("Sparks", "CPUParticles3D", true, false)
	var spills: bool = sparks.any(func(spray): return spray.emitting and spray.global_basis.z.dot(from) > 0.7)
	for i in roundi(AFTER_S * hz):
		await physics_frame
	var after: float = _game.player.planar_velocity().length()
	var out: float = _game.player.planar_velocity().normalized().dot(from)
	print("RAM %s: %.1f m/s in, %.1f m/s %.1f s later, away from him %.2f" % [label, before, after, AFTER_S, out])
	_t.check("the ram counts: " + label, hit)
	_t.check("his light is out in the same instant: " + label, dark)
	_t.check("and he asks for no second one: " + label, not warden.ram_counts())
	_t.check("sparks fly away from the ball: " + label, spills, str(sparks.size()))
	_t.check("the ball keeps nine tenths of its speed: " + label, after >= before * KEEPS, "%.1f of %.1f" % [after, before])
	_t.check("it takes no piece and no health: " + label, warden.chunks_left() == pieces and warden.hp == hp and hurt.is_empty(),
		"%d of %d pieces, %.0f of %.0f, %s" % [warden.chunks_left(), pieces, warden.hp, hp, hurt])
	for i in roundi((DARK_BY_S - AFTER_S) * hz) + 1:
		await physics_frame
	_t.check("and his light stays out: " + label, warden.gone_dark() and not warden.get_node("CoreDischarge").visible)
	_game.events.player_hit.disconnect(note)
	return hit
