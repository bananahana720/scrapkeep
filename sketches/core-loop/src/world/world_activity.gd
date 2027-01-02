extends RefCounted
## Polymorphic WorldActivity behaviors for all 16 live park and pocket activity kinds (F13).

const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const SurvivalCount := preload("res://src/world/survival_count.gd")
const StocktakeDress := preload("res://src/world/stocktake_dress.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const ParkGiven := preload("res://src/core/park_given.gd")


class ActivityHost extends RefCounted:
	var ctx: Object = null
	var graph: Variant = null
	var elite_arrivals := 0
	var ring_height := 8.0
	var outpost_warning := 0.75
	var activity_music: Callable
	var cue: Callable
	var finish: Callable
	var watch_pickup: Callable
	var watch_round_pickups: Callable
	var lay_round_reward: Callable
	var spawn_pocket_pack: Callable
	var spawn_pack: Callable
	var release_crew: Callable
	var host_camp_machine: Callable
	var is_camp_machine_broken: Callable
	var camp_destructibles: Callable
	var mouth_clear: Callable
	var build_hazard: Callable
	var begin_hazards: Callable
	var advance_hazards: Callable
	var show_reward: Callable
	var build_trade: Callable
	var watch_trade: Callable
	var build_altar: Callable
	var build_cache: Callable
	var build_relay: Callable
	var watch_relay: Callable
	var build_surge: Callable
	var watch_surge: Callable
	var watch_yard: Callable
	var watch_gate: Callable
	var watch_wall: Callable
	var open_back_wall: Callable
	var let_rest: Callable
	var warden_first: Callable
	var alive: Callable
	var hurt: Callable
	var planar: Callable
	var is_part: Callable
	var pay_round: Callable
	var begin_round: Callable
	var next_wave: Callable
	var elite_clear: Callable
	var remember: Callable
	var pay_piece: Callable
	var sluice_closed_emit: Callable
	var on_elite_arrival: Callable
	var connect_elite_died: Callable

	func clear() -> void:
		ctx = null
		graph = null
		activity_music = Callable()
		cue = Callable()
		finish = Callable()
		watch_pickup = Callable()
		watch_round_pickups = Callable()
		lay_round_reward = Callable()
		spawn_pocket_pack = Callable()
		spawn_pack = Callable()
		release_crew = Callable()
		host_camp_machine = Callable()
		is_camp_machine_broken = Callable()
		camp_destructibles = Callable()
		mouth_clear = Callable()
		build_hazard = Callable()
		begin_hazards = Callable()
		advance_hazards = Callable()
		show_reward = Callable()
		build_trade = Callable()
		watch_trade = Callable()
		build_altar = Callable()
		build_cache = Callable()
		build_relay = Callable()
		watch_relay = Callable()
		build_surge = Callable()
		watch_surge = Callable()
		watch_yard = Callable()
		watch_gate = Callable()
		watch_wall = Callable()
		open_back_wall = Callable()
		let_rest = Callable()
		warden_first = Callable()
		alive = Callable()
		hurt = Callable()
		planar = Callable()
		is_part = Callable()
		pay_round = Callable()
		begin_round = Callable()
		next_wave = Callable()
		elite_clear = Callable()
		remember = Callable()
		pay_piece = Callable()
		sluice_closed_emit = Callable()
		on_elite_arrival = Callable()
		connect_elite_died = Callable()

	func emit_event(sig_name: String, args: Array) -> void:
		var events: Object = ctx.get("events")
		var sig: Signal = Signal(events, sig_name)
		var _err: Variant = sig.emit.callv(args)


@abstract
class Behavior extends RefCounted:
	@abstract func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void

	func needs_rule_copy(_spec: Dictionary) -> bool: return false
	func configure_rule(_s: Node3D, _spec: Dictionary) -> void: pass
	func build_visual(_host: ActivityHost, _s: Node3D, _spec: Dictionary) -> void: pass
	func after_interior(_host: ActivityHost, _s: Node3D) -> void: pass
	func on_attach(_host: ActivityHost, _s: Node3D, _entry: Dictionary) -> void: pass
	func is_pocket() -> bool: return false
	func is_trade() -> bool: return false
	func step_pocket(_host: ActivityHost, _s: Node3D, _delta: float, _ball: Vector3) -> void: pass
	func on_step_back(_host: ActivityHost, _s: Node3D) -> void: pass
	func in_progress(s: Node3D) -> bool: return bool(s.get("started")) or float(s.get("warning_left")) >= 0.0
	func is_begun(_host: ActivityHost, s: Node3D) -> bool: return not bool(s.get("done")) and not bool(s.get("failed")) and bool(s.get("started"))
	func hand_metres(host: ActivityHost, s: Node3D, ball: Vector3) -> float: return float(host.planar.call(ball, s.global_position))
	func save_under_way(_s: Node3D) -> Dictionary: return {}
	func restore_under_way(_host: ActivityHost, _s: Node3D, _left: Dictionary) -> void: pass
	func on_stand_over(_host: ActivityHost, _s: Node3D, _over: Dictionary) -> void: pass
	func pickup_lift(_s: Node3D) -> float: return 0.0
	func reward_suffix(_s: Node3D) -> String: return "clear"
	func skip_finish_clear_cue() -> bool: return false
	func finish_early_return(_host: ActivityHost, _s: Node3D, _at: Vector3) -> bool: return false
	func uses_reward_parts_on_finish() -> bool: return false
	func uses_pocket_view_for_pickup() -> bool: return false


static func create(id: String) -> Behavior:
	match id:
		"enemy_camp": return EnemyCampBehavior.new()
		"ambush_altar": return AmbushAltarBehavior.new()
		"cracked_cache": return CrackedCacheBehavior.new()
		"hold_the_relay": return HoldRelayBehavior.new()
		"stocktake_yard", "stocktake_muster": return StocktakeBehavior.new()
		"surge_run": return SurgeRunBehavior.new()
		"hauler_bounty": return HaulerBountyBehavior.new()
		"trade_risk", "trade_safe", "curse", "sacrifice": return TradeBehavior.new()
		"arena": return ArenaBehavior.new()
		"elite_arena": return EliteArenaBehavior.new()
		"round_arena": return RoundArenaBehavior.new()
		"ambush": return AmbushPocketBehavior.new()
	assert(false, "Unknown activity kind: %s" % id)
	return null


class EnemyCampBehavior extends Behavior:
	func needs_rule_copy(_spec: Dictionary) -> bool: return true

	func configure_rule(s: Node3D, spec: Dictionary) -> void:
		var rule: Dictionary = s.get("rule")
		rule["pack"] = spec.get("pack", rule["pack"])

	func build_visual(host: ActivityHost, s: Node3D, spec: Dictionary) -> void:
		var interior: Dictionary = s.get("interior")
		if not spec.has("home") and (spec.has("site") or not interior.is_empty()):
			host.build_hazard.call(s)

	func on_attach(host: ActivityHost, s: Node3D, entry: Dictionary) -> void:
		var spec: Dictionary = entry["spec"]
		if spec.has("home"):
			s.set("camp_piece_id", "camp_" + String(spec["home"]))
			var rule: Dictionary = s.get("rule")
			var rule_pack: Array = rule["pack"]
			s.set("camp_enemy_kind", String(rule_pack[0]))
			s.set("started", true)
		else:
			host.host_camp_machine.call(s)

	func is_begun(host: ActivityHost, s: Node3D) -> bool:
		if bool(s.get("done")) or bool(s.get("failed")) or not bool(s.get("started")):
			return false
		var pack: Array = s.get("pack")
		return bool(s.get("camp_broken")) or bool(s.get("crew_left")) or int(host.alive.call(pack)) < pack.size() \
			or pack.any(func(enemy: Variant) -> bool: return bool(host.hurt.call(enemy)))

	func on_stand_over(host: ActivityHost, s: Node3D, _over: Dictionary) -> void:
		var piece_id := String(s.get("camp_piece_id"))
		if piece_id.begins_with("activity_camp_"):
			s.set("camp_broken", true)
			var pieces: Object = host.camp_destructibles.call()
			if pieces != null:
				pieces.call("settle_broken", piece_id)

	func pickup_lift(s: Node3D) -> float:
		var piece_id := String(s.get("camp_piece_id"))
		return EnemyCampBodies.remains_height(String(s.get("camp_enemy_kind"))) + 0.5 if piece_id != "" else 0.0

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		if bool(s.get("done")):
			return
		var machine_dead := bool(host.is_camp_machine_broken.call(s))
		var pack: Array = s.get("pack")
		if machine_dead:
			if int(host.alive.call(pack)) == 0:
				host.finish.call(s, s.global_position)
			elif s.get("stakes") != null and not bool(s.get("crew_left")):
				s.set("crew_left", true)
				var rule: Dictionary = s.get("rule")
				var pay: Dictionary = rule["pay"]
				var stakes: Object = s.get("stakes")
				stakes.call("set_stakes", pay.merged({"held_do": "Smash its crew for a part"}, true))
			host.advance_hazards.call(s, delta, ball)
			return
		if not bool(s.get("started")):
			if bool(host.ctx.get("calm")) or not bool(host.ctx.call("can_spawn")) or bool(host.warden_first.call()):
				host.advance_hazards.call(s, delta, ball)
				return
			var warning_left := float(s.get("warning_left"))
			var rule: Dictionary = s.get("rule")
			if warning_left < 0.0:
				if float(host.planar.call(ball, s.global_position)) <= float(rule["ring"]) \
						and absf(ball.y - s.global_position.y) <= host.ring_height \
						and bool(host.mouth_clear.call(s, ball)):
					var pieces: Object = host.camp_destructibles.call()
					pieces.call("open_piece_door", String(s.get("camp_piece_id")))
					s.set("warning_left", host.outpost_warning)
					host.activity_music.call(String(s.get("id")), "telegraph", "")
			else:
				warning_left -= delta
				s.set("warning_left", warning_left)
				if warning_left <= 0.0:
					s.set("warning_left", -1.0)
					if bool(host.mouth_clear.call(s, ball)):
						host.release_crew.call(s)
		elif int(host.alive.call(pack)) == 0 and machine_dead:
			host.finish.call(s, s.global_position)
		host.advance_hazards.call(s, delta, ball)


class AmbushAltarBehavior extends Behavior:
	func needs_rule_copy(_spec: Dictionary) -> bool: return true

	func configure_rule(s: Node3D, spec: Dictionary) -> void:
		var pack_spec: Array = spec.get("pack", [])
		if not pack_spec.is_empty():
			var rule: Dictionary = s.get("rule")
			rule["pack"] = pack_spec.duplicate()

	func build_visual(host: ActivityHost, s: Node3D, _spec: Dictionary) -> void:
		host.build_altar.call(s)

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		if bool(s.get("done")):
			return
		if not bool(s.get("started")):
			if not bool(host.ctx.get("calm")) and bool(host.ctx.call("can_spawn")) and not bool(host.warden_first.call()):
				var rule: Dictionary = s.get("rule")
				if float(host.planar.call(ball, s.global_position)) <= float(rule["ring"]) \
						and absf(ball.y - s.global_position.y) <= host.ring_height:
					host.spawn_pack.call(s)
					if bool(s.get("started")):
						host.activity_music.call(String(s.get("id")), "telegraph", "")
		elif int(host.alive.call(s.get("pack"))) == 0 and bool(host.is_camp_machine_broken.call(s)):
			host.emit_event("ambush_ended", [String(s.get("id")), true, s.global_position])
			host.finish.call(s, s.global_position)
		host.advance_hazards.call(s, delta, ball)


class CrackedCacheBehavior extends Behavior:
	func build_visual(host: ActivityHost, s: Node3D, _spec: Dictionary) -> void:
		host.build_cache.call(s)

	func on_stand_over(host: ActivityHost, s: Node3D, _over: Dictionary) -> void:
		var wall: Node3D = s.get("wall")
		if wall != null:
			wall.position += Vector3.DOWN * 400.0
			wall.visible = false
			host.open_back_wall.call(s)
			var lock: Object = s.get("lock")
			if lock != null:
				lock.call("give")
			if s.has_meta("front_state"):
				var fstate: Dictionary = s.get_meta("front_state")
				SecretFronts.stand_open(s, fstate)

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		host.watch_gate.call(s, ball, delta)
		host.watch_wall.call(s, ball)
		host.advance_hazards.call(s, delta, ball)


class HoldRelayBehavior extends Behavior:
	func needs_rule_copy(_spec: Dictionary) -> bool: return true

	func configure_rule(s: Node3D, spec: Dictionary) -> void:
		var pack_spec: Array = spec.get("pack", [])
		if not pack_spec.is_empty():
			var rule: Dictionary = s.get("rule")
			rule["pack"] = pack_spec.duplicate()

	func build_visual(host: ActivityHost, s: Node3D, _spec: Dictionary) -> void:
		host.build_relay.call(s)

	func on_step_back(host: ActivityHost, s: Node3D) -> void:
		var relay: Object = s.get("relay")
		if relay != null:
			relay.call("call_off")
			host.let_rest.call(s)
			host.emit_event("event_ended", [String(s.get("id")), "canceled"])

	func on_stand_over(_host: ActivityHost, s: Node3D, _over: Dictionary) -> void:
		var post: Object = s.get("stake_post")
		if post != null:
			post.call("stand_spent")

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		host.watch_relay.call(s, delta, ball)
		host.advance_hazards.call(s, delta, ball)


class StocktakeBehavior extends Behavior:
	func needs_rule_copy(_spec: Dictionary) -> bool: return true
	func uses_reward_parts_on_finish() -> bool: return true
	func uses_pocket_view_for_pickup() -> bool: return true

	func build_visual(host: ActivityHost, s: Node3D, _spec: Dictionary) -> void:
		var rule: Dictionary = s.get("rule")
		var stages_obj: Object = host.ctx.get("stages")
		var run_obj: Object = host.ctx.get("run")
		var world_num := int(stages_obj.call("world_of", run_obj.get("stage")))
		s.set("yard", SurvivalCount.new(world_num, String(rule["form"])))
		var cue_dict: Dictionary = rule["cue"]
		var view: Object = s.get("view")
		view.call("say", String(cue_dict["word"]))
		s.visible = not rule.has("siren_s")
		var terrain_obj: Object = host.ctx.get("terrain")
		var map_ref: Object = terrain_obj.call("map")
		var beacon: Vector2 = map_ref.get("beacon")
		var onward: Vector2 = beacon - Vector2(s.global_position.x, s.global_position.z)
		if s.visible:
			s.set("yard_dress", StocktakeDress.attach(s, float(rule["ring"]), onward, Callable(terrain_obj, "height")))
		else:
			s.set("yard_mast", StocktakeDress.mast(s.get_parent(), Vector2(s.global_position.x, s.global_position.z), onward, Callable(terrain_obj, "height")))

	func save_under_way(s: Node3D) -> Dictionary:
		if not bool(s.get("done")) and not bool(s.get("failed")) and bool(s.get("started")):
			return {"left_yard": true}
		return {}

	func restore_under_way(host: ActivityHost, s: Node3D, left: Dictionary) -> void:
		if left.has("left_yard"):
			s.set("yard_owed", [])
			s.set("done", true)
			var dress: Object = s.get("yard_dress")
			if dress != null:
				dress.call("stand_down")
			var view: Object = s.get("view")
			view.call("finish")
			host.remember.call(s, false, s.global_position)

	func on_stand_over(_host: ActivityHost, s: Node3D, over: Dictionary) -> void:
		var dress: Object = s.get("yard_dress")
		if dress != null:
			dress.call("stand_down")
		if not bool(over.get("paid", true)):
			s.global_position = ParkGiven.at_spot(over.get("ground"), s.global_position)
			s.visible = true

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		host.watch_yard.call(s, delta, ball)
		host.advance_hazards.call(s, delta, ball)


class SurgeRunBehavior extends Behavior:
	func build_visual(host: ActivityHost, s: Node3D, spec: Dictionary) -> void:
		host.build_surge.call(s, spec)

	func hand_metres(host: ActivityHost, s: Node3D, ball: Vector3) -> float:
		return 0.0 if bool(s.get("surge_live")) else float(host.planar.call(ball, s.global_position))

	func on_step_back(host: ActivityHost, s: Node3D) -> void:
		if s.get("course") != null and not bool(s.get("surge_live")):
			host.let_rest.call(s)
			var row_name := String(s.get("surge_row"))
			if not row_name.is_empty():
				host.sluice_closed_emit.call(row_name)

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		host.watch_surge.call(s, delta, ball)
		host.advance_hazards.call(s, delta, ball)


class HaulerBountyBehavior extends Behavior:
	func in_progress(s: Node3D) -> bool:
		return bool(s.get("bounty_active"))

	func is_begun(host: ActivityHost, s: Node3D) -> bool:
		if bool(s.get("done")) or bool(s.get("failed")) or not bool(s.get("started")):
			return false
		return bool(host.hurt.call(s.get("brute")))

	func hand_metres(host: ActivityHost, s: Node3D, ball: Vector3) -> float:
		var brute: Node3D = s.get("brute")
		if is_instance_valid(brute) and bool(brute.get("bounty_met")):
			return float(host.planar.call(ball, brute.global_position))
		return INF

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		var brute: Object = s.get("brute")
		if is_instance_valid(brute) and bool(s.get("bounty_active")) != bool(brute.get("bounty_woken")):
			var active := bool(brute.get("bounty_woken"))
			s.set("bounty_active", active)
			host.activity_music.call(String(s.get("id")), "telegraph" if active else "end", "")
		host.advance_hazards.call(s, delta, ball)


class TradeBehavior extends Behavior:
	func is_trade() -> bool: return true
	func in_progress(_s: Node3D) -> bool: return false
	func hand_metres(_host: ActivityHost, _s: Node3D, _ball: Vector3) -> float: return INF

	func after_interior(host: ActivityHost, s: Node3D) -> void:
		host.build_trade.call(s)

	func step_site(host: ActivityHost, s: Node3D, _delta: float, ball: Vector3) -> void:
		host.watch_trade.call(s, ball)


@abstract
class PocketBehavior extends Behavior:
	func is_pocket() -> bool: return true
	func needs_rule_copy(_spec: Dictionary) -> bool: return true
	func uses_reward_parts_on_finish() -> bool: return true
	func uses_pocket_view_for_pickup() -> bool: return true

	func build_visual(host: ActivityHost, s: Node3D, spec: Dictionary) -> void:
		var rule: Dictionary = s.get("rule")
		s.set("graph", spec.get("graph", host.graph))
		s.set("difficulty", clampf(float(spec.get("difficulty", 1.0)), 1.0, float(rule.get("difficulty_cap", 3.0))))
		host.show_reward.call(s)
		var bundle: Array = rule["bundle"]
		if "hazard" in bundle:
			host.build_hazard.call(s)

	func step_site(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		step_pocket(host, s, delta, ball)
		host.watch_pickup.call(s, ball)

	func step_pocket(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void:
		host.watch_round_pickups.call(s, ball)
		if bool(s.get("done")) or bool(s.get("failed")):
			return
		if not bool(s.get("started")):
			var rule: Dictionary = s.get("rule")
			if float(host.planar.call(ball, s.global_position)) > float(rule["ring"]) \
					or absf(ball.y - s.global_position.y) > host.ring_height \
					or bool(host.warden_first.call()):
				return
			if bool(host.ctx.get("calm")) or host.ctx.get("spawner") == null or not _can_start(host, s):
				return
			s.set("started", true)
			host.cue.call(s, "telegraph")
			if not _on_start(host, s):
				return
		host.advance_hazards.call(s, delta, ball)
		_step_live(host, s, delta, ball)

	func _can_start(_host: ActivityHost, _s: Node3D) -> bool: return true
	@abstract func _on_start(host: ActivityHost, s: Node3D) -> bool
	@abstract func _step_live(host: ActivityHost, s: Node3D, delta: float, ball: Vector3) -> void


class ArenaBehavior extends PocketBehavior:
	func _on_start(host: ActivityHost, s: Node3D) -> bool:
		var rule: Dictionary = s.get("rule")
		var rule_pack: Array = rule["pack"]
		host.spawn_pocket_pack.call(s, rule_pack)
		var pack: Array = s.get("pack")
		if pack.is_empty():
			host.activity_music.call(String(s.get("id")), "end", "")
			s.set("started", false)
			return false
		host.begin_hazards.call(s, 1)
		return true

	func _step_live(host: ActivityHost, s: Node3D, _delta: float, _ball: Vector3) -> void:
		if int(host.alive.call(s.get("pack"))) == 0:
			host.finish.call(s, s.global_position)


class EliteArenaBehavior extends PocketBehavior:
	func _can_start(host: ActivityHost, _s: Node3D) -> bool:
		return host.elite_arrivals < 3

	func _on_start(host: ActivityHost, s: Node3D) -> bool:
		var rule: Dictionary = s.get("rule")
		var rule_pack: Array = rule["pack"]
		host.spawn_pocket_pack.call(s, rule_pack)
		var pack: Array = s.get("pack")
		if pack.is_empty():
			host.activity_music.call(String(s.get("id")), "end", "")
			s.set("started", false)
			return false
		host.begin_hazards.call(s, 1)
		host.on_elite_arrival.call()
		var brute: Object = pack.back()
		s.set("brute", brute)
		host.connect_elite_died.call(brute, s)
		return true

	func _step_live(host: ActivityHost, s: Node3D, _delta: float, _ball: Vector3) -> void:
		var brute: Object = s.get("brute")
		if is_instance_valid(brute) and bool(brute.call("is_dead")):
			host.elite_clear.call(s)

	func on_stand_over(host: ActivityHost, _s: Node3D, _over: Dictionary) -> void:
		host.on_elite_arrival.call()


class RoundArenaBehavior extends PocketBehavior:
	func reward_suffix(s: Node3D) -> String:
		return "round_%d" % maxi(1, int(s.get("round")))

	func skip_finish_clear_cue() -> bool: return true

	func finish_early_return(host: ActivityHost, s: Node3D, at: Vector3) -> bool:
		host.remember.call(s, true, at)
		host.pay_piece.call()
		host.emit_event("activity_done", [String(s.get("id")), at])
		return true

	func save_under_way(s: Node3D) -> Dictionary:
		var left := {}
		var payments := int(s.get("round_payments"))
		if payments > 0:
			left["rounds"] = payments
		var rewards: Array = s.get("round_rewards")
		var waiting: Array = rewards.map(func(reward: Dictionary) -> Dictionary:
			var pickup: Node3D = reward["pickup"]
			var parts: Array = reward["parts"]
			return {"at": ParkGiven.spot(pickup.global_position), "parts": parts.duplicate()})
		if not waiting.is_empty():
			left["rewards"] = waiting
		return left

	func restore_under_way(host: ActivityHost, s: Node3D, left: Dictionary) -> void:
		var rule: Dictionary = s.get("rule")
		var payments := clampi(int(left.get("rounds", 0)), 0, int(rule["rounds"]))
		s.set("round_payments", payments)
		s.set("round", payments)
		var rule_elems: Array = rule["elements"]
		s.set("round_elements", rule_elems.slice(0, payments))
		for reward: Dictionary in left.get("rewards", []):
			var raw_parts: Array = reward.get("parts", [])
			var parts: Array = raw_parts.filter(func(p: Variant) -> bool: return bool(host.is_part.call(p)))
			host.lay_round_reward.call(s, ParkGiven.at_spot(reward.get("at"), s.global_position), parts, false)

	func _on_start(host: ActivityHost, s: Node3D) -> bool:
		host.begin_round.call(s)
		return true

	func _step_live(host: ActivityHost, s: Node3D, _delta: float, _ball: Vector3) -> void:
		var rule: Dictionary = s.get("rule")
		if bool(s.get("awaiting_round")):
			var fog: Object = s.get("fog")
			if fog != null and bool(fog.get("active")):
				s.set("awaiting_round", false)
				var credits := float(s.get("round_credits"))
				var credit_cost := float(rule["enemy_credit"])
				var kinds: Array = []
				var interior: Dictionary = s.get("interior")
				if not interior.is_empty():
					var pack_list: Array = rule["pack"]
					for i: int in maxi(pack_list.size(), floori(credits / credit_cost)):
						kinds.append(pack_list[i % pack_list.size()])
				else:
					var elems: Array = s.get("round_elements")
					for i: int in maxi(elems.size(), floori(credits / credit_cost)):
						kinds.append(elems[i % elems.size()])
				host.spawn_pocket_pack.call(s, kinds)
		elif int(host.alive.call(s.get("pack"))) == 0:
			host.pay_round.call(s)
			if int(s.get("round")) == int(rule["rounds"]):
				host.finish.call(s, s.global_position)
			else:
				host.begin_round.call(s)


class AmbushPocketBehavior extends PocketBehavior:
	func configure_rule(s: Node3D, spec: Dictionary) -> void:
		var interior: Dictionary = s.get("interior")
		var pack_spec: Array = spec.get("pack", [])
		if not interior.is_empty() and not pack_spec.is_empty():
			var rule: Dictionary = s.get("rule")
			rule["waves"] = [pack_spec.slice(0, 1), pack_spec.slice(0, ceili(pack_spec.size() * 0.5)), pack_spec.duplicate()]

	func _on_start(host: ActivityHost, s: Node3D) -> bool:
		host.begin_hazards.call(s, 1)
		host.next_wave.call(s)
		return true

	func _step_live(host: ActivityHost, s: Node3D, _delta: float, _ball: Vector3) -> void:
		var rule: Dictionary = s.get("rule")
		var waves: Array = rule["waves"]
		if int(host.alive.call(s.get("pack"))) == 0:
			if int(s.get("wave")) == waves.size():
				host.finish.call(s, s.global_position)
			else:
				host.next_wave.call(s)
