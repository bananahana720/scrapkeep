extends SceneTree

# PLANT --plant-sunk-cockpit -> [60 Hz the lift holds above both winches with the radiators spread]
# PLANT --plant-lost-marker -> [60 Hz a scratch never draws a false cockpit target]
# PLANT --plant-daylight -> [60 Hz the opening preserves the sky and daylight]
# PLANT --plant-false-crack -> [60 Hz a ram splits the glass on contact without taking a chunk]
# PLANT --plant-stuck-light -> [60 Hz removing the arena restores the stage lights]
# PLANT --plant-cockpit-order -> [1280 wide the objective leaves the plate clear and never orders a cockpit shot]
# PLANT --plant-covered-plate -> [the longest notice leaves the boss plate clear]
# PLANT --plant-covered-kit -> [the kit clears the plate while the objective is hidden]
# PLANT --plant-no-splinters -> [60 Hz the panes burst out at the breaking blow and clear before Furnace]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Icons := preload("res://src/ui/icons.gd")
const Objectives := preload("res://src/core/objectives.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_breach_test")
var _game
var _boss
var _env: Environment
var _fill: DirectionalLight3D
var _stage_ambient: Color
var _stage_fill: Color


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	_boss = _game.boss
	_env = _game.ctx.terrain.environment
	_fill = _game.get_node("SkyFill")
	_stage_ambient = _env.ambient_light_color
	_stage_fill = _fill.light_color
	var motion := MotionPrefs.reduced_motion
	var guard := FlashGuard.on
	Harness.enter(_game, Vector3.FORWARD * 18.0)
	_boss.set_physics_process(false)
	for hz in [60, 90, 120]:
		MotionPrefs.reduced_motion = hz == 90
		FlashGuard.on = hz == 120
		if hz != 60:
			_boss.enter_arena(Vector3.FORWARD * 18.0)
		await _exercise(hz)
	MotionPrefs.reduced_motion = motion
	FlashGuard.on = guard
	_game.queue_free()
	await process_frame
	await physics_frame
	quit(_t.verdict())


func _advance(hz: int, seconds: float) -> void:
	for tick in roundi(hz * seconds):
		_boss.advance(1.0 / hz)
		_boss.ship.step_radiators(1.0 / hz)


func _hit() -> void:
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
	_game.combat.strike(_boss.ship.hull, "ram", 150.0)
	await physics_frame


func _open() -> void:
	_boss.works.score(1, _boss.works.mouth())
	await physics_frame


