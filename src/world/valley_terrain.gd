class_name ValleyTerrain
extends RefCounted
## The valley's ground built from numbers (see ValleyLayout for where things
## are). Gentle rolling grass, level ground along the water, a flat pad under
## every building (the vein brings its own mound), the river's channel and the lake's
## bowl. Past the floor's edge the land sinks away under the sea of clouds
## (ValleyClouds), with the river still running on under them: nothing out
## there shows, so the world can later open in any direction. Painted by vertex colour: grass, rock where it is steep,
## earth on the paths, a pebbly bed under the water.

const L := preload("res://src/world/valley_layout.gd")
const GRASS := Color(0.30, 0.56, 0.17)
const GRASS_SUN := Color(0.48, 0.68, 0.21)
const GRASS_DEEP := Color(0.18, 0.40, 0.15)
const FOREST := Color(0.14, 0.33, 0.17)
const ROCK := Color(0.58, 0.56, 0.52)
const ROCK_DARK := Color(0.40, 0.39, 0.38)
const EARTH := Color(0.78, 0.65, 0.45)
const SOIL := Color(0.47, 0.34, 0.22)
const BED := Color(0.47, 0.47, 0.40)
## The ground is level (0) within LEVEL_NEAR of the water, blending back to
## its rolls by LEVEL_FAR.
const LEVEL_NEAR := 8.0
const LEVEL_FAR := 14.0
## A pad is flat to PAD_FLAT past its footprint, blending out by PAD_FALL.
const PAD_FLAT := 1.0
const PAD_FALL := 8.0

var lo: Vector2
var hi: Vector2
var cell: float
var nx: int
var nz: int
var heights := PackedFloat32Array()
## Where the baked ground is kept (tools/bake_valley_terrain.gd).
const BAKED := "res://assets/world/valley_terrain.res"
# The meshes read from the bake, if this terrain came from it.
var _baked_ground: ArrayMesh
var _baked_water: ArrayMesh
var _sites: Array[ValleyLayout.Site] = ValleyLayout.sites()
var _roll := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _tint := FastNoiseLite.new()
var _fine := FastNoiseLite.new()


## The area covered, its corners in metres, and the grid's spacing.
func _init(p_lo: Vector2 = Vector2(-120.0, -120.0), p_hi: Vector2 = Vector2(120.0, 70.0), p_cell: float = 0.75) -> void:
	lo = p_lo
	hi = p_hi
	cell = p_cell
	nx = int((hi.x - lo.x) / cell) + 1
	nz = int((hi.y - lo.y) / cell) + 1
	_roll.seed = 7
	_roll.frequency = 0.03
	_ridge.seed = 11
	_ridge.frequency = 0.014
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 3
	_tint.seed = 3
	_tint.frequency = 0.06
	_tint.fractal_octaves = 3
	_fine.seed = 5
	_fine.frequency = 0.35


static func _bump(p: Vector2, c: Vector2, r: float, fall: float) -> float:
	return 1.0 - L.ss(r, r + fall, p.distance_to(c))


## How far past the floor's edge (ValleyLayout.outside) the land starts to
## sink, and how deep it goes: the water runs on past the edge first, under
## the clouds, so it never ends in sight.
const SINK_FROM := 0.18
const SINK_TO := 0.45
const SINK := 24.0


func _sink(p: Vector2) -> float:
	return -SINK * L.ss(SINK_FROM, SINK_TO, L.outside(p))


## The ground before the water's channel is cut into it.
func ground(p: Vector2) -> float:
	var h := _roll.get_noise_2d(p.x, p.y) * 1.2
	h = lerpf(h, 0.0, 1.0 - L.ss(LEVEL_NEAR, LEVEL_FAR, L.water_dist(p)))
	h += _sink(p)
	# The nearest pad is blended in last, so on its own footprint it wins.
	# Only the pads within reach count (a farther one blends in nothing), so
	# most points sort none.
	var near: Array = []
	for s in _sites:
		var d := s.distance(p)
		if d < PAD_FLAT + PAD_FALL:
			near.append([d, s])
	if near.size() > 1:
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for n: Array in near:
		h = lerpf(h, (n[1] as ValleyLayout.Site).rise, 1.0 - L.ss(PAD_FLAT, PAD_FLAT + PAD_FALL, n[0]))
	return h


func height(p: Vector2) -> float:
	var h := ground(p)
	if L.outside(p) < SINK_FROM:
		var cut := 1.0 - L.ss(0.0, L.RIVER_BANK, L.water_dist(p))
		h = lerpf(h, L.BED_Y, cut)
	return h


func build() -> void:
	heights.resize(nx * nz)
	for j in nz:
		for i in nx:
			heights[j * nx + i] = height(at(i, j))


func at(i: int, j: int) -> Vector2:
	return lo + Vector2(i, j) * cell


## The height at any point, read from the built grid.
func sample(p: Vector2) -> float:
	var f := (p - lo) / cell
	var i := clampi(int(f.x), 0, nx - 2)
	var j := clampi(int(f.y), 0, nz - 2)
	var u := clampf(f.x - i, 0.0, 1.0)
	var v := clampf(f.y - j, 0.0, 1.0)
	var a := lerpf(heights[j * nx + i], heights[j * nx + i + 1], u)
	var b := lerpf(heights[(j + 1) * nx + i], heights[(j + 1) * nx + i + 1], u)
	return lerpf(a, b, v)


