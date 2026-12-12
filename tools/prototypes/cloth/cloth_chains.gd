class_name ClothChains
extends SkeletonModifier3D
## Hanging cloth (a long skirt, wide sleeves) as a ring of bone chains, moved by its own
## small position-based simulation after the animation:
## - every chain hangs from its anchor bone and keeps the length of its segments;
## - neighbouring chains are sewn together, so the cloth never splits open into slits;
## - capsules on the limbs and the body push every point out, so nothing goes through;
## - a gentle pull back to the rest shape keeps the garment's cut.
## The bones are named <prefix>CC_J (chain CC, joint J), as the garment builder makes them.

## Capsule colliders: [from bone, to bone, radius] or [from bone, to bone, radius, start]:
## start (0..1) skips the first part of the bone, e.g. the thigh near the hip crease.
var capsules: Array = []
var prefix := "x_Skirt_"
## The bone the legs carry the cloth against (the skirt's hips). Each chain hangs from its own
## first bone's parent, so a sleeve's chains go with the upper arm or the forearm.
var anchor_bone := "J_Bip_C_Hips"
var closed := true         # a ring (a skirt) sews its last chain to its first; a sleeve does not
var carry_legs := true     # a skirt is carried by the thighs and fitted at the hips
## The legs that carry the upper part of the cloth, left one first (the left side is +X).
## The cloth near the waist turns with the thigh on its side, like wide trousers, so a
## sitting or kicking leg lifts it over the knee instead of passing through it.
var leg_bones: PackedStringArray = ["J_Bip_L_UpperLeg", "J_Bip_R_UpperLeg"]
var knee_bone := "J_Bip_L_LowerLeg"
var leg_hold := 1.0        # how much the thighs carry the cloth between the hip and the knee
var follow := 0.45         # pull toward the carried shape where it is carried fully
var gravity := 9.8
var drag := 0.18           # share of the speed lost each step
var stiffness := 0.06      # pull toward the garment's cut, each point from the one above it
var stretch := 1.12        # how far two neighbouring chains may part, over their rest distance
var point_radius := 0.012  # thickness kept between the cloth and a collider
var bend_keep := 0.72      # cloth does not fold: a point stays this far, over the two segments, from the one two above
var iterations := 4
var substeps := 6
## Motion limit: a free point never strays further than this (at the hem; less higher up) from
## where the body would hold it, so the cloth cannot stay lifted or flap open when the body moves.
var max_dist := 0.0
var ring_hold := 0.0       # a ring around a limb may drift off its place by this share of its width
## The garment layer underneath (a sleeve over the skirt): this cloth is always kept outside it.
var under: Node = null
var layer_gap := 0.02
## A second bone that takes over the points past its start (a sleeve's forearm, past the elbow),
## blended over this much on either side of it.
var second_anchor := ""
var second_band := 0.05

const TARGET_SEWING := 6   # passes that keep the carried shape sewn together
const SWING_FROM := 0.08  # a thigh starts carrying the cloth once it swings this far (sine) its way
const SWING_FULL := 0.25  # and carries it fully this much further
const CARRY_RAMP := 0.14   # below the hip joint, the stretch over which the thigh takes the cloth

var _chains: Array = []    # per chain: PackedInt32Array of bone indices
var _rest: Array = []      # per chain: PackedVector3Array of points in the anchor's rest space
var _len: Array = []       # per chain: PackedFloat32Array of segment lengths
var _ring: Array = []      # per joint row: PackedFloat32Array of rest distances to the next chain
var _x: Array = []
var _xp: Array = []
var _anchor := -1
var _anchors := PackedInt32Array()   # per chain: the bone it hangs from
var _legs := PackedInt32Array()
var _w: Array = []         # per chain: PackedFloat32Array of [left, right] weight per joint
var _hip_rows := 0         # the first joints of every chain, down to the hip joints, go with the hips
var _prev_caps: Array = []
var _targets: Array = []
var _lifted: Array = []    # per chain: how much a thigh lifts each point of the carried shape (0..1)
var _ready_sim := false
var _second := -1
var _w2: Array = []        # per chain: how much each point goes with the second anchor
var _rest2: Array = []     # per chain: the points in the second anchor's rest space
var _free_from := PackedInt32Array()   # per chain: the first joint the simulation moves
# the shape of this cloth as a layer for the one over it: centre, up, and per chain its points
var _center := Vector3.ZERO
var _up := Vector3.UP
var _side := Vector3.RIGHT
var _top_h := 0.0
var _hem_h := 0.0


