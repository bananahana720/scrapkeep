# smoke: solo fixed-fps=90 timeout=120s
extends SceneTree

# What the player shoots into a Warden's open core loads the next breaking blow: it takes one piece more. Shots alone take
# no piece, too little changes nothing, and a load does not outlast the opening. The bare rule first, then a real Warden
# struck the way every blow is.
# PLANT --plant-no-load -> [a loaded blow takes one piece more]
# PLANT --plant-half -> [half a load changes nothing]
# PLANT --plant-keeps -> [the load is gone when he shuts]

const Game := preload("res://src/game.gd")
const Posture := preload("res://src/combat/boss_posture.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const PLATING := 100.0
const LOAD: float = PLATING * Posture.LOAD_FULL
# The parks whose Warden is broken by blows into an open core.
const LOADS: Array[int] = [3, 4]

var t := T.new("core_loaded_test")
var _frame := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	_rule()
	await _real()
	quit(t.verdict())


func _open() -> Posture:
	var posture := Posture.new({})
	posture.apply({"gain": Posture.FULL, "kind": "ram"}, _frame)
	return posture


func _hit(posture: Posture, kind: String, punch: float) -> void:
	_frame += 1
	posture.apply(posture.judge({"kind": kind, "punch": punch, "plating": PLATING, "tier": Posture.SHATTER_TIER, "frame": _frame,
			"hp": 1000.0, "max_hp": 1000.0}), _frame)


func _rule() -> void:
	var plain := _open()
	_hit(plain, "ram", 200.0)
	var one: int = Posture.CHUNKS - plain.chunks
	var shot := _open()
	for i in 10:
		_hit(shot, "runner", 0.0 if T.plant_active("--plant-no-load") else LOAD * 0.1)
	var _shots := t.check("shots alone take no piece", shot.chunks == Posture.CHUNKS, "%d pieces left" % shot.chunks)
	_hit(shot, "ram", 200.0)
	var _loaded := t.check("a loaded blow takes one piece more", Posture.CHUNKS - shot.chunks == one + 1, "%d, and %d without" % [Posture.CHUNKS - shot.chunks, one])
	var half := _open()
	_hit(half, "runner", LOAD * (1.0 if T.plant_active("--plant-half") else 0.5))
	_hit(half, "ram", 200.0)
	var _half := t.check("half a load changes nothing", Posture.CHUNKS - half.chunks == one, "%d pieces" % (Posture.CHUNKS - half.chunks))
	var shut := _open()
	_hit(shut, "runner", LOAD)
	if not T.plant_active("--plant-keeps"):
		shut.close()
	var _gone := t.check("the load is gone when he shuts", not shut.loaded() and is_zero_approx(shut.stored), "%.2f" % shut.stored)


func _real() -> void:
	var locks: bool = StageLocks.active
	StageLocks.active = false
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for stage: int in LOADS:
		await _stage(game, stage)
	game.free()
	StageLocks.active = locks


func _stage(game: Game, stage: int) -> void:
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 900:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(stage) and is_instance_valid(game.flow.warden):
			break
	var warden: Node3D = game.flow.warden
	var label := "park %d: " % stage
	var _there := t.check(label + "its Warden stands", is_instance_valid(warden), "")
	if not is_instance_valid(warden):
		return
	for i in 20:
		await physics_frame
	var told := [0]
	var count := func(_at: Vector3) -> void: told[0] += 1
	var _wired: int = game.events.core_loaded.connect(count)
	var before: int = warden.chunks_left()
	warden.open_guard(4.0)
	for i in 60:
		game.ctx.spawner.strike(warden, "runner", 60.0, "", "weapon")
	game.events.core_loaded.disconnect(count)
	var _heard := t.check(label + "a full load is told once", told[0] == 1, "%d times" % told[0])
	var _whole := t.check(label + "shots alone take no piece", warden.chunks_left() == before, "%d of %d left" % [warden.chunks_left(), before])
	warden.close_guard()
