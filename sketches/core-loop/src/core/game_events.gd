extends Node

const MomentRows := preload("res://src/core/moment_rows.gd")

signal run_started(class_id: String)
signal flow_changed(state: String)
signal world_entered(world: int)
signal stage_entered(stage: int, retry: bool)
signal stage_cleared(stage: int)
signal run_ended(won: bool)
signal beacon_charge_changed(fraction: float)
signal beacon_unsealed(stage: int)
signal warden_sighted(stage: int)
signal warden_engaged(stage: int)
signal quick_break(stage: int, seconds: float, at: Vector3)
signal stage_content_cleared(reason: String)

signal scrap_collected(amount: int, at: Vector3, total: int)
signal cogs_collected(amount: int, total: int)
signal part_gained(part_id: String, source: String)
# Set while part_gained is told of a part still flying to the ball: what shows or sounds at the ball waits this long
# (SignalWire.listen_part_shown). The part itself works at once.
var part_on_its_way_s := 0.0
# One more than the part can hold: it went for cogs instead.
@warning_ignore("unused_signal")
signal part_surplus(part_id: String, cogs: int)
signal panel_gained(panel_id: String, count: int, at: Vector3, jackpot: bool)
signal evolution_fired(part_id: String)
# A hunted pair (build/hunts.gd): one half is held, its guard is behind, both halves are held.
signal hunt_opened(pair_id: String)
signal hunt_locked(pair_id: String)
# The locked halves have turned home on the ball: the moment to see and hear.
signal hunt_closed(pair_id: String)
signal player_hit(amount: float, source: String)
# Everything shown about one accepted blow, sent once by run_state just before
# player_hit: amount, lost (what armour and health paid of it), source, from (Vector3.INF when it
# has no side), attack, marked, shove and the physics frame.
signal player_blow(blow: Dictionary)
# A strike slid off a ball at speed: it cost nothing. `from` is where the attacker stands, like `side` in player_blow.
signal blow_glanced(from: Vector3)
# A spare frame took a blow that would have ended the run, once a run. `hp` is what is left.
@warning_ignore("unused_signal")
signal death_averted(hp: float)
signal escape_window(seconds: float)
signal player_died
signal enemy_killed(kind: String, at: Vector3, scrap_value: int)
signal milestone_won(event_id: String)
signal heft_class_changed(heft_class: int, heft: float)
@warning_ignore("unused_signal")
signal weight_lifted(heft: float)
signal heft_class_dropped(heft_class: int, heft: float)
signal scrap_lost(amount: int, at: Vector3, total: int, cause: String)
signal core_gained(source: String, at: Vector3, count: int)

signal synergy_discovered(synergy_id: String, category: String, first_time: bool)
signal interaction_found(description: String)

signal jumped(air: bool)
signal boosted(direction: Vector3)
signal dashed(direction: Vector3)
signal landed(impact: float)
signal bumped(at: Vector3, normal: Vector3, speed: float)
signal slammed(at: Vector3, strength: float, flatness: float)
signal carved(at: Vector3, seconds: float, speed: float)
signal drop_landed(hit_count: int)
signal missed_drop
signal grapple_fired(anchor: Vector3)
signal grapple_released
signal harpoon_bit(enemy: Node3D, at: Vector3)
signal harpoon_smashed(enemy: Node3D, at: Vector3, speed: float)
signal mounted(at: Vector3, banked_speed: float)
signal dismounted(velocity: Vector3)

signal enemy_spawned(enemy: Node3D, kind: String)
# The ball carries this many rammed machines now.
@warning_ignore("unused_signal")
signal machine_loaded(enemy: Node3D, count: int)
# The player threw a machine that the ball carries. `enemy` is null once its wreck is all there is.
@warning_ignore("unused_signal")
signal machine_thrown(enemy: Node3D, from: Vector3, way: Vector3, on_beat: bool)
signal enemy_struck(enemy: Node3D, kind: String, force: float)
signal shot_fired(weapon_id: String, from: Vector3, to: Vector3)
# Tally called the crew: home, or at a machine, and so many heard it. None: nobody was there to hear.
@warning_ignore("unused_signal")
signal crew_called(home: bool, on_beat: bool, heard: int)
@warning_ignore("unused_signal")
signal crew_joined(at: Vector3)
signal special_used(special_id: String, at: Vector3)
signal strike_deflected(enemy: Node3D, kind: String, punch: float, plating: float)

signal reward_offered(offers: Array)
signal reward_chosen(part_id: String)
signal element_resolved(element_id: String, material_id: String, behaviour: String, at: Vector3)