func setup() -> void:
	var sk := get_skeleton()
	_anchor = sk.find_bone(anchor_bone)
	var anchor_rest := sk.get_bone_global_rest(_anchor)
	var c := 0
	_chains.clear(); _rest.clear(); _len.clear(); _anchors.clear()
	while sk.find_bone("%s%02d_0" % [prefix, c]) != -1:
		var bones := PackedInt32Array(); var j := 0
		while sk.find_bone("%s%02d_%d" % [prefix, c, j]) != -1:
			bones.append(sk.find_bone("%s%02d_%d" % [prefix, c, j])); j += 1
		var own := sk.get_bone_parent(bones[0]); _anchors.append(own)
		var own_rest := sk.get_bone_global_rest(own)
		var pts := PackedVector3Array()
		for b in bones: pts.append(own_rest.affine_inverse() * sk.get_bone_global_rest(b).origin)
		pts.append(pts[-1] + (pts[-1] - pts[-2]))   # the hem: one more segment below the last joint
		var lens := PackedFloat32Array()
		for k in range(1, pts.size()): lens.append(pts[k].distance_to(pts[k - 1]))
		_chains.append(bones); _rest.append(pts); _len.append(lens)
		c += 1
	_legs.clear()
	for l in leg_bones: _legs.append(sk.find_bone(l))
	_w.clear(); _hip_rows = 0
	if not carry_legs:
		for k in _chains.size():
			var ws := PackedFloat32Array(); ws.resize((_rest[k] as PackedVector3Array).size() * 2); _w.append(ws)
	else:
		_setup_carry(anchor_rest)
	_ring.clear()
	for j in (_rest[0] as PackedVector3Array).size():
		var row := PackedFloat32Array()
		for k in _chains.size():
			row.append((_rest[k] as PackedVector3Array)[j].distance_to((_rest[(k + 1) % _chains.size()] as PackedVector3Array)[j]))
		_ring.append(row)
	_second = sk.find_bone(second_anchor) if second_anchor != "" else -1
	_w2.clear(); _rest2.clear()
	if _second != -1:
		var sr := sk.get_bone_global_rest(_second); var dir := sr.basis.y.normalized()
		for k in _chains.size():
			var own_rest := sk.get_bone_global_rest(_anchors[k])
			var ws2 := PackedFloat32Array(); var r2 := PackedVector3Array()
			for r in _rest[k]:
				var pg: Vector3 = own_rest * (r as Vector3)
				ws2.append(clampf(((pg - sr.origin).dot(dir) / second_band + 1.0) * 0.5, 0.0, 1.0))
				r2.append(sr.affine_inverse() * pg)
			_w2.append(ws2); _rest2.append(r2)
	_free_from.clear()
	for k in _chains.size():
		var f := 1
		while f < (_rest[k] as PackedVector3Array).size() and _carried(_w[k], f): f += 1
		_free_from.append(f)
	_ready_sim = false


## Which part of a skirt the thighs carry, and which goes with the hips.
func _setup_carry(anchor_rest: Transform3D) -> void:
	var sk := get_skeleton()
	var hip_y := (anchor_rest.affine_inverse() * sk.get_bone_global_rest(_legs[0]).origin).y
	var knee_y := (anchor_rest.affine_inverse() * sk.get_bone_global_rest(sk.find_bone(knee_bone)).origin).y
	for k in _chains.size():
		var pts: PackedVector3Array = _rest[k]
		var dir := Vector2(pts[0].x, pts[0].z).normalized()
		# either thigh may carry any part (a raised knee tents the whole front), its own side a bit more
		var side_l := clampf(0.5 + 0.6 * dir.x, 0.15, 0.85)
		var ws := PackedFloat32Array()
		for j in pts.size():
			# nothing above the hip joint (it would swing back); from just below it down to the
			# knee the thigh carries it fully, like wide trousers; below the knee it hangs free
			var below_hip := clampf((hip_y - pts[j].y) / CARRY_RAMP, 0.0, 1.0)
			var carry := leg_hold * below_hip if pts[j].y >= knee_y - 0.01 else 0.0
			ws.append(carry * side_l); ws.append(carry * (1.0 - side_l))
		_w.append(ws)
	while _hip_rows < (_rest[0] as PackedVector3Array).size() and (_rest[0] as PackedVector3Array)[_hip_rows].y >= hip_y - 0.01: _hip_rows += 1


