extends Node3D
# The great ball as a boss of the run: the ground behind the last door, who gets hurt, where a fight that is tried again goes on,
# and when the run is won. What happens on that ground is great_fight.gd.
# Tried again, it starts at the phase it had come to. The climb is never tried again, for nothing on it hurts.

const Arena := preload("res://src/boss/arena.gd")
const SafeReturn := preload("res://src/boss/safe_return.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatBody := preload("res://src/world/great_body.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const GreatFight := preload("res://src/presentation/great_fight.gd")
const GreatRows := preload("res://src/world/great_rows.gd")
const GreatSidings := preload("res://src/world/great_sidings.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")

const GROUND := "res://assets/grounds/climb.heights"
const PLAN := "res://assets/grounds/climb.json"
# What can be seen or reached from the bowl and the climb.
const AREA := Rect2(-480, -480, 960, 1120)
# So far above the park that nothing of it is near.
const UP_M := 400.0
const RESCUE_DEPTH := 40.0
const SOURCE := GreatBout.GreatBall.CAUSE
# A ball that is set back goes round a point this far ahead on its way, and stays this clear of the stone's skin.
const RESCUE_AHEAD := 20.0
const STONE_CLEAR := 6.0
const BANDS := 4
# The drums are the last of the band to go.
const LEAVES: Array[String] = ["other", "bass", "drums"]
# So near its end the band steps back, once in a phase.
const STEP_BACK := 0.75

enum { IDLE, FIGHT, DEFEATED }

static var _land := PackedFloat32Array()
static var _made: Array[Dictionary] = []
static var _task := -1

var ctx
var state := IDLE
# 1 to 4, for what a lost run is told.
var phase := 1
var fight: GreatFight
var ground: GreatGround
var _again := false
var _quiet := false
var _stepped_back := false
var _clock := 0.0
var _hit_at := -INF


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "GreatBoss"
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool) -> void: exit_arena())
	ctx.events.run_started.connect(func(_class_id: String) -> void: exit_arena())
	ctx.events.stage_content_cleared.connect(func(reason: String) -> void: _again = reason == "arena_retry")
	ctx.events.flow_changed.connect(func(flow_state: String) -> void:
		if flow_state in ["title", "class_select", "summary"]:
			exit_arena())


# The ground is read and its tiles are worked out on another thread while the last stage's way out is open.
static func prepare_arena() -> void:
	if _task < 0 and _made.is_empty():
		_task = WorkerThreadPool.add_task(_work_out)


static func settle_arena() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


static func reset_for_tests() -> void:
	settle_arena()
	_land = PackedFloat32Array()
	_made = []
	_task = -1


static func _work_out() -> void:
	var land := GreatGround.read(GROUND)
	var made: Array[Dictionary] = []
	for corner in GreatGround.tiles(AREA):
		made.append(GreatGround.make(land, corner))
	_land = land
	_made = made


# What the run has opened on the round that leads here.
func _open_sidings() -> Array[bool]:
	var out: Array[bool] = []
	var flow: Object = ctx.flow
	var given: ParkGiven = ctx.given
	var def: Dictionary = flow.call("stage_def")
	var ball: Dictionary = GreatRows.of(String(def.get("map", ""))).get("ball", {})
	for siding: Dictionary in ball.get("sidings", []):
		out.append(given != null and given.taken(GreatSidings.name_of(String(siding.id))))
	return out


func enter_arena(entry_velocity: Vector3) -> void:
	var from := phase - 1 if _again else GreatBout.GROOVE
	_hit_at = -INF
	exit_arena()
	prepare_arena()
	settle_arena()
	if _made.is_empty():
		_work_out()
	ground = GreatGround.new()
	fight = GreatFight.new()
	ctx.root.add_child(fight)
	fight.global_position = Arena.place(ctx.terrain, ctx.run.stage) + Vector3.UP * UP_M
	ground.land = _land
	fight.add_child(ground)
	for made in _made:
		ground.lay(made)
	fight.setup(ctx.player, ctx.camera, _sound(), ground, JSON.parse_string(FileAccess.get_file_as_string(PLAN)))
	fight.light_climb(_open_sidings())
	ctx.events.heat_laid.emit(fight.works)
	var _began := fight.began.connect(_begin_phase)
	fight.bout.kindled.connect(func(_at: Vector3) -> void: _band_stands("open"))
	fight.bout.thrown.connect(func(_at: Vector3) -> void: _band_stands("closed"))
	fight.bout.lands = _lands
	fight.slowed.connect(_band_leaves)
	fight.home.connect(_set_quiet.bind(true))
	fight.daylight.connect(func() -> void: ctx.events.moment_seen.emit("radio_back", {}))
	fight.gone_up.connect(_win)
	fight.begin(from)
	state = FIGHT
	_light()
	_place_ball(fight.start(from, _again), entry_velocity)
	ctx.flow.boss_active = true
	ctx.events.boss_arena_entered.emit()
	_tell_phase()


# One mistake costs one blow. Then it spares the ball for a while, as every boss does.
func _lands() -> bool:
	if _clock < _hit_at + DamageRule.BOSS_SPARES_S or not ctx.run.big_hit(SOURCE):
		return false
	_hit_at = _clock
	return true


