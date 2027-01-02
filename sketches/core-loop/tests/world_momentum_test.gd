extends SceneTree

# smoke: timeout=600s fixed-fps=90

# PLANT --plant-braking-machine -> [a throwing machine never slows the ball]
# PLANT --plant-flip-hit -> [a hit never turns a rolling ball]
# PLANT --plant-braking-wind -> [the world never brakes a rolling ball]
# PLANT --plant-line-cut -> [the line stays]
# PLANT --plant-waking-brake -> [the world never brakes a rolling ball]
# PLANT --plant-roof-brake -> [the world never brakes a rolling ball]
# PLANT --plant-pile-drag -> [what only moves scrap leaves the ball alone]
# PLANT --plant-standing-throw -> [a ball that hardly moves is not thrown]
# PLANT --plant-flood-brake -> [the world never brakes a rolling ball]
# PLANT --plant-flood-leap -> [a leap out of the water is not swallowed]
# PLANT --plant-carry-brake -> [the world never brakes a rolling ball]
# PLANT --plant-churn-brake -> [the world never brakes a rolling ball]
# PLANT --plant-new-force -> [every force on the ball is written down]

# Nothing takes the wheel from a rolling ball. Every place the world or an enemy
# pushes the ball is found in the source and driven for real, against a ball at
# rest and rolling at 7, 14 and 28 m/s, with, across and against the push.
# Forces that act every tick are also counted per function, so a new one is red
# until it is written down here. `--table` prints every case.

