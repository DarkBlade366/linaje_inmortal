extends SceneTree
## Precomputes, for a packed library, which triangles of each base body's skin
## a garment hides: godot --headless -s precompute_hide.gd -- <pack dir>
##
## harvest.py lists the trunk skin a garment covers as positions; here they
## become the numbers of the body skin's triangles, written into the piece's
## card as hide_tris, so dressing someone in the game is only skipping them.

const BODIES := ["hombre", "mujer", "nino", "nina"]
# a listed position and a skin vertex this close are the same point: Blender, which wrote it, moves
# some (the hands) by a third of a millimetre; the skin's vertices lie farther apart than this
const SAME := 0.001


func _key(v: Vector3) -> Vector3i:
	return Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0))


func _init() -> void:
	var pack: String = OS.get_cmdline_user_args()[0]
	for body in BODIES:
		var doc := GLTFDocument.new(); var st := GLTFState.new()
		doc.append_from_file(pack.path_join("bodies/%s.glb" % body), st)
		var scene := doc.generate_scene(st)
		var skin_mesh: Mesh = null; var surface := -1
		for m in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if not mi.name.begins_with("Body"): continue
			for si in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(si)
				if mat and "Body_00_SKIN" in mat.resource_name:
					skin_mesh = mi.mesh; surface = si
		var arr := skin_mesh.surface_get_arrays(surface)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		# every skin vertex by its millimetre cell, so a listed position finds its vertex even when
		# the two sides rounded a coordinate lying on a half millimetre apart
		var cells := {}
		for i in pos.size():
			var k := _key(pos[i])
			if not cells.has(k): cells[k] = []
			cells[k].append(i)
		var card_path := pack.path_join("bodies/%s.json" % body)
		var card: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(card_path))
		if card.has("open_skin"):
			var open := {}
			for p in card.open_skin:
				var v := Vector3(p[0], p[1], p[2]); var c := _key(v)
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						for dz in [-1, 0, 1]:
							for i in cells.get(c + Vector3i(dx, dy, dz), []):
								if pos[i].distance_to(v) < SAME: open[i] = true
			var open_tris := PackedInt32Array()
			for t in idx.size() / 3:
				if open.has(idx[3 * t]) or open.has(idx[3 * t + 1]) or open.has(idx[3 * t + 2]): open_tris.append(t)
			card.erase("open_skin"); card.open_tris = Array(open_tris)
			FileAccess.open(card_path, FileAccess.WRITE).store_string(JSON.stringify(card, " "))
		var done := 0
		var dir := pack.path_join(body)
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"): continue
			var path := dir.path_join(f)
			var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not meta.has("hide_skin"): continue
			var hide := {}
			for p in meta.hide_skin:
				var v := Vector3(p[0], p[1], p[2]); var c := _key(v)
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						for dz in [-1, 0, 1]:
							for i in cells.get(c + Vector3i(dx, dy, dz), []):
								if pos[i].distance_to(v) < SAME: hide[i] = true
			var tris := PackedInt32Array()
			for t in idx.size() / 3:
				# a triangle at least two of whose corners are under the garment: one with a single
				# corner under it lies mostly at the opening of a collar or a cuff, and hiding it would
				# leave a hole; one with two pokes out between them
				var under := int(hide.has(idx[3 * t])) + int(hide.has(idx[3 * t + 1])) + int(hide.has(idx[3 * t + 2]))
				if under >= 2:
					tris.append(t)
			meta.erase("hide_skin")
			meta.hide_tris = Array(tris)
			meta.skin_surface = surface
			FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(meta, " "))
			done += 1
		print("HIDE ", body, " ", done, " pieces, skin of ", idx.size() / 3, " triangles")
		scene.free()
	quit()
