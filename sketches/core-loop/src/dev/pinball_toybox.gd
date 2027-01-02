extends Node3D

## Playable Pinball Toybox Arena Controller for `src/dev/pinball_toybox.tscn`.
## Wires PlayerBall, ChaseCamera, Bolts, live Chaser squads, two arena flippers, procedural SFX/VFX and a plain-language HUD.

const AppShell := preload("res://src/core/app_shell.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

const PLAYER_SPAWN := Vector3(0.0, 1.2, 28.5)
const ARENA_HALF_W := 28.0
const ARENA_HALF_L := 34.0
# Higher than any toy throws the ball: the flipper tops out at 15 m/s up and a jump adds to it, about 6.6 m in all.
const WALL_HEIGHT := 8.0
const WALL_THICK := 2.4
const RAM_REACH_M := 2.5
const RAM_AGAIN_S := 0.5
const RAM_DAMAGE_PER_MPS := 1.0
const SHOT_COOLDOWN_S := 0.16
const SHOT_SPEED := 86.0
const SHOT_RANGE := 90.0
const SHOT_DAMAGE := 6.0
# Less than a throw: shots push a machine about, only a ram or a toy throws it.
const SHOT_KNOCK := 6.0
const AUDIO_POOL_SIZE := 10

const INITIAL_SQUAD_POSITIONS: Array[Vector3] = [
	Vector3(0.0, 0.0, -1.5),
	Vector3(-3.6, 0.0, 1.8),
	Vector3(3.6, 0.0, 1.8),
	Vector3(-8.5, 0.0, 12.5),
	Vector3(8.5, 0.0, 12.5),
	Vector3(-7.8, 0.0, -12.5),
	Vector3(7.8, 0.0, -12.5),
	Vector3(0.0, 0.0, -15.5),
]

const WAVE_SPAWN_POSITIONS: Array[Vector3] = [
	Vector3(-6.0, 0.0, 9.5),
	Vector3(6.0, 0.0, 9.5),
	Vector3(-3.0, 0.0, -10.5),
	Vector3(3.0, 0.0, -10.5),
]


class FlatTerrainStub:
	extends RefCounted

	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, lift := 1.05) -> Vector3:
		return Vector3(x, lift, z)

	func world() -> int:
		return 1


## Minimal context dictionary discovered by EnemyBase._setup_common so Chasers wake immediately.
var ctx: Dictionary = {"calm": true}
var tuning: Tuning
var events: GameEvents
var terrain: FlatTerrainStub
var player: PlayerBall
var camera: ChaseCamera
var bolts: Bolts

var _flippers: Array[ArenaFlipperToy] = []
var _ram_cd: Dictionary[int, float] = {}
var _enemies: Array[EnemyBase] = []
var _enemies_root: Node3D
var _arena_root: Node3D
var _fx_root: Node3D
var _audio_pool: Array[AudioStreamPlayer3D] = []
var _audio_cursor: int = 0
var _shot_cd: float = 0.0
var _hud_layer: CanvasLayer
var _hud_label: Label
var _hud_visible: bool = true
var _headless: bool = false
var _bootstrapped: bool = false
@export var auto_spawn_squad: bool = true


func _ready() -> void:
	bootstrap()


func bootstrap() -> void:
	if _bootstrapped:
		return
	_bootstrapped = true
	_headless = AppShell.headless() or AudioServer.get_driver_name() == "Dummy"
	Bindings.register_actions()

	events = GameEvents.new()
	events.name = "GameEvents"
	add_child(events)

	tuning = Tuning.new()
	terrain = FlatTerrainStub.new()

	_arena_root = Node3D.new()
	_arena_root.name = "ArenaGeometry"
	add_child(_arena_root)
	_build_pinball_bowl()

	_enemies_root = Node3D.new()
	_enemies_root.name = "Enemies"
	add_child(_enemies_root)

	_fx_root = Node3D.new()
	_fx_root.name = "FxRoot"
	add_child(_fx_root)

	_build_audio_pool()
	_setup_player_and_camera()
	_setup_bolts()
	_setup_flippers()
	_connect_events()
	_build_hud()

	if auto_spawn_squad:
		respawn_squad()
	if not _headless:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func live_enemies() -> Array[EnemyBase]:
	var out: Array[EnemyBase] = []
	for i in _enemies.size():
		if is_instance_valid(_enemies[i]) and not _enemies[i].is_dead():
			out.append(_enemies[i])
	return out


