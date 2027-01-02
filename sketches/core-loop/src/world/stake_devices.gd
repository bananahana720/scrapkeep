extends "res://src/world/device.gd"

const Trade := preload("res://src/world/trade_pockets.gd")
const Altar := preload("res://src/world/ambush_altar.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const HullMark := preload("res://src/world/hull_mark.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Parts := preload("res://src/build/parts.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Relics := preload("res://src/build/relics.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")


const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const SHRINE_MODEL := "res://assets/models/world_one/stake_shrine_pedestal.glb"
const KINDS := {
	"trade_chest": {"verb": "Trade", "pays": ["health", "cogs"], "wins": "part", "seal": "diamond", "height": 2.85},
	"blood_shrine": {"verb": "Bleed", "pays": ["health"], "wins": "scrap", "seal": "cross", "height": 4.7},
	"healing_ward": {"verb": "Mend", "pays": ["cores"], "wins": "heal", "seal": "ring", "height": 4.8},
}
const TIERS := [1, 2, 3]
const HEALTH_SHARES := [0.25, 0.5, 0.75]
const FLOOR_SHARE := 0.1
const SCRAP_PER_HP_PAID := 0.5
const WARD_RADIUS_BASE := 3.0
const WARD_RADIUS_BONUS := 1.5

const OWNERS := ["gamble", "kindness"]
const KINDNESS_FACT := "kindness_offered"
const KINDNESS_CHIME := "mind_wrong_"
const KINDNESS_GLOW := 1.0
const KINDNESS_PULSE := 2.6
const PULSE_S := 0.6

const CHALLENGE_DEVICE := "challenge_stake"
const CHALLENGE_STAKE_CAP := 3
const CHALLENGE_GATE_ROLLS_PER_STACK := 1
const CHALLENGE_AGGRESSION_PER_STACK := 0.15
const CHALLENGE_PACK_EXTRA_PER_STACK := 1
const CHALLENGE_HP_MULT := 1.0
const CHALLENGE_META := "w50_challenge_stakes"

var kind := "trade_chest"
var offer := {}
var last := {}
var spot_owner := ""
var _offered := false
var _signal: SalvageSignal
var _lid: MeshInstance3D
var _pulse: Tween


static func route_prompt(site: Node3D, pay: Dictionary) -> Label:
	var sign := WorldPrompt.new()
	sign.attach(site, Vector3.UP * 5.0, 42.0)
	sign.set_stakes(pay)
	site.add_child(sign)
	return sign


static func pays(device_kind: String) -> Array:
	return KINDS[device_kind]["pays"]


static func floor_hp(run) -> float:
	return ceilf(run.max_hp * FLOOR_SHARE)


static func challenge_state(run) -> Dictionary:
	if run == null:
		return {"stage": 0, "stacks": 0, "cap": CHALLENGE_STAKE_CAP}
	var cur_stage := int(run.stage)
	var raw = run.get_meta(CHALLENGE_META) if run.has_meta(CHALLENGE_META) else null
	if not (raw is Dictionary) or int(raw.get("stage", -1)) != cur_stage:
		raw = {"stage": cur_stage, "stacks": 0, "cap": CHALLENGE_STAKE_CAP}
		run.set_meta(CHALLENGE_META, raw)
	return raw


static func challenge_stacks(run) -> int:
	return int(challenge_state(run).get("stacks", 0))


static func can_stack_challenge(run) -> bool:
	return run != null and run.alive() and challenge_stacks(run) < CHALLENGE_STAKE_CAP


static func challenge_modifiers(run) -> Dictionary:
	var stacks := challenge_stacks(run)
	return {
		"stacks": stacks,
		"cap": CHALLENGE_STAKE_CAP,
		"gate_rolls_bonus": stacks * CHALLENGE_GATE_ROLLS_PER_STACK,
		"aggression_mult": 1.0 + float(stacks) * CHALLENGE_AGGRESSION_PER_STACK,
		"pack_pressure_bonus": stacks * CHALLENGE_PACK_EXTRA_PER_STACK,
		"hp_mult": CHALLENGE_HP_MULT,
	}


static func warden_gate_bonus_rolls(run) -> int:
	return challenge_stacks(run) * CHALLENGE_GATE_ROLLS_PER_STACK


static func stack_challenge(run, at := Vector3.ZERO) -> Dictionary:
	if run == null or not run.alive():
		return {"ok": false, "reason": "dead", "stacks": challenge_stacks(run), "cap": CHALLENGE_STAKE_CAP, "hp_mult": CHALLENGE_HP_MULT}
	var st := challenge_state(run)
	var cur := int(st.get("stacks", 0))
	if cur >= CHALLENGE_STAKE_CAP:
		return challenge_modifiers(run).merged({"ok": false, "reason": "capped", "at": at}, true)
	st["stacks"] = cur + 1
	return challenge_modifiers(run).merged({"ok": true, "reason": "ok", "at": at}, true)


static func take_back_challenge(run, stacks: int) -> void:
	if stacks > 0:
		challenge_state(run)["stacks"] = mini(stacks, CHALLENGE_STAKE_CAP)


static func reset_challenge_stakes(run) -> void:
	if run == null:
		return
	run.set_meta(CHALLENGE_META, {"stage": int(run.stage), "stacks": 0, "cap": CHALLENGE_STAKE_CAP})


static func make_offer(device_kind: String, tier: int, pay: String, run, rng: RandomNumberGenerator, marks := false, reward := {}) -> Dictionary:
	var row: Dictionary = KINDS[device_kind]
	tier = clampi(tier, TIERS[0], TIERS[-1])
	if not pay in row["pays"]:
		pay = String(row["pays"][0])
	var share: float = HEALTH_SHARES[tier - 1]
	var o := {"kind": device_kind, "tier": tier, "pay": pay, "verb": row["verb"],
		"win_kind": row["wins"], "floor": int(floor_hp(run))}
	match pay:
		"health":
			o["cost_kind"] = "hp"
			o["cost"] = int(round(run.max_hp * share))
			if marks:
				o["marks"] = true
				o["verb"] = "Weld"
		"cores":
			o["cost_kind"] = "cores"
			o["cost"] = tier
	match String(row["wins"]):
		"part":
			var rarities: Array = reward.get("rarities", [])
			if rarities.is_empty():
				o["win"] = _pick_part(tier, run, rng)
				o["part_tier"] = tier
			else:
				var picks := Parts.roll_high_impact(rng, rarities, run.class_id(), run.parts, 1, [], {}, run.stage, "relic" in rarities) \
					if reward.get("high_impact", false) else Parts.roll(rng, rarities, run.class_id(), run.parts, 1)
				o["win"] = picks[0] if not picks.is_empty() else ""
				o["part_tier"] = int(Parts.row(o.win).get("tier", tier)) if o.win != "" else tier
			if pay == "cogs":
				o["cost_kind"] = "cogs"
				o["cost"] = Fabricators.off_shelf_price(tier, int(run.stage))
		"scrap":
			o["win"] = int(round(float(o["cost"]) * SCRAP_PER_HP_PAID))
		"heal":
			o["win"] = int(round(run.max_hp * share))
			o["radius"] = WARD_RADIUS_BASE + WARD_RADIUS_BONUS * (tier - 1)
	return o


# The prize was drawn when the device was built. Where it has become one that does the ball no good, another with as many
# stars takes its place, of the same rarity where there is one. Ask before anything is paid.
static func renew_prize(o: Dictionary, run: Variant) -> void:
	if String(o.get("win_kind", "")) != "part" or String(o["win"]) == "":
		return
	var drawn := String(o["win"])
	if not drawn in Parts.withheld() and not Parts.stacked_out(drawn, run.parts) and not _slot_taken(drawn, run.parts):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run.run_seed, run.stage, o["kind"]])
	o["win"] = _pick_part(int(o["part_tier"]), run, rng, [Parts.rarity_of(drawn)])
	if String(o["win"]) == "":
		o["win"] = _pick_part(int(o["part_tier"]), run, rng)


