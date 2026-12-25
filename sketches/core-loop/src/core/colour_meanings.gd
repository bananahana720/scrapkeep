extends RefCounted


const Palette := preload("res://src/core/palette.gd")

const MEANINGS := {
	"danger": "HAZARD",
	"live": "ARC",
	"ancient": "ANCIENT",
	"loss": "RUST",
	"boss": "BRASS",
	"goal": "AMBER",
	"kindness": "KINDNESS",
}
const REWARD_RUNGS := {
	"common": "ARC",
	"rare": "COBALT",
	"relic": "RELIC",
}

const RESERVED := {
	"HAZARD": {"meaning": "danger", "never": ["player", "reward"]},
	"ANCIENT": {"meaning": "ancient", "never": ["player", "reward"]},
	"BRASS": {"meaning": "boss", "never": ["player"]},
	"ARC": {"meaning": "live", "never": ["enemy"]},
	"COBALT": {"meaning": "reward", "never": ["enemy"]},
}

const DOMAINS := {
	"player": {
		"extends": ["res://src/combat/ultimate.gd"],
		"dirs": ["res://src/combat/actives/"],
		"files": ["res://src/combat/ultimate.gd", "res://src/combat/rivet_kit.gd", "res://src/combat/tarn_claw.gd",
			"res://src/presentation/player_fx.gd", "res://src/presentation/damage_numbers.gd",
			"res://src/presentation/pilot_antics.gd", "res://src/build/maker_bonuses.gd", "res://src/build/called_shot.gd",
			"res://src/build/shot_bits.gd", "res://src/build/element_field.gd", "res://src/build/item_effects.gd",
			"res://src/build/synergies.gd"],
	},
	"enemy": {
		"extends": ["res://src/combat/enemy.gd", "res://src/boss/colossal_boss.gd"],
		"dirs": [],
		"files": ["res://src/combat/enemy.gd", "res://src/boss/boss.gd", "res://src/boss/boss_model.gd",
			"res://src/boss/colossal_boss.gd", "res://src/boss/requisition.gd", "res://src/boss/weak_part.gd",
			"res://src/boss/boss_target.gd"],
	},
	"reward": {
		"extends": [],
		"dirs": [],
		"files": ["res://src/build/reward_gates.gd", "res://src/build/item_gen.gd", "res://src/build/items.gd",
			"res://src/build/parts.gd", "res://src/build/relics.gd", "res://src/build/shop.gd", "res://src/build/accretion.gd",
			"res://src/ui/reward_view.gd", "res://src/ui/shop_tile.gd", "res://src/ui/workshop.gd",
			"res://src/presentation/reward_ceremony.gd"],
	},
}