func chain_count() -> int:
	return _chains.size()


## The simulated points of a chain, in skeleton space (for tests).
func points(chain: int) -> PackedVector3Array:
	return _x[chain]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or _chains.is_empty(): return
	var axs: Array[Transform3D] = []
	for a in _anchors: axs.append(sk.get_bone_global_pose(a))
	var sec_xf := sk.get_bone_global_pose(_second) if _second != -1 else Transform3D()
	if not _ready_sim:
		_x.clear(); _xp.clear()
		for c in _chains.size():
			var p := PackedVector3Array()
			for r in _rest[c]: p.append(axs[c] * r)
			_x.append(p); _xp.append(p.duplicate())
		_ready_sim = true
	var g := sk.global_basis.inverse() * Vector3.DOWN * gravity
	# The colliders move in small steps between the last frame and this one, so a fast kick
	# cannot jump past the cloth in one go.
	var caps := _posed_capsules(sk)
	if _prev_caps.size() != caps.size(): _prev_caps = caps
	var rest_a := sk.get_bone_global_rest(_anchor)
	var legs_xf: Array[Transform3D] = []
	for l in _legs: legs_xf.append(sk.get_bone_global_pose(l) * sk.get_bone_global_rest(l).affine_inverse() * rest_a)
	# The carried shape: each point goes with whatever pushes it furthest out its own way
	# (the hips, or the thigh that comes forward or back on that side), softly blended,
	# so the cloth drapes over the leading leg instead of averaging two legs into the crotch.
	_targets = []
	_lifted = []
	var hips_o := sk.get_bone_global_pose(_anchor).origin
	# where the hips would hold the cloth if they only turned about the vertical: a leaning body
	# does not tilt its skirt up in front like a stiff cone, the cloth keeps hanging down
	var hp := sk.get_bone_global_pose(_anchor)
	var up := sk.global_basis.inverse() * Vector3.UP
	var fwd_rest := (rest_a.basis * Vector3.FORWARD); var fwd_now := hp.basis * rest_a.basis.inverse() * fwd_rest
	fwd_rest = (fwd_rest - up * fwd_rest.dot(up)).normalized(); fwd_now = (fwd_now - up * fwd_now.dot(up))
	var turn := Basis()
	if fwd_now.length() > 1e-3: turn = Basis(Quaternion(fwd_rest, fwd_now.normalized()))
	var hang_xf := Transform3D(turn * rest_a.basis, hp.origin)
	# how far each thigh swings off the vertical, and which way (its sideways part)
	var swing: Array[Vector3] = []
	for k in 2:
		var knee_now := sk.get_bone_global_pose(sk.get_bone_children(_legs[k])[0]).origin
		var d := (knee_now - sk.get_bone_global_pose(_legs[k]).origin).normalized()
		swing.append(d - up * d.dot(up))
	for c in _chains.size():
		var r: PackedVector3Array = _rest[c]; var ws: PackedFloat32Array = _w[c]
		var out_dir := (hang_xf.basis * Vector3(r[0].x, 0.0, r[0].z)).normalized()
		var tg := PackedVector3Array(); var lift := PackedFloat32Array()
		for j in r.size():
			lift.append(0.0)
			var carry := (ws[j * 2] + ws[j * 2 + 1]) / leg_hold if carry_legs else 0.0
			var ph := axs[c] * r[j]
			if _second != -1: ph = ph.lerp(sec_xf * (_rest2[c] as PackedVector3Array)[j], (_w2[c] as PackedFloat32Array)[j])
			if carry_legs and j >= _hip_rows and carry <= 0.0 and j > 0:
				# below the knee: hanging straight down from wherever the row above is held
				tg.append(tg[j - 1] + hang_xf.basis * (r[j] - r[j - 1])); continue
			if carry <= 0.0 or j < _hip_rows:
				tg.append(ph); continue
			# each thigh carries the cloth on the side it swings toward, the more the further it
			# leaves the vertical; a thigh hanging straight down carries nothing and the cloth hangs
			var hang := hang_xf * r[j]
			var acc := hang; var total := 0.0
			for k in 2:
				var s := clampf((swing[k].dot(out_dir) - SWING_FROM) / SWING_FULL, 0.0, 1.0)
				if s <= 0.0: continue
				acc += (legs_xf[k] * r[j] - hang) * s; total += s
			if total > 1.0: acc = hang + (acc - hang) / total
			lift[j] = carry * minf(total, 1.0)
			tg.append(hang.lerp(acc, carry))
		_targets.append(tg); _lifted.append(lift)
	_sew_targets(caps)
	var dt := minf(delta, 1.0 / 20.0) / substeps
	for s in substeps:
		var w := float(s + 1) / substeps
		var mid := []
		for k in caps.size():
			mid.append([(_prev_caps[k][0] as Vector3).lerp(caps[k][0], w), (_prev_caps[k][1] as Vector3).lerp(caps[k][1], w), caps[k][2]])
		_step(axs, g, dt, mid)
	_prev_caps = caps
	_pose_bones(sk, axs)
	_center = hp.origin; _up = up; _side = (hang_xf.basis * Vector3.RIGHT).normalized()
	_top_h = -INF; _hem_h = INF
	for c in _chains.size():
		var x: PackedVector3Array = _x[c]
		_top_h = maxf(_top_h, (x[0] - _center).dot(_up))
		for p in x: _hem_h = minf(_hem_h, (p - _center).dot(_up))