# Of two relics for one slot only the first works.
static func _slot_taken(part_id: String, held: Array) -> bool:
	return Relics.is_relic(part_id) and Relics.held(held).has(Relics.slot_of(Relics.relic_of(part_id)))


static func _pick_part(tier: int, run, rng: RandomNumberGenerator, rarities: Array = ItemGen.RARITIES) -> String:
	var pool: Array = Parts.offer_pool(run.class_id(), rarities).filter(
		func(key): return Parts.def(key) != null and Parts.def(key).tier == tier and not Parts.stacked_out(key, run.parts))
	pool.sort()
	var fresh: Array = pool.filter(func(key): return not key in run.parts)
	if not fresh.is_empty():
		pool = fresh
	return String(pool[rng.randi_range(0, pool.size() - 1)]) if not pool.is_empty() else ""


static func required_hp(o: Dictionary) -> int:
	return int(o["cost"]) + int(o["floor"])


static func can_take(o: Dictionary, run) -> bool:
	if o.is_empty() or not run.alive():
		return false
	if String(o["win_kind"]) == "part" and String(o["win"]) == "":
		return false
	if nothing_to_mend(o, run):
		return false
	var cost: int = o["cost"]
	match String(o["cost_kind"]):
		"hp":
			return run.hp >= required_hp(o) and float(o["floor"]) > 0.0
		"cogs":
			return run.cogs >= cost
		"cores":
			return run.bonus_cores >= cost
	return false


