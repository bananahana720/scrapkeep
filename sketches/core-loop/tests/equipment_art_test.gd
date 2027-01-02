extends SceneTree

const T := preload("res://tests/support/t.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Gear := preload("res://src/core/field_tools.gd")
const PartCard := preload("res://src/ui/part_card.gd")
const RewardView := preload("res://src/ui/reward_view.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const Panels := preload("res://src/build/panels.gd")
const Sets := preload("res://src/build/maker_sets.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Attachments := preload("res://src/build/attachments.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Pockets := preload("res://src/world/trade_pockets.gd")
const Gadgets := preload("res://src/combat/actives/active_defs.gd")
const ActiveRack := preload("res://src/combat/actives/active_rack.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Marks := preload("res://src/ui/equipment_marks.gd")
const OfferEffect := preload("res://src/ui/offer_effect.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const ShopTile := preload("res://src/ui/shop_tile.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const PartName := preload("res://src/ui/part_name.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const BuildRead := preload("res://src/ui/build_read.gd")
const CodexBanner := preload("res://src/presentation/codex_banner.gd")
const RunState := preload("res://src/core/run_state.gd")


var _t := T.new("equipment_art_test")


class Options:
	func option(key: String) -> String:
		return "on" if key == "actives" else ""


func _initialize() -> void:
	_coverage()
	_shelf()
	_trade()
	_slots()
	_build()
	_amounts()
	quit(_t.verdict())


func _coverage() -> void:
	var ids := Parts.all_rows().keys() + Parts.all_evolved().keys() + Parts.HOTWIRED.keys()
	ids.append_array(Panels.ROWS.keys() + Synergies.ROWS.keys() + Synergies.all_cross_system().keys())
	ids.append_array(Attachments.ROWS.keys() + Pockets.CONTRACTS.keys() + ["belt:pocket_belt"])
	for counters in Pockets.FAMILIES.values():
		ids.append_array(counters)
	for group in [["consumable:", Consumables.ROWS.merged(Consumables.ROWS_W50)], ["maker:", Sets.SETS],
			["relic:", Relics.all_rows()], ["active:", Gadgets.ROWS], ["grapple_mut:", Parts.GRAPPLE_MUTATIONS]]:
		for id in group[1]:
			ids.append(group[0] + id)
	for base in ItemGen.GENERATED_BASES:
		ids.append(ItemGen.make_id(base, "common", "", "on_hit"))
	var masks := {}
	var sheets := {}
	var failures := []
	for id in ids:
		var mark := Marks.for_id(id)
		if not mark is AtlasTexture:
			failures.append("blank %s" % id)
			continue
		if not sheets.has(mark.atlas):
			sheets[mark.atlas] = mark.atlas.get_image()
		var tile: Image = sheets[mark.atlas].get_region(Rect2i(mark.region))
		tile.resize(32, 32, Image.INTERPOLATE_LANCZOS)
		var mask := PackedByteArray()
		var light := 0
		for y in 32:
			for x in 32:
				var v := tile.get_pixel(x, y)
				mask.append(int(v.a > 0.5))
				light += int(v.a > 0.5 and v.v > 0.6)
		var shape := hash(mask)
		if light < 40 or masks.has(shape):
			failures.append("%s lit %d, same shape as %s" % [id, light, masks.get(shape, "")])
		masks[shape] = id
	_t.check("every piece has its own lit silhouette even at 32 px", failures.is_empty(), "%d shapes, %s" % [masks.size(), failures])
	_t.check("unknown equipment has no unrelated picture", Marks.for_id("missing") == null and PartCard.for_id("missing").is_empty())
	_t.eq("a long pickup uses two words from its real name", PartName.name_of("grapple_mut:hot_wire"), "Hot-Wire Arc")
	_t.eq("a missing pickup never exposes its internal name", PartName.name_of("sunforged_core_ring"), "Spare part")
	for id in Gear.ROWS:
		_t.check("tools keep their world emblem in the build", Marks.for_id(id) == load("res://assets/icons/%s.svg" % id))
		_t.eq("the field tool is named as it fits", PartName.name_of(id), Gear.ROWS[id].name)


func _same(a: Texture2D, b: Texture2D) -> bool:
	return a is AtlasTexture and b is AtlasTexture and a.atlas == b.atlas and a.region == b.region


func _shelf() -> void:
	var missing := []
	var offered := Parts.all_rows().keys() + Parts.all_evolved().keys() + Parts.HOTWIRED.keys()
	for group in [["relic:", Relics.all_rows()], ["grapple_mut:", Parts.GRAPPLE_MUTATIONS], ["active:", Gadgets.ROWS]]:
		for id in group[1]:
			offered.append(group[0] + id)
	var crowded := []
	for id in offered:
		if id.begins_with("active:"):
			continue
		var sheet := BuildReadout.describe([id])
		if sheet.parts.size() != 1 or sheet.parts.front().text.split(" ", false).size() > BuildReadout.ROW_WORDS:
			crowded.append(id)
	_t.check("each fitted part fits one short line", crowded.is_empty(), str(crowded))
	_fitted_effects(offered.filter(func(id): return not id.begins_with("active:")))
	for trigger in ItemGen.TEMPLATES:
		for rarity in ItemGen.RARITIES:
			var forged := ItemGen.make_id("weapon", rarity, "frost", trigger)
			offered.append(forged)
			var factory := PartCard.face({"id": forged})
			var words: String = BuildReadout.describe([forged]).parts.front().text
			var when: String = ItemGen.TRIGGER_WHEN[trigger].format(Parts.def(forged).effect).replace("rebound", "bounce")
			if factory.get("stamps", []) != PackedStringArray(["el_frost", "trg_" + trigger]) or not when in words \
					or words.split(" ", false).size() > BuildReadout.ROW_WORDS or not " ".join(factory.effect) in words:
				missing.append("forged %s %s" % [trigger, words])
	for id in offered:
		var face := PartCard.face({"id": id, "part": id})
		if face.get("effect", []).is_empty() or not _same(face.get("mark"), Marks.for_id(id)):
			missing.append("%s has no matching face" % id)
		var held := []
		for level in 3:
			var effect := OfferEffect.compare(id, held)
			if effect.is_empty() or effect.size() > 2:
				missing.append("%s level %d" % [id, level + 1])
				break
			var wide := UiDraw.width(effect.back(), UiTokens.CAPTION)
			if effect.size() == 2:
				wide += UiDraw.width(effect.front(), UiTokens.CAPTION + 3) + 6.0
			if wide > 158.0 - 22.0 or "_" in " ".join(effect) or ":" in " ".join(effect):
				missing.append("%s, %.0f px" % [effect, wide])
				break
			held.append(id)
	_t.check("all offers carry a readable comparison at every level", missing.is_empty(), str(missing))
	_t.check("relic timing and reserve use different signs", OfferEffect.compare("relic:vice_heart", []) == ["−25%", "wait"]
		and OfferEffect.compare("relic:crown_cell", []) == ["+2", "charges"])
	_t.eq("a plain sling shows its wire", OfferEffect.compare("relic:arc_sling", []), ["Live wire"])
	_t.eq("a wire that shocks water has its own cue", OfferEffect.compare("relic:return_wire", []), ["Shock water"])
	for key in Relics.WORLD_SWAPS:
		var bonus := OfferEffect.compare("relic:" + key, [])
		var pct := roundi((Relics.overdrive_of(key) - 1.0) * 100)
		_t.check("the stronger relic names its boost for " + key, bonus.size() == 2 and bonus.front() == "+%d%%" % pct, str(bonus))
	_t.check("a burden shows the cost, not a gain", OfferEffect.compare("cracked_plating", [])[0].begins_with("−"))
	_t.eq("burdens show the damage ceiling", OfferEffect.compare("load_dividend", []), ["+75%", "hit cap"])
	_t.eq("pocket bonus uses the real return on a first copy", OfferEffect.compare("patch_tether", [])[0], "+18%")
	_t.eq("glide time reflects slower falling", OfferEffect.compare("glide_vane", []), ["+20%", "glide"])
	for id in ["hot_rivets", "rivet_plating", "magnet_spool"]:
		var full := OfferEffect.compare(id, [id, id])
		_t.check("show the offered dose of " + id, full != OfferEffect.compare(id, []) and full[0] in Parts.offer_def(id, [id, id]).text.replace("reaches ", "+"))
	var sealed := {"kind": "tri", "name": "Hot Rivets", "part_id": "hot_rivets", "effect": ["+12%", "damage"],
		"revealed": false, "price": 26}
	var tile := ShopTile.new(sealed, Vector2(164, 182))
	_t.check("unopened crates disclose only their price", tile.emblem() == null and tile.drawn_words() == PackedStringArray(["26"])
		and tile.accessibility_description == "26" and tile.accessibility_name == "Sealed crate")
	tile.set_record(sealed.merged({"revealed": true}, true))
	_t.check("revealing the crate gives the part its own face", _same(tile.emblem(), Marks.for_id("hot_rivets")) and tile.drawn_words().has("damage"))
	tile.set_record(sealed.merged({"state": "sold"}, true))
	_t.check("a spent offer has no price or stale effect", tile.emblem() == null and tile.drawn_words().is_empty())
	tile.free()
	var view := RewardView.new()
	view.card = {"part": "galvanic_rounds", "find": {"partner": "live_line"}}
	var marks := view.discovery_marks()
	_t.check("the pickup carries the fitted partner's picture", marks.size() == 2 and _same(marks[0], Marks.for_id("galvanic_rounds"))
		and _same(marks[1], Marks.for_id("live_line")))
	view.card = {"part": "relic:crater_heart", "milestone": "relic", "find": {"partner": "live_line"}}
	_t.check("the milestone crest replaces both ordinary discovery marks", view.discovery_marks().is_empty())
	view.card = {"part": "rivet_plating", "ceremony": true}
	_t.check("no discovery marks leak into a ceremony", view.discovery_marks().is_empty())
	view.free()


func _fitted_effects(held: Array) -> void:
	var book := BuildReadout.new()
	book.show_build(held)
	var words := book.visible_text()
	var missing := []
	var unnamed := 0
	for effect in Parts.active_lenticular_mutations(held):
		if not effect.has("name"):
			unnamed += 1
		var title := String(effect.get("name", Parts.display_name(effect.part_id)))
		if not title + " " + effect.text in words:
			missing.append(effect.part_id)
	_t.check("effects without a nickname use the fitted part's name", unnamed > 0 and missing.is_empty(),
		"%d without nicknames, missing %s" % [unnamed, missing])
	book.free()


func _trade() -> void:
	var prompt := WorldPrompt.new()
	prompt.visible = true
	var offer := {"verb": "Trade", "cost_kind": "hp", "cost": 25, "win_kind": "part", "part_tier": 3, "win": "chain_arc"}
	prompt.set_trade(offer, "blood_counter")
	prompt.set_interact("obj_gate", "Trade 25 HP for a part", "key_e", -1.0)
	var words := " ".join(prompt.drawn_words())
	_t.check("the trade shows a price, grade and no surprise item", "−25" in words and "Part" in words and "arc" not in words
		and prompt.trade_grade() == 3 and prompt.sign_margin() > 0.0)
	@warning_ignore("return_value_discarded")
	_t.check("a price that grows back says nothing of the most the hull can hold", not "max" in words, words)
	offer["marks"] = true
	prompt.set_trade(offer, "blood_counter")
	words = " ".join(prompt.drawn_words())
	@warning_ignore("return_value_discarded")
	_t.check("a price that stays says so before it is paid", "−25 max" in words, words)
	prompt.set_interact("obj_gate", "Need 35 HP", "", -1.0)
	_t.eq("a refusal replaces the trade", prompt.shown_lines(), PackedStringArray(["Need 35 HP"]))
	prompt.free()
	var sign := WorldPrompt.new()
	sign.owner_placed = true
	sign.set_parts("Glass Lance", "11s to refill")
	sign.set_equipment("active:glass_lance")
	sign.name_rows = PackedStringArray(["Glass Lance"])
	var distant: float = sign.drawn_rows()[0].width
	sign.detail_shown = true
	_t.check("the sign reserves its picture only when its effect fits", sign.sign_margin() > 0.0
		and distant == WorldPrompt.row_width("Glass Lance", WorldPrompt.SIGN_NAME_SIZE)
		and sign.drawn_rows()[0].width == distant + sign.sign_margin())
	sign.free()


func _slots() -> void:
	var def := ClassDef.by_id("pylon_engineer")
	var abilities := AbilityState.new()
	abilities.fit(def)
	var rack := ActiveRack.new()
	rack.ctx = {"tuning": Options.new()}
	var game := {"run": {"class_def": def}, "player": {"abilities": abilities}, "combat": {"actives": rack}}
	var source := AbilitySlots.new()
	var bar := AbilityBar.new()
	for id in Gadgets.ROWS:
		rack.rack(id, false)
		var target := Marks.for_id("active:" + id)
		var slot: Dictionary = source.slots(game).back()
		var ok: bool = _same(slot.get("gear_mark"), target) and slot.gear_mark == source.slots(game).back().gear_mark
		var cap: int = Gadgets.ROWS[id].max_charges
		for step in cap:
			rack.recharge(0.5)
			var partial := bar.charge_sections(source.slots(game).back())
			ok = ok and partial.size() == cap and is_equal_approx(partial.reduce(func(a, b): return a + b, 0.0), step + 0.5)
			rack.recharge(0.5)
		ok = ok and bar.charge_sections(source.slots(game).back()).count(1.0) == cap
		_t.check("rack matches shelf and splits each use of " + id, ok)
	for hz in [60, 90, 120]:
		var timed := {"id": "weapon", "state": "cooling", "charges": 0, "max_charges": 1, "cooldown_frac": 1.0}
		for tick in hz / 2:
			timed.cooldown_frac -= 1.0 / hz
		_t.near("half a timed refill at %d Hz" % hz, bar.charge_sections(timed)[0], 0.5)
		var skill := AbilityState.SPECIAL
		abilities.set_max_charges(skill, 2)
		abilities.refill()
		abilities.spend(skill)
		for tick in roundi(abilities.cooldown_of(skill) * hz * 0.5):
			abilities.tick(1.0 / hz)
		var ready: Dictionary = source.slots(game).filter(func(s): return s.get("slot") == skill).front()
		var reserve := bar.charge_sections(ready)
		_t.check("one use ready and one refilling at %d Hz" % hz, ready.state == "ready"
			and reserve.size() == 2 and reserve[0] == 1.0 and is_equal_approx(reserve[1], 0.5), str(reserve))
	rack.free()
	bar.free()


func _build() -> void:
	var part := PartName.new()
	for result in Synergies.all_evolutions_w52():
		var pair := Synergies.evolution_pair(result)
		part.show_part(result)
		var recipe := part.recipe_marks()
		var source := CodexBanner.ingredients(result)
		_t.check("discovery keeps the same pair for " + result, source.size() == 2 and recipe.size() == 3
			and _same(source[0], recipe[0]) and _same(source[1], recipe[1]))
		_t.check("show both ingredients of " + result, recipe.size() == 3 and _same(recipe.back(), Marks.for_id(result))
			and _same(recipe[0], Marks.for_id(pair[0])) and _same(recipe[1], Marks.for_id(pair[1])))
	part.show_part("cap_relay")
	_t.check("no stale pair on next pickup", part.recipe_marks().size() == 1 and _same(part.recipe_marks().front(), Marks.for_id("cap_relay")))
	part.free()
	for id in Synergies.ROWS:
		var stamps := CodexBanner.ingredients(id)
		var maker := "maker:" + String(Synergies.ROWS[id].maker)
		_t.check("discovery shows who made " + id, stamps.size() == 1 and _same(stamps[0], Marks.for_id(maker)))
	_t.check("a loose part carries no set stamp", CodexBanner.ingredients("cap_relay").is_empty())
	var panel := BuildRead.new()
	root.add_child(panel)
	var run := RunState.new()
	run.panels.assign(Panels.ROWS.keys())
	panel.refresh(run)
	panel.layout(Vector2(1280, 590), 430.0)
	var panel_art := panel.find_children("*", "TextureRect", true, false)
	for id in Panels.ROWS:
		var tile := Marks.for_id(id)
		_t.check("hull shows " + id, panel_art.any(func(pic): return _same(pic.texture, tile)))
	_t.check("a packed hull stays on short screens", panel.size.y <= 590.0, "height %.0f" % panel.size.y)
	panel.free()
	var book := BuildReadout.new()
	var ids := ["hot_rivets", "slag_rounds", "double_feed", "loose_trigger", "live_line", "galvanic_rounds",
		"relic:" + String(Relics.all_rows().keys()[0])]
	book.show_build(ids, {}, [], [], {"gadget": "lift_pulse", "tools": Gear.ROWS.keys()})
	for tool in Gear.ROWS.values():
		_t.check("build explains " + tool.name, tool.action in book.visible_text())
	var pictures := book.find_children("*", "TextureRect", true, false)
	for id in ids + ["active:lift_pulse", "live_wire"]:
		var mark := Marks.for_id(id)
		_t.check("build shows the equipped mark for " + id, pictures.any(func(pic): return _same(pic.texture, mark)))
	book.free()


func _amounts() -> void:
	for count in [
		[["cap_relay"], "+1 special charge"], [["cap_relay", "cap_relay"], "+2 special charges"],
		[["vault_battery"], "+1 extra vault charge"], [["orbital_flywheel"], "+1 satellite"],
		[["chain_arc"], "+1 chain arc"], [["heavy_breech"], "+1 heavy breech"],
		[["tempest_core"], "+2 spiral waves"],
	]:
		var words: String = BuildReadout.describe(count[0]).parts.front().text
		_t.check("fitted count for %s" % [count[0]], words.ends_with(count[1]), words)
	var examples := {
		"boomerang_spool": "100% damage", "long_lane": "+6%", "shock_liner": "80% of damage",
		"spring_hull": "+15%", "prism_splitter": "3 rays", "overpressure": "+60%",
		"scrap_armor": "+1 health per 50 heft", "debt_collector": "22 damage", "feedback_loop": "+0.4s",
		"load_dividend": "Take a burden", "slag_furnace": "3.2 m", "basalt_ram": "24 damage",
		"storm_capacitor": "+41.5%", "patch_tether": "+18%", "jet_vent": "+14 m/s", "brace_frame": "+20%",
		"grapple_mut:sonic_snap_sling": "+12 m/s", "grapple_mut:tether_slam": "×2 crush",
	}
	for id in examples:
		var words: String = BuildReadout.describe([id]).parts.front().text
		_t.check("fitted amount for " + id, examples[id] in words, words)
	for pair in [
		[["boomerang_spool", "boomerang_spool"], "120% damage"],
		[["basalt_ram", "basalt_ram"], "30 damage"],
		[["prism_splitter", "prism_splitter", "prism_splitter", "prism_splitter"], "5 rays"],
		[["load_dividend", "cracked_plating"], "+15%"],
		[["load_dividend", "cracked_plating", "thin_pickings"], "+25%"],
	]:
		var words: String = BuildReadout.describe(pair[0]).parts.front().text
		_t.check("resolved amount for %s" % [pair[0]], pair[1] in words, words)