## The carried shape is cloth too: two neighbouring chains never part wider than it allows,
## so the front cannot open where one leg leads and the other stays back.
func _sew_targets(caps: Array) -> void:
	var n := _targets.size()
	for it in (TARGET_SEWING if carry_legs else 0):
		for j in range(1, (_targets[0] as PackedVector3Array).size()):
			var row: PackedFloat32Array = _ring[j]
			for c in (n if closed else n - 1):
				var k := (c + 1) % n
				if not (_carried(_w[c], j) or _carried(_w[k], j)): continue
				var a: PackedVector3Array = _targets[c]; var b: PackedVector3Array = _targets[k]
				var d := b[j] - a[j]; var dl := d.length(); var most := row[c] * stretch
				if dl > most and dl > 1e-6:
					# the cloth a thigh lifts holds its place; the loose cloth beside it rides up after it
					var fa := 1.0 - (_lifted[c] as PackedFloat32Array)[j]; var fb := 1.0 - (_lifted[k] as PackedFloat32Array)[j]
					if fa + fb < 1e-4: fa = 0.5; fb = 0.5
					var fix := d * ((dl - most) / dl / (fa + fb))
					a[j] += fix * fa; b[j] -= fix * fb
					_targets[c] = a; _targets[k] = b
	for c in n:
		var t: PackedVector3Array = _targets[c]
		for j in range(1, t.size()):
			t[j] = _push_out(t[j], caps)
			# and the cloth between two rows: a bent knee cannot poke out between them
			t[j] = _push_segment(t[j - 1], t[j], caps)
		_targets[c] = t
	# nor between two chains
	for j in range(1, (_targets[0] as PackedVector3Array).size()):
		for c in (n if closed else n - 1):
			var k := (c + 1) % n
			var a: PackedVector3Array = _targets[c]; var b: PackedVector3Array = _targets[k]
			var pr := _push_pair(a[j], b[j], caps)
			a[j] = pr[0]; b[j] = pr[1]; _targets[c] = a; _targets[k] = b
	# nor through the middle of a patch between two chains and two rows
	_push_quads(_targets, caps, func(_c: int, _j: int) -> bool: return true)


func _posed_capsules(sk: Skeleton3D) -> Array:
	var out := []
	for c in capsules:
		var a := sk.get_bone_global_pose(sk.find_bone(c[0])).origin
		var b := sk.get_bone_global_pose(sk.find_bone(c[1])).origin
		if c.size() > 3: a = a.lerp(b, float(c[3]))
		out.append([a, b, float(c[2])])
	return out