const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Intent := preload("res://src/movement/intent.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Boss := preload("res://src/boss/boss.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const GapNet := preload("res://src/combat/gap_net.gd")
const KiteDrone := preload("res://src/combat/kite_drone.gd")
const LiveActors := preload("res://src/experimental/live_world_actors.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const SluiceValves := preload("res://src/world/sluice_valves.gd")
const CaveIns := preload("res://src/world/events/cave_ins.gd")
const Industrial := preload("res://src/world/events/industrial.gd")
const Natural := preload("res://src/world/events/natural.gd")
const NeutralWorks := preload("res://src/world/neutral_works.gd")
const ThrowLine := preload("res://src/world/throw_line.gd")
const HungMachine := preload("res://src/world/hung_machine.gd")
const World := preload("res://src/world/world.gd")
const FenderRun := preload("res://src/world/fender_run.gd")
const Waking := preload("res://src/boss/waking.gd")
const PitProps := preload("res://src/world/pit_props.gd")
const MagnetPile := preload("res://src/combat/magnet_pile.gd")
const Flood := preload("res://src/world/flood.gd")
const FloodCycle := preload("res://src/world/flood_cycle.gd")
const Overtime := preload("res://src/world/overtime.gd")
const ChurnGround := preload("res://src/combat/churn_ground.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [0.0, 7.0, 14.0, 28.0]
const HEADINGS := {"with": 0.0, "across": 90.0, "against": 180.0}
const MOST_LOST := 0.1
const MOST_TURN_DEG := 17.0
# Rolling, for the rule: above the speed where a push may still throw the ball.
const ROLLING := 6.0

# Where the player's own moves set or add speed. Anything else that pushes the
# ball needs a driver below.
const OWN_MOVES := ["game.gd", "movement/player_ball.gd", "combat/combat.gd", "combat/ultimate.gd",
	"combat/tarn_claw.gd", "combat/kest_kit.gd", "combat/rivet_kit.gd", "combat/deflector.gd",
	"combat/swatter.gd", "combat/consumables_runtime.gd", "combat/ramp_flipper.gd", "combat/pit_jaw.gd",
	"dev/dev_fight.gd", "dev/heat_yard.gd", "presentation/reward_ceremony.gd", "world/victory_lap.gd", "world/camp_sandbox.gd",
	"world/world.gd:_on_stage_entered", "world/world.gd:_physics_process", "world/world.gd:_on_reward_chosen",
	"world/world.gd:_hold_ride", "world/world.gd:_contraption_fact",
	# An arena fence is a wall: the ball bounces off it.
	"world/stage_locks.gd:_ride_fence",
	# `carry` there is the rising air's own clock; the lift goes to the ball as a contraption fact.
	"world/contraptions.gd:step",
	# `course.shove` is a force already held to `EventDirector.never_brake`.
	"world/activities.gd:_watch_surge"]
# A push that only adds speed along the ball's own way.
# hook_rack_test drives the rack at 24 m/s and holds both its speed and its heading.
const ALONG_ONLY := ["combat/warden_mind.gd:on_shrug", "build/hook_racks.gd:_touch",
	# bash_toy_through_test sends a real ball through each toy; world_bash_toys_test holds the wind.
	"boss/bash_toy_base.gd:_trigger_core_jackpot", "boss/lockhouse_bash_toy.gd:_hit_core",
	"boss/gale_loom_bash_toy.gd:_step_toy", "boss/kiln_heart_bash_toy.gd:_step_toy"]

# `carry` there is no push: it works out a path, takes a thing along or moves the great ball's own body.
const OTHER_THINGS := ["combat/ball_sense.gd:sense", "world/wish_thing.gd:_take", "world/great_ball.gd:_place",
	"world/great_bout.gd:_place", "world/great_climb.gd:_place", "world/crews.gd:_physics_process",
	# The sign of the title menu carries its buttons.
	"ui/screens.gd:_layout_backdrop",
	# There it is a call of the hand, the way it takes the charge.
	"world/events/perch_relay.gd:step"]
# Steam that throws a glowing ball, and the great ball that throws whoever stands in its way. These tests drive them.
const HELD_ELSEWHERE := {
	"build/rule_breakers/no_floor.gd:throw_up": "rule_breakers_test",
	"combat/warden_glaze.gd:_send": "glaze_warden_test",
	"world/world.gd:_lay_heat": "heat_works_test",
	"world/world.gd:_roll_great_ball": "great_round_test",
	"world/world.gd:_set_crews_to_work": "crews_test",
	"presentation/great_fight.gd:_throw": "great_bout_test",
	"world/pinball/arena_flipper_toy.gd:_launch_player": "pinball_toybox_test",
	"world/pinball/kickout_saucer_toy.gd:_kick_ball": "pinball_toybox_test",
	"world/pinball/pop_bumper_toy.gd:_step_player": "pinball_toybox_test",
	"world/pinball/slingshot_toy.gd:_step_player": "pinball_toybox_test",
	"experimental/dynamic_setpieces.gd:_launch_from_pad": "experimental_live_game_test",
}

# A throwing machine is a wall that gives speed: it turns the ball off its face, so it has rules of its own (`_machine_throws`).
const THROWS := ["world/throw_line.gd:_physics_process"]
const THROW_SPEEDS := [7.0, 14.0, 28.0, 45.0]
const THROW_ANGLES := [-50.0, 0.0, 50.0]
# How long the ball is watched after the throw: long enough to meet the solid behind the face, if it could.
const THROW_WATCH_S := 0.25

# Every call that puts a force on the ball, by `file:function`, with how many the
# function holds. `crowd_control` counts too: its shove goes on as a force.
const FORCES := {
	# Water and churned ground, driven below.
	"world/world.gd:_physics_process": 1,
	"world/overtime.gd:_carry": 1,
	"combat/churn_ground.gd:step": 1,
	# Only on a ball in the air, thrown out over the hall's rim; waking_rim_throw_test holds it to give the speed back.
	"boss/waking.gd:lead_back": 1,
	# Held to `EventDirector.never_brake` or `DamageRule.shove`, or added along the ball's own way or straight up.
	"boss/colossal_boss.gd:_ride_vent": 1,
	"build/element_field.gd:_lift_ball": 1,
	"build/item_effects.gd:_apply": 1,
	"build/item_effects.gd:_surge": 1,
	"combat/boom_tender.gd:_climb": 1,
	"combat/cable_crew.gd:_jerk": 1,
	"combat/caisson_rig.gd:_erupt": 1,
	"combat/chaser.gd:_air_parry": 1,
	"combat/combat.gd:_escape_act": 1,
	"combat/combat.gd:_ride_blast": 1,
	"combat/consumables_runtime.gd:_step_nitro_siphon": 1,
	"combat/kite_drone.gd:_step_slipstream": 1,
	"combat/line_cutter.gd:_offer_rebite": 1,
	"combat/pit_jaw.gd:_snap": 1,
	"combat/pit_jaw.gd:_fire_bench_skip_cannon": 1,
	"combat/ramp_flipper.gd:_ride": 1,
	"combat/sable_kit.gd:_step_ride": 1,
	"combat/sable_kit.gd:_jump_off": 1,
	"combat/warden.gd:_step_counter": 1,
	"combat/warden.gd:_pulse": 1,
	"combat/warden_dam.gd:step": 1,
	"combat/warden_swarm.gd:_lift_target": 1,
	"movement/player_ball.gd:push_on": 1,
	"movement/player_ball.gd:_leap_lands": 1,
	"movement/player_ball.gd:carry": 1,
	"movement/player_ball.gd:_step_kest_air_draw": 1,
	"world/activities.gd:_watch_surge": 1,
	"world/bottle_prizes.gd:_draw_up": 1,
	"world/stoplogs.gd:_physics_process": 1,
	"world/trough_course.gd:_physics_process": 1,
	# These only hand a caller's force on to the ball.
	"combat/sight.gd:add_external_accel": 1,
	"combat/sight.gd:crowd_control": 1,
	"movement/player_ball.gd:crowd_control": 1,
	# These can push against a rolling ball in some state. Written down, not yet held to the rule.
	"build/live_run_bridge.gd:live_step": 1,
	"combat/ballast_heavy.gd:_live": 1,
	"combat/boom_tender.gd:_strike": 1,
	"combat/combat.gd:_step_escape_lane": 1,
	"combat/combat.gd:_rocket_jump": 1,
	"combat/combat.gd:_step_micro_mutations": 1,
	"combat/combat.gd:trigger_tether_slam": 1,
	"combat/combat.gd:_on_player_hit": 1,
	"combat/deflector.gd:_live": 1,
	"combat/holds.gd:catch": 1,
	"combat/holds.gd:pull": 1,
	"combat/holds.gd:_refund": 1,
	"combat/hooker.gd:_grant_catapult": 1,
	"combat/kite_drone.gd:_watch_air_ram": 1,
	"combat/ramp_flipper.gd:_fling": 1,
	"combat/tarn_claw.gd:_step_pendulum_guard": 1,
	"presentation/great_fight.gd:_physics_process": 1,
	"world/camp_sandbox.gd:_on_hit": 1,
	"world/domino_run.gd:_physics_process": 1,
	"world/great_ball.gd:_step_ball": 1,
	"world/great_bout.gd:_wake": 1,
	"world/great_climb.gd:_step_wake": 1,
	"world/heat_works.gd:step": 1,
	"world/park/dam_ride.gd:step": 1,
	"world/park/dam_ride.gd:_step_channel": 1,
	"world/park/dam_ride.gd:_push_toward": 1,
	"world/park/pipe_works.gd:_push_along": 1,
	"world/pit_blast.gd:_run_out": 1,
	"world/world.gd:_step_draft": 1,
	"world/world.gd:_step_net": 1,
	"world/world.gd:_contraption_fact": 4,
}

# Every driven place, by `file:function`. `force` acts every tick while the ball
# is in it; `net` is a wall the ball runs into; `airborne` starts off the ground;
# `inert` is left with no push on a rolling ball at all; `feels` is the least a
# gentle force must move the ball, where the usual 3 m/s is more than it can give.
# `scrap_only` draws loose scrap about and must leave the ball as if it were not there.
const PLACES := {
	"boss/boss.gd:_shove_ball": {"drive": "boss"},
	"combat/gap_net.gd:_live": {"drive": "net", "net": true, "airborne": true},
	"combat/gap_net.gd:_grant_electric_aura": {"drive": "aura", "airborne": true},
	"combat/kite_drone.gd:_step_slipstream": {"drive": "kite", "force": true, "airborne": true},
	"experimental/live_world_actors.gd:_hull_hazard": {"drive": "hull"},
	"world/contraptions.gd:_apply_surge": {"drive": "surge", "force": true},
	"world/sluice_valves.gd:_apply_wash": {"drive": "wash", "force": true},
	"world/events/cave_ins.gd:_hit_ball": {"drive": "cave_in", "lifts": true},
	"world/events/industrial.gd:_strike": {"drive": "industrial", "lifts": true},
	"world/events/natural.gd:_strike_ball": {"drive": "natural", "lifts": true},
	"world/world.gd:_on_neutral_player_hit": {"drive": "neutral"},
	"world/hung_machine.gd:_on_died": {"drive": "hung"},
	"world/fender_run.gd:_strike": {"drive": "drum"},
	"boss/waking.gd:_hurt": {"drive": "waking"},
	"world/pit_props.gd:_push_clear": {"drive": "roof"},
	"combat/magnet_pile.gd:_carry_scrap": {"drive": "pile", "force": true, "scrap_only": true},
	# The current is 6 m/s2 and a rolling ball spends two sevenths of a level push on its spin: 3 m/s at most here.
	"world/world.gd:_physics_process flood": {"drive": "flood", "force": true, "feels": 2.5},
	"world/overtime.gd:_carry": {"drive": "carry", "force": true},
	"combat/churn_ground.gd:step": {"drive": "churn", "force": true, "inert": true},
}


class Run extends RefCounted:
	func damage(_amount: float, _source := "") -> void:
		pass
	func lose_scrap(_amount: int, _at: Vector3, _cause: String) -> int:
		return 0
	func big_hit(_source: String, _hits := 1.0) -> bool:
		return true


class BossProbe extends Boss:
	func hit(dv: Vector3) -> void:
		_shove_ball("brindle_charge", dv)


class NetProbe extends GapNet:
	func run(delta: float) -> void:
		_live(delta)
	func tear_live(player, net: Dictionary) -> void:
		_grant_electric_aura(player, net)


class KiteProbe extends KiteDrone:
	func run(delta: float) -> void:
		_step_slipstream(delta)


class HullProbe extends LiveActors:
	func touch(context, origin: Vector3) -> void:
		_ctx = context
		_hull_hazard(origin, 0.0, "hull")


class SurgeProbe extends Contraptions:
	func run(context, s: Dictionary, hazard, motion: Dictionary, delta: float) -> void:
		_ctx = context
		_apply_surge(s, hazard, motion, delta)


class WashProbe extends SluiceValves:
	func run(context, v: Dictionary, hazard, motion: Dictionary, delta: float) -> void:
		ctx = context
		_apply_wash(v, hazard, motion, delta)


class CaveProbe extends CaveIns:
	func hit() -> void:
		_hit_ball()


class IndustrialProbe extends Industrial:
	func strike(row: Dictionary, state: Dictionary, context: Dictionary) -> void:
		_strike(row, state, context)


class NaturalProbe extends Natural:
	func strike(row: Dictionary, ball: Vector3) -> void:
		_strike_ball(row, ball)


class BrakingLine extends ThrowLine:
	func step(delta: float, ball: Vector3, velocity: Vector3, aim := Vector3.ZERO, pressed := false) -> Vector3:
		var push := super.step(delta, ball, velocity, aim, pressed)
		return Vector3.ZERO if push == Vector3.ZERO else velocity * -0.5


class SluiceProbe extends Overtime:
	func open(context, at: Vector3, flow: Vector3, wide: float) -> void:
		set_physics_process(false)
		ctx = context
		centre = at
		radius = wide
		flow_dir = flow

	func run(delta: float) -> void:
		_carry(delta)


class ChurnProbe extends ChurnGround:
	# Every cell `reach` cells round the start, rolled over often enough to be churned.
	func till(reach: int) -> void:
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				_cells[Vector2i(x, z)] = {"passes": 3, "last": 0.0, "left": 0.0}


class NeutralProbe extends World:
	func hit(push: Vector3) -> void:
		_on_neutral_player_hit(0.0, push, "works_surge")


class WakingProbe extends Waking:
	func hit(push: Vector3) -> void:
		_hurt("bite", push)


class RoofProbe extends PitProps:
	func land(player, middle: Vector3) -> void:
		_ctx = {"player": player}
		var slab := Load.new()
		slab.origin = middle
		_push_clear(slab)


class PileProbe extends MagnetPile:
	func run(scrap, middle: Vector3, delta: float) -> void:
		_scrap = scrap
		_terrain = scrap
		_middle = middle
		for i in SCRAP_EVERY:
			_carry_scrap(delta, 1.0)


# One piece of scrap beside the ball, moved the way the field moves it.
class ScrapDouble extends RefCounted:
	var piece := Vector3.ZERO
	var moved := 0.0
	func height(_x: float, _z: float) -> float:
		return 0.0
	func carry(drift: Callable, _ground: Callable, delta: float) -> int:
		var by: Vector3 = drift.call(piece) * delta
		piece += by
		moved += by.length()
		return 1


class WorldDouble extends Node:
	var ctx


# What the churned ground reads: a stage it churns on, no terrain under it.
class ChurnContext extends RefCounted:
	var player
	var root: Node3D
	var tuning
	var terrain = null
	var run := {"stage": 1}
	var flow = self

	func in_stage() -> bool:
		return true


# What a machine that hangs needs around it, and a machine that dies when told to.
class HungBody extends Node3D:
	signal died(at: Vector3, scrap: int)
	func hang(_at: Vector3, _lean: Basis, _delta: float) -> void:
		pass
	func unhang(_velocity: Vector3) -> void:
		pass


class HungEvents extends RefCounted:
	signal hung_machine_ended(holder: String, how: String, at: Vector3)
	signal hung_machine_passed(holder: String)


class HungWorld extends RefCounted:
	var player
	var spawner = self
	var events := HungEvents.new()
	var body: HungBody
	func spawn_enemy(_kind: String, _at: Vector3) -> Node3D:
		body = HungBody.new()
		return body


var t := T.new("world_momentum_test")
var _table := false
var _world: Node3D
var _player: PlayerBall
var _made: Array = []
var _scrap: ScrapDouble
var _reached := false


func _initialize() -> void:
	_table = OS.get_cmdline_user_args().has("--table")
	_run.call_deferred()


func _run() -> void:
	var found := _find_places()
	t.check("places that push the ball are found", found.size() >= 10, str(found.size()))
	var unknown := []
	for place in found:
		if not PLACES.has(place) and not ALONG_ONLY.has(place) and not THROWS.has(place) \
				and not OTHER_THINGS.has(place) and not HELD_ELSEWHERE.has(place):
			unknown.append(place)
	t.check("every place that pushes the ball is driven here", unknown.is_empty(), str(unknown))
	var forces := _find_forces()
	if T.plant_active("--plant-new-force"):
		forces["world/new_water.gd:push"] = 1
	var unwritten := []
	for place in forces:
		if forces[place] != FORCES.get(place, 0):
			unwritten.append("%s: %d in the source, %d written down" % [place, forces[place], FORCES.get(place, 0)])
	for place in FORCES:
		if not forces.has(place):
			unwritten.append("%s: gone from the source" % place)
	t.check("every force on the ball is written down", unwritten.is_empty(), str(unwritten))
	var stale := []
	for test in HELD_ELSEWHERE.values():
		t.check("%s is there to hold its throw" % test, FileAccess.file_exists("res://tests/%s.gd" % test))
	for place in PLACES.keys() + THROWS + OTHER_THINGS + HELD_ELSEWHERE.keys():
		var called := String(place).get_slice(" ", 0)
		if not found.has(called) and not forces.has(called):
			stale.append(place)
	t.check("every driver still has its place", stale.is_empty(), str(stale))
	var original := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for place in PLACES:
			await _measure(String(place), PLACES[place], hz)
		_hung_throw(hz)
		await _machine_throws(hz)
		await _fall_and_leap(hz)
	Engine.physics_ticks_per_second = original
	quit(t.verdict())


# `file:function` of every call that pushes the ball, the player's own moves aside. A push written as call("add_velocity") counts too.
# The title's sign carries the menu, and the scrap field carries scrap: neither holds the ball.
func _find_places() -> Dictionary:
	var found := {}
	var pushes := RegEx.create_from_string("\\.(shove|carry|set_velocity_now|add_velocity|set_live_velocity)\\(|\\bcall(_deferred)?\\(&?\"(shove|carry|set_velocity_now|add_velocity|set_live_velocity)\"")
	var declares := RegEx.create_from_string("^(static )?func (\\w+)")
	for path: String in _scripts("res://src"):
		var rel: String = path.trim_prefix("res://src/")
		var lines := FileAccess.get_file_as_string(path).split("\n")
		var inside := ""
		for line in lines:
			var head := declares.search(line)
			if head != null:
				inside = head.get_string(2)
			var code := String(line).get_slice("#", 0).replace("DamageRule.shove(", "").replace(".scrap.carry(", "").replace("_sign.carry(", "")
			if pushes.search(code) == null:
				continue
			var place := "%s:%s" % [rel, inside]
			if OWN_MOVES.has(rel) or OWN_MOVES.has(place):
				continue
			found[place] = true
	return found


# `file:function` of every call that puts a force on the ball, with how many each holds.
func _find_forces() -> Dictionary:
	var found := {}
	var calls := RegEx.create_from_string("\\b(add_external_accel\\(|crowd_control\\((?![^#]*, Vector3\\.ZERO))")
	var declares := RegEx.create_from_string("^(static )?func (\\w+)")
	for path: String in _scripts("res://src"):
		var inside := ""
		for line in FileAccess.get_file_as_string(path).split("\n"):
			var head := declares.search(line)
			if head != null:
				inside = head.get_string(2)
			if String(line).strip_edges().begins_with("func "):
				continue
			var count := calls.search_all(String(line).get_slice("#", 0)).size()
			if count > 0:
				var place := "%s:%s" % [path.trim_prefix("res://src/"), inside]
				found[place] = found.get(place, 0) + count
	return found


func _scripts(folder: String) -> Array:
	var out := []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			out.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(sub)))
	return out


func _start(velocity: Vector3, airborne: bool) -> void:
	_world = Node3D.new()
	root.add_child(_world)
	if not airborne:
		var floor_body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(400, 2, 400)
		shape.shape = box
		floor_body.add_child(shape)
		floor_body.position = Vector3(0, -1, 0)
		_world.add_child(floor_body)
	var events := GameEvents.new()
	_world.add_child(events)
	_player = PlayerBall.new()
	_world.add_child(_player)
	var at := Vector3(0, 30.0 if airborne else Tuning.RADIUS + 0.02, 0)
	_player.setup(Tuning.new(), events, at)
	_player.source = Intent.Scripted.new()
	_player.fit_class(ClassDef.by_id("runner_gunner"))
	_player.reset_to(at, velocity)


func _end() -> void:
	for node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()
	_world.free()
	ChallengeDials.set_overrides({})


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# Returns the call to make each tick (a force) or once (a hit). `push` is the way
# the world pushes, level.
func _driver(kind: String, push: Vector3, delta: float) -> Callable:
	var ball := _player.ball_position()
	var context := {"player": _player, "run": Run.new(), "calm": false, "camera": {"yaw": 0.0}}
	match kind:
		"boss":
			var boss := BossProbe.new()
			# His shove notes where the player was pushing, which is the stick turned by the view.
			context["camera"] = {"yaw": 0.0}
			boss.ctx = context
			_made.append(boss)
			return func(): boss.hit(push * 14.0 + Vector3.UP * 9.0)
		"net":
			var net := NetProbe.new()
			net.holds = {"player": _player}
			_made.append(net)
			# The wall faces the ball, a step ahead of it on its own way.
			var way := _flat(_player.state.velocity).normalized()
			var centre := ball + way * maxf(0.05, _player.state.velocity.length() * delta * 0.5)
			net.nets = [{"center": centre, "normal": -push, "side": push.cross(Vector3.UP), "low": ball.y - 20.0,
				"high": ball.y + 20.0, "live": true, "last": (ball - centre).dot(-push), "mesh": null},
				# A second net far off, so tearing the first does not end the netter.
				{"center": ball + Vector3.UP * 900.0, "normal": -push, "side": push.cross(Vector3.UP),
				"low": ball.y + 800.0, "high": ball.y + 1000.0, "live": true, "last": 0.0, "mesh": null}]
			return func(): net.run(delta)
		"aura":
			var net := NetProbe.new()
			net.holds = {"player": _player}
			_made.append(net)
			return func(): net.tear_live(_player, {"normal": push})
		"kite":
			var kite := KiteProbe.new()
			kite.holds = {"player": _player}
			kite.slipstream_active = true
			kite.slipstream_left = 3.0
			kite.slipstream_origin = ball - push
			# A wind square to the ball catches only one already heading down it.
			kite.slipstream_dir = push if absf(push.dot(_flat(_player.state.velocity).normalized())) > 0.1 \
				else push.rotated(Vector3.UP, deg_to_rad(20.0))
			_made.append(kite)
			return func(): kite.run(delta)
		"hull":
			var hull := HullProbe.new()
			_made.append(hull)
			return func(): hull.touch(context, ball - push * 3.0)
		"surge", "wash":
			var hazard := Hazard.new()
			_made.append(hazard)
			hazard.commit_lane("lane", Threat.Type.LANE, ball - push * 8.0, push, 0.0, 40.0, 12.0, 40.0, 1.0, 1.0)
			var state := {"dir": push, "props_broken_this_surge": true, "struck_enemies": {}, "ball_hit": false, "ball_hits": 0}
			var probe: Node3D = SurgeProbe.new() if kind == "surge" else WashProbe.new()
			_made.append(probe)
			return func():
				var v: Vector3 = _player.state.velocity
				var motion := {"pos": _player.ball_position(), "vel": v, "planar": _flat(v).length(), "riding": false}
				probe.run(context, state, hazard, motion, delta)
		"cave_in":
			var world := WorldDouble.new()
			world.ctx = context
			var cave := CaveProbe.new()
			cave.world = world
			_made.append_array([cave, world])
			return func(): cave.hit()
		"industrial":
			var world := WorldDouble.new()
			world.ctx = context
			var industrial := IndustrialProbe.new()
			industrial.world = world
			var hazard := Hazard.new()
			hazard.commit_lane("press", Threat.Type.LANE, ball - push * 4.0, push, 0.0, 8.0, 8.0, 20.0, 1.0, 1.0)
			_world.add_child(hazard)
			hazard.step(hazard.warn_seconds + 0.01)
			_made.append_array([industrial, world])
			return func(): industrial.strike({"kind": "industrial", "effect": {"damage": 1}},
				{"hazard": hazard, "hit": false, "struck": {}}, {"ball": _player.ball_position()})
		"natural":
			var world := WorldDouble.new()
			world.ctx = context
			var natural := NaturalProbe.new()
			natural.world = world
			_made.append_array([natural, world])
			return func(): natural.strike({"kind": "impact", "effect": {"damage": 1}}, _player.ball_position())
		"neutral":
			var probe := NeutralProbe.new()
			probe.ctx = context
			_made.append(probe)
			return func(): probe.hit(push * NeutralWorks.SURGE_BALL_TOSS + Vector3.UP * NeutralWorks.SURGE_BALL_LIFT)
		"hung":
			return func(): _smash_hung(true, delta)
		"drum":
			# The struck drum stands on the far side of the push. A second one far off keeps the field from paying.
			var drums := FenderRun.new()
			var foot := ball - push * FenderRun.DRUM_R
			drums.setup(context.merged({"root": {}}), {"drums": [[foot.x, foot.z], [900.0, 900.0]]}, func(_x, _z): return 0.0, Callable())
			_made.append(drums)
			return func(): drums.step(delta, _player.ball_position(), _player.state.velocity)
		"waking":
			var waking := WakingProbe.new()
			waking.ctx = context
			# The blow notes the time of its floors.
			waking.floors = Waking.WakingFloors.new()
			# Outside its fight a blow throws nobody.
			waking.state = Waking.FIGHT
			_made.append(waking)
			# As hard as its blows throw, from every side, also the ones its own aim avoids.
			return func(): waking.hit(push * 9.0 + Vector3.UP * 5.0)
		"roof":
			var roof := RoofProbe.new()
			_made.append(roof)
			# The slab's middle lies on the far side of the push, the ball still under it.
			return func(): roof.land(_player, ball - push * 3.0)
		"pile":
			var pile := PileProbe.new()
			_made.append(pile)
			_scrap = ScrapDouble.new()
			_scrap.piece = ball
			return func(): pile.run(_scrap, ball + push * 5.0, delta)
		"flood":
			var flood := _flood(ball + push * 300.0)
			return func():
				_player.add_external_accel(flood.external_accel(_player.ball_position(), _player.state.velocity))
				if T.plant_active("--plant-flood-brake"):
					_player.add_external_accel(-_player.state.velocity * Flood.DRAG)
		"carry":
			var sluice := SluiceProbe.new()
			_world.add_child(sluice)
			sluice.open(context, ball, push, 400.0)
			return func():
				sluice.run(delta)
				if T.plant_active("--plant-carry-brake"):
					_player.add_external_accel(-_flat(_player.state.velocity).normalized() * 8.0)
		"churn":
			ChallengeDials.set_overrides(ChallengeDials.parse(PackPressure.tune_spec("D")))
			var ground := ChurnContext.new()
			ground.player = _player
			ground.root = _world
			ground.tuning = _player.tuning
			var churn := ChurnProbe.new()
			churn.setup(ground)
			churn.till(12)
			return func():
				churn.step(delta)
				_reached = _reached or churn.level_at(_player.ball_position()) >= 2
				if T.plant_active("--plant-churn-brake"):
					_player.add_external_accel(-_flat(_player.state.velocity) * ChurnGround.DRAG * 2.0)
	return Callable()


# A flood at its height round `centre`, deep enough that a ball on the ground is wholly under.
func _flood(centre: Vector3) -> Flood:
	var flood := Flood.new()
	flood.cycle = FloodCycle.new()
	flood.cycle.phase = FloodCycle.HIGH
	flood.basin = {"centre": Vector2(centre.x, centre.z), "radius": 600.0, "depth": 8.0}
	_made.append(flood)
	return flood


# The ball flies from `height` with `up` m/s, in the air or in the flood. Gives how high it got and its last rise.
func _flight(height: float, up: float, seconds: float, hz: int, wet: bool) -> Vector2:
	var velocity := Vector3(14.0, up, 0.0)
	_start(velocity, true)
	_player.reset_to(Vector3(0.0, height, 0.0), velocity)
	var flood := _flood(Vector3(300.0, 0.0, 0.0))
	var peak := height
	for i in int(seconds * hz):
		if wet:
			_player.add_external_accel(flood.external_accel(_player.ball_position(), _player.state.velocity))
			if T.plant_active("--plant-flood-leap"):
				_player.add_external_accel(Vector3.DOWN * maxf(_player.state.velocity.y, 0.0) * Flood.DRAG)
		await physics_frame
		peak = maxf(peak, _player.ball_position().y)
	var out := Vector2(peak, _player.state.velocity.y)
	_end()
	return out


# Water catches a ball that falls into it and never holds down one that leaps out.
func _fall_and_leap(hz: int) -> void:
	var fell := await _flight(5.0, -14.0, 0.2, hz, false)
	var caught := await _flight(5.0, -14.0, 0.2, hz, true)
	t.check("the water catches a falling ball", caught.y >= fell.y + 4.0,
		"%.1f m/s up in water, %.1f in air at %d Hz" % [caught.y, fell.y, hz])
	var free := await _flight(1.0, 14.0, 1.2, hz, false)
	var leapt := await _flight(1.0, 14.0, 1.2, hz, true)
	t.check("a leap out of the water is not swallowed", leapt.x >= free.x - 0.05,
		"%.2f m high from the water, %.2f from the air at %d Hz" % [leapt.x, free.x, hz])


# The ball ends a machine that hangs a step ahead of it: on the line it reels itself in by, or with no line at all.
func _smash_hung(reeled: bool, delta: float) -> void:
	var around := HungWorld.new()
	around.player = _player
	var machine := HungMachine.new(around, "rake", "chaser")
	var at := _player.ball_position() + Vector3.UP * 2.0
	machine.hold(at, Basis.IDENTITY, delta)
	var kit = _player.kit
	var was := [kit.hooked, kit.anchor_body, kit.smash_left]
	if reeled:
		kit.hooked = true
		kit.anchor_body = around.body
		kit.smash_left = 1.0
	machine.hold(at, Basis.IDENTITY, delta)
	around.body.died.emit(at, 0)
	kit.hooked = was[0]
	kit.anchor_body = was[1]
	kit.smash_left = was[2]
	around.body.free()


# The throw off a smashed machine is the reward for reeling in: along the ball's way, never slower, and nothing to throw
# where there is no way.
func _hung_throw(hz: int) -> void:
	for speed: float in [0.0, 0.01, 0.3, 3.0, 7.0, 14.0, 28.0]:
		var roll := Vector3.RIGHT.rotated(Vector3.UP, 0.6) * speed
		var out := []
		for reeled: bool in [true, false]:
			_start(roll, true)
			var before := _flat(_player.state.velocity)
			_smash_hung(reeled, 1.0 / hz)
			if T.plant_active("--plant-standing-throw") and reeled:
				_player.shove(Vector3.BACK * HungMachine.THROW_MPS)
			out.append([before, _flat(_player.state.velocity)])
			_end()
		var was: Vector3 = out[0][0]
		var now: Vector3 = out[0][1]
		var at := "%.2f m/s at %d Hz: %s to %s" % [speed, hz, was, now]
		t.check("a smashed machine never slows the ball", now.length() >= was.length() - 0.001, at)
		t.check("a smashed machine never turns the ball", was.length() < 0.001 or was.angle_to(now) < 0.01, at)
		if speed < 1.0:
			t.check("a ball that hardly moves is not thrown", now.length() <= was.length() * 2.0 + 0.001, at)
		elif speed >= HungMachine.THROW_MPS:
			t.check("a rolling ball gets the whole throw", absf(now.length() - was.length() - HungMachine.THROW_MPS) < 0.01, at)
		t.check("a machine nobody reeled in throws nobody", out[1][0].is_equal_approx(out[1][1]), "%.2f m/s at %d Hz: %s" % [speed, hz, out[1]])


# The ball rolls into each machine of the Pit's own line, on a flat floor, and the line's own tick throws it.
func _machine_throws(hz: int) -> void:
	_start(Vector3.ZERO, false)
	var line: ThrowLine = BrakingLine.new() if T.plant_active("--plant-braking-machine") else ThrowLine.new()
	_world.add_child(line)
	line.setup({"player": _player, "camera": null, "events": _player.events, "root": {}}, ThrowLine.rows_of("park_pit")[0],
		func(_x, _z): return 0.0, 26.0)
	var throws := []
	line.thrown.connect(func(hit: Dictionary): throws.append([hit["id"], _flat(_player.state.velocity).length()]))
	for i in line.machines.machines.size():
		var row: Dictionary = line.machines.machines[i]["row"]
		var out := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(row["face_deg"])))
		for speed: float in THROW_SPEEDS:
			for angle: float in THROW_ANGLES:
				throws.clear()
				line.machines.reset()
				var from := out.rotated(Vector3.UP, deg_to_rad(angle))
				_player.reset_to(line.machines.strike_point(i) + from * maxf(1.0, speed * 0.1) + Vector3.UP * 0.02, -from * speed)
				var ticks := 0
				while throws.is_empty() and ticks < hz:
					await physics_frame
					ticks += 1
				var least := INF
				for k in ceili(hz * THROW_WATCH_S):
					await physics_frame
					least = minf(least, _flat(_player.state.velocity).length())
				var at := "%s at %.0f m/s, %.0f deg, %d Hz: %s, then no slower than %.1f" % [row["id"], speed, angle, hz, throws, least]
				t.check("a ball that rolls into a throwing machine is thrown once", throws.size() == 1 and throws[0][0] == row["id"], at)
				if not throws.is_empty():
					t.check("a throwing machine never slows the ball", least >= throws[0][1] - 0.01, at)
				if _table:
					print("THROW|%s" % at)
	_end()


