extends Node

# Standalone Audio rig for the warden_ultimate_* and warden_radio_* music tests.
# Mirrors Game's Audio wiring on the park stage table without booting physics, world, or UI.

const Audio := preload("res://src/presentation/audio.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RunState := preload("res://src/core/run_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Worlds := preload("res://src/core/worlds.gd")


class RigAbilities extends RefCounted:
	var meter = null


class RigPlayer extends RefCounted:
	var chain = null
	var abilities := RigAbilities.new()
	var _frozen := false

	func shown_position() -> Vector3:
		return Vector3.ZERO

	func ball_position() -> Vector3:
		return Vector3.ZERO

	func speed_fraction() -> float:
		return 0.0

	func set_frozen(value: bool) -> void:
		_frozen = value

	func frozen() -> bool:
		return _frozen


class RigFlow extends RefCounted:
	var state := "stage"
	var sealed := false
	var in_arena := false
	var boss_active := false
	var _world := 0
	var _run: RunState
	var _events: GameEvents
	var _player: RigPlayer

	func _init(run_ref: RunState, events_ref: GameEvents, player_ref: RigPlayer) -> void:
		_run = run_ref
		_events = events_ref
		_player = player_ref

	func in_play() -> bool:
		return state in ["stage", "beacon", "gates", "launch", "boss"]

	func state_name() -> String:
		return state

	func stage_def() -> Dictionary:
		return ParkDefs.of(_run.stage)

	func boss_row(world: int) -> Dictionary:
		return Worlds.boss_of(world)

	func enter_stage(index: int, _carried: Vector3, retry: bool) -> void:
		_run.enter_stage(index)
		var world: int = ParkDefs.world_of(index)
		_run.world = world
		if not retry and world != _world:
			_world = world
			_events.world_entered.emit(world)
		_events.stage_entered.emit(index, retry)
		state = "stage"
		_events.flow_changed.emit(state)

	func enter_boss(_carried: Vector3) -> void:
		in_arena = true
		state = "boss"
		_events.flow_changed.emit(state)
		_events.stage_content_cleared.emit("arena")
		_player.set_frozen(false)
		boss_active = true
		_events.boss_arena_entered.emit()


class RigPresentation extends RefCounted:
	var audio: Audio


class RigCtx extends RefCounted:
	var events: GameEvents
	var run: RunState
	var tuning: Tuning
	var stages = ParkDefs
	var calm := true
	var dev := false
	var player: RigPlayer
	var flow: RigFlow
	var spawner = null
	var boss = null
	var terrain = null
	var build = null
	var root: Node = null
	var deep_beat = null

	func aim_forward() -> Vector3:
		return Vector3.FORWARD


var test_mode := true
var events: GameEvents
var run: RunState
var tuning: Tuning
var player: RigPlayer
var flow: RigFlow
var presentation: RigPresentation
var ctx: RigCtx
var audio: Audio


func setup(tree_root: Node) -> void:
	name = "WardenAudioRig"
	tree_root.add_child(self)
	events = GameEvents.new()
	add_child(events)
	run = RunState.new(events)
	tuning = Tuning.new()
	tuning.set_option(Tuning.MUSIC_KEY, "ace")
	player = RigPlayer.new()
	flow = RigFlow.new(run, events, player)
	ctx = RigCtx.new()
	ctx.events = events
	ctx.run = run
	ctx.tuning = tuning
	ctx.stages = ParkDefs
	ctx.calm = true
	ctx.player = player
	ctx.flow = flow
	ctx.root = self
	audio = Audio.new()
	add_child(audio)
	audio.setup(ctx)
	presentation = RigPresentation.new()
	presentation.audio = audio
	# Mirror Game's start flow: enter stage 1 with mass 100 before bake_now/advance_music(0).
	var chosen: Resource = ClassDef.all()[0]
	run.begin(chosen)
	run.mass = 100.0
	events.run_started.emit(chosen.id)
	flow.enter_stage(1, Vector3.ZERO, false)
	player.set_frozen(true)
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)


func _exit_tree() -> void:
	if ctx != null:
		ctx.root = null
		ctx.events = null
		ctx.flow = null
		ctx.player = null
		ctx.run = null
		ctx.tuning = null
		ctx = null
	if presentation != null:
		presentation.audio = null
		presentation = null