func _step(axs: Array[Transform3D], g: Vector3, dt: float, caps: Array) -> void:
	var n := _chains.size()
	for c in n:
		var x: PackedVector3Array = _x[c]; var xp: PackedVector3Array = _xp[c]; var tg: PackedVector3Array = _targets[c]
		var ws: PackedFloat32Array = _w[c]
		var r: PackedVector3Array = _rest[c]
		x[0] = tg[0]; xp[0] = x[0]
		for j in range(1, x.size()):
			if _carried(ws, j):
				x[j] = tg[j]; xp[j] = tg[j]; continue
			var cur := x[j]
			# where the thighs carry it, toward the carried shape; elsewhere, toward the cut of
			# the garment measured from the point above (never toward a spot inside a leg)
			var carry := (ws[j * 2] + ws[j * 2 + 1]) / leg_hold
			var cut := x[j - 1] + (tg[j] - tg[j - 1])
			var nx := cur + (cur - xp[j]) * (1.0 - drag) + g * dt * dt + (tg[j] - cur) * follow * carry + (cut - cur) * stiffness * (1.0 - carry)
			xp[j] = cur; x[j] = nx
		_x[c] = x; _xp[c] = xp
	for it in iterations:
		# 1. each chain keeps its segment lengths, hanging from its parent point
		for c in n:
			var x: PackedVector3Array = _x[c]; var l: PackedFloat32Array = _len[c]
			var ws: PackedFloat32Array = _w[c]
			for j in range(1, x.size()):
				if _carried(ws, j): continue
				var d := x[j] - x[j - 1]; var dl := d.length()
				if dl > 1e-6: x[j] = x[j - 1] + d * (l[j - 1] / dl)
				# no fold limit over a carried point: the cloth drapes over the knee as sharply as it must
				if j >= 2 and not _carried(ws, j - 1):
					var e := x[j] - x[j - 2]; var el := e.length(); var least := bend_keep * (l[j - 2] + l[j - 1])
					if el < least:
						if el < 1e-6: e = x[j - 1] - x[j - 2]; el = maxf(e.length(), 1e-6)
						x[j] = x[j - 2] + e * (least / el)
			_x[c] = x
		# 2. neighbouring chains stay sewn together: never wider apart than the cloth allows
		for j in range(1, (_x[0] as PackedVector3Array).size()):
			var row: PackedFloat32Array = _ring[j]
			for c in (n if closed else n - 1):
				var k := (c + 1) % n
				var a: PackedVector3Array = _x[c]; var b: PackedVector3Array = _x[k]
				var d := b[j] - a[j]; var dl := d.length(); var most := row[c] * stretch
				var fa := not _carried(_w[c], j); var fb := not _carried(_w[k], j)
				if dl > most and dl > 1e-6 and (fa or fb):
					var fix := d * ((dl - most) / dl)
					if fa and fb: a[j] += fix * 0.5; b[j] -= fix * 0.5
					elif fa: a[j] += fix
					else: b[j] -= fix
					_x[c] = a; _x[k] = b
		# 3. never further from where the body holds it than the motion limit (the colliders, after, win)
		if max_dist > 0.0:
			for c in n:
				var x: PackedVector3Array = _x[c]; var tg: PackedVector3Array = _targets[c]
				var f0 := _free_from[c]; var span := float(x.size() - f0)
				for j in range(f0, x.size()):
					var lim := max_dist * float(j - f0 + 1) / span
					var d := x[j] - tg[j]; var dl := d.length()
					if dl > lim: x[j] = tg[j] + d * (lim / dl)
				_x[c] = x
		# 3b. a ring that goes all around a limb (a sleeve) keeps the limb inside it: the whole ring
		# may drift off its place only by a share of its own width, however its points hang
		if ring_hold > 0.0 and closed:
			for j in range(1, (_x[0] as PackedVector3Array).size()):
				var cx := Vector3.ZERO; var ct := Vector3.ZERO
				for c in n:
					cx += (_x[c] as PackedVector3Array)[j]; ct += (_targets[c] as PackedVector3Array)[j]
				cx /= n; ct /= n
				var wide := 0.0
				for c in n: wide += (_targets[c] as PackedVector3Array)[j].distance_to(ct)
				var most := ring_hold * wide / n
				var d := cx - ct; var dl := d.length()
				if dl <= most or dl < 1e-6: continue
				var fix := d * ((dl - most) / dl)
				for c in n:
					var x: PackedVector3Array = _x[c]; x[j] -= fix; _x[c] = x
		# 4. nothing inside the limbs or the body: neither the points nor the cloth between them
		for c in n:
			var x: PackedVector3Array = _x[c]; var ws: PackedFloat32Array = _w[c]
			for j in range(1, x.size()):
				if _carried(ws, j): continue
				x[j] = _push_out(x[j], caps)
				x[j] = _push_segment(x[j - 1], x[j], caps)
			_x[c] = x
		# 5. nor the cloth between two neighbouring chains: a leg cannot slip between them
		for j in range(1, (_x[0] as PackedVector3Array).size()):
			for c in (n if closed else n - 1):
				var k := (c + 1) % n
				var fa := not _carried(_w[c], j); var fb := not _carried(_w[k], j)
				if not (fa or fb): continue
				var a: PackedVector3Array = _x[c]; var b: PackedVector3Array = _x[k]
				var pr := _push_pair(a[j], b[j], caps)
				if fa: a[j] = pr[0]
				if fb: b[j] = pr[1]
				_x[c] = a; _x[k] = b
	# the middle of every patch, too (after the last pass, so it is the final word on the shape)
	_push_quads(_x, caps, func(cc: int, jj: int) -> bool: return not _carried(_w[cc], jj))
	# 6. always outside the layer underneath
	if under != null:
		for c in n:
			var x: PackedVector3Array = _x[c]; var tg: PackedVector3Array = _targets[c]
			for j in range(1, x.size()):
				# where the arm itself is in the skirt (a hand on the thigh) the sleeve goes with the arm
				if under.inside(tg[j], 0.0): continue
				x[j] = under.push_outside(x[j], layer_gap)
			_x[c] = x


