extends RefCounted
## Prototype: what stands on the valley's ground. Swaying grass and flowers
## drawn thousands at a time, crops on the terraces, pines, bamboo, rocks,
## the stream's water, mist at the edges, and plain blocks where buildings go.

const L := preload("res://tools/prototypes/valley_map/layout.gd")
const T := preload("res://tools/prototypes/valley_map/terrain.gd")

const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform float sway = 0.10;
varying float tip;
void vertex() {
	tip = UV.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(TIME * 1.5 + wp.x * 0.30 + wp.z * 0.20) + 0.5 * sin(TIME * 2.6 + wp.x * 0.9);
	VERTEX.x += w * sway * tip * tip;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	ALBEDO = COLOR.rgb * mix(0.78, 1.18, tip);
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
void fragment() {
	float flow = UV.x * 0.35 - TIME * 0.8;
	float ripple = sin(flow * 5.0 + sin(UV.y * 11.0 + TIME) * 1.3) * 0.5 + 0.5;
	float mid = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.75, UV.y);
	vec3 deep = vec3(0.13, 0.43, 0.55);
	vec3 shallow = vec3(0.45, 0.78, 0.82);
	vec3 c = mix(shallow, deep, mid) + ripple * 0.07;
	c = mix(vec3(0.92, 0.96, 0.95), c, smoothstep(0.0, 0.12, min(UV.y, 1.0 - UV.y)));
	ALBEDO = c;
	ROUGHNESS = 0.12;
	ALPHA = 0.92;
}
"""

var terrain: T
var rng := RandomNumberGenerator.new()


func _init(t: T) -> void:
	terrain = t
	rng.seed = 1234


func _at(p: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, terrain.sample(p) + lift, p.y)


func _mat(c: Color, rough: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


func _piece(mesh: Mesh, c: Color, at: Vector3, scale: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = at
	mi.rotation = rot
	mi.scale = scale
	return mi


## Where grass may grow: on the valley floor, off paths, yards, the stream,
## the terraces, rock, and the buildings' ground.
func _grassy(p: Vector2) -> bool:
	if T.outside(p) > 0.3:
		return false
	if terrain.normal_at(p).y < 0.7:
		return false
	if L.path_dist(p) < 0.95 or L.stream_dist(p) < 2.0 or L.in_home(p, -0.5) or L.in_terraces(p):
		return false
	if (absf(p.x - L.HALL.x) < 7.5 and absf(p.y - L.HALL.y) < 6.5) or p.distance_to(L.SHELF) < 3.2 or p.distance_to(L.STORE) < 3.0:
		return false
	return true


func _clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 6:
		var a := TAU * b / 6.0 + rng.randf() * 0.5
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x) * 0.035
		var base := dir * 0.05
		var h := rng.randf_range(0.32, 0.55)
		var top := base + dir * 0.10 + Vector3(0, h, 0)
		st.set_uv(Vector2(0, 0)); st.add_vertex(base - side)
		st.set_uv(Vector2(1, 0)); st.add_vertex(base + side)
		st.set_uv(Vector2(0.5, 1)); st.add_vertex(top)
	return st.commit()


func _multi(mesh: Mesh, xforms: Array[Transform3D], colours: PackedColorArray, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
		mm.set_instance_color(k, colours[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func grass(count: int) -> MultiMeshInstance3D:
	var xforms: Array[Transform3D] = []
	var colours := PackedColorArray()
	var tries := 0
	while xforms.size() < count and tries < count * 4:
		tries += 1
		var p := Vector2(rng.randf_range(-48, 48), rng.randf_range(-58, 42))
		if not _grassy(p):
			continue
		var s := rng.randf_range(0.8, 1.4)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		xforms.append(Transform3D(basis, _at(p, -0.02)))
		var ground := terrain.colour(p, 1.0)
		colours.append(ground.lightened(rng.randf_range(0.0, 0.15)))
	var sh := Shader.new()
	sh.code = GRASS_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return _multi(_clump(), xforms, colours, mat)


func flowers(count: int) -> MultiMeshInstance3D:
	var petals := [Color(0.98, 0.85, 0.25), Color(0.72, 0.52, 0.90), Color(0.98, 0.97, 0.92),
		Color(0.98, 0.62, 0.72), Color(0.95, 0.45, 0.30)]
	var xforms: Array[Transform3D] = []
	var colours := PackedColorArray()
	var tries := 0
	while xforms.size() < count and tries < count * 6:
		tries += 1
		# Flowers grow in patches.
		var centre := Vector2(rng.randf_range(-38, 38), rng.randf_range(-45, 38))
		var tint: Color = petals[rng.randi() % petals.size()]
		for k in 12:
			var p := centre + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6))
			if not _grassy(p):
				continue
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2))
			xforms.append(Transform3D(basis, _at(p, 0.32)))
			colours.append(tint)
	var mesh := SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.12
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := _mat(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	return _multi(mesh, xforms, colours, mat)


func crops() -> MultiMeshInstance3D:
	var leaves := [Color(0.30, 0.62, 0.22), Color(0.40, 0.70, 0.26), Color(0.55, 0.45, 0.78)]
	var xforms: Array[Transform3D] = []
	var colours := PackedColorArray()
	for t in L.TERRACE_COUNT:
		var z0 := L.TERRACE_Z - (t + 1) * L.TERRACE_STEP + 1.0
		var tint: Color = leaves[t % leaves.size()]
		var x := L.TERRACE_X.x + 1.6
		while x < L.TERRACE_X.y - 1.6:
			var z := z0
			while z < z0 + L.TERRACE_STEP - 1.6:
				var p := Vector2(x + rng.randf_range(-0.1, 0.1), z)
				var s := rng.randf_range(0.8, 1.15)
				xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.8, s)), _at(p, 0.12)))
				colours.append(tint.lightened(rng.randf_range(0.0, 0.12)))
				z += 0.9
			x += 1.1
	var mesh := SphereMesh.new()
	mesh.radius = 0.32
	mesh.height = 0.45
	mesh.radial_segments = 7
	mesh.rings = 4
	var mat := _mat(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	return _multi(mesh, xforms, colours, mat)


func rock(at: Vector3, size: float, tint: Color = Color(0.62, 0.61, 0.57)) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 10
	sphere.rings = 6
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.6
	for k in verts.size():
		var v := verts[k]
		v *= 1.0 + noise.get_noise_3dv(v) * 0.45
		v.y *= 0.65
		verts[k] = v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for k in idx:
		st.add_vertex(verts[k])
	st.generate_normals()
	return _piece(st.commit(), tint, at, Vector3.ONE * size, Vector3(0, rng.randf() * TAU, 0))


func pine(p: Vector2, size: float = 1.0) -> Node3D:
	var tree := Node3D.new()
	tree.position = _at(p, -0.1)
	tree.rotation.y = rng.randf() * TAU
	tree.scale = Vector3.ONE * size
	var bark := Color(0.40, 0.29, 0.22)
	var lean := rng.randf_range(-0.25, 0.25)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.3
	trunk.height = 4.2
	tree.add_child(_piece(trunk, bark, Vector3(lean, 2.1, 0), Vector3.ONE, Vector3(0, 0, -lean * 0.3)))
	var needles := [Color(0.16, 0.40, 0.22), Color(0.22, 0.48, 0.25), Color(0.13, 0.34, 0.20)]
	for k in 5:
		var pad := SphereMesh.new()
		pad.radial_segments = 12
		pad.rings = 6
		var a := TAU * k / 5.0 + rng.randf() * 0.6
		var r := 0.6 + k * 0.25
		var at := Vector3(lean * 1.6 + cos(a) * r, 3.0 + k * 0.55 + rng.randf() * 0.3, sin(a) * r)
		tree.add_child(_piece(pad, needles[k % 3], at, Vector3(2.4 - k * 0.2, 0.75, 2.0 - k * 0.15)))
	return tree


func bamboo(p: Vector2, stems: int = 14) -> Node3D:
	var grove := Node3D.new()
	grove.position = _at(p, -0.1)
	for k in stems:
		var off := Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6))
		var h := rng.randf_range(5.5, 8.5)
		var stem := CylinderMesh.new()
		stem.top_radius = 0.05
		stem.bottom_radius = 0.07
		stem.height = h
		stem.radial_segments = 6
		var tilt := Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08))
		grove.add_child(_piece(stem, Color(0.50, 0.66, 0.28), Vector3(off.x, h * 0.5, off.y), Vector3.ONE, tilt))
		for f in 3:
			var leaf := SphereMesh.new()
			leaf.radial_segments = 8
			leaf.rings = 4
			var at := Vector3(off.x + tilt.z * h * 0.9 + rng.randf_range(-0.5, 0.5), h * (0.62 + f * 0.14), off.y - tilt.x * h * 0.9 + rng.randf_range(-0.5, 0.5))
			grove.add_child(_piece(leaf, Color(0.42, 0.70, 0.30).lightened(rng.randf() * 0.1), at, Vector3(1.3, 0.45, 1.0)))
	return grove


const PATH_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, depth_draw_opaque;
uniform vec3 earth : source_color = vec3(0.90, 0.79, 0.60);
void fragment() {
	float wobble = sin(UV.x * 2.3) * 0.05 + sin(UV.x * 7.1) * 0.03;
	float across = abs(UV.y - 0.5) * 2.0 + wobble;
	float pebbles = fract(sin(dot(floor(UV * vec2(14.0, 18.0)), vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = earth * (0.92 + pebbles * 0.12) * mix(1.0, 0.86, smoothstep(0.55, 0.95, across));
	ALPHA = 1.0 - smoothstep(0.82, 1.0, across);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""


## The earth paths: strips laid just over the ground, with clean edges.
func paths() -> Node3D:
	var root := Node3D.new()
	var sh := Shader.new()
	sh.code = PATH_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	for line in L.paths():
		var mi := MeshInstance3D.new()
		mi.mesh = _ribbon(line, 1.0, 0.05, true)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


## A strip along a line, half_width to each side, following the ground
## (or the water's level), UV.x along it in metres and UV.y across 0..1.
func _ribbon(line: PackedVector2Array, half_width: float, lift: float, on_ground: bool) -> ArrayMesh:
	var points := PackedVector2Array()
	for i in line.size() - 1:
		var n := maxi(int(line[i].distance_to(line[i + 1]) / 0.4), 1)
		for k in n:
			points.append(line[i].lerp(line[i + 1], float(k) / n))
	points.append(line[line.size() - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	var across := 5
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var da := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var db := (points[mini(i + 2, points.size() - 1)] - points[i]).normalized()
		var sa := Vector2(-da.y, da.x) * half_width
		var sb := Vector2(-db.y, db.x) * half_width
		var next := along + a.distance_to(b)
		for c in across - 1:
			var u0 := float(c) / (across - 1)
			var u1 := float(c + 1) / (across - 1)
			var pa0 := a - sa + sa * 2.0 * u0
			var pa1 := a - sa + sa * 2.0 * u1
			var pb0 := b - sb + sb * 2.0 * u0
			var pb1 := b - sb + sb * 2.0 * u1
			var quad := [[pa0, along, u0], [pa1, along, u1], [pb0, next, u0], [pa1, along, u1], [pb1, next, u1], [pb0, next, u0]]
			for q in quad:
				var p: Vector2 = q[0]
				var y := terrain.sample(p) if on_ground else terrain.water_level(p)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(q[1], q[2]))
				st.add_vertex(Vector3(p.x, y + lift, p.y))
		along = next
	return st.commit()


func water() -> MeshInstance3D:
	var line := L.stream()
	var points := PackedVector2Array()
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var n := maxi(int(a.distance_to(b) / 0.8), 1)
		for k in n:
			points.append(a.lerp(b, float(k) / n))
	points.append(line[line.size() - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x) * 1.9
		var ya := terrain.water_level(a)
		var yb := terrain.water_level(b)
		var next := along + a.distance_to(b)
		var quad := [[a - side, ya, along, 0.0], [a + side, ya, along, 1.0], [b - side, yb, next, 0.0],
			[a + side, ya, along, 1.0], [b + side, yb, next, 1.0], [b - side, yb, next, 0.0]]
		for q in quad:
			var p: Vector2 = q[0]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(q[2], q[3]))
			st.add_vertex(Vector3(p.x, q[1], p.y))
		along = next
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = WATER_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func mist(at: Vector3, size: float, alpha: float = 0.6) -> MeshInstance3D:
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, alpha))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size * 0.45)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = Color(0.97, 0.98, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _roof(width: float, depth: float, height: float, c: Color, at: Vector3, yaw: float = 0.0) -> MeshInstance3D:
	var prism := PrismMesh.new()
	prism.size = Vector3(depth, height, width)
	return _piece(prism, c, at, Vector3.ONE, Vector3(0, yaw + PI * 0.5, 0))


func _house(at: Vector3, width: float, depth: float, yaw: float, roof: Color) -> Node3D:
	var house := Node3D.new()
	house.position = at
	house.rotation.y = yaw
	var walls := BoxMesh.new()
	walls.size = Vector3(width, 2.6, depth)
	house.add_child(_piece(walls, Color(0.90, 0.85, 0.74), Vector3(0, 1.3, 0)))
	var frame := BoxMesh.new()
	frame.size = Vector3(width + 0.1, 0.25, depth + 0.1)
	house.add_child(_piece(frame, Color(0.42, 0.28, 0.20), Vector3(0, 2.55, 0)))
	var door := BoxMesh.new()
	door.size = Vector3(1.2, 2.0, 0.1)
	house.add_child(_piece(door, Color(0.38, 0.25, 0.17), Vector3(0, 1.0, depth * 0.5 + 0.02)))
	house.add_child(_roof(width + 1.2, depth + 1.4, 1.7, roof, Vector3(0, 3.5, 0)))
	return house


## Plain stand-ins for the buildings, to judge the layout and the colours.
func placeholders(hall: Node3D) -> Node3D:
	var root := Node3D.new()
	hall.position = _at(L.HALL, 0.0) - Vector3(0, 0.05, 0)
	root.add_child(hall)
	# The home: three houses round a courtyard, closed by a low wall with a gate.
	var h := L.HOME
	var half := L.HOME_SIZE * 0.5
	var slate := Color(0.27, 0.30, 0.36)
	root.add_child(_house(_at(h + Vector2(0, -half.y + 2.4)), 9.0, 4.2, 0.0, slate))
	root.add_child(_house(_at(h + Vector2(-half.x + 2.3, 1.0)), 6.0, 3.8, PI * 0.5, slate))
	root.add_child(_house(_at(h + Vector2(half.x - 2.3, 1.0)), 6.0, 3.8, -PI * 0.5, Color(0.70, 0.58, 0.34)))
	var wall := BoxMesh.new()
	wall.size = Vector3(L.HOME_SIZE.x * 0.5 - 1.2, 1.3, 0.35)
	for s in [-1.0, 1.0]:
		root.add_child(_piece(wall, Color(0.80, 0.74, 0.64), _at(h + Vector2(s * (L.HOME_SIZE.x * 0.25 + 0.6), half.y), 0.65)))
	# The storehouse.
	var store := _house(_at(L.STORE), 4.4, 3.4, 0.25, Color(0.78, 0.64, 0.36))
	root.add_child(store)
	# The vein's mouth in the hill.
	var mouth := Node3D.new()
	mouth.position = _at(L.MINE + Vector2(1.2, 0.0))
	mouth.rotation.y = PI * 0.5
	var dark := BoxMesh.new()
	dark.size = Vector3(2.4, 2.6, 2.0)
	mouth.add_child(_piece(dark, Color(0.06, 0.05, 0.05), Vector3(0, 1.2, -0.6)))
	var beam := BoxMesh.new()
	beam.size = Vector3(0.3, 3.0, 0.3)
	for s in [-1.0, 1.0]:
		mouth.add_child(_piece(beam, Color(0.45, 0.30, 0.18), Vector3(s * 1.35, 1.5, 0.5)))
	var lintel := BoxMesh.new()
	lintel.size = Vector3(3.4, 0.35, 0.35)
	mouth.add_child(_piece(lintel, Color(0.45, 0.30, 0.18), Vector3(0, 3.0, 0.5)))
	root.add_child(mouth)
	# The meditation clearing: a ring of stones.
	for k in 14:
		var a := TAU * k / 14.0
		root.add_child(rock(_at(L.SHELF + Vector2(cos(a), sin(a)) * 2.9, 0.05), 0.42, Color(0.70, 0.69, 0.65)))
	# The bridge: an arch of stone across the stream.
	var line := L.stream()
	var flow := (line[5] - line[4]).normalized()
	var bridge := Node3D.new()
	bridge.position = _at(L.BRIDGE)
	bridge.position.y = terrain.ground(L.BRIDGE)
	bridge.rotation.y = -atan2(flow.y, flow.x)
	var deck := BoxMesh.new()
	deck.size = Vector3(1.1, 0.3, 2.4)
	for k in 9:
		var t := (k - 4) / 4.0
		var seg := _piece(deck, Color(0.74, 0.72, 0.67), Vector3(t * 3.6, 0.15 + (1.0 - t * t) * 0.8, 0))
		seg.rotation.z = -atan(t * 0.9) * 0.6
		bridge.add_child(seg)
	root.add_child(bridge)
	return root


func scatter(root: Node3D) -> void:
	root.add_child(grass(200000))
	root.add_child(paths())
	root.add_child(flowers(2600))
	root.add_child(crops())
	root.add_child(water())
	for p in [Vector2(-12, 22), Vector2(-21, -12), Vector2(9, -24), Vector2(-9, -27), Vector2(22, 22),
			Vector2(-24, 18), Vector2(13, -30), Vector2(-15, 12)]:
		root.add_child(pine(p, rng.randf_range(0.9, 1.25)))
	for p in [Vector2(30, 0), Vector2(31, 10), Vector2(27, 22), Vector2(-30, -2), Vector2(18, -24), Vector2(-8, 30)]:
		root.add_child(bamboo(p))
	# Rocks along the stream and at the foot of the hill.
	for k in 40:
		var line := L.stream()
		var i := rng.randi_range(1, line.size() - 3)
		var p := line[i].lerp(line[i + 1], rng.randf()) + Vector2(rng.randf_range(-3.2, 3.2), rng.randf_range(-3.2, 3.2))
		if L.path_dist(p) < 1.5 or p.distance_to(L.BRIDGE) < 4.5:
			continue
		root.add_child(rock(_at(p, 0.1), rng.randf_range(0.35, 0.9)))
	for k in 14:
		var p := Vector2(rng.randf_range(-24, -14), rng.randf_range(-18, 4))
		if p.distance_to(L.MINE) < 3.5 or L.path_dist(p) < 1.5:
			continue
		root.add_child(rock(_at(p, 0.2), rng.randf_range(0.8, 1.8)))
	# Forest on the mountain slopes.
	for k in 900:
		var p := Vector2(rng.randf_range(-75, 75), rng.randf_range(-95, 20))
		var e := T.outside(p)
		if e < 0.1 or e > 0.9 or terrain.normal_at(p).y < 0.5:
			continue
		root.add_child(pine(p, rng.randf_range(1.2, 2.0)))
	# Mist hanging between the mountains, behind and at the sides only:
	# nearer, a billboard this big would veil the valley itself.
	for k in (0 if OS.has_environment("NO_MIST") else 22):
		var a := PI * 1.05 + PI * 0.9 * k / 21.0
		var p := Vector2(cos(a) * 62.0, -6.0 + sin(a) * 66.0)
		root.add_child(mist(Vector3(p.x, terrain.sample(p) * 0.5 + rng.randf_range(6, 14), p.y), rng.randf_range(34, 50), 0.45))