func _exercise(hz: int) -> void:
	var ship = _boss.ship
	var lift := ship.get_node("Suspension/CockpitLift") as Node3D
	var glass := lift.get_node("PressureGlass") as MeshInstance3D
	var split := lift.get_node("Split") as MeshInstance3D
	var jets := lift.get_node("ReliefJets") as MeshInstance3D
	var panes := lift.get_node("BrokenGlass") as MultiMeshInstance3D
	var left := ship.get_node("Suspension/PortRadiator") as Node3D
	var right := ship.get_node("Suspension/StarboardRadiator") as Node3D
	var day := _env.ambient_light_color
	var fill := _fill.light_color
	var fill_energy := _fill.light_energy
	var seat: Vector3 = ship.cockpit_point()
	var hull: Transform3D = ship.hull.transform
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
	_advance(hz, 1.50)
	var closed := not lift.visible and not left.visible and not right.visible
	await _open()
	_advance(hz, 0.10)
	var rising := lift.position.y < 9.0
	var burst := jets.is_visible_in_tree()
	_advance(hz, 0.65)
	var high := lift.position.y
	var sky := _env.ambient_light_color
	if T.plant_active("--plant-daylight"):
		_fill.light_color = Color.CYAN
	var stable := sky.is_equal_approx(day) and _fill.light_color.is_equal_approx(fill)
	if hz == 60:
		await _check_sightline()
	var unbroken := not split.is_visible_in_tree()
	await _hit()
	if T.plant_active("--plant-false-crack"):
		split.visible = false
	_t.check("%d Hz a ram splits the glass on contact without taking a chunk" % hz,
		unbroken and split.is_visible_in_tree() and _boss.chunk_cracked() and _boss.chunks_left() == 4)
	if hz == 60:
		var shift := absf(_fill.light_energy - fill_energy)
		var glow: float = glass.material_override.emission_energy_multiplier
		FlashGuard.on = true
		_advance(hz, 0.65)
		_t.check("Flash Guard softens the glass without relighting the room", not jets.visible
			and is_zero_approx(shift) and is_equal_approx(_fill.light_energy, fill_energy) and glass.material_override.emission_energy_multiplier < glow)
		FlashGuard.on = false
		_advance(hz, 1.70)
	else:
		_advance(hz, 2.35)
	if T.plant_active("--plant-sunk-cockpit"):
		lift.position.y = 6.1
	_t.check("%d Hz the lift holds above both winches with the radiators spread" % hz,
		closed and rising != MotionPrefs.reduced_motion and high > 9.0 and is_equal_approx(lift.position.y, high)
		and left.visible and right.visible and left.rotation.z > 1.0 and right.rotation.z < -1.0
		and not jets.visible and burst == (not MotionPrefs.reduced_motion and not FlashGuard.on)
		and ship.hull.transform == hull)
	var tracked := true
	for i in roundi(0.8 * hz):
		_advance(hz, 1.0 / hz)
		var targets: Array = _boss.plate_targets()
		if T.plant_active("--plant-lost-marker"):
			targets.append({"what": "cockpit", "at": seat})
		var cargo = _boss.works.nearest(_game.player.shown_position(), 1)
		tracked = tracked and glass.is_visible_in_tree() and (targets.is_empty() if cargo == null else
			targets.size() == 1 and targets[0].what == "magnet" and cargo.global_position.distance_to(targets[0].at) < 0.01)
	_t.check("%d Hz a scratch never draws a false cockpit target" % hz, tracked and glass.scale.y < 0.32)
	_advance(hz, 0.15)
	var parked: Array = []
	var load = _boss.works.nearest(_game.player.shown_position(), 1)
	if load != null:
		parked.append(load.global_position)
	for sweep in _boss.active_hazards():
		if sweep.attack_id.begins_with("crane_"):
			parked.erase(ship.magnets[int(sweep.attack_id.right(1))].global_position)
	var dark: bool = not glass.is_visible_in_tree() and not _boss.plate_reading().open \
		and _boss.plate_targets().map(func(m): return m.at) == parked
	_advance(hz, 0.80)
	_t.check("%d Hz the opening preserves the sky and daylight" % hz,
		stable and dark and not lift.visible and not left.visible and _env.ambient_light_color.is_equal_approx(day) and _fill.light_color.is_equal_approx(fill))
	await _open()
	_advance(hz, 0.75)
	var scar := split.is_visible_in_tree()
	var centre := glass.global_position
	for i in _boss.works.QUOTAS[1] - _boss.works.hits:
		_boss.works.score(_boss.phase, _boss.works.mouth())
	_advance(hz, 1.0 / hz)
	_t.check("%d Hz the next opening carries the crack and goes dark on the breaking blow" % hz,
		scar and not glass.is_visible_in_tree() and not _boss.plate_reading().open and _boss.chunks_left() == 3)
	if T.plant_active("--plant-no-splinters"):
		panes.visible = false
	var ejected := panes.is_visible_in_tree() and centre.distance_to(panes.global_position) < 0.01
	_advance(hz, 0.12)
	var free := panes.is_visible_in_tree() and panes.multimesh.instance_count > 0 \
		and centre.distance_to(panes.global_position) < 0.01 and centre.distance_to(lift.global_position) > 0.5
	_advance(hz, 0.31)
	_t.check("%d Hz the panes burst out at the breaking blow and clear before Furnace" % hz,
		ejected != MotionPrefs.reduced_motion and free == ejected and not panes.is_visible_in_tree())
	_boss.jump_to_phase(2)
	_advance(hz, 0.80)
	_t.check("%d Hz Furnace keeps daylight and all four quench vents are clear" % hz,
		not lift.visible and _fill.light_color.is_equal_approx(fill) and _boss.works.vents.filter(func(v): return v.visible).size() == 4 and _boss.plate_targets().size() == 1)
	_boss.exit_arena()
	if T.plant_active("--plant-stuck-light"):
		_env.ambient_light_color = Color.RED
	_t.check("%d Hz removing the arena restores the stage lights" % hz,
		_env.ambient_light_color.is_equal_approx(_stage_ambient) and _fill.light_color.is_equal_approx(_stage_fill))


func _notice(hud) -> Rect2:
	await process_frame
	await process_frame
	for label in hud.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == hud.toast_on_screen() and label.text != "":
			return label.get_global_rect()
	return Rect2()


func _check_sightline() -> void:
	var hud = _game.hud
	hud.launch_card.hide()
	# This places the words; the boss's arrival card would hold a message back while it speaks.
	_game.presentation.flourish.stop_all()
	hud.clear_toasts()
	hud.confirm_kit("Kit taken", Icons.shape("diamond"), Color.WHITE)
	var kit := await _notice(hud)
	var diamonds: Rect2 = hud.piece_rects().top.back()
	if T.plant_active("--plant-covered-kit"):
		kit.position = diamonds.get_center()
	_t.check("the kit clears the plate while the objective is hidden", hud.kit_confirming() and not hud.objective_rect().has_area()
		and kit.has_area() and not kit.intersects(diamonds), "kit %s against %s" % [kit, diamonds])
	hud.clear_toasts()
	# The longest line a notice can carry, whichever it is today.
	var kinds: Array = hud.toast_kinds()
	kinds.sort_custom(func(a, b): return hud.toast_text(a).length() > hud.toast_text(b).length())
	hud.toast_kind(kinds[0])
	var warning := await _notice(hud)
	if T.plant_active("--plant-covered-plate"):
		warning.position = diamonds.get_center()
	_t.check("the longest notice leaves the boss plate clear", warning.has_area() and not warning.intersects(diamonds),
		"%s %s against %s" % [kinds[0], warning, diamonds])
	hud.clear_toasts()
	for size in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]:
		hud.layout(size)
		var top: Array = hud.piece_rects().top
		var goal: Rect2 = top[0]
		var order: String = Objectives.words(hud.objective_reading().id)
		var plate: Rect2 = top.back()
		if T.plant_active("--plant-cockpit-order"):
			order = "Shoot magnets, then cockpit"
		_t.check("%d wide the objective leaves the plate clear and never orders a cockpit shot" % int(size.x), hud.objective_rect().has_area()
			and order == "Swing loads into the furnace" and not goal.intersects(plate), "%s %s against %s" % [order, goal, plate])
	hud.layout(root.get_visible_rect().size)