## A patch of cloth (two chains, two rows) whose middle is inside a collider is moved out as a
## whole: a round knee or elbow cannot poke through between four points that each clear it.
func _push_quads(pts: Array, caps: Array, movable: Callable) -> void:
	var n := pts.size()
	for j in range(1, (pts[0] as PackedVector3Array).size()):
		for c in (n if closed else n - 1):
			var k := (c + 1) % n
			var a: PackedVector3Array = pts[c]; var b: PackedVector3Array = pts[k]
			var mid := (a[j] + b[j] + a[j - 1] + b[j - 1]) * 0.25
			var out := _push_out(mid, caps) - mid
			if out.length_squared() < 1e-10: continue
			if movable.call(c, j): a[j] += out
			if movable.call(k, j): b[j] += out
			if j - 1 >= 1 and movable.call(c, j - 1): a[j - 1] += out
			if j - 1 >= 1 and movable.call(k, j - 1): b[j - 1] += out
			pts[c] = a; pts[k] = b


## Pushes both ends of a segment out of the colliders it passes through.
func _push_pair(a: Vector3, b: Vector3, caps: Array) -> Array:
	for cap in caps:
		var ca: Vector3 = cap[0]; var cb: Vector3 = cap[1]; var rad: float = cap[2] + point_radius
		var pts := Geometry3D.get_closest_points_between_segments(a, b, ca, cb)
		var d: Vector3 = pts[0] - pts[1]; var dl := d.length()
		if dl >= rad: continue
		if dl < 1e-5: continue
		var push := d / dl * minf(rad - dl, 0.04)
		a += push; b += push
	return [a, b]


