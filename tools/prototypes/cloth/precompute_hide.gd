extends SceneTree
## Precomputes, for a packed library, which triangles of each base body's skin
## a garment hides: godot --headless -s precompute_hide.gd -- <pack dir>
##
## harvest.py lists the trunk skin a garment covers as positions; here they
## become the numbers of the body skin's triangles, written into the piece's
## card as hide_tris, so dressing someone in the game is only skipping them.

const BODIES := ["hombre", "mujer", "nino", "nina"]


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
		var done := 0
		var dir := pack.path_join(body)
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"): continue
			var path := dir.path_join(f)
			var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not meta.has("hide_skin"): continue
			var hide := {}
			for p in meta.hide_skin: hide[_key(Vector3(p[0], p[1], p[2]))] = true
			var tris := PackedInt32Array()
			for t in idx.size() / 3:
				if hide.has(_key(pos[idx[3 * t]])) or hide.has(_key(pos[idx[3 * t + 1]])) or hide.has(_key(pos[idx[3 * t + 2]])):
					tris.append(t)
			meta.erase("hide_skin")
			meta.hide_tris = Array(tris)
			meta.skin_surface = surface
			FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(meta, " "))
			done += 1
		print("HIDE ", body, " ", done, " pieces, skin of ", idx.size() / 3, " triangles")
		scene.free()
	quit()