# The stone itself while the ball is in its shadow, for the mark at the edge of the picture (edge_markers.gd).
func coming_blow() -> Dictionary:
	if fight == null or _clock < _hit_at + DamageRule.BOSS_SPARES_S:
		return {}
	var shadow := fight.shadow()
	var ball: PlayerBall = ctx.player
	var spot := fight.bout.to_local(ball.shown_position())
	for i in shadow.size():
		if GreatBall.covers(spot, shadow[i], i):
			return {"at": fight.stone_at(), "share": 1.0 - (i + 1.0) / shadow.size()}
	return {}


func _place_ball(at: Array, entry_velocity: Vector3) -> void:
	var way: Vector3 = at[1]
	ctx.player.reset_to(at[0], way * maxf(Vector2(entry_velocity.x, entry_velocity.z).length(), ctx.tuning.f("cruise")))
	if ctx.camera != null and ctx.camera.has_method("snap"):
		ctx.camera.snap(way)


# Its own evening over the one of the park below.
func _light() -> void:
	var air: Environment = ctx.terrain.environment if ctx.terrain != null else null
	if air == null:
		return
	var look: Dictionary = WorldLook.ARENAS.great
	var suns: Array = ctx.root.find_children("*", "DirectionalLight3D", true, false).filter(func(light: Node) -> bool: return light.name != "SkyFill")
	GraphicsPreset.set_lighting(self, air, WorldLook.environment(look, GraphicsPreset.PRESETS[GraphicsPreset.current].air),
		WorldLook.lights(look, suns[0] if not suns.is_empty() else null), "arena", look)


func exit_arena() -> void:
	_set_quiet(false)
	GraphicsPreset.release_lighting(get_instance_id())
	if is_instance_valid(fight):
		fight.process_mode = Node.PROCESS_MODE_DISABLED
		fight.get_parent().remove_child(fight)
		fight.queue_free()
	fight = null
	ground = null
	phase = 1
	if state != DEFEATED:
		state = IDLE


func active() -> bool:
	return state == FIGHT


func routed() -> bool:
	return state == DEFEATED


# One band goes with each phase, and each pays health as a piece knocked off a machine does.
func pieces_left() -> int:
	return BANDS + 1 - phase if active() else -1


# Nothing about it is ever written.
func door_quiet() -> bool:
	return state != IDLE


func objective_text() -> String:
	return ""


func plate_targets(_warden = null) -> Array:
	return []


func plate_reading(_warden = null) -> Dictionary:
	return {"quiet": door_quiet()}


# There is no guard to break and so nothing for the music to count. It hears the phases and band_stands().
func music_state() -> Dictionary:
	return {}


func live_plating() -> float:
	return 0.0


func ground_height_at(point: Vector3) -> float:
	if ground == null:
		return 0.0
	var at := fight.to_local(point)
	return fight.global_position.y + ground.height(at.x, at.z)


func floor_y() -> float:
	return fight.global_position.y - RESCUE_DEPTH if fight != null else -INF


func rescue_point() -> Vector3:
	if fight == null:
		return Vector3.INF
	var from := fight.start(phase - 1, true)
	return SafeReturn.place(fight.get_world_3d().direct_space_state, from[0], from[0] + from[1] * RESCUE_AHEAD, may_set_down.bind(fight.shadow()),
		fight.stone_at())


func rescue_velocity(landing: Vector3, rolling: Vector3) -> Vector3:
	if fight == null:
		return rolling.slide(Vector3.UP)
	var from := fight.start(phase - 1, true)
	return SafeReturn.way(fight.get_world_3d().direct_space_state, landing, rolling, from[0] + from[1] * RESCUE_AHEAD)


# Whether a ball may come down at this point of the ground now: clear of the stone, and of the shadow on the way it takes next.
func may_set_down(at: Vector3, shadow: Array[Dictionary]) -> bool:
	return at.distance_to(fight.stone_at()) > GreatBody.RADIUS + STONE_CLEAR and not GreatBall.in_shadow(fight.bout.to_local(at), shadow)


func _physics_process(delta: float) -> void:
	_clock += delta
	if fight == null:
		return
	global_position = fight.stone_at()
	if not _stepped_back and phase < BANDS and fight.bout.state == phase - 1 and fight.bout.share() >= STEP_BACK:
		_stepped_back = true
		_band_stands("telegraph")


func _begin_phase(which: int) -> void:
	phase = which + 1
	_stepped_back = false
	if state == FIGHT:
		_tell_phase()


# For the music. The first phase comes with the arena, and the climb is never told: there the band leaves by itself.
func _tell_phase() -> void:
	if phase > 1 and phase < BANDS:
		Signal(ctx.events, "boss_phase_changed").emit(phase, "")


func _win() -> void:
	if state != FIGHT:
		return
	state = DEFEATED
	ctx.flow.boss_active = false
	ctx.events.boss_defeated.emit()


# Hides the HUD.
func _set_quiet(on: bool) -> void:
	if on == _quiet:
		return
	_quiet = on
	var hud = ctx.root.get("hud") if ctx.root != null else null
	if is_instance_valid(hud):
		hud.quiet(on)


func _band_stands(how: String) -> void:
	var sound: Object = _sound()
	if sound != null:
		sound.call("band_stands", how)


func _band_leaves() -> void:
	if _sound() != null:
		_sound().band_walks_out(LEAVES)


func _sound() -> Variant:
	return ctx.root.audio() if ctx.root != null and ctx.root.has_method("audio") else null
