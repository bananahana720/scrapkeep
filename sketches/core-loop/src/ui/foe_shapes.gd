extends RefCounted

# One picture for everything that can hurt the ball: cream enamel with dark cuts, the same shape
# small beside the ball and large on a page. An id nobody knows gets the neutral shape. Every one
# lies within REACH of its size from the middle, so a ring that wide holds it whole.

const Roster := preload("res://src/combat/roster.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const NEUTRAL := "thing"
const REACH := 0.61
# Clear steel between the picture and the red ring of a badge.
const CLEAR := 0.03
const PICTURES := {
	"dam": preload("res://assets/ui/signs/heads/dam.svg"),
	"reactor": preload("res://assets/ui/signs/heads/reactor.svg"),
	"hive": preload("res://assets/ui/signs/heads/hive.svg"),
	"hand": preload("res://assets/ui/signs/heads/hand.svg"),
	"brindle": preload("res://assets/ui/signs/heads/brindle.svg"),
	"waking": preload("res://assets/ui/signs/heads/waking.svg"),
	"mind": preload("res://assets/ui/signs/heads/mind.svg"),
	"anchor_crew": preload("res://assets/ui/signs/foes/anchor_crew.png"),
	"ballast_heavy": preload("res://assets/ui/signs/foes/ballast_heavy.png"),
	"bola_thrower": preload("res://assets/ui/signs/foes/bola_thrower.png"),
	"boom_tender": preload("res://assets/ui/signs/foes/boom_tender.svg"),
	"burrower": preload("res://assets/ui/signs/foes/burrower.svg"),
	"catch_trap": preload("res://assets/ui/signs/foes/catch_trap.png"),
	"chaser": preload("res://assets/ui/signs/foes/chaser.png"),
	"cloud": preload("res://assets/ui/signs/foes/cloud.svg"),
	"cog": preload("res://assets/ui/signs/foes/cog.svg"),
	"deflector": preload("res://assets/ui/signs/foes/deflector.png"),
	"dispatcher": preload("res://assets/ui/signs/foes/dispatcher.svg"),
	"drill_crew": preload("res://assets/ui/signs/foes/drill_crew.png"),
	"fire": preload("res://assets/ui/signs/foes/fire.svg"),
	"flood": preload("res://assets/ui/signs/foes/flood.svg"),
	"foreman": preload("res://assets/ui/signs/foes/foreman.png"),
	"gap_net": preload("res://assets/ui/signs/foes/gap_net.png"),
	"gyro_jammer": preload("res://assets/ui/signs/foes/gyro_jammer.png"),
	"hooker": preload("res://assets/ui/signs/foes/hooker.png"),
	"jolt_layer": preload("res://assets/ui/signs/foes/jolt_layer.png"),
	"kite_drone": preload("res://assets/ui/signs/foes/kite_drone.png"),
	"lamp_swarm": preload("res://assets/ui/signs/foes/lamp_swarm.png"),
	"lightning": preload("res://assets/ui/signs/foes/lightning.svg"),
	"line_cutter": preload("res://assets/ui/signs/foes/line_cutter.png"),
	"linker": preload("res://assets/ui/signs/foes/linker.png"),
	"load": preload("res://assets/ui/signs/foes/load.svg"),
	"lobber": preload("res://assets/ui/signs/foes/lobber.png"),
	"mag_trapper": preload("res://assets/ui/signs/foes/mag_trapper.png"),
	"magnet": preload("res://assets/ui/signs/foes/magnet.svg"),
	"mind_hand": preload("res://assets/ui/signs/foes/mind_hand.png"),
	"miniboss": preload("res://assets/ui/signs/foes/miniboss.png"),
	"mud": preload("res://assets/ui/signs/foes/mud.svg"),
	"netcaster": preload("res://assets/ui/signs/foes/netcaster.png"),
	"pit_jaw": preload("res://assets/ui/signs/foes/pit_jaw.png"),
	"plated_brute": preload("res://assets/ui/signs/foes/plated_brute.png"),
	"prop_crew": preload("res://assets/ui/signs/foes/prop_crew.png"),
	"ramp_flipper": preload("res://assets/ui/signs/foes/ramp_flipper.png"),
	"reactor_relic": preload("res://assets/ui/signs/foes/reactor_relic.png"),
	"rogue_crane": preload("res://assets/ui/signs/foes/rogue_crane.png"),
	"rogue_skip": preload("res://assets/ui/signs/foes/rogue_skip.png"),
	"rogue_tender": preload("res://assets/ui/signs/foes/rogue_tender.png"),
	"slag": preload("res://assets/ui/signs/foes/slag.svg"),
	"splitter": preload("res://assets/ui/signs/foes/splitter.png"),
	"splitter_pod": preload("res://assets/ui/signs/foes/splitter_pod.png"),
	"swarm_remnant": preload("res://assets/ui/signs/foes/swarm_remnant.png"),
	"swatter": preload("res://assets/ui/signs/foes/swatter.png"),
	"powder_car": preload("res://assets/ui/signs/foes/powder_car.svg"),
	"tail_loader": preload("res://assets/ui/signs/foes/tail_loader.svg"),
	"big_drum": preload("res://assets/ui/signs/foes/big_drum.svg"),
	"five_stamp": preload("res://assets/ui/signs/foes/five_stamp.svg"),
	"toller": preload("res://assets/ui/signs/foes/toller.svg"),
	"pourer": preload("res://assets/ui/signs/foes/pourer.svg"),
	"thing": preload("res://assets/ui/signs/foes/thing.svg"),
	"vault": preload("res://assets/ui/signs/foes/vault.png"),
	"winch_drone": preload("res://assets/ui/signs/foes/winch_drone.png"),
}
# Beside the ball: the outline and the eyes, without the fine lines.
const SMALL := {
	"anchor_crew": preload("res://assets/ui/signs/foes/small/anchor_crew.png"),
	"ballast_heavy": preload("res://assets/ui/signs/foes/small/ballast_heavy.png"),
	"bola_thrower": preload("res://assets/ui/signs/foes/small/bola_thrower.png"),
	"catch_trap": preload("res://assets/ui/signs/foes/small/catch_trap.png"),
	"chaser": preload("res://assets/ui/signs/foes/small/chaser.png"),
	"deflector": preload("res://assets/ui/signs/foes/small/deflector.png"),
	"drill_crew": preload("res://assets/ui/signs/foes/small/drill_crew.png"),
	"foreman": preload("res://assets/ui/signs/foes/small/foreman.png"),
	"gap_net": preload("res://assets/ui/signs/foes/small/gap_net.png"),
	"gyro_jammer": preload("res://assets/ui/signs/foes/small/gyro_jammer.png"),
	"hooker": preload("res://assets/ui/signs/foes/small/hooker.png"),
	"jolt_layer": preload("res://assets/ui/signs/foes/small/jolt_layer.png"),
	"kite_drone": preload("res://assets/ui/signs/foes/small/kite_drone.png"),
	"lamp_swarm": preload("res://assets/ui/signs/foes/small/lamp_swarm.png"),
	"line_cutter": preload("res://assets/ui/signs/foes/small/line_cutter.png"),
	"linker": preload("res://assets/ui/signs/foes/small/linker.png"),
	"lobber": preload("res://assets/ui/signs/foes/small/lobber.png"),
	"mag_trapper": preload("res://assets/ui/signs/foes/small/mag_trapper.png"),
	"mind_hand": preload("res://assets/ui/signs/foes/small/mind_hand.png"),
	"miniboss": preload("res://assets/ui/signs/foes/small/miniboss.png"),
	"netcaster": preload("res://assets/ui/signs/foes/small/netcaster.png"),
	"pit_jaw": preload("res://assets/ui/signs/foes/small/pit_jaw.png"),
	"plated_brute": preload("res://assets/ui/signs/foes/small/plated_brute.png"),
	"prop_crew": preload("res://assets/ui/signs/foes/small/prop_crew.png"),
	"ramp_flipper": preload("res://assets/ui/signs/foes/small/ramp_flipper.png"),
	"reactor_relic": preload("res://assets/ui/signs/foes/small/reactor_relic.png"),
	"rogue_crane": preload("res://assets/ui/signs/foes/small/rogue_crane.png"),
	"rogue_skip": preload("res://assets/ui/signs/foes/small/rogue_skip.png"),
	"rogue_tender": preload("res://assets/ui/signs/foes/small/rogue_tender.png"),
	"splitter": preload("res://assets/ui/signs/foes/small/splitter.png"),
	"splitter_pod": preload("res://assets/ui/signs/foes/small/splitter_pod.png"),
	"swarm_remnant": preload("res://assets/ui/signs/foes/small/swarm_remnant.png"),
	"swatter": preload("res://assets/ui/signs/foes/small/swatter.png"),
	"vault": preload("res://assets/ui/signs/foes/small/vault.png"),
	"winch_drone": preload("res://assets/ui/signs/foes/small/winch_drone.png"),
}
const SMALL_BELOW := 100.0
# What has no body of its own, by the source its damage is booked under.
const HAZARDS := {
	"flood": "flood",
	"grapple_sluice": "flood",
	"silt_boil": "mud",
	"cinder_floor": "fire",
	"heat_cook_off": "fire",
	"pocket_veil": "cloud",
	"lightning": "lightning",
	"works_surge": "lightning",
	"slag_pour": "slag",
	"crane_magnet": "magnet",
	"rolling_load": "load",
	"cut_governor": "cog",
}
# A boss's attacks are booked one by one, each under his own name first.
const OWNERS := ["brindle", "waking", "mind"]


# The picture's id for a blow: its source, and the machine that dealt it where one stands.
static func id_of(source: String, body: Node = null) -> String:
	if source.begins_with("warden"):
		return head_of(body) if is_instance_valid(body) else "reactor"
	if PICTURES.has(source):
		return source
	if HAZARDS.has(source):
		return HAZARDS[source]
	for owner: String in OWNERS:
		if source.begins_with(owner + "_"):
			return owner
	return NEUTRAL


# Which head a Warden or boss carries: its own, or its family's.
static func head_of(body: Node) -> String:
	var own := String(body.get_meta("head", ""))
	return own if PICTURES.has(own) else String(Roster.WARDEN_HEADS.get(body.get("family"), "reactor"))


static func texture(id: String, px := SMALL_BELOW) -> Texture2D:
	if px < SMALL_BELOW and SMALL.has(id):
		return SMALL[id]
	return PICTURES.get(id, PICTURES[NEUTRAL])


static func draw_on(canvas: CanvasItem, id: String, centre: Vector2, px: float, alpha := 1.0) -> void:
	canvas.draw_texture_rect(texture(id, px), Rect2(centre - Vector2.ONE * px * 0.5, Vector2.ONE * px), false, Color(1.0, 1.0, 1.0, alpha))


# How far the middle of a badge's ring lies from its middle.
static func badge_radius(px: float, stroke: float) -> float:
	return px * (REACH + CLEAR) + stroke * 0.5


# Whoever goes for the ball: its shape on steel in a red ring, with `under` of ink round it.
static func draw_badge(canvas: CanvasItem, id: String, centre: Vector2, px: float, stroke: float, under: float, alpha := 1.0) -> void:
	var disc := badge_radius(px, stroke)
	canvas.draw_circle(centre, disc + (stroke + under) * 0.5, Color(UiTokens.INK, 0.7 * alpha), true, -1.0, true)
	canvas.draw_circle(centre, disc, Color(UiTokens.STEEL_FILL, alpha), true, -1.0, true)
	canvas.draw_arc(centre, disc, 0.0, TAU, 48, Color(Palette.HAZARD, alpha), stroke, true)
	draw_on(canvas, id, centre, px, alpha)


# The same as a piece for a page, `px` wide and high.
static func picture(id: String, px: float) -> TextureRect:
	var out := TextureRect.new()
	out.texture = texture(id, px)
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	out.custom_minimum_size = Vector2.ONE * px
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out