static func nothing_to_mend(o: Dictionary, run) -> bool:
	return String(o.get("win_kind", "")) == "heal" and run.hp >= run.max_hp and HullMark.held(run) <= 0.0


static func paid_share(o: Dictionary, run) -> float:
	if o.is_empty() or nothing_to_mend(o, run):
		return 0.0
	var cost := maxf(float(o["cost"]), 1.0)
	match String(o["cost_kind"]):
		"hp":
			return clampf(run.hp / maxf(1.0, required_hp(o)), 0.0, 1.0)
		"cogs":
			return clampf(float(run.cogs) / cost, 0.0, 1.0)
		"cores":
			return clampf(float(run.bonus_cores) / cost, 0.0, 1.0)
	return 0.0


static func take(o: Dictionary, run, at: Vector3) -> Dictionary:
	renew_prize(o, run)
	if not can_take(o, run):
		return {"ok": false, "charged": 0}
	var cost: int = o["cost"]
	match String(o["cost_kind"]):
		"hp":
			run.hp -= float(cost)
			run.since_damage = 0.0
			if o.get("marks", false):
				HullMark.stake(run, float(cost))
		"cogs":
			if not run.spend_cogs(cost):
				return {"ok": false, "charged": 0}
		"cores":
			run.bonus_cores -= cost
	match String(o["win_kind"]):
		"part":
			run.add_part(String(o["win"]), String(o["kind"]))
		"scrap":
			run.add_scrap(int(o["win"]), at)
		"heal":
			HullMark.lift(run)
			run.heal(float(o["win"]))
	return {"ok": true, "charged": cost, "won": o["win"]}


static func offer_words(o: Dictionary) -> String:
	var cost: int = o["cost"]
	var price: String
	match String(o["cost_kind"]):
		"hp":
			price = "%d HP" % cost
		"cogs":
			price = "%d cogs" % cost
		_:
			price = "%d %s" % [cost, "core" if cost == 1 else "cores"]
	var win: String
	match String(o["win_kind"]):
		"part":
			win = "%d-star part" % int(o["part_tier"])
		"scrap":
			win = "%d scrap" % int(o["win"])
		_:
			win = "%d HP" % int(o["win"])
	return "%s %s, +%s" % [o["verb"], price, win]


func _init() -> void:
	family = "bet"