# One case: settle, then apply for `ticks` and watch every step. With no kind it
# is the control, the same ball left alone.
func _case(kind: String, row: Dictionary, speed: float, heading: String, hz: int) -> Dictionary:
	var push := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(HEADINGS[heading]))
	# A net is a wall the ball runs into: across is a glancing approach.
	if row.get("net", false):
		push = Vector3.LEFT.rotated(Vector3.UP, deg_to_rad(45.0 if heading == "across" else 0.0))
		if heading == "against":
			push = Vector3.LEFT.rotated(Vector3.UP, deg_to_rad(-45.0))
	_start(Vector3.RIGHT * speed, bool(row.get("airborne", false)))
	for i in 4:
		await physics_frame
	var delta := 1.0 / hz
	var apply := _driver(kind, push, delta) if kind != "" else Callable()
	if T.plant_active("--plant-flip-hit") and kind == "cave_in":
		apply = func(): _player.set_velocity_now(-_player.state.velocity)
	if T.plant_active("--plant-braking-wind") and kind == "wash":
		apply = func(): _player.add_external_accel(-_flat(_player.state.velocity).normalized() * 40.0)
	var against := func(): _player.add_velocity(-_flat(_player.state.velocity).normalized() * 1.0)
	if T.plant_active("--plant-waking-brake") and kind == "waking" or T.plant_active("--plant-roof-brake") and kind == "roof" \
			or T.plant_active("--plant-pile-drag") and kind == "pile":
		apply = against
	var before: Vector3 = _player.state.velocity
	var last := before
	var seen := {"lost": 0.0, "turned": 0.0, "against": 0.0}
	var top_up := before.y
	for i in int(hz * 0.7):
		if apply.is_valid() and (i == 0 or row.get("force", false) or row.get("net", false)):
			var was: Vector3 = _player.state.velocity
			apply.call()
			var push_now: Vector3 = _player.state.velocity - was + _player.body().external_accel * delta
			_weigh(seen, _flat(was), _flat(push_now))
		await physics_frame
		last = _player.state.velocity
		top_up = maxf(top_up, last.y)
	_end()
	seen.merge({"before": before, "after": last, "up": top_up})
	return seen


