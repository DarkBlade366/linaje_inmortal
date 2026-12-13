"""Shared workshop for the valley's buildings, run inside Blender.

Geometry is written straight in world coordinates (metres, Z up, the front
of a building facing -Y) into Parts; each Part becomes one object with one
material slot per material it uses. Faces get box-projected UVs in metres
unless explicit UVs are given, so painted tileable textures keep their size
on any shape.

Textures are the Gemini paintings in art_bases/map/, prepared here with
numpy: edges blended so the tiling seam disappears, a normal map taken from
their brightness, faded or torn variants for damaged buildings.
"""
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ART = ""  # set by the building script: folder with the source paintings


# --------------------------------------------------------------------------
# Images
# --------------------------------------------------------------------------

def load_pixels(name):
    """Painting `name` (file in ART) as a float array, rows bottom-up."""
    img = bpy.data.images.load(os.path.join(ART, name), check_existing=True)
    w, h = img.size
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    return arr.reshape(h, w, 4)


def to_image(name, arr, non_color=False):
    h, w, _ = arr.shape
    img = bpy.data.images.new(name, w, h, alpha=False)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.clip(arr, 0.0, 1.0).astype(np.float32).ravel())
    img.pack()
    return img


def seamless(arr, border=0.08):
    """Blend the edges with the half-shifted copy so tiles join unseen."""
    h, w, _ = arr.shape
    shifted = np.roll(arr, (h // 2, w // 2), axis=(0, 1))
    ramp = lambda n: np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / (border * n), 0, 1)
    m = np.minimum(ramp(h)[:, None], ramp(w)[None, :])
    m = (m * m * (3 - 2 * m))[..., None]
    return arr * m + shifted * (1 - m)


def blur(a, radius=2, passes=2):
    for _ in range(passes):
        acc = np.zeros_like(a)
        for dy in range(-radius, radius + 1):
            for dx in range(-radius, radius + 1):
                acc += np.roll(a, (dy, dx), axis=(0, 1))
        a = acc / (2 * radius + 1) ** 2
    return a


def luminance(arr):
    return arr[..., 0] * 0.3 + arr[..., 1] * 0.59 + arr[..., 2] * 0.11


def normal_from(arr, strength):
    """Tangent-space normal map (OpenGL, Y up) from the painting's light."""
    hgt = blur(luminance(arr), 1, 2)
    gx = (np.roll(hgt, -1, axis=1) - np.roll(hgt, 1, axis=1)) * 0.5
    gy = (np.roll(hgt, -1, axis=0) - np.roll(hgt, 1, axis=0)) * 0.5
    n = np.stack([-gx * strength, -gy * strength, np.ones_like(hgt)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    out = np.ones(arr.shape, dtype=np.float32)
    out[..., :3] = n * 0.5 + 0.5
    return out


def tint(arr, mul=(1, 1, 1), sat=1.0, add=(0, 0, 0)):
    out = arr.copy()
    grey = luminance(arr)[..., None]
    out[..., :3] = (grey + (arr[..., :3] - grey) * sat) * np.array(mul) + np.array(add)
    return out


def noise(h, w, cells, seed):
    """Smooth value noise in [0, 1] that tiles."""
    rng = np.random.default_rng(seed)
    grid = rng.random((cells, cells)).astype(np.float32)
    ys = np.arange(h) * cells / h
    xs = np.arange(w) * cells / w
    y0, x0 = ys.astype(int), xs.astype(int)
    fy, fx = (ys - y0)[:, None], (xs - x0)[None, :]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    y1, x1 = (y0 + 1) % cells, (x0 + 1) % cells
    a = grid[y0][:, x0]
    b = grid[y0][:, x1]
    c = grid[y1][:, x0]
    d = grid[y1][:, x1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def stains(arr, colour, amount, seed, cells=6):
    """Darker blotches (water, dirt, moss) over a painting."""
    h, w, _ = arr.shape
    n = noise(h, w, cells, seed) * 0.65 + noise(h, w, cells * 3, seed + 1) * 0.35
    m = np.clip((n - (1 - amount)) / 0.18, 0, 1)[..., None]
    out = arr.copy()
    out[..., :3] = arr[..., :3] * (1 - m * 0.55) + np.array(colour) * m * 0.55
    return out


# --------------------------------------------------------------------------
# Materials
# --------------------------------------------------------------------------

class Mat:
    """A material as the .glb keeps it: a name and a flat colour for Blender's
    own view. Its painted texture, relief and glow come from the shared
    library (materials.json) when the game draws it."""

    def __init__(self, name, tile=1.0, colour=(0.8, 0.8, 0.8), two_sided=False):
        self.name = name
        self.tile = tile
        self.colour = colour
        self.two_sided = two_sided
        self._bl = None

    def blender(self):
        if self._bl:
            return self._bl
        mat = bpy.data.materials.new(self.name)
        mat.use_nodes = True
        mat.use_backface_culling = not self.two_sided
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*self.colour, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.92
        self._bl = mat
        return mat


def load_table():
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "materials.json")) as f:
        return json.load(f)


def materials(table, wear=""):
    """Mat per name in the table. wear: "" new, "_worn" lightly weathered,
    "_old" weathered (True/False also mean _old / new)."""
    suffix = {True: "_old", False: ""}.get(wear, wear)
    assert suffix in ("", "_worn", "_old"), wear
    out = {}
    for name, m in table["materials"].items():
        colour = tuple(m.get("colour", m.get("tint", (0.8, 0.8, 0.8))))
        out[name] = Mat(name + suffix, m.get("tile", 1.0), colour,
                        m.get("two_sided", False))
    return out


def save_png(arr, path, non_color=False):
    img = to_image(os.path.basename(path), arr, non_color)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()


def write_textures(table, out_dir, seed=11):
    """Prepares the library: seamless paintings, relief maps, the torn doors
    and the bare laths under missing tiles, as PNG files in out_dir."""
    os.makedirs(out_dir, exist_ok=True)
    rng = np.random.default_rng(seed)
    done = {}
    for name, t in table["textures"].items():
        if t.get("laths"):
            arr = np.zeros((256, 256, 4), dtype=np.float32)
            arr[...] = (0.08, 0.06, 0.045, 1)
            lath = (np.arange(256) % 64 < 14)[:, None, None]
            grain = noise(256, 256, 16, 21)[..., None] * 0.12
            arr[..., :3] = np.where(lath, np.array([0.30, 0.20, 0.12]) + grain, arr[..., :3])
        elif t.get("torn"):
            arr = torn(done[t["from"]], rng)
        else:
            arr = load_pixels(t["file"])
            if t.get("seamless", True):
                arr = seamless(arr)
        done[name] = arr
        save_png(arr, os.path.join(out_dir, name + ".png"))
        if t.get("normal"):
            save_png(normal_from(arr, t["normal"]), os.path.join(out_dir, name + "_n.png"), True)


def torn(door, rng):
    """The lattice doors with ragged tears in their paper."""
    h, w, _ = door.shape
    paper = np.clip((luminance(door) - 0.62) / 0.12, 0, 1)
    holes = np.zeros((h, w), dtype=np.float32)
    yy, xx = np.mgrid[0:h, 0:w]
    cand = np.argwhere(paper > 0.9)
    wobble = noise(h, w, 24, 13)
    for _ in range(7):
        cy, cx = cand[rng.integers(len(cand))]
        r = rng.uniform(40, 90)
        a = rng.uniform(0, math.pi)
        u = ((xx - cx) * math.cos(a) + (yy - cy) * math.sin(a)) / r
        v = (-(xx - cx) * math.sin(a) + (yy - cy) * math.cos(a)) / (r * 0.45)
        holes = np.maximum(holes, ((np.hypot(u, v) + (wobble - 0.5) * 1.6) < 1.0).astype(np.float32))
    holes *= paper
    out = door.copy()
    out[..., :3] = door[..., :3] * (1 - holes[..., None]) + np.array([0.16, 0.11, 0.07]) * holes[..., None]
    return out


# --------------------------------------------------------------------------
# Geometry
# --------------------------------------------------------------------------

def newell(vs):
    n = Vector((0, 0, 0))
    for i, a in enumerate(vs):
        b = vs[(i + 1) % len(vs)]
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    return n.normalized() if n.length > 1e-12 else Vector((0, 0, 1))


def box_uv(v, n, tile):
    ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
    if az >= ax and az >= ay:
        return (v.x / tile, v.y / tile)
    if ax >= ay:
        return (v.y / tile, v.z / tile)
    return (v.x / tile, v.z / tile)


class Part:
    """Faces gathered for one object of the building."""

    def __init__(self, name):
        self.name = name
        self.faces = []  # (verts, mat, uvs)
        # Placement applied to every face added (move / turn a whole piece).
        self.xf = Matrix.Identity(4)

    def place(self, x=0.0, y=0.0, z=0.0, turn=0.0):
        """Later faces are turned `turn` degrees about Z, then moved."""
        self.xf = Matrix.LocRotScale(Vector((x, y, z)), _euler((0, 0, turn)), None)
        return self

    def face(self, vs, mat, uvs=None, up=False):
        vs = [self.xf @ Vector(v) for v in vs]
        if up and newell(vs).z < 0:
            vs.reverse()
            if uvs:
                uvs = list(reversed(uvs))
        self.faces.append((vs, mat, uvs))

    # --- primitives -------------------------------------------------------
    def hexa(self, c, mat):
        """Six faces from 8 corners: bottom 0-3 then top 4-7, same order."""
        idx = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        for f in idx:
            self.face([c[i] for i in f], mat)

    def box(self, lo, hi, mat):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        self.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                   (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], mat)

    def box_at(self, centre, size, mat, rot=(0, 0, 0)):
        m = Matrix.LocRotScale(Vector(centre), _euler(rot), None)
        sx, sy, sz = (s / 2 for s in size)
        corners = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
                   (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
        self.hexa([m @ Vector(c) for c in corners], mat)

    def cylinder(self, base, radius, height, mat, segs=16, caps=True, r_top=None, rot=(0, 0, 0)):
        m = Matrix.LocRotScale(Vector(base), _euler(rot), None)
        r_top = radius if r_top is None else r_top
        ring = lambda r, z: [m @ Vector((r * math.cos(a), r * math.sin(a), z))
                             for a in (2 * math.pi * i / segs for i in range(segs))]
        lo, hi = ring(radius, 0), ring(r_top, height)
        for i in range(segs):
            j = (i + 1) % segs
            self.face([lo[i], lo[j], hi[j], hi[i]], mat)
        if caps:
            self.face(list(reversed(lo)), mat)
            self.face(hi, mat)

    def ellipsoid(self, centre, radii, mat, segs=14, rings=9):
        c = Vector(centre)
        pts = []
        for r in range(rings + 1):
            t = math.pi * r / rings
            pts.append([c + Vector((radii[0] * math.sin(t) * math.cos(2 * math.pi * s / segs),
                                    radii[1] * math.sin(t) * math.sin(2 * math.pi * s / segs),
                                    -radii[2] * math.cos(t))) for s in range(segs)])
        for r in range(rings):
            for s in range(segs):
                q = (s + 1) % segs
                self.face([pts[r][s], pts[r][q], pts[r + 1][q], pts[r + 1][s]], mat)

    def sweep(self, pts, width, height, below, mat, side_axis=None):
        """A beam of rectangular section laid along a polyline (ridges).

        The section's width lies across the line on the ground; pass
        side_axis for lines that climb straight up (curled ornaments)."""
        pts = [Vector(p) for p in pts]
        sections = []
        for i, p in enumerate(pts):
            a = pts[max(i - 1, 0)]
            b = pts[min(i + 1, len(pts) - 1)]
            t = (b - a).normalized()
            if side_axis is not None:
                side = Vector(side_axis).normalized()
                n = t.cross(side).normalized()
                side = side * (width / 2)
                sections.append([p - side - n * below, p + side - n * below,
                                 p + side + n * height, p - side + n * height])
                continue
            up = Vector((0, 0, 1))
            n = (up - t * up.dot(t)).normalized()
            side = t.cross(n).normalized() * (width / 2)
            sections.append([p - side - n * below, p + side - n * below,
                             p + side + n * height, p - side + n * height])
        for i in range(len(sections) - 1):
            a, b = sections[i], sections[i + 1]
            for k in range(4):
                kk = (k + 1) % 4
                self.face([a[k], a[kk], b[kk], b[k]], mat)
        self.face(list(reversed(sections[0])), mat)
        self.face(sections[-1], mat)

    def sweep_round(self, pts, radius, mat, segs=8, sink=0.35, cap=None):
        """A rounded roll laid along a polyline (ridge tiles), its lower part
        sunk into the roof by `sink` of the radius."""
        pts = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            a = pts[max(i - 1, 0)]
            b = pts[min(i + 1, len(pts) - 1)]
            t = (b - a).normalized()
            up = Vector((0, 0, 1))
            n = (up - t * up.dot(t)).normalized()
            side = t.cross(n).normalized()
            c = p + n * radius * (1 - sink)
            rings.append([c + (side * math.cos(2 * math.pi * k / segs) +
                               n * math.sin(2 * math.pi * k / segs)) * radius for k in range(segs)])
        for i in range(len(rings) - 1):
            for k in range(segs):
                kk = (k + 1) % segs
                self.face([rings[i][k], rings[i][kk], rings[i + 1][kk], rings[i + 1][k]], mat)
        self.face(rings[0], mat)
        self.face(list(reversed(rings[-1])), cap or mat)

    def tuft(self, base, size, mats, rng, blades=7):
        """A clump of grass blades (weeds) standing on `base`."""
        b = Vector(base)
        for k in range(blades):
            ang = rng.uniform(0, 2 * math.pi)
            lean = rng.uniform(0.2, 0.6)
            h = size * rng.uniform(0.6, 1.0)
            d = Vector((math.cos(ang), math.sin(ang), 0))
            side = Vector((-d.y, d.x, 0)) * size * 0.06
            root = b + d * size * 0.08
            tip = root + d * h * lean + Vector((0, 0, h))
            self.face([root - side, root + side, tip], mats[k % len(mats)])

    # --- output -----------------------------------------------------------
    def build(self, collection=None):
        mats = []
        for _, m, _ in self.faces:
            if m not in mats:
                mats.append(m)
        mesh = bpy.data.meshes.new(self.name)
        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.new("UVMap")
        for vs, m, uvs in self.faces:
            verts = [bm.verts.new(v) for v in vs]
            f = bm.faces.new(verts)
            f.material_index = mats.index(m)
            n = newell(vs)
            for k, loop in enumerate(f.loops):
                loop[uv_layer].uv = uvs[k] if uvs else box_uv(vs[k], n, m.tile)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            if not e.is_manifold or e.calc_face_angle(math.pi) > math.radians(38):
                e.smooth = False
        bm.to_mesh(mesh)
        bm.free()
        for m in mats:
            mesh.materials.append(m.blender())
        ob = bpy.data.objects.new(self.name, mesh)
        (collection or bpy.context.scene.collection).objects.link(ob)
        return ob


def _euler(rot):
    from mathutils import Euler
    return Euler([math.radians(a) for a in rot], "XYZ")


def solidify(ob, thickness, inner_mat):
    """Gives a roof surface its thickness; the underside and rim get inner_mat."""
    ob.data.materials.append(inner_mat.blender())
    mod = ob.modifiers.new("thickness", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = -1.0
    mod.use_even_offset = True
    mod.use_rim = True
    mod.material_offset = len(ob.data.materials) - 1
    mod.material_offset_rim = len(ob.data.materials) - 1
    return ob


def clear_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)


def export_glb(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              export_yup=True, export_image_format="NONE")
