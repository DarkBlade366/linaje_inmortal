extends RefCounted
## Prototype: the valley's ground built from numbers. Gentle rolling grass,
## a rise for the hall, a shelf for the meditation clearing, a hill for the
## vein, stepped terraces, the stream's bed, and mountains behind and at the
## sides (never in front, where the camera looks from). Painted by vertex
## colour: vivid grass, rock where it is steep, earth on paths and yards.

const L := preload("res://tools/prototypes/valley_map/layout.gd")

const MIN := Vector2(-75.0, -100.0)
const MAX := Vector2(75.0, 50.0)
const CELL := 0.6

const GRASS := Color(0.30, 0.56, 0.17)
const GRASS_SUN := Color(0.48, 0.68, 0.21)
const GRASS_DEEP := Color(0.18, 0.40, 0.15)
const FOREST := Color(0.14, 0.33, 0.17)
const ROCK := Color(0.58, 0.56, 0.52)
const ROCK_DARK := Color(0.40, 0.39, 0.38)
const EARTH := Color(0.78, 0.65, 0.45)
const SOIL := Color(0.47, 0.34, 0.22)
const BED := Color(0.47, 0.47, 0.40)

var nx: int
var nz: int
var heights := PackedFloat32Array()
var _roll := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _tint := FastNoiseLite.new()
var _fine := FastNoiseLite.new()


func _init() -> void:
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
	nx = int((MAX.x - MIN.x) / CELL) + 1
	nz = int((MAX.y - MIN.y) / CELL) + 1


static func _bump(p: Vector2, c: Vector2, r: float, fall: float) -> float:
	return 1.0 - L.ss(r, r + fall, p.distance_to(c))


## How far outside the valley's floor a point is (0 inside).
static func outside(p: Vector2) -> float:
	return maxf(Vector2(p.x / 38.0, (p.y + 6.0) / 44.0).length() - 1.0, 0.0)


func _hill(p: Vector2) -> float:
	var across := L.ss(-15.5, -22.0, p.x)
	var along := L.ss(-30.0, -17.0, p.y) * L.ss(9.0, 1.0, p.y)
	return (9.0 + _roll.get_noise_2d(p.x * 3.0, p.y * 3.0) * 2.5) * across * along


func _terraces(p: Vector2) -> float:
	var t := (L.TERRACE_Z - p.y) / L.TERRACE_STEP
	if t <= 0.0:
		return 0.0
	var steps := minf(floorf(t) + L.ss(0.88, 1.0, t - floorf(t)), float(L.TERRACE_COUNT))
	var sides := L.ss(L.TERRACE_X.x - 5.0, L.TERRACE_X.x, p.x) * L.ss(L.TERRACE_X.y + 6.0, L.TERRACE_X.y, p.x)
	var back := L.TERRACE_Z - L.TERRACE_STEP * L.TERRACE_COUNT
	return steps * L.TERRACE_RISE * sides * L.ss(back - 9.0, back - 1.0, p.y)


func _mountains(p: Vector2) -> float:
	var e := outside(p)
	if e <= 0.0:
		return 0.0
	var front := L.ss(30.0, 8.0, p.y)
	var ridge := _ridge.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	# A slope that climbs steadily away from the floor, with ridged peaks on it.
	return (e * 28.0 + ridge * 30.0 * L.ss(0.0, 0.6, e)) * front


## The ground without the stream's bed.
func ground(p: Vector2) -> float:
	var h := _roll.get_noise_2d(p.x, p.y) * 1.4
	h = lerpf(h, 0.0, _bump(p, L.HOME, 9.0, 6.0))
	h += _hill(p) + _terraces(p) + _mountains(p)
	h = lerpf(h, L.HALL_RISE, _bump(p, L.HALL, 9.5, 10.0))
	h = lerpf(h, L.SHELF_RISE, _bump(p, L.SHELF, 4.5, 8.0))
	return h


func height(p: Vector2) -> float:
	var h := ground(p)
	if outside(p) < 0.2:
		h -= 1.1 * (1.0 - L.ss(1.4, 3.3, L.stream_dist(p)))
	return h


func water_level(p: Vector2) -> float:
	return ground(p) - 0.5