func setup(ctx_ref, system_ref, spec_ref: Dictionary) -> void:
	kind = String(spec_ref.get("device", kind))
	if kind == CHALLENGE_DEVICE:
		spot_owner = ""
		offer = {"kind": CHALLENGE_DEVICE, "verb": "Raise", "cost_kind": "stake", "cost": 1, "win_kind": "warden_roll", "win": 1}
		super.setup(ctx_ref, system_ref, spec_ref)
		return
	if not KINDS.has(kind):
		kind = "trade_chest"
	spot_owner = String(spec_ref.get("owner", ""))
	if not spot_owner in OWNERS:
		spot_owner = ""
	if spec_ref.has("contract"):
		var status := Trade.contract_status(ctx_ref.run)
		if spec_ref.contract == Trade.SALVAGE_AUCTION:
			offer = {"cost": Trade.BIDS[0]}
			spent = status.auction_spent
		else:
			spent = status.overtime_signed
		super.setup(ctx_ref, system_ref, spec_ref)
		return
	var device_id := String(spec_ref.get("id", kind))
	var rng: RandomNumberGenerator = system_ref.luck(device_id)
	var marks: bool = ctx_ref.tuning != null and ctx_ref.tuning.option("marked_hull") == "on"
	offer = make_offer(kind, int(spec_ref.get("tier", 1)), String(spec_ref.get("pay", pays(kind)[0])), ctx_ref.run, rng, marks, spec_ref)
	super.setup(ctx_ref, system_ref, spec_ref)
	if not spec.has("risk"):
		prompt.set_trade(offer, String(spec.get("counter", "")))


func build() -> void:
	var tier: int = offer.get("tier", 1)
	if KINDS.has(kind):
		var row: Dictionary = KINDS[kind]
		_signal = SalvageSignal.mount(self, Vector3.UP * row.height, row.seal, 0.74)
		_signal.available(ready_now())
	if spot_owner == "kindness":
		_build_kindness(tier)
		return
	match kind:
		"blood_shrine":
			_solid_box(Vector3(1.6, 2.4, 1.6), Vector3.UP * 1.2)
			var shrine_scene := load(SHRINE_MODEL) as PackedScene if stage_world() == 1 and ResourceLoader.exists(SHRINE_MODEL) else null
			if shrine_scene != null:
				var shrine := shrine_scene.instantiate() as Node3D
				shrine.name = "ShrinePedestal"
				_dress_shrine_glb(shrine)
				add_child(shrine)
			else:
				_dress(PropMeshes.stake_shrine_body(), PropMeshes.weathered_material(Palette.RUST, 0.78, 0.24, 0.0, "shrine_body", true, 2.6), "ShrineBody")
				var basin := _dress(PropMeshes.stake_shrine_basin(), PropMeshes.weathered_material(Palette.HAZARD.darkened(0.24), 0.72, 0.22, 0.16, "shrine_basin", true, 1.8), "ShrineBasin")
				basin.position = Vector3.UP * 2.55
			display_tool(Vector3.UP * 2.71, float(spec.get("risk", {}).get("tool_scale", 1.42)))
		"healing_ward":
			_dress(PropMeshes.stake_ward_pillar(), PropMeshes.weathered_material(Palette.BRASS.darkened(0.18), 0.50, 0.50, 0.0, "ward_pillar", true, 2.2), "WardPillar")
			var lantern := _dress(PropMeshes.stake_ward_lantern(), PropMeshes.weathered_material(Palette.ARC.darkened(0.36), 0.94, 0.0, 0.28, "ward_lantern", true, 2.0), "WardLantern")
			lantern.position = Vector3.UP * 2.9
			ground_ring(float(offer.get("radius", WARD_RADIUS_BASE)), Palette.ARC)
		_:
			_dress(PropMeshes.stake_chest_body(), PropMeshes.weathered_material(Palette.VERDIGRIS, 0.72, 0.30, 0.0, "chest_body", true, 2.4), "ChestBody")
			_solid_box(Vector3(2.2, 1.3, 1.5), Vector3.UP * 0.65)
			_lid = _dress(PropMeshes.stake_chest_lid(), PropMeshes.weathered_material(Palette.COPPER, 0.52, 0.48, 0.0, "chest_lid", true, 2.0), "ChestLid")
			_lid.position = Vector3.UP * 1.45
	var stud_mat := bolt_material()
	var stud_mesh := PropMeshes.stake_tier_rivet()
	var stud_y := 2.22 if kind == "blood_shrine" else 1.0
	for i in tier:
		var stud := _dress(stud_mesh, stud_mat, "TierStud_%d" % i)
		stud.position = Vector3(-0.35 * (tier - 1) * 0.5 + 0.35 * i, stud_y, 0.92 if kind == "blood_shrine" else 0.85)
	if spot_owner == "gamble":
		_dress(gamble_marks_mesh(kind, "bolts"), bolt_material(), "GambleBolts")
		_dress(gamble_marks_mesh(kind, "chalk"), chalk_material(), "GambleChalk")


