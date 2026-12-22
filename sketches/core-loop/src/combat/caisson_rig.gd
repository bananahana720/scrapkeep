extends Node3D

# The lamps count from the gallery down to the last shift on the floor.
const Palette := preload("res://src/core/palette.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const WARN := 1.2
const DANGER := 8.0
const RUNG := 4.8
const WARM := Color(1.0, 0.52, 0.12)
const IRON := Color(0.20, 0.19, 0.18)

var water: MeshInstance3D
var lamps := []
var strings := []
var plate: MeshInstance3D
var flash := 0.0
var level := 0.0
var dark := -1.0
var falls := []
var _box := BoxMesh.new()
var _glow := StandardMaterial3D.new()
var _metal := StandardMaterial3D.new()


func build(centre: Vector3, ways: Array, terrain) -> void:
	top_level = true
	global_position = centre
	_glow.albedo_color = WARM
	_glow.emission_enabled = true
	_glow.emission = WARM
	_glow.emission_energy_multiplier = 1.0
	_metal.albedo_color = IRON
	Palette.fade_scenery(_glow)
	Palette.fade_scenery(_metal)
	plate = _disc(8.5, 0.45, _metal)
	plate.position.y = 0.22
	for i in 16:
		var angle := TAU * i / 16
		var ray := Vector3(sin(angle), 0, cos(angle))
		var p := centre + ray * 8.0
		p.y = terrain.height(p.x, p.z) + 0.22
		_bar(p, Vector3(2.6, 0.32, 1.3), _glow).rotation.y = angle
		for rung in 3:
			var r: float = [33.0, 26.0, 18.0][rung]
			p = centre + ray * r
			p.y = terrain.height(p.x, p.z) + 0.15
			_bar(p, Vector3(0.55, 0.35, 2.6), _metal).rotation.y = angle
			if rung > 0:
				_bar(p + Vector3.UP * 0.5, Vector3(0.5, 0.65, 0.5), _glow)
	var wet := Palette.water(Color(0.06, 0.54, 0.79))
	wet.albedo_color.a = 0.29
	water = _disc(39.5, 0.06, wet)
	water.position.y = 19.6
	level = water.position.y
	for i in 7:
		var p := centre + Vector3(0, 0, 36.0 - 5.0 * i)
		p.y = terrain.height(p.x, p.z) + 1.5
		_bar(p - Vector3.UP * 0.9, Vector3(0.32, 1.8, 0.32), _metal)
		lamps.append(_bar(p, Vector3(1.1, 1.1, 1.1), _glow))
	for way in ways:
		var chain := []
		for j in 12:
			var s: float = -way.mouth_m - 25.0 + j * 5.0
			var f: Transform3D = way.frame(s)
			var pair := []
			for side in [-1.0, 1.0]:
				var p: Vector3 = f.origin + f.basis.x * side * (way.half(s).x - 0.5)
				if s < -way.mouth_m:
					p = centre + way.first.z * (18.0 + j * 5.0) + f.basis.x * side * (3.5 + j * 1.6)
					p.y = terrain.height(p.x, p.z) + 0.8
				var bulb := _bar(p, Vector3(1.5, 3.8 if j == 5 else 1.3, 1.5), _glow)
				bulb.visible = false
				pair.append(bulb)
			chain.append(pair)
		strings.append(chain)


func _disc(radius: float, depth: float, material: Material) -> MeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = depth
	var node := MeshInstance3D.new()
	node.mesh = disc
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _bar(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _box
	node.material_override = material
	node.scale = size
	add_child(node)
	node.global_position = at
	return node


func drain(left: int) -> void:
	level = left * RUNG
	if left == 0:
		dark = 0.0
		for fall in falls:
			fall.holder.queue_free()
		falls.clear()


func pose(delta: float, lit: int, age: float) -> void:
	water.position.y = move_toward(water.position.y, level, delta * 3.0)
	flash = maxf(0.0, flash - delta)
	plate.material_override = _glow if flash > 0.0 else _metal
	for i in strings.size():
		for j in strings[i].size():
			for bulb in strings[i][j]:
				bulb.visible = i == lit and age >= j * 0.085
	if dark >= 0.0:
		dark += delta
		for i in lamps.size() - 1:
			lamps[i].visible = dark < (i + 1) * 0.24
		water.visible = water.position.y > 0.1


func loosen(terrain, at: Vector3) -> void:
	var holder := Node3D.new()
	add_child(holder)
	var ring := Telegraph.ring(holder, terrain, Threat.Type.INSTANT, at, DANGER)
	var stone := _bar(ring.center + Vector3.UP * 23.0, Vector3(6.0, 1.8, 6.0), _metal)
	stone.reparent(holder)
	var dust := []
	for i in 18:
		var p: Vector3 = ring.center + Vector3.BACK.rotated(Vector3.UP, TAU * i / 18) * DANGER
		p.y = terrain.height(p.x, p.z)
		var grit := _bar(p, Vector3(0.25, 0.72, 0.25), _glow)
		grit.reparent(holder)
		dust.append([grit, p.y])
	falls.append({"holder": holder, "ring": ring, "stone": stone, "dust": dust, "age": 0.0})


func drop(delta: float, warden, brood) -> void:
	for fall in falls.duplicate():
		fall.age += delta
		var share := minf(1.0, fall.age / WARN)
		fall.ring.set_progress(share)
		for i in fall.dust.size():
			var grit: Array = fall.dust[i]
			grit[0].global_position.y = grit[1] + 6.0 * fposmod(i * 0.37 - share * 2.5, 1.0)
		fall.stone.global_position.y = fall.ring.center.y + 0.9 + 22.0 * (1.0 - pow(share, 4))
		if share < 1.0:
			continue
		if fall.ring.contains(warden.target.shown_position()):
			var v: Vector3 = warden.target.planar_velocity()
			warden.deal_big_hit(v.normalized() * 4.0, 1.0)
		if brood != null:
			for drone in brood.alive():
				if fall.ring.contains(drone.global_position):
					warden.fleet.combat.strike(drone, "slam", 1000.0)
		warden.fleet.events().world_fact.emit("hoist_ore", fall.ring.center)
		fall.holder.queue_free()
		falls.erase(fall)