func clear_enemies() -> void:
	for i in _enemies.size():
		if is_instance_valid(_enemies[i]):
			_enemies[i].free()
	_enemies.clear()


func spawn_enemy_at(at: Vector3, hp_scale := 1.0) -> EnemyBase:
	var chaser := Chaser.new()
	chaser.position = Vector3(at.x, maxf(at.y, 1.5), at.z)
	_enemies_root.add_child(chaser)
	chaser.setup(player, terrain, self, func() -> bool: return true, hp_scale, {"run_speed": 4.8})
	chaser.set_lod_tier(EnemyBase.LodTier.NEAR)
	_enemies.append(chaser)
	return chaser


func respawn_squad() -> void:
	clear_enemies()
	for flipper in _flippers:
		flipper.reset_toy()
	for pt in INITIAL_SQUAD_POSITIONS:
		ArenaFlipperToy.drop(spawn_enemy_at(pt))


func spawn_wave() -> void:
	for pt in WAVE_SPAWN_POSITIONS:
		ArenaFlipperToy.drop(spawn_enemy_at(pt))


func reset_ball() -> void:
	if is_instance_valid(player):
		player.reset_to(PLAYER_SPAWN, Vector3.ZERO)
	if is_instance_valid(camera):
		camera.snap(Vector3.FORWARD)


func fire_bolt_from(origin: Vector3, dir: Vector3, damage := SHOT_DAMAGE, extra_bounces := 0) -> Dictionary:
	var norm := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var bolt := {
		"origin": origin,
		"fired_from": origin,
		"dir": norm,
		"speed": SHOT_SPEED,
		"max_dist": SHOT_RANGE,
		"radius": 0.38,
		"damage": damage,
		"knock": SHOT_KNOCK,
		"color": Palette.SAND,
		"weapon_id": "rapid_laser",
		"source": "weapon",
		"extra_bounces": extra_bounces,
		"wave_amp": 0.0,
		"wave_hz": 0.0,
		"phase": 0.0,
	}
	bolts.fire(bolt)
	_play_sfx("weapon_zap", origin, -8.0, 1.0)
	return bolt