static func _dress_shrine_glb(model: Node3D) -> void:
	var copies := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var active := mi.get_active_material(s)
			if not (active is StandardMaterial3D):
				continue
			var std := active as StandardMaterial3D
			var has_vc := (mi.mesh is ArrayMesh) and ((mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0
			if not has_vc or std.vertex_color_use_as_albedo:
				continue
			var key := std.get_instance_id()
			if not copies.has(key):
				var copy := std.duplicate() as StandardMaterial3D
				copy.vertex_color_use_as_albedo = true
				copies[key] = copy
			mi.set_surface_override_material(s, copies[key])


func _solid_box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	body.position = at
	add_child(body)


func reach_point() -> Vector3:
	return global_position + Vector3.UP * 1.2


func select_bid(bid: int) -> bool:
	if spent or spec.get("contract") != Trade.SALVAGE_AUCTION or bid not in Trade.BIDS:
		return false
	offer.cost = bid
	return true


func cycle_bid() -> void:
	select_bid(Trade.BIDS[(Trade.BIDS.find(offer.cost) + 1) % Trade.BIDS.size()])


func ready_now() -> bool:
	if spec.has("contract"):
		return not spent and ctx.run.alive()
	if kind == CHALLENGE_DEVICE:
		return not spent and can_stack_challenge(ctx.run)
	return not spent and can_take(offer, ctx.run)


func gauge() -> float:
	if spent or kind == CHALLENGE_DEVICE or spec.has("contract"):
		return 0.0
	return paid_share(offer, ctx.run)


func reward_words() -> String:
	return "%d scrap · %s" % [offer.win, super.reward_words()]


func words() -> String:
	if spec.get("contract") == Trade.SALVAGE_AUCTION:
		var grade: String = ["Common", "Rare", "Rare/relic"][Trade.BIDS.find(offer.cost)]
		return "%s%d cogs · %s" % ["" if ctx.run.cogs >= offer.cost else "Need ", offer.cost, grade]
	if spec.get("contract") == Trade.OVERTIME_CONTRACT:
		return "Bet: clear in %ds" % Trade.CONTRACTS[Trade.OVERTIME_CONTRACT].time_limit_s
	if spec.has("risk"):
		return "Hold −%d HP, +1 curse" % offer.cost
	if kind == CHALLENGE_DEVICE:
		return "Raise for +1 Warden roll"
	return offer_words(offer)


func sign_words() -> String:
	return words() if price_visible() else ""


func price_visible() -> bool:
	return not nothing_to_mend(offer, ctx.run)


func refusal_reason(_ball: Vector3) -> String:
	if spent:
		return ""
	if nothing_to_mend(offer, ctx.run):
		return "full_hull"
	if offer.get("cost_kind") == "hp" and ctx.run.hp < required_hp(offer):
		return "low_hp"
	return ""


func refusal_label() -> String:
	return "Full hull" if nothing_to_mend(offer, ctx.run) else "Need %d HP" % required_hp(offer)


func fire() -> bool:
	if spent:
		return false
	if spec.get("contract") == Trade.SALVAGE_AUCTION:
		last = Trade.bid_salvage_auction(ctx.run, offer.cost)
	elif spec.get("contract") == Trade.OVERTIME_CONTRACT:
		last = Trade.sign_overtime_contract(ctx.run)
	elif kind == CHALLENGE_DEVICE:
		last = stack_challenge(ctx.run, reach_point())
	else:
		last = take(offer, ctx.run, reach_point())
	var took := bool(last.get("ok", false))
	spent = took or spent
	if took and _signal != null:
		_signal.finish(true)
	if took and _lid != null:
		if MotionSettings.reduced_motion or not is_inside_tree():
			_open_lid(1.0)
		else:
			var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			tw.tween_method(_open_lid, 0.0, 1.0, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return took


func stand_spent() -> void:
	super()
	if _signal != null:
		_signal.finish(false)
	if _lid != null:
		_open_lid(1.0)


func _open_lid(fraction: float) -> void:
	_lid.rotation.x = -1.65 * fraction
	_lid.position = Vector3(0.0, 1.45, -0.7) + _lid.basis.z * 0.7


func tick(_delta: float) -> void:
	# The enamel signal is readable long before the HUD price comes into range.
	if _signal != null and not spent:
		_signal.available(ready_now())


# At the auction a tap still cycles the bids, so the key stays, but holding it buys nothing without the cogs.
func show_hold() -> void:
	super.show_hold()
	if spec.get("contract") == Trade.SALVAGE_AUCTION and ctx.run.cogs < offer.cost:
		prompt.call("set_hold", -1.0)


func show_prompt(targeted: bool) -> void:
	if spec.has("contract") and not spent:
		var auction: bool = spec.contract == Trade.SALVAGE_AUCTION
		var detail := "Scrap Auction · Tap to cycle"
		if not auction:
			var row: Dictionary = Trade.CONTRACTS[Trade.OVERTIME_CONTRACT]
			detail = "+%d cogs, core & part\nLate · −%d%% HP and +1 curse" % [row.payout_cogs, roundi(row.penalty_hp_share * 100.0)]
		prompt.detail_range = Interactables.RELEASE_REACH + 4.0
		_prompt_anchor.global_position = reach_point() + PROMPT_LIFT
		prompt.set_interact("res_scrap" if auction else "res_timer", words(), Glyphs.of("interact") if targeted else "", -1.0, detail)
		show_hold()
	else:
		super.show_prompt(targeted)
	if targeted and spot_owner == "kindness" and not _offered and not spent:
		_offered = true
		_offer_made()


func _offer_made() -> void:
	var at := reach_point()
	if ctx != null and ctx.get("events") != null:
		ctx.events.world_fact.emit(KINDNESS_FACT, at)
	var motif := ""
	if ctx != null and ctx.run != null and ctx.run.class_def != null:
		motif = String(ctx.run.class_def.motif)
	var audio = _audio()
	if EventKinds.world_row(KINDNESS_FACT).is_empty() and audio != null and SfxBank.has_recipe(KINDNESS_CHIME + motif):
		audio.play_at("world_fact", at, 0.0, 1.0, "SFX", KINDNESS_CHIME + motif)
	_swell()


func _swell() -> void:
	var view := get_node_or_null("KindnessGlow") as MeshInstance3D
	if view == null:
		return
	if _pulse != null and _pulse.is_valid():
		_pulse.kill()
	var own := glow_material().duplicate() as StandardMaterial3D
	view.material_override = own
	_pulse = create_tween()
	_pulse.tween_property(own, "emission_energy_multiplier", FlashGuard.spike(KINDNESS_GLOW, KINDNESS_PULSE), PULSE_S * 0.25).set_ease(Tween.EASE_OUT)
	_pulse.tween_property(own, "emission_energy_multiplier", FlashGuard.emit(KINDNESS_GLOW), PULSE_S * 0.75).set_ease(Tween.EASE_IN)
	_pulse.finished.connect(func(): view.material_override = glow_material())


func _audio() -> Variant:
	var root = ctx.get("root") if ctx != null else null
	return root.audio() if root != null and root.has_method("audio") else null


func offered() -> bool:
	return _offered


const KINDNESS_PILLAR_PATH := "res://assets/models/props/foreman_kindness_pillar.glb"


func _build_kindness(tier: int) -> void:
	var radius := float(offer.get("radius", WARD_RADIUS_BASE)) if kind == "healing_ward" else 0.0
	var body_mesh: Mesh = _kindness_pillar_mesh() if kind == "healing_ward" else kindness_mesh(kind)
	_dress(body_mesh, cast_material(), "KindnessBody")
	var glow := _dress(kindness_glow_mesh(kind, tier, radius), glow_material(), "KindnessGlow")
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind != "healing_ward":
		var body := StaticBody3D.new()
		body.name = "KindnessSolid"
		var shape := CollisionShape3D.new()
		var size := BoxShape3D.new()
		size.size = Vector3(2.2, 1.3, 1.5)
		shape.shape = size
		body.add_child(shape)
		body.position = Vector3.UP * 0.65
		add_child(body)


static func _kindness_pillar_mesh() -> Mesh:
	var path := ModelVariantPaths.path(KINDNESS_PILLAR_PATH)
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var scene := packed.instantiate()
			var mi := scene.find_child("KindnessBody", true, false) as MeshInstance3D
			if mi == null:
				var meshes := scene.find_children("*", "MeshInstance3D", true, false)
				if not meshes.is_empty():
					mi = meshes[0] as MeshInstance3D
			var mesh: Mesh = mi.mesh if mi != null else null
			scene.free()
			if mesh != null:
				return mesh
	return kindness_mesh("healing_ward")


func _dress(mesh: Mesh, material: Material, node_name: String) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = node_name
	view.mesh = mesh
	view.material_override = material
	add_child(view)
	return view


static func kindness_mesh(device_kind: String) -> ArrayMesh:
	var pillar := device_kind == "healing_ward"
	return RecipeProps.piece("kindness_body_" + ("pillar" if pillar else "kiosk"), func(st: SurfaceTool):
		var foot := Color(0.78, 0.78, 0.78)
		if pillar:
			RecipeProps.add_hull(st, RecipeProps.prism(Vector3.ZERO, 8, 0.78, 0.72, 0.0, 0.18, 0.05), foot)
			RecipeProps.add_hull(st, RecipeProps.prism(Vector3.ZERO, 8, 0.46, 0.33, 0.18, 2.55, 0.0))
			RecipeProps.add_hull(st, RecipeProps.prism(Vector3.ZERO, 8, 0.42, 0.2, 2.65, 2.98, 0.09))
		else:
			RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-1.22, 0.0, -0.87), Vector3(1.22, 0.14, 0.87), 0.05), foot)
			RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-1.1, 0.14, -0.75), Vector3(1.1, 1.3, 0.75), 0.11, 0.1))
			RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-0.84, 1.33, -0.5), Vector3(0.84, 1.64, 0.5), 0.12, 0.09)))


