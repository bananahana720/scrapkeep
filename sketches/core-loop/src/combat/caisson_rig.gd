extends Node3D

# The lamps count from the gallery down to the last shift on the floor.
const DamageRule := preload("res://src/core/damage_rule.gd")
const Deck := preload("res://src/combat/caisson_deck.gd")
const Paint := preload("res://src/core/craft_prop_meshes.gd")
const LOW := preload("res://assets/models/world_two/bc_run_lamp_low.glb")
const TALL := preload("res://assets/models/world_two/bc_run_lamp_tall.glb")
const BEAM := preload("res://assets/models/world_two/bc_warning_beam.glb")
const Palette := preload("res://src/core/palette.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const WARN := 1.2
const DANGER := 8.0
const WARM := Color(1.0, 0.52, 0.12)

var water: MeshInstance3D
var lamps := []
var lantern: Node3D
var strings := []
var spills := []
var puffs := []
var kicks := []
var _dust := QuadMesh.new()
var _spray := QuadMesh.new()
var deck := Deck.new()
var flash := 0.0
var level := 0.0
var dark := -1.0
var falls := []
var _box := BoxMesh.new()
var _glow := StandardMaterial3D.new()


func build(centre: Vector3, ways: Array, terrain) -> void:
	top_level = true
	global_position = centre
	_glow.albedo_color = WARM
	_glow.emission_enabled = true
	_glow.emission = WARM
	_glow.emission_energy_multiplier = 1.0
	Palette.fade_scenery(_glow)
	_glow.distance_fade_min_distance = 6.0
	_glow.distance_fade_max_distance = 11.0
	_make_dust()
	deck.name = "CaissonDeck"
	get_parent().add_child(deck)
	deck.build(centre)
	var wet := Palette.water(Color(0.06, 0.54, 0.79))
	wet.albedo_color.a = 0.29
	water = _disc(39.5, 0.06, wet)
	water.name = "Pool"
	water.position.y = 19.6
	level = water.position.y
	for i in 7:
		var p := centre + Vector3(0, 0, 36.0 - 5.0 * i)
		p.y = terrain.height(p.x, p.z) + 1.5
		lamps.append(_lamp(p, true, "LastLamp"))
	_last_light()
	for way in ways:
		var lip: Transform3D = way.frame(-way.mouth_m)
		spills.append(_spill(lip, terrain))
		kicks.append(1.0)
		var puff := []
		for k in 18:
			var foot := lip.origin + lip.basis.x * (k - 8.5) * 1.25 - lip.basis.z * (k % 4)
			foot.y = terrain.height(foot.x, foot.z) + 0.3
			var mote := _mote(self, foot)
			mote.visible = false
			puff.append([mote, foot.y])
		puffs.append(puff)
		var radius := ((lip.origin - centre) * Vector3(1, 0, 1)).length()
		var chain := []
		for j in 12:
			var s: float = -way.mouth_m - 25.0 + j * 5.0
			var f: Transform3D = way.frame(s)
			var pair := []
			for side in [-1.0, 1.0]:
				var p: Vector3 = f.origin + f.basis.x * side * (way.half(s).x - 0.5)
				if s < -way.mouth_m:
					p = centre + way.first.z * (radius - 25.0 + j * 5.0) + f.basis.x * side * (3.5 + j * 1.6)
					p.y = terrain.height(p.x, p.z) + 0.8
				var bulb := _lamp(p, j == 5, "RunLamp")
				bulb.visible = false
				pair.append(bulb)
			chain.append(pair)
		strings.append(chain)


# The seventh lamp stays at the foot of a turning diamond cage. Two
# crossed outlines keep it legible even when seen edge-on from a bank.
func _last_light() -> void:
	lantern = Node3D.new()
	lantern.name = "SeventhLantern"
	add_child(lantern)
	lantern.global_position = lamps.back().global_position + Vector3.UP * 2.4
	for plane in 2:
		for i in 4:
			var rib := MeshInstance3D.new()
			rib.name = "Bow%d" % (plane * 4 + i)
			rib.mesh = _box
			rib.material_override = _glow
			lantern.add_child(rib)
			var angle := TAU * i / 4.0 + PI / 4.0
			var face := Basis(Vector3.UP, plane * PI / 2.0) * Basis(Vector3.BACK, angle)
			rib.position = face.y * (2.4 / sqrt(2.0))
			rib.basis = face
			rib.scale = Vector3(2.4 * sqrt(2.0) + 0.16, 0.28, 0.28)
	lantern.visible = false


# Project the glow down the curved bank. The bright end is just inside the mouth.
func _spill(lip: Transform3D, terrain) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 11:
		for col in 11:
			var across := (col - 5.0) / 5.0
			var down := float(row) / 10.0
			var at := lip * Vector3(across * 12.0, 0, 2.0 - down * 20.0)
			at.y = terrain.height(at.x, at.z) + 0.11
			var strength := (1.0 - across * across) * (1.0 - down)
			st.set_color(Color(1, 1, 1, strength * strength))
			st.add_vertex(at - global_position)
			if row > 0 and col > 0:
				var corner := row * 11 + col
				for offset in [0, 1, 11, 11, 1, 12]:
					st.add_index(corner - offset)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = WARM
	var node := MeshInstance3D.new()
	node.name = "MouthSpill%d" % (spills.size() + 1)
	node.mesh = st.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


func _make_dust() -> void:
	var haze := GradientTexture2D.new()
	haze.fill = GradientTexture2D.FILL_RADIAL
	haze.fill_from = Vector2(0.5, 0.5)
	haze.fill_to = Vector2(1.0, 0.5)
	haze.gradient = Gradient.new()
	haze.gradient.colors = PackedColorArray([Color(0.64, 0.52, 0.42, 0.72), Color(0.46, 0.39, 0.33, 0.0)])
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 6.0
	mat.distance_fade_max_distance = 9.0
	mat.albedo_texture = haze
	_dust.material = mat
	_dust.size = Vector2(0.85, 0.85)
	var spray := mat.duplicate() as StandardMaterial3D
	spray.albedo_texture = haze.duplicate()
	spray.albedo_texture.gradient = Gradient.new()
	spray.albedo_texture.gradient.colors = PackedColorArray([Color(0.58, 0.92, 1.0, 0.92), Color(0.28, 0.8, 0.97, 0.0)])
	_spray.material = spray
	_spray.size = Vector2(1.0, 2.4)


func _mote(holder: Node3D, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _dust
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(node)
	node.global_position = at
	return node


func answer_below(index: int) -> void:
	kick(index)
	for lamp in lamps:
		lamp.visible = true


func kick(index: int) -> void:
	kicks[index] = 0.0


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


# Only the glass lights up. Keep the stake in the bank between answers.
func _lamp(at: Vector3, tall: bool, label: String) -> MeshInstance3D:
	var post := (TALL if tall else LOW).instantiate() as Node3D
	post.name = label + str(get_child_count())
	add_child(post)
	Paint.apply_paint(post)
	var glass := post.find_child("Lamp", true, false) as MeshInstance3D
	post.global_position = at - glass.position
	glass.material_override = _glow
	glass.scale *= 2.8
	return glass


func drain(left: int) -> void:
	deck.set_stage(left)
	lantern.visible = left <= 1
	level = 0.0 if left <= 1 else (left - 1) * 19.6 / 3.0
	if left == 1:
		for i in lamps.size() - 1:
			lamps[i].visible = false
	if left == 0:
		dark = 0.0
		for fall in falls:
			fall.holder.queue_free()
		falls.clear()


func pose(delta: float, lit: int, age: float, alternate := -1) -> void:
	if lantern.visible:
		lantern.rotate_y(delta * 0.85)
	water.position.y = move_toward(water.position.y, level, delta * 5.0)
	water.visible = water.position.y > 0.1
	flash = maxf(0.0, flash - delta)
	deck.light(_glow if flash > 0.0 else null)
	for i in strings.size():
		var on := i == lit or i == alternate
		var pulse := minf(1.0, kicks[i] + delta / 0.65)
		kicks[i] = pulse
		spills[i].visible = on
		spills[i].material_override.albedo_color.a = 0.43 + 0.47 * (1.0 - pulse)
		for k in puffs[i].size():
			var dust: Array = puffs[i][k]
			dust[0].visible = pulse < 1.0
			if pulse < 1.0:
				dust[0].global_position.y = dust[1] + (2.0 + k % 3) * sin(pulse * PI)
		for j in strings[i].size():
			for bulb in strings[i][j]:
				bulb.visible = on and age >= j * 0.065
	if dark >= 0.0:
		dark += delta
		for i in lamps.size() - 1:
			lamps[i].visible = dark < (i + 1) * 0.24


func loosen(terrain, at: Vector3, vent := false) -> bool:
	if falls.size() >= 2:
		return false
	for fall in falls:
		if ((at - fall.ring.center) * Vector3(1, 0, 1)).length() <= DANGER * 2.0 + 1.0:
			return false
	var holder := Node3D.new()
	holder.name = "RoofFall"
	add_child(holder, true)
	var ring := Telegraph.ring(holder, terrain, Threat.Type.INSTANT, at, DANGER, 2.1)
	var stone: Node3D
	if not vent:
		stone = BEAM.instantiate() as Node3D
		holder.add_child(stone)
		Paint.apply_paint(stone)
		stone.global_position = ring.center + Vector3.UP * 22.0
	var dust := []
	for i in 18:
		var p: Vector3 = ring.center + Vector3.BACK.rotated(Vector3.UP, TAU * i / 18) * DANGER
		p.y = terrain.height(p.x, p.z)
		var grit := _mote(holder, p)
		if vent:
			grit.mesh = _spray
		dust.append([grit, p.y])
	falls.append({"holder": holder, "ring": ring, "stone": stone, "dust": dust, "age": 0.0})
	return true


func drop(delta: float, warden, brood) -> void:
	for fall in falls.duplicate():
		fall.age += delta
		var share := minf(1.0, fall.age / WARN)
		fall.ring.set_progress(share)
		for i in fall.dust.size():
			var grit: Array = fall.dust[i]
			if fall.stone == null:
				grit[0].global_position.y = grit[1] + 4.0 * share * fposmod(i * 0.37 + share * 2.5, 1.0)
			else:
				grit[0].global_position.y = grit[1] + 6.0 * fposmod(i * 0.37 - share * 2.5, 1.0)
		if fall.stone != null:
			fall.stone.global_position.y = fall.ring.center.y + 22.0 * (1.0 - pow(share, 4))
		if share < 1.0:
			continue
		var ball: Vector3 = warden.target.shown_position()
		if fall.stone == null:
			_erupt(warden, fall, ball)
		elif fall.ring.contains(ball):
			var away: Vector3 = (ball - fall.ring.center) * Vector3(1, 0, 1)
			if away.is_zero_approx():
				away = Vector3.BACK
			warden.deal_big_hit(away.normalized() * 4.0)
		if brood != null:
			for drone in brood.alive():
				if fall.ring.contains(drone.global_position):
					warden.fleet.combat.strike(drone, "slam", 1000.0)
		if fall.stone != null:
			warden.fleet.events().world_fact.emit("hoist_ore", fall.ring.center)
		fall.holder.queue_free()
		falls.erase(fall)


func _erupt(warden, fall: Dictionary, ball: Vector3) -> void:
	var at: Vector3 = fall.ring.center
	warden.fleet.events().world_fact.emit("pool_swell", at)
	var plume := Node3D.new()
	add_child(plume)
	var tween := plume.create_tween().set_parallel()
	for i in 12:
		var foot := at + Vector3.BACK.rotated(Vector3.UP, TAU * i / 12) * (1 + i % 5)
		foot.y = warden.terrain.height(foot.x, foot.z)
		var spray := _mote(plume, foot)
		spray.mesh = _spray
		spray.scale = Vector3.ONE * 2.0
		tween.tween_property(spray, "global_position:y", foot.y + 5.0 + i % 4, 0.32)
		tween.tween_property(spray, "scale", Vector3.ZERO, 0.32)
	tween.chain().tween_callback(plume.queue_free)
	if fall.ring.contains(ball) and warden.fleet.ctx.run.big_hit("caisson_jet"):
		var lift := DamageRule.shove(warden.target.state.velocity, Vector3.UP * 4.0)
		warden.target.crowd_control("knock", lift / get_physics_process_delta_time())