const KNOWN := [
	{"path": "res://src/presentation/damage_numbers.gd", "colour": "ANCIENT", "kind": "overload",
		"why": "frost damage numbers are ancient green; frost is ICE"},
	{"path": "res://src/combat/ultimate.gd", "colour": "ANCIENT", "kind": "overload",
		"why": "the Cannon's ultimate landing ring is ancient green"},
	{"path": "res://src/build/maker_bonuses.gd", "colour": "ANCIENT", "kind": "overload",
		"why": "the tremor bonus rings are ancient green, a player effect"},
	{"path": "res://src/build/item_gen.gd", "colour": "ANCIENT", "kind": "overload",
		"why": "the evolved rung is ancient green (DESIGN-NOTES unit RR1); VISUAL-LANGUAGE.md keeps it off rewards"},
	{"path": "res://src/build/accretion.gd", "colour": "ANCIENT", "kind": "overload",
		"why": "the evolved rung's growth colour, as item_gen"},
	{"path": "res://src/ui/shop_tile.gd", "colour": "ANCIENT", "kind": "overload",
		"why": "the evolved rung's frame, as item_gen"},
	{"path": "res://src/ui/shop_tile.gd", "colour": "HAZARD", "kind": "overload",
		"why": "the strike through a core's cost is danger red; a cost is loss"},
	{"path": "res://src/combat/actives/cutting_torch.gd", "colour": "HAZARD", "kind": "overload",
		"why": "the cutting torch, a player active, draws in danger red"},
	{"path": "res://src/combat/actives/lift_pulse.gd", "colour": "ANCIENT", "kind": "overload",
		"why": "the lift pulse shock fan crest draws in ancient green"},
	{"path": "res://src/presentation/player_fx.gd", "colour": "HAZARD", "kind": "ruled",
		"why": "the heat kettle's twin (W1-108): over the fuse's last 2 s the shell is about to cook off and hurt the player, so its rim beats in danger red"},
	{"path": "res://src/presentation/player_fx.gd", "colour": "BRASS", "kind": "overload",
		"why": "heft up, fused and STRIKE words and the growth column are boss brass"},
	{"path": "res://src/combat/jolt_layer.gd", "colour": "ARC", "kind": "overload",
		"why": "the jolt layer's cable coil, an enemy part, is mint"},
	{"path": "res://src/build/maker_bonuses.gd", "colour": "BRASS", "kind": "overload",
		"why": "a maker set's rings around the ball are boss brass"},
	{"path": "res://src/build/called_shot.gd", "colour": "BRASS", "kind": "overload",
		"why": "the called shot's stamp is boss brass"},
	{"path": "res://src/build/shot_bits.gd", "colour": "BRASS", "kind": "overload",
		"why": "the split shot bit is boss brass"},
	{"path": "res://src/boss/requisition.gd", "colour": "ARC", "kind": "overload",
		"why": "Brindle's cockpit glass is mint, on an enemy part"},
	{"path": "res://src/combat/rogue.gd", "colour": "ARC", "kind": "ruled",
		"why": "Palette.live() on the open weak point: live means your verb works on this now"},
	{"path": "res://src/combat/miniboss.gd", "colour": "ARC", "kind": "ruled",
		"why": "Palette.live() on the open core, as rogue.gd"},
	{"path": "res://src/combat/mag_trapper.gd", "colour": "ARC", "kind": "ruled",
		"why": "the disc the ball hit back is the player's own now"},
	{"path": "res://src/combat/enemy.gd", "colour": "ARC", "kind": "ruled",
		"why": "rim_color's default before a run sets the pilot's class colour (identity only)"},
	{"path": "res://src/core/event_kinds.gd", "colour": "COPPER", "kind": "overload",
		"why": "every pilot's hit and kill star is copper, Rivet's class colour; yours is the class colour"},
	{"path": "res://src/combat/lobber.gd", "colour": "ARC", "kind": "ruled",
		"why": "the sparks where a shell the player sent back comes down: the shell is the player's now"},
	{"path": "res://src/combat/dispatcher.gd", "colour": "ARC", "kind": "ruled",
		"why": "a pod the player sent back: it is the player's now"},
]

# Every script that draws amber, and how often. A new use fails colour_meanings_test until it is written down here, and a use
# that goes takes its number down. Only "goal" is what amber means; every other group is an exception that remains.
# As near to amber as this it is amber to the eye, whatever it is called, and belongs in AMBER_USES.
const SAME_AMBER := 6.0
# Between that and this it can be taken for amber. In the scripts of DOMAINS, where a colour speaks to the player, each of
# these is written down here with its reason. Brass has a meaning of its own (RESERVED).
const NEAR_AMBER := 20.0
const NEAR_AMBER_USES := {
	"res://src/build/called_shot.gd": {"count": 2, "why": "the lamp-yellow ink of a stamp that is words"},
	"res://src/combat/anchor_crew.gd": {"count": 1, "why": "paint of its cleats"},
	"res://src/combat/burrower.gd": {"count": 1, "why": "paint of its claws"},
	"res://src/combat/cable_crew.gd": {"count": 1, "why": "a spark"},
	"res://src/combat/chaser.gd": {"count": 1, "why": "its accent paint"},
	"res://src/combat/drill_crew.gd": {"count": 2, "why": "paint of its cutters"},
	"res://src/combat/kite_drone.gd": {"count": 1, "why": "its beacon"},
	"res://src/combat/splitter.gd": {"count": 2, "why": "the seams and scutes of its hatch"},
	"res://src/combat/splitter_pod.gd": {"count": 1, "why": "the rings on its body"},
	"res://src/combat/winch_drone.gd": {"count": 1, "why": "a spark"},
	"res://src/presentation/player_fx.gd": {"count": 5, "why": "sparks and flame around the ball"},
	"res://src/ui/shop_tile.gd": {"count": 6, "why": "the lamp over the tile that is looked at, and its lit edge; never a tile's rung"},
}