func _unhandled_input(event: InputEvent) -> void:
	if _headless:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if is_instance_valid(camera):
			camera.look((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var code := (event as InputEventKey).keycode
		match code:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			KEY_R:
				respawn_squad()
			KEY_T:
				spawn_wave()
			KEY_F:
				reset_ball()
			KEY_TAB:
				_hud_visible = not _hud_visible
				if is_instance_valid(_hud_layer):
					_hud_layer.visible = _hud_visible


func _physics_process(delta: float) -> void:
	if not _bootstrapped:
		return
	if is_instance_valid(player) and is_instance_valid(camera):
		player.drive_basis = camera.yaw_basis()
	var ball_at: Vector3 = player.ball_position()
	if absf(ball_at.x) > ARENA_HALF_W + WALL_THICK or absf(ball_at.z) > ARENA_HALF_L + WALL_THICK:
		reset_ball()  # leapt over the rim: this is a test bowl, so back to the start
	_step_player_fire(delta)

	_enemies = live_enemies()
	if get_world_3d() != null:
		bolts.step(delta, get_world_3d().direct_space_state, _enemies, get_tree().get_nodes_in_group("enemy_shot"))
	for flipper in _flippers:
		flipper.step_toy(delta, player, _enemies)
	_step_ram(delta)
	_update_hud(live_enemies().size())


# The run's ram stands in here in short, and like it needs cruising speed: the ball drives a machine on along the line it came in, as fast as the ball rolls.
# That aim is what the bowl is for: the ram sends the machine onto a flipper or into a wall.
func _step_ram(delta: float) -> void:
	for id: int in _ram_cd.keys():
		_ram_cd[id] = float(_ram_cd[id]) - delta
		if _ram_cd[id] <= 0.0:
			ArenaFlipperToy.drop(_ram_cd.erase(id))
	var speed: float = player.planar_velocity().length()
	if player.speed_tier() < SpeedTier.CRUISE:
		return
	var way: Vector3 = player.planar_velocity() / speed
	for enemy in live_enemies():
		var to: Vector3 = enemy.global_position - player.ball_position()
		var flat := Vector3(to.x, 0.0, to.z)
		if _ram_cd.has(enemy.get_instance_id()) or absf(to.y) > 2.0 or flat.length() > RAM_REACH_M or flat.dot(way) <= 0.0:
			continue
		_ram_cd[enemy.get_instance_id()] = RAM_AGAIN_S
		enemy.redirect_knock((way + flat.normalized()).normalized(), speed, 3.0)
		var _dealt := enemy.take_damage(speed * RAM_DAMAGE_PER_MPS)


func _step_player_fire(delta: float) -> void:
	_shot_cd = maxf(0.0, _shot_cd - delta)
	if not is_instance_valid(player) or _shot_cd > 0.0:
		return
	if not (player.intent.fire_held or player.intent.fire_pressed):
		return
	_shot_cd = SHOT_COOLDOWN_S
	var muzzle: Vector3 = player.ball_position() + Vector3.UP * 0.65
	var aim_dir := Vector3.FORWARD
	if is_instance_valid(camera) and camera.cam != null:
		var cam_pos: Vector3 = camera.cam.global_position
		var cam_fwd: Vector3 = -camera.cam.global_basis.z
		var aim_target := cam_pos + cam_fwd * SHOT_RANGE
		var query := PhysicsRayQueryParameters3D.create(cam_pos, aim_target, 1 | 4)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			aim_target = hit["position"]
		var to_target := aim_target - muzzle
		aim_dir = to_target.normalized() if to_target.length_squared() > 0.25 else cam_fwd
	ArenaFlipperToy.drop(fire_bolt_from(muzzle, aim_dir, SHOT_DAMAGE, 0))


func _setup_player_and_camera() -> void:
	player = PlayerBall.new()
	player.name = "PlayerBall"
	add_child(player)
	player.setup(tuning, events, PLAYER_SPAWN)
	var pilot := ClassDef.by_id("runner_gunner")
	if pilot != null:
		player.fit_class(pilot)
	if not _headless:
		player.source = Intent.Keyboard.new()

	camera = ChaseCamera.new()
	camera.name = "ChaseCamera"
	add_child(camera)
	camera.setup(player, tuning)
	camera.snap(Vector3.FORWARD)
	player.drive_basis = camera.yaw_basis()


func _setup_bolts() -> void:
	bolts = Bolts.new()
	add_child(bolts)
	bolts.setup()
	bolts.on_hit = func(bolt: Dictionary, enemy: EnemyBase, point: Vector3, _part: String) -> void:
		if not is_instance_valid(enemy) or enemy.is_dead():
			return
		var dir: Vector3 = bolt["dir"]
		enemy.last_damage_source = "toybox_bolt"
		var _dealt := enemy.take_damage(float(bolt["damage"]))
		enemy.knock(Vector3(dir.x, 0.12, dir.z).normalized(), float(bolt["knock"]))
		_play_sfx("hit_thwack", point, -6.0, 1.0)
		_burst_fx("steel_spark", point, 6, Palette.ARC)

	bolts.on_world_hit = func(bolt: Dictionary, collider: Object, at: Vector3, normal: Vector3) -> void:
		for flipper in _flippers:
			flipper.on_shot_hit(bolt, collider, at, normal)

	bolts.on_bounce = func(_bolt: Dictionary, at: Vector3) -> void:
		_play_sfx("clank", at, -5.0, 1.18)
		_burst_fx("brass_spark", at, 8, Palette.ARC)

	bolts.on_stop = func(at: Vector3, tone: Color) -> void:
		_burst_fx("steel_spark", at, 4, tone)


func _setup_flippers() -> void:
	var chains: Dictionary[int, ArenaFlipperToy.Chain] = {}
	for flipper: ArenaFlipperToy in $Toys.get_children():
		flipper.setup_toy(chains)
		ArenaFlipperToy.drop(flipper.fired.connect(_on_flipper_fired))
		ArenaFlipperToy.drop(flipper.enemy_launched.connect(_on_enemy_launched))
		ArenaFlipperToy.drop(flipper.player_launched.connect(_on_player_launched))
		ArenaFlipperToy.drop(flipper.bolt_ricocheted.connect(_on_bolt_ricocheted))
		ArenaFlipperToy.drop(flipper.shell_deflected.connect(_on_shell_deflected))
		_flippers.append(flipper)


func _connect_events() -> void:
	ArenaFlipperToy.drop(events.enemy_walled.connect(_on_enemy_walled))
	ArenaFlipperToy.drop(events.jumped.connect(_on_player_jumped))
	ArenaFlipperToy.drop(events.boosted.connect(_on_player_boosted))


func _on_enemy_walled(_enemy: Node3D, at: Vector3, normal: Vector3, _into_speed: float) -> void:
	_play_sfx("smash_crack", at, -2.0, 1.0)
	_burst_fx("crack_debris", at, 12, Palette.ARC, normal)
	_burst_fx("plate_chunks", at, 6, Palette.SAND, normal)


func _on_player_jumped(_air: bool) -> void:
	for flipper in _flippers:
		flipper.notify_player_jump_or_boost()


func _on_player_boosted(_dir: Vector3) -> void:
	for flipper in _flippers:
		flipper.notify_player_jump_or_boost()


func _on_flipper_fired(_source: StringName, at: Vector3) -> void:
	_play_sfx("dock_click", at, -4.0, 1.0)
	_play_sfx("bat_return_clang", at, -2.0, 1.05)
	_burst_fx("slam_dust", at, 10, Palette.SAND)
	_burst_fx("brass_spark", at, 10, Palette.LEDGER_CREAM)


func _on_enemy_launched(enemy: EnemyBase, _impulse: Vector3) -> void:
	_play_sfx("slam_boom", enemy.global_position, -3.0, 1.0)


func _on_player_launched(impulse: Vector3) -> void:
	if not _headless:
		camera.shake(clampf(impulse.length() * 0.008, 0.08, 0.28), 0.16)


func _on_bolt_ricocheted(at: Vector3, normal: Vector3) -> void:
	_burst_fx("brass_spark", at, 8, Palette.ARC, normal)


func _on_shell_deflected(at: Vector3) -> void:
	_play_sfx("bat_return_clang", at, -2.0, 1.2)
	_burst_fx("spark_core", at, 10, Palette.ARC)


func _build_audio_pool() -> void:
	for i in AUDIO_POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.name = "ToySfx_%d" % i
		p.max_distance = 110.0
		add_child(p)
		_audio_pool.append(p)


func _play_sfx(id: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	if _headless or _audio_pool.is_empty():
		return
	var wav := SfxBank.stream(id)
	if wav == null:
		return
	var p := _audio_pool[_audio_cursor % _audio_pool.size()]
	_audio_cursor += 1
	p.global_position = at
	p.stream = wav
	p.volume_db = db + SfxBank.trim_db(id)
	p.pitch_scale = clampf(pitch, 0.5, 2.2)
	p.play()


func _burst_fx(id: String, at: Vector3, count: int, tint: Color, toward := Vector3.ZERO) -> void:
	if _headless or not is_instance_valid(_fx_root):
		return
	ArenaFlipperToy.drop(FxLibrary.burst(_fx_root, id, at, count, tint, toward))


## Zero decorative props: every slab, chamfer bank, cheek guide, and painted lane inlay
## directly defines pinball wall-slam rebounds, flipper funneling, and firing lanes.
func _build_pinball_bowl() -> void:
	var rebound_mat := PhysicsMaterial.new()
	rebound_mat.friction = 0.14
	rebound_mat.bounce = 0.58

	var floor_body := StaticBody3D.new()
	floor_body.name = "PinballFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(ARENA_HALF_W * 2.0 + 4.0, 1.0, ARENA_HALF_L * 2.0 + 4.0)
	fcs.shape = fbox
	fcs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(fcs)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "FloorDeckMesh"
	floor_mi.position = Vector3(0.0, -0.5, 0.0)
	var fmesh := BoxMesh.new()
	fmesh.size = fbox.size
	floor_mi.mesh = fmesh
	floor_mi.material_override = CraftPropMeshes.weathered_material(Palette.SANDSTONE.darkened(0.32), 0.86, 0.08, 0.0, "toybox_floor")
	floor_body.add_child(floor_mi)
	_arena_root.add_child(floor_body)

	var wall_visual := CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.14), 0.78, 0.25, 0.0, "toybox_wall")
	var bank_visual := CraftPropMeshes.weathered_material(Palette.VERDIGRIS, 0.72, 0.30, 0.0, "toybox_bank")

	# Perimeter rebound walls (Layer-1 StaticBody3D so EnemyBase._wall_slam fires natively!)
	_add_rebound_wall("WallNorth", Vector3(0.0, WALL_HEIGHT * 0.5, -ARENA_HALF_L - WALL_THICK * 0.5), Vector3(ARENA_HALF_W * 2.0 + WALL_THICK * 2.0, WALL_HEIGHT, WALL_THICK), 0.0, rebound_mat, wall_visual)
	_add_rebound_wall("WallSouth", Vector3(0.0, WALL_HEIGHT * 0.5, ARENA_HALF_L + WALL_THICK * 0.5), Vector3(ARENA_HALF_W * 2.0 + WALL_THICK * 2.0, WALL_HEIGHT, WALL_THICK), 0.0, rebound_mat, wall_visual)
	_add_rebound_wall("WallWest", Vector3(-ARENA_HALF_W - WALL_THICK * 0.5, WALL_HEIGHT * 0.5, 0.0), Vector3(WALL_THICK, WALL_HEIGHT, ARENA_HALF_L * 2.0), 0.0, rebound_mat, wall_visual)
	_add_rebound_wall("WallEast", Vector3(ARENA_HALF_W + WALL_THICK * 0.5, WALL_HEIGHT * 0.5, 0.0), Vector3(WALL_THICK, WALL_HEIGHT, ARENA_HALF_L * 2.0), 0.0, rebound_mat, wall_visual)

	# 4 Chamfered 45-degree corner banks (eliminates dead corners -> crisp 90-degree pinball deflections)
	_add_rebound_wall("BankNW", Vector3(-23.5, WALL_HEIGHT * 0.5, -29.5), Vector3(13.0, WALL_HEIGHT, 2.2), deg_to_rad(45.0), rebound_mat, bank_visual)
	_add_rebound_wall("BankNE", Vector3(23.5, WALL_HEIGHT * 0.5, -29.5), Vector3(13.0, WALL_HEIGHT, 2.2), deg_to_rad(-45.0), rebound_mat, bank_visual)
	_add_rebound_wall("BankSW", Vector3(-23.5, WALL_HEIGHT * 0.5, 29.5), Vector3(13.0, WALL_HEIGHT, 2.2), deg_to_rad(-45.0), rebound_mat, bank_visual)
	_add_rebound_wall("BankSE", Vector3(23.5, WALL_HEIGHT * 0.5, 29.5), Vector3(13.0, WALL_HEIGHT, 2.2), deg_to_rad(45.0), rebound_mat, bank_visual)

	# South outlane cheek guides funneling balls & enemies cleanly onto the twin Giant Arena Flippers
	_add_rebound_wall("CheekGuideLeft", Vector3(-21.2, 1.4, 18.8), Vector3(15.2, 2.8, 1.4), deg_to_rad(-28.0), rebound_mat, bank_visual)
	_add_rebound_wall("CheekGuideRight", Vector3(21.2, 1.4, 18.8), Vector3(15.2, 2.8, 1.4), deg_to_rad(28.0), rebound_mat, bank_visual)

	# Flush floor lane-inlay guides showing the lane that leads to the flippers
	var lane_mat := CraftPropMeshes.weathered_material(Palette.BRASS, 0.56, 0.30, 0.35, "toybox_lane").duplicate() as StandardMaterial3D
	lane_mat.emission_enabled = true
	lane_mat.emission = Palette.LEDGER_CREAM
	ArenaFlipperToy.drop(FlashGuard.set_emission(lane_mat, 0.22, 0.35))
	for lx: float in [-2.3, 2.3]:
		var strip := MeshInstance3D.new()
		strip.name = "LaneInlay_%d" % int(lx)
		strip.position = Vector3(lx, 0.015, -2.0)
		var sm := BoxMesh.new()
		sm.size = Vector3(0.22, 0.02, 42.0)
		strip.mesh = sm
		strip.material_override = lane_mat
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arena_root.add_child(strip)


func _add_rebound_wall(wall_name: String, pos: Vector3, size: Vector3, yaw: float, pmat: PhysicsMaterial, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = wall_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.physics_material_override = pmat
	body.position = pos
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = CraftPropMeshes.cached_mesh("pinball_wall_%.1f_%.1f_%.1f" % [size.x, size.y, size.z], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, size, 0.14, 0.35)
		st.generate_tangents()
		return st.commit())
	mi.material_override = mat
	body.add_child(mi)
	_arena_root.add_child(body)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "ToyboxHud"
	add_child(_hud_layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 16.0)
	_hud_layer.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	_hud_label = Label.new()
	_hud_label.add_theme_font_size_override("font_size", 18)
	_hud_label.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	margin.add_child(_hud_label)

	var hint := Label.new()
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 18.0
	hint.offset_top = -40.0
	hint.offset_right = 1100.0
	hint.offset_bottom = -12.0
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	hint.text = "WASD Roll  |  Mouse Aim  |  LMB Shoot Switches  |  Space Jump  |  Shift Boost  |  R Respawn  |  T Add Wave  |  F Reset Ball"
	_hud_layer.add_child(hint)

	# Crisp center reticle for the flippers' shot switches
	var dot := ColorRect.new()
	dot.color = Palette.ARC
	dot.size = Vector2(6.0, 6.0)
	dot.anchor_left = 0.5
	dot.anchor_top = 0.5
	dot.anchor_right = 0.5
	dot.anchor_bottom = 0.5
	dot.offset_left = -3.0
	dot.offset_top = -3.0
	dot.offset_right = 3.0
	dot.offset_bottom = 3.0
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(dot)

	_update_hud(0)


func _update_hud(alive_count: int) -> void:
	if not is_instance_valid(_hud_label):
		return
	var speed := 0.0
	if is_instance_valid(player):
		speed = player.planar_velocity().length()
	_hud_label.text = "Flipper bowl   |   Speed: %.0f m/s   |   Machines: %d" % [speed, alive_count]