static func kindness_glow_mesh(device_kind: String, tier: int, radius: float) -> ArrayMesh:
	var pillar := device_kind == "healing_ward"
	var key := "kindness_glow_%s_%d_%.2f" % ["pillar" if pillar else "kiosk", tier, radius]
	return RecipeProps.piece(key, func(st: SurfaceTool):
		if pillar:
			RecipeProps.add_hull(st, RecipeProps.prism(Vector3.ZERO, 8, 0.36, 0.36, 2.55, 2.65))
			var lean := atan2(0.13, 2.37)
			for i in tier:
				var y := 1.75 - 0.3 * i
				var face := 0.46 - 0.13 * (y - 0.18) / 2.37
				_lens(st, Vector3(0.0, y, face * cos(PI / 8.0)), Vector3(0.16, 0.16, 0.04), lean)
			_ring(st, radius, 0.16, 0.03, 48)
		else:
			var lean := atan2(0.1, 1.16)
			_lens(st, Vector3(0.0, 0.92, 0.75 - 0.1 * (0.92 - 0.14) / 1.16), Vector3(1.5, 0.11, 0.04), lean)
			RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-0.92, 1.3, -0.58), Vector3(0.92, 1.34, 0.58), 0.02))
			var crown := atan2(0.09, 0.31)
			for i in tier:
				var x := -0.2 * (tier - 1) * 0.5 + 0.2 * i
				_lens(st, Vector3(x, 1.49, 0.5 - 0.09 * (1.49 - 1.33) / 0.31), Vector3(0.11, 0.11, 0.04), crown))


