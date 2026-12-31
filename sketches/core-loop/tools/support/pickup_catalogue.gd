extends RefCounted

# Everything that lies or stands in the world for the player to take, from the code's own tables, and every place
# that gives the run something. tools/pickups_seen.gd draws each kind; tests/pickup_sources_test.gd fails on a
# way of giving that is not named here.

const Field := preload("res://src/build/scrap_field.gd")
const Panels := preload("res://src/build/panels.gd")
const Consumables := preload("res://src/build/consumables.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const Hunts := preload("res://src/build/hunts.gd")

# The classes of pickup inside scrap_field.gd, each of which has its groups below.
const FIELD_KINDS := ["KIND_PIECE", "KIND_RECOVERY", "KIND_COG"]

const DEVICE := "no loose thing: a counter or a device the player works"
const AT_ONCE := "no loose thing: paid at once"
const NOT_PLAY := "not in the game: developer tools and experiments"

# "file method" under src/ to the group that is drawn for it, or to why nothing lies in the world.
const GRANTS := {
	"boss/boss.gd recover_mass": "boss_reward",
	"boss/boss.gd add_scrap": "boss_reward",
	"boss/boss.gd add_cogs": "boss_reward",
	"boss/boss.gd add_part": AT_ONCE,
	"build/build.gd add_scrap": "scrap_piece",
	"build/build.gd recover_mass": "scrap_spill",
	"build/build.gd add_cogs": "gear",
	"build/build.gd add_panel": "plate",
	"build/build.gd add_consumable": "tool",
	"build/build.gd add_part": AT_ONCE,
	"build/build.gd add_core": AT_ONCE,
	"build/consumables.gd add_consumable": "tool",
	"build/consumables.gd add_core": AT_ONCE,
	"build/consumables.gd add_part": AT_ONCE,
	"build/consumables.gd add_cogs": AT_ONCE,
	"build/consumables.gd add_scrap": AT_ONCE,
	"build/fabricators.gd add_part": DEVICE,
	"build/hook_racks.gd add_part": DEVICE,
	"build/maker_bonuses.gd add_part": AT_ONCE,
	"build/shop.gd add_part": DEVICE,
	"build/shop.gd add_consumable": DEVICE,
	"build/shop.gd add_cogs": DEVICE,
	"combat/warden_dam.gd add_scrap": AT_ONCE,
	"core/companion.gd add_cogs": AT_ONCE,
	"core/companion.gd add_consumable": "tool",
	"core/flow.gd add_scrap": AT_ONCE,
	"core/flow.gd add_cogs": AT_ONCE,
	"core/flow.gd add_part": AT_ONCE,
	"core/flow.gd add_panel": AT_ONCE,
	"core/start_picks.gd add_part": AT_ONCE,
	"core/start_picks.gd add_cogs": AT_ONCE,
	"core/start_picks.gd add_core": AT_ONCE,
	"dev/dev_fight.gd add_scrap": NOT_PLAY,
	"dev/dev_fight.gd add_cogs": NOT_PLAY,
	"dev/dev_fight.gd add_part": NOT_PLAY,
	"dev/dev_fight.gd add_relic": NOT_PLAY,
	"experimental/live_world_actors.gd add_scrap": NOT_PLAY,
	"experimental/live_world_actors.gd add_cogs": NOT_PLAY,
	"game.gd add_part": NOT_PLAY,
	"world/activities.gd add_part": "job_reward",
	"world/activities.gd add_scrap": "job_reward",
	"world/activities.gd add_cogs": "job_reward",
	"world/activities.gd add_core": "job_reward",
	"world/ambush_altar.gd add_core": DEVICE,
	"world/bet_crate.gd add_core": DEVICE,
	# The goods on a cracked cache's pedestals are part of that place and are not drawn by the check.
	"world/cracked_cache.gd add_part": DEVICE,
	"world/home_ride.gd add_cogs": AT_ONCE,
	"world/interact.gd add_core": DEVICE,
	"world/park/pipe_works.gd add_scrap": DEVICE,
	"world/part_guard.gd add_part": "part_post",
	"world/radio_cache.gd cache_found": "radio",
	"world/rescue_site.gd add_scrap": DEVICE,
	"world/stake_devices.gd add_part": DEVICE,
	"world/stake_devices.gd add_scrap": DEVICE,
	"world/trade_pockets.gd add_cogs": DEVICE,
	"world/trade_pockets.gd add_core": DEVICE,
	"world/trade_pockets.gd add_part": DEVICE,
	"world/world.gd add_cogs": AT_ONCE,
	"world/world.gd add_scrap": AT_ONCE,
	"world/world.gd add_event_core": AT_ONCE,
}


static func tools() -> Array:
	var out: Array = Consumables.ORDER.duplicate()
	out.append_array(Consumables.ORDER_W50)
	return out


# What the parks' post guards wear to be taken; a row that asks for the missing half may hold either half of a pair.
static func posted_parts() -> Array:
	var out: Array = []
	for park: Dictionary in ParkDefs.PARKS:
		for row in PartGuard.rows_in(park):
			var wears := String(row.get("wears", ""))
			var held: Array = []
			if wears == Hunts.MISSING_HALF:
				for pair_id in Hunts.ROWS:
					held.append_array(Hunts.halves(pair_id))
			elif wears != "":
				held.append(wears)
			for part in held:
				if not out.has(part):
					out.append(part)
	return out


static func job_stakes() -> Array:
	return EventKinds.ACTIVITY_ROWS.keys().filter(func(id): return String(EventKinds.ACTIVITY_ROWS[id].get("shape", "none")) != "none")


# Each thing to draw, as [group, which].
static func kinds() -> Array:
	var out: Array = []
	for i in Field.PICKUP_VARIANTS.size():
		out.append(["scrap_piece", i])
	for i in Field.PICKUP_VARIANTS.size():
		out.append(["scrap_spill", i])
	out.append(["gear", 0])
	for id in Panels.ROWS:
		out.append(["plate", id])
	for id in tools():
		out.append(["tool", id])
	for id in ActiveDefs.ROWS:
		out.append(["active", id])
	for id in job_stakes():
		out.append(["job_reward", id])
	for id in posted_parts():
		out.append(["part_post", id])
	out.append(["radio", ""])
	out.append(["boss_reward", ""])
	return out