signal event_announced(event_id: String, seconds_until: float, at: Vector3)
signal event_started(event_id: String)
signal event_ended(event_id: String, outcome: String)
signal event_progress(event_id: String, fraction: float)
signal launched(velocity: Vector3)
# A park that plays as a table (world/park_table.gd): a lit shot was made and the chain stands at `mult`; the mode or the
# peak has begun ("mode", "peak") or is over (""); the chain ended and paid, or its pot was banked and it starts again.
@warning_ignore("unused_signal")
signal table_shot(id: String, at: Vector3, mult: int)
@warning_ignore("unused_signal")
signal table_phase(phase: String)
# A machine beaten in the mode brought its peak this near, from 0 to 1.
@warning_ignore("unused_signal")
signal table_rises(share: float)
@warning_ignore("unused_signal")
signal table_chain_ended(mult: int, pay: float)
# A machine thrown through an open shot paid at once. The chain runs on.
@warning_ignore("unused_signal")
signal table_throw_paid(pay: float)
# The piece of the running peak was fetched.
@warning_ignore("unused_signal")
signal table_piece_paid()
# The ball made a move of this kind and the chain has so many steps, or "" when a poor landing or a hit took its moves, or "lost"
# when a hit took its pot.
@warning_ignore("unused_signal")
signal table_move(kind: String, steps: int)
signal pressure_changed(pressure: float)
signal threat_rose(tier: int)

signal boss_arena_entered
signal boss_phase_changed(phase: int, name: String)
signal boss_attack_telegraphed(attack_id: String, seconds_until: float)
signal fight_phase_changed(fight_id: String, phase: int, phases: int)
signal attack_cued(fight_id: String, attack_id: String, seconds_until: float)
signal boss_weak_point_hit(point_id: String)
signal boss_reeled(at: Vector3, scrap: int)
signal boss_defeated
signal boss_spoke(line_id: String)
signal quiet_scene(on: bool)

signal enemy_rebounded(enemy: Node3D, speed: float)
signal enemy_pinned(enemy: Node3D, damage: float)
signal enemy_ringed_out(kind: String, at: Vector3)
# A beaten heavy machine has just gone off shift.
signal pack_offshift(kind: String, at: Vector3)
# A pack at its nest has come into earshot, and each time its little scene lands.
signal pack_idle(kind: String, at: Vector3)
signal pack_work(kind: String, at: Vector3)
signal enemy_walled(enemy: Node3D, at: Vector3, normal: Vector3, speed: float)
# The first touch of the ground after it hung in the air, at its feet.
signal enemy_fell(at: Vector3, speed: float)
signal vault_kicked(at: Vector3, speed: float)
signal gauge_charging(ability_id: String)
signal gauge_released(ability_id: String, fraction: float)
signal gauge_cancelled(ability_id: String, reason: String)
signal sprint_started(direction: Vector3)
signal cc_ignored(kind: String)
signal cloak_started(seconds: float)
signal cloak_broken(reason: String)
signal sticky_detonated(at: Vector3, crit: bool)
signal rocket_jumped(at: Vector3, speed: float)
signal blink_used(from: Vector3, to: Vector3)
signal arc_slammed(at: Vector3)
signal skid_smashed(at: Vector3, hits: int)
signal demo_slammed(at: Vector3)
signal tree_offered(class_id: String, depth: int, choices: Array)
signal tree_picked(class_id: String, node_id: String, depth: int)

signal caisson_knock(at: Vector3, speed: float)
signal caisson_roof(at: Vector3)
# It lies now. `clear` turns true once the ball is off it: only then is it solid and can be ridden.
signal rail_fell(rail: Dictionary)
signal world_fact(kind: String, at: Vector3)

signal hold_started(kind: String, at: Vector3)
signal hold_broken(kind: String, method: String)
signal hold_ended(kind: String, reason: String)
signal tenacity_gained(seconds: float)
signal pack_arrived(faction: String, at: Vector3, kinds: Array)
signal shield_vaulted(at: Vector3, speed: float)
signal vent_charging(at: Vector3, seconds: float)
signal vent_erupted(at: Vector3)
signal swarm_scattered(at: Vector3, drones: int)
signal mind_adapted(habit: String, icon: String)
signal weak_point_opened(point_id: String, at: Vector3, seconds: float)

signal near_miss(kind: String, at: Vector3)
# A machine too fast to be solid went through the ball, which did not ram it.
signal machine_passed(at: Vector3)
# Something worth a remark, named by a row of moment_rows.gd.
signal moment_seen(moment: String, detail: Dictionary)
signal interact_armed(family: String, device_id: String, at: Vector3)
signal field_tool(id: String, phase: String, at: Vector3)
signal interact_fired(family: String, device_id: String, at: Vector3)
signal ambush_ended(device_id: String, won: bool, at: Vector3)
# `how` is "killed", "torn" or "let_go": see hung_machine.gd.
signal hung_machine_ended(holder_id: String, how: String, at: Vector3)
# The ball has gone by it, once. It may stay at its work for a while yet.
signal hung_machine_passed(holder_id: String)
signal bet_resolved(device_id: String, won: bool, stake: int, at: Vector3)

