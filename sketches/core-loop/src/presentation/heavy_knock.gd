extends Node3D

# A thing too heavy for the ball answers when it is run into: it gives a hand's breadth and comes back, iron rings low and
# timber groans, and dust falls from it. Stone that can break sounds and cracks in stone_marks.gd and only gives here.
# Nothing here touches the ball.

const Heavy := preload("res://src/core/heavy.gd")
const Lean := preload("res://src/core/lean.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const StoneMarks := preload("res://src/presentation/stone_marks.gd")

const KIND := "heavy_knocked"
# The sound of its row is the metal one.
const TIMBER := "destructible_timber"
const STONE := "destructible_masonry"
const FROM_SPEED := 9.0
const FULL_SPEED := 30.0
# Metres it is shoved along by a full blow, and how much farther its head goes than its foot. From this speed on it gives
# as much as it can.
const GIVES_M := 0.14
const HEAD_M := 0.16
const GIVES_MPS := 20.0
const DB := [-7.0, 1.0]
const PITCH := [0.8, 0.6]
const DUST := "fall_dust"
const DUSTS := {"metal": Color("9c7a5e"), "wood": Color("c0a47a"), "rock": Color("b9ae9c")}
const MOTES := [7, 16]
# Dust comes from its top edge, or from this far over the ball where the top is higher, and falls in front of its face.
const FALLS_M := 2.2
const OFF_M := 0.35

var _audio
var _leans := {}
var _dust: Array[GPUParticles3D] = []
var _next := 0


func setup(ctx, audio) -> void:
	_audio = audio
	name = "HeavyKnock"
	# All of it is made at the start, so that the first hit builds nothing.
	for k in int(FxLibrary.spec(DUST)["pool"]):
		var dust := FxLibrary.build(DUST)
		add_child(dust)
		_dust.append(dust)
	ctx.events.bumped.connect(_on_bumped)
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool) -> void: clear())
	set_physics_process(false)


func clear() -> void:
	_leans.clear()
	set_physics_process(false)


## How many things are still moving from a blow.
func moving() -> int:
	return _leans.size()


func _on_bumped(at: Vector3, normal: Vector3, speed: float) -> void:
	if absf(normal.y) > StoneMarks.STEEP:
		return
	var body := StoneMarks.struck(get_world_3d(), at, normal) as Node3D
	var heavy := Heavy.of(body)
	if heavy.is_empty():
		return
	var share := clampf((speed - FROM_SPEED) / (FULL_SPEED - FROM_SPEED), 0.0, 1.0)
	var stuff: String = heavy["stuff"]
	# Stone that can break has its own sound and chips.
	if not (stuff == "rock" and body.has_meta("destructible_id")) and _audio != null:
		_audio.play_at(KIND, at, lerpf(DB[0], DB[1], share), lerpf(PITCH[0], PITCH[1], share), "SFX",
			{"wood": TIMBER, "rock": STONE}.get(stuff, ""))
	var tall: float = heavy["tall"]
	var top: float = heavy["top"]
	for node in heavy["drawn"]:
		if is_instance_valid(node):
			_give(node, body.global_position + Vector3.DOWN * (tall - top), tall, -normal, speed / GIVES_MPS)
	var edge := minf(body.global_position.y + top, at.y + FALLS_M)
	var dust := _dust[_next]
	_next = (_next + 1) % _dust.size()
	FxLibrary.fire(dust, DUST, KIND, roundi(lerpf(MOTES[0], MOTES[1], share)), Vector3(at.x, edge, at.z) + normal * OFF_M, DUSTS[stuff])


func _give(node: Node3D, foot: Vector3, tall: float, push: Vector3, share: float) -> void:
	var home := node.get_parent_node_3d()
	var into := home.global_transform.affine_inverse() if home != null else Transform3D.IDENTITY
	if not _leans.has(node):
		_leans[node] = Lean.new(node, HEAD_M / maxf(tall, 1.0), into * foot, GIVES_M)
	(_leans[node] as Lean).knock(into.basis * push, minf(share, 1.0))
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	for node in _leans.keys():
		if is_instance_valid(node):
			var lean: Lean = _leans[node]
			lean.step(delta)
			if not lean.still():
				continue
		_leans.erase(node)
	if _leans.is_empty():
		set_physics_process(false)
