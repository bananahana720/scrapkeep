extends RefCounted

# What Moss writes on the morning card: which thing got you, by how it looks, and the way past it.

const EventKinds := preload("res://src/core/event_kinds.gd")
const DeathCause := preload("res://src/core/death_cause.gd")

const LONGEST := 82

# By attack where one thing has several, else by what did it.
const ROWS := {
	"E03": "The big hammer jumped on you. Off its ring, love, then hit it stuck.",
	"E04": "The big hammer ran you flat. Step aside. It gets stuck after.",
	"E34": "That crane's hook swings back, too. Wait for both, then go in.",
	"E35": "The crane dropped a gate on you. Never stand on its mark.",
	"E36": "The haul skip dragged you off. Get out of its lane sideways.",
	"E37": "The haul skip tipped its load on you. Keep off the cross.",
	"E38": "The cable tender speared you. Sideways, love, never straight back.",
	"E39": "The cable tender's whip goes all round. Get outside the ring.",
	"B01": "His crane arm sweeps the floor. Hop it like a skipping rope.",
	"B02": "Hot slag in a ring, was it. Jump it. Mind your hem.",
	"B03": "He charges like the milk cart. Sideways, and let him hit the wall.",
	"chaser": "The crouching one sprang at you. Hit it first, while it's crouched.",
	"lobber": "The one that lobs shells got you. Roll at the shell. Knock it back.",
	"mag_trapper": "Its magnet dish held you down. Jump off before you've stopped.",
	"hooker": "The harpoon had you on a line. Boost hard and it snaps.",
	"netcaster": "That net only catches what's in the air. Stay down, or smash it.",
	"bola_thrower": "Wrapped up in its rope, were you. Jump, and the rope lets go.",
	"plated_brute": "The one with the steel plate slammed you. Hit it twice, love. Hard.",
	"deflector": "It bounced you off its dish. Jump as you bounce, come down on top.",
	"winch_drone": "The flying winch reeled you in. Shoot it. You'll not reach it.",
	"gyro_jammer": "Something had you rolling crooked. Get out of its ring first.",
	"swatter": "Batted by the paddle. It swings low, so jump it.",
	"ramp_flipper": "That flap tips slow things over. Take it at a run.",
	"catch_trap": "A big cup shut on you. Boost, or it'll keep you till supper.",
	"reactor_relic": "The ground ticked, then blew. When it ticks, leave.",
	"swarm_remnant": "The little ones dive together. Go straight through the middle.",
	"mind_hand": "It knew what you'd do. Do the other thing.",
	"burrower": "It came up under you. It likes them slow. Get on the wall.",
	"drill_crew": "The drill took the floor away. Smash it while it's still boring.",
	"toller": "The bell stood on its head and you stood there with it. Crack, one, jump.",
	"pourer": "You rolled into the slag. If it glows, it is not a road.",
	"powder_car": "That keg was a present. You were meant to send it back.",
	"tail_loader": "It turned its back and you followed. The rock comes out there. Try the front.",
	"lamp_swarm": "You followed the pretty lamps. Boost straight through them.",
	"line_cutter": "Its disc lands where you're headed, so turn. Line cut? Hook on again.",
	"anchor_crew": "Hooked and winched, like washing. Jump before it pulls tight.",
	"kite_drone": "The kite dropped on you. Off its mark, then ride up after it.",
	"splitter_pod": "The little one with the fuse. Out of its ring before it pops.",
	"splitter": "It keeps sending little ones with fuses. Squash the big one first.",
	"dispatcher": "Its post came down on you. Off the cross, then up the mast.",
	"jolt_layer": "That mat stings if you dawdle. Cross it fast, or jump it.",
	"pit_jaw": "Teeth in the floor. Go round, love. Round.",
	"prop_crew": "The roof came down. Not underneath when the prop goes, please.",
	"ballast_heavy": "You'll never dent the slab one. Push it off the edge.",
	"gap_net": "The net caught you going slow. Cross that gap at a run.",
	"boom_tender": "The one with the floats pinned you. Go through them at full tilt.",
	"warden": "The big one's ring filled up with you in it. Back off, then hit.",
	"warden_counter": "The big one hits back when it staggers. Once, then get clear.",
	"silt_boil": "Mud boiled up under you. It finds whoever stands still. Keep rolling.",
	"flood": "The water had you. Up, love. Anywhere up.",
	"cinder_floor": "You stood on the hot floor. Keep rolling. Same as my kitchen.",
	"pocket_veil": "You stayed out in the bad air. Get back inside the ring.",
	"heat_cook_off": "Your own shell went off. Let it cool. Same as pie.",
	"lightning": "Lightning, now. Keep off the mark it draws first.",
	"cut_governor": "You stopped, and that thing on you bites. Keep rolling.",
	"great_ball": "That big stone only knows its groove. Shove it off the line from the side.",
}

const BY_THREAT := {
	"threat_lane": "It came straight down its line. Step off the line sideways.",
	"threat_instant": "Its ring shut with you inside. Be out before it's full.",
	"threat_projectile": "It landed on the mark, and so did you. Turn off sooner.",
	"threat_wave": "The wave went over you. Next time you go over it.",
}
const BY_OWNER := {
	"brindle_": "He had you, the old crook. He's open right after he misses.",
	"mind_": "It hits where you were going. Go somewhere daft.",
	"waking_": "It's big, so it's slow. Watch the floor, then move.",
	"great_": "It wants one tidy groove. Push from the side and spoil its arithmetic.",
	"governor_": "It hates a crooked line. Give it two crooked lines at once.",
}
const PLAIN := "Didn't see what got you. The floor lights up first. Watch the floor."


static func line(last_hit: Dictionary) -> String:
	var source := String(last_hit.get("by", ""))
	var id := DeathCause.row_id(source, String(last_hit.get("attack", "")))
	for key in [id, source]:
		if ROWS.has(key):
			return String(ROWS[key])
	for owner in BY_OWNER:
		if source.begins_with(owner):
			return String(BY_OWNER[owner])
	return String(BY_THREAT.get(EventKinds.attack_threat(id), PLAIN)) if id != "" else PLAIN