## This cloth as a tube around the hips: how far out it reaches at a height and a direction.
## Returns -1 where it does not reach (above its top or below its hem).
func _reach(h: float, dir: Vector3) -> float:
	if h > _top_h or h < _hem_h: return -1.0
	var e2 := _up.cross(_side)
	var want := atan2(dir.dot(e2), dir.dot(_side))
	var best_lo := -1.0; var best_hi := -1.0; var d_lo := -INF; var d_hi := INF
	for c in _chains.size():
		var x: PackedVector3Array = _x[c]
		for j in range(1, x.size()):
			var h0 := (x[j - 1] - _center).dot(_up); var h1 := (x[j] - _center).dot(_up)
			if (h0 - h) * (h1 - h) > 0.0 or is_equal_approx(h0, h1): continue
			var p := x[j - 1].lerp(x[j], (h - h0) / (h1 - h0)) - _center
			var hor := p - _up * p.dot(_up)
			var da := wrapf(atan2(hor.dot(e2), hor.dot(_side)) - want, -PI, PI)
			if da <= 0.0 and da > d_lo: d_lo = da; best_lo = hor.length()
			if da > 0.0 and da < d_hi: d_hi = da; best_hi = hor.length()
			break
	if best_lo < 0.0 or best_hi < 0.0: return maxf(best_lo, best_hi)
	return lerpf(best_lo, best_hi, -d_lo / (d_hi - d_lo))


func inside(p: Vector3, gap: float) -> bool:
	var rel := p - _center; var h := rel.dot(_up); var hor := rel - _up * h
	if hor.length() < 1e-4: return true
	var r := _reach(h, hor.normalized())
	return r > 0.0 and hor.length() < r + gap


## Moves a point of the layer above out to this cloth's outside, keeping its height.
func push_outside(p: Vector3, gap: float) -> Vector3:
	var rel := p - _center; var h := rel.dot(_up); var hor := rel - _up * h
	if hor.length() < 1e-4: return p
	var r := _reach(h, hor.normalized())
	if r <= 0.0 or hor.length() >= r + gap: return p
	return _center + _up * h + hor.normalized() * (r + gap)


## A point that goes with the hips (above the hip joints) or that the thighs carry fully is
## placed, not simulated.
func _carried(ws: PackedFloat32Array, j: int) -> bool:
	return j < _hip_rows or ws[j * 2] + ws[j * 2 + 1] >= leg_hold - 1e-4


func _push_out(p: Vector3, caps: Array) -> Vector3:
	for cap in caps:
		var a: Vector3 = cap[0]; var b: Vector3 = cap[1]; var rad: float = cap[2] + point_radius
		var q := Geometry3D.get_closest_point_to_segment(p, a, b)
		var d := p - q; var dl := d.length()
		if dl < rad:
			if dl < 1e-5: d = Vector3.FORWARD; dl = 1.0
			p = q + d / dl * rad
	return p


## When the segment from a to b passes through a collider, moves b so that it clears it.
func _push_segment(a: Vector3, b: Vector3, caps: Array) -> Vector3:
	for cap in caps:
		var ca: Vector3 = cap[0]; var cb: Vector3 = cap[1]; var rad: float = cap[2] + point_radius
		var pts := Geometry3D.get_closest_points_between_segments(a, b, ca, cb)
		var on_seg: Vector3 = pts[0]; var on_axis: Vector3 = pts[1]
		var d := on_seg - on_axis; var dl := d.length()
		if dl >= rad: continue
		var t := clampf((on_seg - a).length() / maxf(a.distance_to(b), 1e-5), 0.25, 1.0)
		if dl < 1e-5: d = (b - on_axis); dl = maxf(d.length(), 1e-5)
		b += d / dl * minf((rad - dl) / t, 0.04)
	return b


## Turns each bone of each chain to point from its joint to the next one.
func _pose_bones(sk: Skeleton3D, axs: Array[Transform3D]) -> void:
	for c in _chains.size():
		var bones: PackedInt32Array = _chains[c]; var x: PackedVector3Array = _x[c]; var r: PackedVector3Array = _rest[c]
		var parent_global := sk.get_bone_global_pose(sk.get_bone_parent(bones[0]))
		for j in bones.size():
			var b := bones[j]
			var rest_dir := (axs[c].basis * (r[j + 1] - r[j])).normalized()
			var now_dir := (x[j + 1] - x[j]).normalized()
			var turn := Basis(Quaternion(rest_dir, now_dir)) if rest_dir.dot(now_dir) > -0.999 else Basis()
			var rest_global := sk.get_bone_global_rest(b)
			var global := Transform3D(turn * axs[c].basis * sk.get_bone_global_rest(_anchors[c]).basis.inverse() * rest_global.basis, x[j])
			var local := parent_global.affine_inverse() * global
			sk.set_bone_pose_position(b, local.origin)
			sk.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
			parent_global = global