static func _lens(st: SurfaceTool, at: Vector3, size: Vector3, lean: float) -> void:
	var xf := Transform3D(Basis(Vector3.RIGHT, -lean), at)
	RecipeProps.add_hull(st, RecipeProps.bevel_box(-size * 0.5, size * 0.5, minf(size.x, size.y) * 0.2), Color.WHITE, xf)


static func _ring(st: SurfaceTool, r: float, w: float, y: float, segments: int) -> void:
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var quad := [Vector3(cos(a0) * (r - w * 0.5), y, sin(a0) * (r - w * 0.5)), Vector3(cos(a0) * (r + w * 0.5), y, sin(a0) * (r + w * 0.5)),
			Vector3(cos(a1) * (r + w * 0.5), y, sin(a1) * (r + w * 0.5)), Vector3(cos(a1) * (r - w * 0.5), y, sin(a1) * (r - w * 0.5))]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color.WHITE)
			st.set_normal(Vector3.UP)
			st.add_vertex(quad[k])


static func gamble_marks_mesh(device_kind: String, marks: String) -> ArrayMesh:
	var shrine := device_kind == "blood_shrine"
	var half := 0.8 if shrine else 1.1
	var top := 2.4 if shrine else 1.3
	var front := 0.8 if shrine else 0.75
	return RecipeProps.piece("gamble_%s_%s" % [marks, "shrine" if shrine else "chest"], func(st: SurfaceTool):
		if marks == "bolts":
			var face_up := Basis(Vector3.RIGHT, PI * 0.5)
			var side_up := Basis(Vector3.BACK, -PI * 0.5)
			for y in [0.16, top - 0.16]:
				for sx in [-1.0, 1.0]:
					RecipeProps.add_hull(st, RecipeProps.prism(Vector3.ZERO, 6, 0.065, 0.055, 0.0, 0.045, 0.012), Color.WHITE,
						Transform3D(face_up, Vector3(sx * (half - 0.15), y, front)))
					for sz in [-1.0, 1.0]:
						RecipeProps.add_hull(st, RecipeProps.prism(Vector3.ZERO, 6, 0.065, 0.055, 0.0, 0.045, 0.012), Color.WHITE,
							Transform3D(side_up.rotated(Vector3.UP, 0.0 if sx > 0.0 else PI), Vector3(sx * half, y, sz * (front - 0.15))))
		else:
			var base := Vector3(-half * 0.45, 0.62 if shrine else 0.34, front + 0.006)
			var strokes := [[0.0, 0.0, 0.03, 0.34], [0.09, 0.01, 0.1, 0.35], [0.18, 0.0, 0.17, 0.33], [0.27, 0.02, 0.29, 0.36],
				[-0.05, 0.06, 0.34, 0.27], [0.48, 0.03, 0.5, 0.34], [0.57, 0.02, 0.56, 0.33], [-0.04, -0.1, 0.62, -0.08]]
			for s in strokes:
				var a: Vector3 = base + Vector3(s[0], s[1], 0.0)
				var b: Vector3 = base + Vector3(s[2], s[3], 0.0)
				var across := (b - a).cross(Vector3.BACK).normalized() * 0.018
				for p in [a - across, b + across, a + across, a - across, b - across, b + across]:
					st.set_color(Color.WHITE)
					st.set_normal(Vector3.BACK)
					st.add_vertex(p))


