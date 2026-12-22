class_name DestructibleVisuals
extends RefCounted

# Builds dressed kit visuals for park destructible rows, reusing shared World 1 materials
# registered on PieceSurfaces so pieces never duplicate materials per surface.

const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")


static func build(row: Dictionary) -> Node3D:
	var glb_path := String(row.get("glb", ""))
	if glb_path.is_empty() or not ResourceLoader.exists(glb_path):
		return null
	var packed: PackedScene = load(glb_path)
	if packed == null:
		return null
	var yaw := deg_to_rad(float(row.get("yaw_deg", 0.0)))
	var p: Array = row["at"]
	var sz := Vector3(float(row["size"][0]), float(row["size"][1]), float(row["size"][2]))
	var fit := String(row.get("glb_fit", ""))
	# What goes back stands at the piece's centre: whoever takes it places that node on the body, so a
	# model's own offset from the centre lives on a child.
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(float(p[0]), float(p[1]), float(p[2])))
	if fit.is_empty():
		var vis := packed.instantiate()
		if not (vis is Node3D):
			vis.free()
			holder.free()
			return null
		if bool(row.get("origin_bottom", false)):
			(vis as Node3D).position.y = -sz.y * 0.5
		PieceSurfaces.dress(vis)
		holder.add_child(vis)
		return holder
	var probe := packed.instantiate()
	if not (probe is Node3D):
		probe.free()
		holder.free()
		return null
	var box := _local_mesh_aabb(probe as Node3D)
	probe.free()
	if box.size.x <= 0.001 or box.size.y <= 0.001 or box.size.z <= 0.001:
		holder.free()
		return null
	var nx := 1
	var ny := 1
	if fit == "tile_x":
		nx = maxi(1, int(round(sz.x / box.size.x)))
	elif fit == "tile_y":
		ny = maxi(1, int(round(sz.y / box.size.y)))
	var cell := Vector3(sz.x / float(nx), sz.y / float(ny), sz.z)
	var sc := Vector3(cell.x / box.size.x, cell.y / box.size.y, cell.z / box.size.z)
	if fit == "stretch":
		sc.z = 1.0
		if sz.z > box.size.z * 1.1:
			sc.z = sz.z / box.size.z
	var centre_offset := box.position + box.size * 0.5
	for ix in nx:
		for iy in ny:
			var inst := packed.instantiate() as Node3D
			var target_c := Vector3(
				-sz.x * 0.5 + (float(ix) + 0.5) * cell.x,
				-sz.y * 0.5 + (float(iy) + 0.5) * cell.y,
				0.0)
			inst.scale = sc
			inst.position = target_c - centre_offset * sc
			PieceSurfaces.dress(inst)
			holder.add_child(inst)
	return holder


static func _local_mesh_aabb(node: Node3D) -> AABB:
	var out := AABB()
	var found := false
	var stack: Array = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var xf: Transform3D = item[1]
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var b: AABB = xf * (cur as MeshInstance3D).mesh.get_aabb()
			out = b if not found else out.merge(b)
			found = true
		for ch in cur.get_children():
			var cxf := xf * (ch as Node3D).transform if ch is Node3D else xf
			stack.append([ch, cxf])
	return out