func colour(p: Vector2, up: float) -> Color:
	var n := _tint.get_noise_2d(p.x, p.y)
	var c := GRASS.lerp(GRASS_SUN, clampf(n * 1.6, 0.0, 1.0)).lerp(GRASS_DEEP, clampf(-n * 1.6, 0.0, 1.0))
	var rock := ROCK.lerp(ROCK_DARK, clampf(_tint.get_noise_2d(p.x * 3.0, p.y * 3.0) + 0.5, 0.0, 1.0))
	var e := L.outside(p)
	if e > 0.0:
		# The mountains: forest on the slopes, rock only where it is very steep.
		var wood := FOREST.lerp(GRASS_DEEP, clampf(n + 0.5, 0.0, 1.0))
		c = c.lerp(wood, L.ss(0.0, 0.15, e))
		var outcrop := clampf(_ridge.get_noise_2d(p.x * 2.0, p.y * 2.0) * 2.5 - 0.6, 0.0, 1.0)
		c = c.lerp(rock, maxf(L.ss(0.5, 0.3, up), outcrop) * L.ss(0.0, 0.15, e))
	else:
		c = c.lerp(rock, L.ss(0.7, 0.5, up))
	if e < 0.25:
		var dirt := EARTH.lerp(SOIL, clampf(_fine.get_noise_2d(p.x, p.y) * 0.4, 0.0, 0.3))
		c = c.lerp(dirt, 1.0 - L.ss(0.6, 1.1, L.path_dist(p)))
		c = c.lerp(BED, 1.0 - L.ss(0.6, 1.4, L.water_dist(p)))
	return c


## The valley's terrain as baked, or null when there is no bake.
static func baked(path: String = BAKED) -> ValleyTerrain:
	if not ResourceLoader.exists(path):
		return null
	var b := load(path) as ValleyTerrainBake
	if b == null:
		return null
	var t := ValleyTerrain.new(b.lo, b.hi, b.cell)
	if b.heights.size() != t.nx * t.nz:
		push_error("the baked valley does not fit its grid: bake it again")
		return null
	t.heights = b.heights
	t._baked_ground = b.ground
	t._baked_water = b.water
	return t


## Works the terrain out and keeps it at `path`.
func bake(path: String = BAKED) -> Error:
	build()
	var b := ValleyTerrainBake.new()
	b.lo = lo
	b.hi = hi
	b.cell = cell
	b.heights = heights
	b.ground = mesh()
	b.water = water_mesh()
	return ResourceSaver.save(b, path, ResourceSaver.FLAG_COMPRESS)


## The ground as one mesh, coloured per vertex.
func mesh() -> ArrayMesh:
	if _baked_ground != null:
		return _baked_ground
	if heights.is_empty():
		build()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	verts.resize(nx * nz)
	normals.resize(nx * nz)
	colours.resize(nx * nz)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var p := at(i, j)
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, nx - 1)
			var jd := maxi(j - 1, 0)
			var ju := mini(j + 1, nz - 1)
			var dx := (heights[j * nx + ir] - heights[j * nx + il]) / ((ir - il) * cell)
			var dz := (heights[ju * nx + i] - heights[jd * nx + i]) / ((ju - jd) * cell)
			var nrm := Vector3(-dx, 1.0, -dz).normalized()
			verts[k] = Vector3(p.x, heights[k], p.y)
			normals[k] = nrm
			colours[k] = colour(p, nrm.y)
	return _surface(verts, normals, colours, _grid_indices(nx, nz))


## The water's surface: a level sheet at WATER_Y over the cells of the
## river and the lake whose ground dips below it (none elsewhere).
func water_mesh() -> ArrayMesh:
	if _baked_water != null:
		return _baked_water
	if heights.is_empty():
		build()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for j in nz - 1:
		for i in nx - 1:
			var p := at(i, j) + Vector2(cell, cell) * 0.5
			if L.water_dist(p) > L.RIVER_BANK or L.outside(p) > SINK_FROM:
				continue
			var k := j * nx + i
			var low := minf(minf(heights[k], heights[k + 1]), minf(heights[k + nx], heights[k + nx + 1]))
			if low >= L.WATER_Y:
				continue
			var a := at(i, j)
			for q in [a, a + Vector2(cell, 0), a + Vector2(0, cell), a + Vector2(cell, 0), a + Vector2(cell, cell),
					a + Vector2(0, cell)]:
				var v: Vector2 = q
				verts.append(Vector3(v.x, L.WATER_Y, v.y))
				normals.append(Vector3.UP)
				uvs.append(v / 4.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	if not verts.is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _grid_indices(cols: int, rows: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	idx.resize((cols - 1) * (rows - 1) * 6)
	var w := 0
	for j in rows - 1:
		for i in cols - 1:
			var a := j * cols + i
			var b := a + 1
			var c := a + cols
			var d := c + 1
			idx[w] = a
			idx[w + 1] = b
			idx[w + 2] = c
			idx[w + 3] = b
			idx[w + 4] = d
			idx[w + 5] = c
			w += 6
	return idx


static func _surface(verts: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray,
		idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