signal line_state_changed(state: String, target: Node3D, at: Vector3, cause: String)
signal verb_failed(verb: String, reason: String, at: Vector3)
# A hook leaves the ball with nothing in reach. It is told as empty only once it is home (line_state_changed).
signal hook_thrown_empty
# The hook came off with its work not done. `reason` is "slipped" (it lost its hold) or "early" (let go before a held pull
# was done). A release that was meant, after a catch or a swing, never sends it. It comes just before the line_state_changed
# that ends the line, so whoever hears both knows by then which end it is.
signal hook_went_slack(reason: String, at: Vector3)
signal prompt_shown(verb: String)
signal cause_armed(id: String)
signal cause_fired(id: String, target: Node3D, at: Vector3)
signal posture_changed(enemy: Node3D, posture: float, staggered: bool)
@warning_ignore("unused_signal")
signal core_loaded(at: Vector3)
signal activity_done(id: String, at: Vector3)
signal achievement_earned(id: String)
signal rescue_completed(quest_id: String)

signal slot_selected(slot: String, reason: String)
signal slot_cast(slot: String, ability_id: String, at: Vector3)
signal line_skill_loaded(ability_id: String, seconds: float)
signal line_skill_fired(ability_id: String, target: Node3D, at: Vector3, on: String)
signal line_skill_expired(ability_id: String)
signal active_fired(active_id: String, at: Vector3, count: int)
signal active_heat(active_id: String, at: Vector3, fraction: float)
signal ultimate_ready(ultimate_id: String)
signal ultimate_started(ultimate_id: String, path: String, from: Vector3, to: Vector3, seconds: float)
signal ultimate_peak(ultimate_id: String, at: Vector3)
signal ultimate_landed(ultimate_id: String, at: Vector3, hits: int, damage: float)
signal ultimate_cancelled(ultimate_id: String, reason: String, refunded: bool)

signal special_broken(kind: String)
signal radio_take_found(take_id: String, tier: String, source: String)
signal relay_stake_paid(stakes: int)
signal trade_taken(kind: String, at: Vector3)
signal maker_set_completed(maker: String, bonus: String)
signal overflow_cashed(active_id: String, pieces: int)
# The fires, water and wax of a stage stand. `works` is a HeatWorks and goes with the stage.
signal heat_laid(works: Node3D)
# The crews of a stage are at work. `crews` is a world/crews.gd and goes with the stage.
signal crews_laid(crews: Node3D)
# The great ball rolls through this stage. `ball` is a GreatRound and goes with the stage.
signal great_ball_rolls(ball: Node3D)
# Prizes hang in the open of a stage. `prizes` is a HungPrizes and goes with the stage.
signal prizes_hung(prizes: Node3D)
# The bells of a stage hang in their gates. `bells` is a world/track_bells.gd and goes with the stage.
signal bells_hung(bells: Node3D)
# The great ball's sidings, with their points and walls. `sidings` is a world/great_sidings.gd and goes with the great ball.
signal sidings_laid(sidings: Node3D)

var consumable_used: Signal
var environment_baited_kill: Signal
var lunch_eaten: Signal


func hang_bells(bells: Node3D) -> void:
	bells_hung.emit(bells)


func lay_sidings(sidings: Node3D) -> void:
	sidings_laid.emit(sidings)


func lay_crews(crews: Node3D) -> void:
	crews_laid.emit(crews)


func _init() -> void:
	# A build under test says so when somebody sends a moment that has no row.
	if OS.is_debug_build():
		moment_seen.connect(func(moment: String, _detail: Dictionary):
			if not MomentRows.ROWS.has(moment):
				push_warning("moment_seen: no row for '%s' in moment_rows.gd" % moment))
	add_user_signal("consumable_used", [
		{"name": "consumable_id", "type": TYPE_STRING},
		{"name": "at", "type": TYPE_VECTOR3},
	])
	consumable_used = Signal(self, &"consumable_used")
	add_user_signal("environment_baited_kill", [
		{"name": "enemy_pos", "type": TYPE_VECTOR3},
		{"name": "cause", "type": TYPE_STRING},
	])
	environment_baited_kill = Signal(self, &"environment_baited_kill")
	add_user_signal("lunch_eaten")
	lunch_eaten = Signal(self, &"lunch_eaten")


static func signal_names() -> PackedStringArray:
	var names := PackedStringArray()
	var instance := new()
	var script: Script = instance.get_script()
	instance.free()
	for info in script.get_script_signal_list():
		names.append(info["name"])
	return names
