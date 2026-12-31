extends RefCounted

@warning_ignore_start("return_value_discarded")

# From the second park of a run a machine stands on the way that is ready for the player: it is braced (combat/brace.gd)
# against what the run has done most with, ramming or shooting, and wears a part. Beating it takes the other hand.

const Combat := preload("res://src/combat/combat.gd")
const Context := preload("res://src/core/context.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const LeftPost := preload("res://src/world/left_post.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Parts := preload("res://src/build/parts.gd")
const RunHabit := preload("res://src/core/run_habit.gd")
const RunState := preload("res://src/core/run_state.gd")

const ID := "answer"
# Who stands ready in each world, and with how much of its health. The third world's heavy machine is only beaten over the
# edge, so its winch crew stands here.
const READY: Dictionary[int, String] = {1: "plated_brute", 2: "drill_crew", 3: "anchor_crew"}
const HEALTH: Dictionary[int, float] = {1: 1.0, 2: 1.25, 3: 2.0}
const FIRST_STAGE := 2
const SOONEST := 0.35
const LATEST := 0.65


# A test may set the world up on less than a whole context: then nothing is counted.
static func listen(with: RefCounted) -> void:
	var ctx := with as Context
	if ctx == null:
		return
	var events: GameEvents = ctx.events
	events.enemy_struck.connect(_note.bind(ctx))


# During the signal, combat still knows what the blow does and what dealt it.
static func _note(enemy: Node3D, kind: String, force: float, ctx: Context) -> void:
	var combat := ctx.spawner as Combat
	# A blow may be told of when nobody is left to have taken it.
	if combat == null or not is_instance_valid(enemy):
		return
	var way := RunHabit.RAM if kind == "ram" else RunHabit.SHOT if combat.pending_strike_source() == "weapon" else ""
	if way == "":
		return
	var run: RunState = ctx.run
	var blow := combat.resolve(enemy, kind, force)
	var dealt: float = blow["dealt"]
	RunHabit.note(run.extra, way, minf(dealt, DamageDoor.hp_of(enemy)))


# The row for part_guard.gd in this park, or an empty one. `taken` are the posts that others hold already.
static func row_in(ctx: Context, map: ParkMap, taken: Array[Vector2]) -> Dictionary:
	var run: RunState = ctx.run
	if run.stage < FIRST_STAGE:
		return {}
	var way := RunHabit.answered(run.extra, run.stage)
	if way == "":
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run.run_seed, run.stage, ID])
	var spot := LeftPost.place(map, map.spawn.lerp(map.beacon, rng.randf_range(SOONEST, LATEST)), taken)
	if not spot.is_finite():
		return {}
	var parts := Parts.roll(rng, ["common"], run.class_id(), run.parts, 1)
	if parts.is_empty():
		return {}
	var world := clampi(ParkDefs.world_of(run.stage), 1, READY.size())
	return {"id": ID, "enemy": READY[world], "at": [spot.x, spot.y], "wears": parts[0], "health": HEALTH[world], "braced": way}