const AMBER_USES := {
	"goal": {
		"why": "A place to go to, or the way there.",
		"files": {
			"res://src/build/reward_gates.gd": 5,
			"res://src/combat/vault.gd": 2,
			"res://src/ui/edge_markers.gd": 1,
			"res://src/world/activities.gd": 1,
			"res://src/world/ambush_altar.gd": 3,
			"res://src/world/bet_crate.gd": 3,
			"res://src/world/event_view.gd": 2,
			"res://src/world/guide_marks.gd": 4,
			"res://src/world/interactables.gd": 1,
			"res://src/world/overtime.gd": 2,
			"res://src/world/relay_stake.gd": 2,
			"res://src/world/survey_posts.gd": 2,
			"res://src/world/travel_device.gd": 4,
		},
	},
	"hits": {
		"why": "The marks of the player's own blows, tools and part effects. Open: they are the player's, so teal; stills first.",
		"files": {
			"res://src/build/build.gd": 3,
			"res://src/build/consumables.gd": 3,
			"res://src/build/item_effects.gd": 3,
			"res://src/build/parts.gd": 5,
			"res://src/build/synergies.gd": 4,
			"res://src/combat/actives/cutting_torch.gd": 3,
			"res://src/combat/actives/quake_knock.gd": 1,
			"res://src/combat/actives/scrap_rockets.gd": 2,
			"res://src/combat/actives/silo_battery.gd": 2,
			"res://src/combat/actives/slag_mortar.gd": 1,
			"res://src/combat/combat.gd": 38,
			"res://src/combat/consumables_runtime.gd": 1,
			"res://src/combat/impact_look.gd": 1,
			"res://src/combat/orbital_satellites.gd": 11,
			"res://src/combat/relic_swaps.gd": 1,
			"res://src/combat/rivet_kit.gd": 2,
			"res://src/combat/rivet_turns.gd": 1,
			"res://src/combat/tally_kit.gd": 11,
			"res://src/combat/threat_grammar.gd": 1,
			"res://src/combat/wear_trail.gd": 1,
			"res://src/core/ability_state.gd": 1,
			"res://src/core/class_def.gd": 1,
			"res://src/presentation/fx_library.gd": 2,
			"res://src/presentation/grapple_rig.gd": 4,
			"res://src/presentation/harpoon_physics_rig.gd": 1,
			"res://src/presentation/hero_fx.gd": 14,
			"res://src/presentation/juice.gd": 1,
			"res://src/presentation/kill_mark.gd": 1,
			"res://src/presentation/line_view.gd": 7,
			"res://src/presentation/machine_fx.gd": 3,
			"res://src/presentation/panel_fx.gd": 3,
			"res://src/presentation/rows.gd": 2,
			"res://src/presentation/vfx.gd": 12,
			"res://src/presentation/weapon_rig_fx.gd": 2,
			"res://src/world/throw_look.gd": 1,
		},
	},
	"display": {
		"why": "Dials, short notes and stamps on the screen. Open: waits for the display's own pass.",
		"files": {
			"res://src/core/event_kinds.gd": 72,
			"res://src/presentation/flourish_rows.gd": 16,
			"res://src/presentation/launch_take.gd": 6,
			"res://src/ui/chain_counter.gd": 1,
			"res://src/ui/chase_plate.gd": 2,
			"res://src/ui/companion_panel.gd": 3,
			"res://src/ui/gauge.gd": 1,
			"res://src/ui/heft_dial.gd": 1,
			"res://src/ui/hud.gd": 7,
			"res://src/ui/key_glyphs.gd": 1,
			"res://src/ui/music_credit_line.gd": 1,
			"res://src/ui/nixie_rail.gd": 2,
			"res://src/ui/radio_dial.gd": 2,
			"res://src/ui/reward_view.gd": 1,
			"res://src/world/victory_lap.gd": 5,
		},
	},
	"names": {
		"why": "The inner name of a state, not a colour: the plate that would break now is drawn in the live colour.",
		"files": {
			"res://src/combat/enemy.gd": 5,
		},
	},
	"light": {
		"why": "Warm light from below, in a hall. Nobody takes it for a goal.",
		"files": {
			"res://src/boss/mind_below.gd": 1,
			"res://src/boss/mind_room.gd": 1,
		},
	},
	"foes": {
		"why": "Brindle's lamps and paint. Open: they wait for the next version of that fight.",
		"files": {
			"res://src/boss/arena.gd": 2,
			"res://src/boss/boss.gd": 4,
			"res://src/boss/boss_target.gd": 2,
			"res://src/boss/crane_boom.gd": 2,
			"res://src/boss/crane_drive.gd": 6,
			"res://src/boss/crane_field.gd": 1,
			"res://src/boss/requisition.gd": 10,
			"res://src/presentation/brindle_fall.gd": 1,
		},
	},
	"paint": {
		"why": "Paint, lamps and light of the parks, the camp and the scenery. Open: what can be used among them should be cream.",
		"files": {
			"res://src/boot/boot.gd": 1,
			"res://src/core/craft_prop_meshes.gd": 1,
			"res://src/core/park_defs.gd": 1,
			"res://src/core/sign_meshes.gd": 1,
			"res://src/experimental/live_world_actors.gd": 3,
			"res://src/presentation/arena_bowl_dress.gd": 3,
			"res://src/presentation/arena_waking_dress.gd": 4,
			"res://src/presentation/arena_waking_win.gd": 1,
			"res://src/presentation/codex_style.gd": 1,
			"res://src/presentation/counterweight_dress.gd": 4,
			"res://src/presentation/craft/experimental_setpiece_craft.gd": 2,
			"res://src/presentation/craft/vista_atmosphere_rig.gd": 3,
			"res://src/presentation/craft/vista_megastructures.gd": 1,
			"res://src/presentation/destructible_kit.gd": 2,
			"res://src/presentation/great_fight.gd": 1,
			"res://src/presentation/hero_assets.gd": 4,
			"res://src/presentation/highdraft_finishes.gd": 1,
			"res://src/presentation/material_slots.gd": 1,
			"res://src/presentation/spillway_scenery.gd": 1,
			"res://src/presentation/world23_chunk_craft.gd": 2,
			"res://src/presentation/world_fx/world_fx_specs.gd": 10,
			"res://src/presentation/world_look.gd": 1,
			"res://src/world/bowl_approach.gd": 6,
			"res://src/world/camp_ring.gd": 3,
			"res://src/world/camp_sandbox.gd": 1,
			"res://src/world/camp_skee.gd": 1,
			"res://src/world/camp_trial.gd": 2,
			"res://src/world/contraptions.gd": 6,
			"res://src/world/events/industrial.gd": 1,
			"res://src/world/flood.gd": 3,
			"res://src/world/map_gorge.gd": 5,
			"res://src/world/map_spillway.gd": 3,
			"res://src/world/neutral_works.gd": 2,
			"res://src/world/sluice_valves.gd": 4,
			"res://src/world/stage_map.gd": 1,
			"res://src/world/terrain.gd": 1,
			"res://src/world/terrain_event_view.gd": 1,
		},
	},
	"menus": {
		"why": "What is chosen, pressed, earned or a title. Nobody rolls to a menu.",
		"files": {
			"res://src/ui/achievements_page.gd": 5,
			"res://src/ui/build_pager.gd": 1,
			"res://src/ui/caller_tile.gd": 1,
			"res://src/ui/camp_enemy_picker.gd": 3,
			"res://src/ui/camp_menu.gd": 1,
			"res://src/ui/camp_scrapbook.gd": 2,
			"res://src/ui/choice_button.gd": 6,
			"res://src/ui/class_card.gd": 3,
			"res://src/ui/class_preview.gd": 4,
			"res://src/ui/comic_page.gd": 7,
			"res://src/ui/customize_page.gd": 3,
			"res://src/ui/field_notes.gd": 2,
			"res://src/ui/jukebox_page.gd": 5,
			"res://src/ui/logbook_page.gd": 9,
			"res://src/ui/mechanics_diagram.gd": 3,
			"res://src/ui/page_shell.gd": 11,
			"res://src/ui/radio_page.gd": 4,
			"res://src/ui/screens.gd": 28,
			"res://src/ui/setting_row.gd": 4,
			"res://src/ui/shop_tile.gd": 10,
			"res://src/ui/start_pick_card.gd": 1,
			"res://src/ui/threat_sheet.gd": 3,
			"res://src/ui/tree_card.gd": 7,
			"res://src/ui/ui_tokens.gd": 1,
			"res://src/ui/volume_row.gd": 1,
			"res://src/ui/work_orders_page.gd": 11,
		},
	},
	"tools": {
		"why": "Developer tools: no player sees them.",
		"files": {
			"res://src/dev/dev_console.gd": 11,
			"res://src/dev/dev_overlay.gd": 2,
		},
	},
}

# Whether a painted surface is taken for danger red at speed. Warm sun pulls a strong orange towards red, so a
# bright one counts from further off. Rust, dark or worn, stays outside.
static func reads_as_danger(paint: Color) -> bool:
	var hue := fposmod(paint.h * 360.0 + 180.0, 360.0) - 180.0
	if hue < -15.0:
		return false
	return (hue <= 13.0 and paint.s >= 0.6 and paint.v >= 0.38) or (hue <= 22.0 and paint.s >= 0.72 and paint.v >= 0.55)


static func of(meaning: String, class_def = null) -> Color:
	if meaning == "yours":
		return class_def.color if class_def != null else Palette.live()
	var constant: String = MEANINGS.get(meaning, "")
	assert(constant != "", "colour_meanings: unknown meaning " + meaning)
	return _constant(constant)


static func rung(rung_id: String) -> Color:
	var constant: String = REWARD_RUNGS.get(rung_id, "")
	assert(constant != "", "colour_meanings: unknown reward rung " + rung_id)
	return _constant(constant)


static func _constant(name: String) -> Color:
	return (Palette as GDScript).get_script_constant_map().get(name, Palette.SAND)