# One push against a rolling ball: the share of its speed it takes, how far it
# turns it, and how much of it points back against the roll.
func _weigh(seen: Dictionary, roll: Vector3, push_now: Vector3) -> void:
	if roll.length() < ROLLING:
		return
	var then := roll + push_now
	seen.lost = maxf(seen.lost, (roll.length() - then.length()) / roll.length())
	seen.turned = maxf(seen.turned, rad_to_deg(roll.angle_to(then)))
	seen.against = maxf(seen.against, -push_now.dot(roll.normalized()))


func _line_kept(row: Dictionary, hz: int) -> bool:
	_start(Vector3.RIGHT * 14.0, bool(row.get("airborne", false)))
	for i in 4:
		await physics_frame
	_player.grapple_to(_player.ball_position() + Vector3(4.0, 12.0, 0.0))
	await physics_frame
	var hooked: bool = _player.kit.hooked
	var apply := _driver(row.drive, Vector3.BACK, 1.0 / hz)
	for i in 8:
		if T.plant_active("--plant-line-cut") and row.drive == "cave_in":
			_player.cut_line("cave_in")
		apply.call()
		await physics_frame
	var kept: bool = hooked and _player.kit.hooked
	_end()
	return kept


func _measure(place: String, row: Dictionary, hz: int) -> void:
	var worst := {"lost": 0.0, "turned": 0.0, "against": 0.0}
	var moved := 0.0
	var lifted := 0.0
	var drawn := INF
	_reached = false
	for speed in SPEEDS:
		for heading in HEADINGS:
			if speed == 0.0 and heading != "with":
				continue
			var hit := await _case(row.drive, row, speed, heading, hz)
			if row.get("scrap_only", false):
				drawn = minf(drawn, _scrap.moved)
			var alone := await _case("", row, speed, heading, hz)
			var before := _flat(hit.before)
			var after := _flat(hit.after)
			var turn := rad_to_deg(before.angle_to(after)) if before.length() > 0.5 and after.length() > 0.5 else 0.0
			moved = maxf(moved, ((hit.after as Vector3) - (alone.after as Vector3)).length())
			if speed == 0.0:
				lifted = maxf(lifted, float(hit.up))
			for key in worst:
				worst[key] = maxf(worst[key], float(hit[key]))
			if _table:
				print("TABLE|%s|%d|%.0f|%s|%.1f|%.1f|%.0f" % [place, hz, speed, "" if speed == 0.0 else heading,
					before.length(), after.length(), turn])
	# Labels name the rule, so a planted fault is matched by it; the place is in the detail.
	var at := "%s at %d Hz" % [place, hz]
	t.check("the world never takes a tenth of a rolling ball's speed in one step", worst.lost <= MOST_LOST,
		"%s: %.0f%%" % [at, worst.lost * 100.0])
	t.check("a hit never turns a rolling ball", worst.turned <= MOST_TURN_DEG, "%s: %.1f deg in one step" % [at, worst.turned])
	t.check("the world never brakes a rolling ball", worst.against <= 0.01, "%s: %.2f m/s against the roll" % [at, worst.against])
	if row.get("inert", false):
		t.check("the churned ground reaches the ball", _reached, at)
	elif row.get("lifts", false):
		t.check("a hit that lifts still lifts a standing ball", lifted >= 3.0, "%s: %.1f m/s up" % [at, lifted])
	elif row.get("scrap_only", false):
		t.check("what only moves scrap leaves the ball alone", moved <= 0.01 and drawn >= 1.0, "%s: ball %.3f m/s, scrap %.1f m" % [at, moved, drawn])
	else:
		t.check("the ball still feels it", moved >= float(row.get("feels", 3.0)), "%s: %.1f m/s" % [at, moved])
	var kept := await _line_kept(row, hz)
	t.check("the line stays", kept, at)
	if _table:
		print("LINE|%s|%d|%s" % [place, hz, "kept" if kept else "cut"])