func build() -> void:
	heights.resize(nx * nz)
	for j in nz:
		for i in nx:
			heights[j * nx + i] = height(_at(i, j))


func _at(i: int, j: int) -> Vector2:
	return MIN + Vector2(i, j) * CELL


## The height at any point, read from the built grid.
func sample(p: Vector2) -> float:
	var f := (p - MIN) / CELL
	var i := clampi(int(f.x), 0, nx - 2)
	var j := clampi(int(f.y), 0, nz - 2)
	var u := clampf(f.x - i, 0.0, 1.0)
	var v := clampf(f.y - j, 0.0, 1.0)
	var a := lerpf(heights[j * nx + i], heights[j * nx + i + 1], u)
	var b := lerpf(heights[(j + 1) * nx + i], heights[(j + 1) * nx + i + 1], u)
	return lerpf(a, b, v)


func normal_at(p: Vector2) -> Vector3:
	var e := CELL
	var dx := sample(p + Vector2(e, 0)) - sample(p - Vector2(e, 0))
	var dz := sample(p + Vector2(0, e)) - sample(p - Vector2(0, e))
	return Vector3(-dx, 2.0 * e, -dz).normalized()


func colour(p: Vector2, up: float) -> Color:
	var n := _tint.get_noise_2d(p.x, p.y)
	var c := GRASS.lerp(GRASS_SUN, clampf(n * 1.6, 0.0, 1.0)).lerp(GRASS_DEEP, clampf(-n * 1.6, 0.0, 1.0))
	var rock := ROCK.lerp(ROCK_DARK, clampf(_tint.get_noise_2d(p.x * 3.0, p.y * 3.0) + 0.5, 0.0, 1.0))
	var e := outside(p)
	if e > 0.0:
		# The mountains: forest on the slopes, rock only where it is very steep.
		var wood := FOREST.lerp(GRASS_DEEP, clampf(n + 0.5, 0.0, 1.0))
		c = c.lerp(wood, L.ss(0.0, 0.15, e))
		var outcrop := clampf(_ridge.get_noise_2d(p.x * 2.0, p.y * 2.0) * 2.5 - 0.6, 0.0, 1.0)
		c = c.lerp(rock, maxf(L.ss(0.5, 0.3, up), outcrop) * L.ss(0.0, 0.15, e))
	else:
		c = c.lerp(rock, L.ss(0.7, 0.5, up))
	if outside(p) < 0.25:
		var dirt := EARTH.lerp(SOIL, clampf(_fine.get_noise_2d(p.x, p.y) * 0.4, 0.0, 0.3))
		c = c.lerp(dirt, 1.0 - L.ss(0.5, 0.9, L.path_dist(p)))
		if L.in_home(p, 1.2):
			c = dirt
		if L.in_terraces(p) and up > 0.9:
			var row := sin(p.x * PI / 1.1) * 0.5 + 0.5
			c = SOIL.lerp(SOIL.darkened(0.25), row)
		c = c.lerp(BED, 1.0 - L.ss(1.5, 2.1, L.stream_dist(p)))
		c = c.lerp(EARTH, _bump(p, L.SHELF, 2.6, 0.8))
		c = c.lerp(EARTH.darkened(0.08), _bump(p, L.MINE + Vector2(2.5, 0.5), 2.0, 1.5))
	return c


func mesh() -> ArrayMesh:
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
			var p := _at(i, j)
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, nx - 1)
			var jd := maxi(j - 1, 0)
			var ju := mini(j + 1, nz - 1)
			var dx := (heights[j * nx + ir] - heights[j * nx + il]) / ((ir - il) * CELL)
			var dz := (heights[ju * nx + i] - heights[jd * nx + i]) / ((ju - jd) * CELL)
			var nrm := Vector3(-dx, 1.0, -dz).normalized()
			verts[k] = Vector3(p.x, heights[k], p.y)
			normals[k] = nrm
			colours[k] = colour(p, nrm.y)
	var idx := PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var w := 0
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx[w] = a; idx[w + 1] = b; idx[w + 2] = c
			idx[w + 3] = b; idx[w + 4] = d; idx[w + 5] = c
			w += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