static var _cast: StandardMaterial3D
static var _glow: StandardMaterial3D
static var _bolt: StandardMaterial3D
static var _chalk: StandardMaterial3D


static func reset_for_tests() -> void:
	_cast = null
	_glow = null
	_bolt = null
	_chalk = null


static func cast_material() -> StandardMaterial3D:
	if _cast == null:
		_cast = StandardMaterial3D.new()
		_cast.resource_name = "kindness_cast"
		_cast.albedo_color = Palette.VERDIGRIS
		_cast.vertex_color_use_as_albedo = true
		_cast.roughness = 0.38
		_cast.metallic = 0.35
	return _cast


static func glow_material() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.resource_name = "kindness_glow"
		_glow.albedo_color = Color(Palette.KINDNESS * 0.6, 1.0)
		_glow.roughness = 0.5
		_glow.emission_enabled = true
		_glow.emission = Palette.KINDNESS
		_glow.emission_energy_multiplier = FlashGuard.emit(KINDNESS_GLOW)
	return _glow


static func bolt_material() -> StandardMaterial3D:
	if _bolt == null:
		_bolt = Palette.solid(Palette.BRASS, 0.0, false)
		_bolt.resource_name = "gamble_bolt"
	return _bolt


static func chalk_material() -> StandardMaterial3D:
	if _chalk == null:
		_chalk = StandardMaterial3D.new()
		_chalk.resource_name = "gamble_chalk"
		_chalk.albedo_color = Palette.LEDGER_CREAM
		_chalk.roughness = 1.0
		_chalk.emission_enabled = true
		_chalk.emission = Palette.LEDGER_CREAM
		_chalk.emission_energy_multiplier = 0.08
	return _chalk
