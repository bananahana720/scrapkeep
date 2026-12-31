# smoke: solo fixed-fps=90 timeout=120s
extends SceneTree

# What the player shoots into a Warden's open core loads the next breaking blow: it takes one piece more. Shots alone take
# no piece, too little changes nothing, and a load does not outlast the opening. The bare rule first, then a real Warden
# struck the way every blow is.
# PLANT --plant-no-load -> [a loaded blow takes one piece more]
# PLANT --plant-everywhere -> [park 2: no load is told]
# PLANT --plant-half -> [half a load changes nothing]
# PLANT --plant-keeps -> [the load is gone when he shuts]
# PLANT --plant-no-ring -> [park 3: a whole ring stands round a loaded core]

const Game := preload("res://src/game.gd")
const Posture := preload("res://src/combat/boss_posture.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const PLATING := 100.0
const LOAD: float = PLATING * Posture.LOAD_FULL
# The parks whose Warden is broken by blows into an open core.
const READY_TICKS := 2000
const LOADS: Array[int] = [3, 4]
const OTHERS: Array[int] = [1, 2, 5, 6]

var t := T.new("core_loaded_test")
var _frame := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rule()
	await _real()
	quit(t.verdict())


func _open() -> Posture:
	var posture := Posture.new({"loads": true})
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
	var last := _open()
	last.chunks = 2
	_hit(last, "runner", LOAD)
	_hit(last, "ram", 200.0)
	var _last := t.check("the last piece never goes with another", last.chunks == 1, "%d left" % last.chunks)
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
	var flow: Object = game.flow
	flow.call("press_start")
	flow.call("choose_class", 1)
	for stage: int in OTHERS + LOADS:
		await _stage(game, stage)
	game.free()
	StageLocks.active = locks


func _stage(game: Game, stage: int) -> void:
	var flow: Object = game.flow
	var terrain: Object = game.ctx.terrain
	flow.call("enter_stage", stage, Vector3.ZERO, false)
	var waited := 0
	while waited < 40 or not (terrain.call("is_ready", stage) and is_instance_valid(game.flow.warden)):
		await physics_frame
		waited += 1
		if waited > READY_TICKS:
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
	var bus: Object = game.events
	var _wired: Error = bus.connect("core_loaded", count)
	var before: int = warden.call("chunks_left")
	if T.plant_active("--plant-everywhere"):
		var posture: Posture = warden.call("posture_model")
		posture.loads = true
	warden.call("open_guard", 4.0)
	var spawner: Object = game.ctx.spawner
	for i in 60:
		spawner.call("strike", warden, "runner", 60.0, "", "weapon")
	bus.disconnect("core_loaded", count)
	if not stage in LOADS:
		var _silent := t.check(label + "no load is told", told[0] == 0, "%d times" % told[0])
		warden.call("close_guard")
		return
	var _heard := t.check(label + "a full load is told once", told[0] == 1, "%d times" % told[0])
	var left: int = warden.call("chunks_left")
	var _whole := t.check(label + "shots alone take no piece", left == before, "%d of %d left" % [left, before])
	await physics_frame
	var ring := warden.get_node("CoreLoadRing") as MeshInstance3D
	if T.plant_active("--plant-no-ring"):
		ring.hide()
	var full: float = (ring.material_override as ShaderMaterial).get_shader_parameter("stored")
	var _shown := t.check(label + "a whole ring stands round a loaded core", ring.visible and is_equal_approx(full, 1.0), "shown %s, %.2f" % [ring.visible, full])
	spawner.call("strike", warden, "ram", 200.0)
	left = warden.call("chunks_left")
	var _broken := t.check(label + "a loaded ram takes two pieces", left == before - 2, "%d of %d left" % [left, before])
	warden.call("close_guard")
	for i in 3:
		await physics_frame
	var _off := t.check(label + "the ring is gone when he shuts", not ring.visible, "")
