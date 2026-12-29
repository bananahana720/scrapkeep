extends RefCounted

# Every lamp in Camp and why it burns: place, the moving part it hangs in if any, where in the place,
# colour, energy, reach, throws shadows, and for a lamp that points somewhere the point it lights and how wide.

const Ground := preload("res://src/world/camp_ground.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const ROWS := [
	{"place": "fire", "at": Vector3(0.0, 2.3, 0.0), "color": Color("ff8a3a"), "energy": 7.0, "range": 26.0, "shadow": true, "flicker": 0.16},
	{"place": "gate", "in": "LampRight", "at": Vector3(4.5, 7.3, 1.9), "color": Color("ffc98a"), "energy": 20.0, "range": 34.0, "shadow": true, "to": Vector3(-1.0, 0.0, 5.0), "angle": 48.0},
	{"place": "gate", "in": "LampLeft", "at": Vector3(-4.5, 7.3, 1.9), "color": Color("ffc98a"), "energy": 26.0, "range": 42.0, "to": Vector3(0.5, 0.0, 17.0), "angle": 40.0},
	{"place": "table", "at": Vector3(0.0, 4.4, 0.0), "color": Color("ffb765"), "energy": 5.6, "range": 16.0},
	{"place": "cradle", "at": Vector3(0.0, 3.55, 0.0), "color": Color("ffc27a"), "energy": 7.5, "range": 13.0, "to": Vector3.ZERO, "angle": 58.0},
	{"place": "moss", "at": Vector3(0.2, 2.7, 0.9), "color": Color("ffa850"), "energy": 5.0, "range": 13.0},
]

const DIP := 0.55

var lights: Array[Light3D] = []
# The generator misses a beat: 1 is as dark as the lamps on its cable go.
var dip := 0.0


# Hangs the lamps of the places that stand, and leaves alone those that already have theirs.
func hang(places: Dictionary) -> void:
	for i in ROWS.size():
		var row: Dictionary = ROWS[i]
		var place: Node3D = places.get(row.place)
		if place == null:
			continue
		var holder: Node3D = place.get_node(row.in) if row.has("in") else place
		if holder.has_node("Light_%d" % i):
			continue
		var light: Light3D
		if row.has("to"):
			var spot := SpotLight3D.new()
			spot.spot_range = row.range
			spot.spot_angle = row.angle
			spot.spot_attenuation = 0.9
			var way: Vector3 = row.to - row.at
			spot.basis = Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.BACK)
			light = spot
		else:
			var omni := OmniLight3D.new()
			omni.omni_range = row.range
			omni.omni_attenuation = 1.3
			# Two pictures instead of six: the crew and all their things stand round the fire.
			omni.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
			light = omni
		light.name = "Light_%d" % i
		light.light_color = row.color
		light.light_energy = row.energy
		light.shadow_enabled = row.get("shadow", false)
		light.shadow_caster_mask &= ~(Ground.LAND_LAYER | Ground.CLIFF_LAYER)
		light.position = row.at
		light.set_meta("place", row.place)
		light.set_meta("energy", row.energy)
		light.set_meta("flicker", row.get("flicker", 0.0))
		holder.add_child(light)
		if holder != place:
			light.transform = holder.transform.affine_inverse() * light.transform
		lights.append(light)


# The first lamp of a place, null while it does not hang.
func of(place: String) -> Light3D:
	for light in lights:
		if light.get_meta("place") == place:
			return light
	return null


# Fire is never still. `clock` in seconds; `live` is false for whoever wants less motion.
func flicker(clock: float, live: bool) -> void:
	for light in lights:
		var share := float(light.get_meta("flicker"))
		if share > 0.0:
			var flare := sin(clock * 11.3) * 0.45 + sin(clock * 17.9 + 1.0) * 0.35 + sin(clock * 5.1) * 0.2 if live else 0.0
			var energy := float(light.get_meta("energy"))
			light.light_energy = FlashGuard.spike(energy, energy * (1.0 + share * flare))
		else:
			light.light_energy = float(light.get_meta("energy")) * (1.0 - DIP * dip)
