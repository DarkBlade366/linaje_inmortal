"""Shapes of nature shared by the valley's props and trees, run inside Blender:
round limbs, rough blobs (stones, clumps of leaves), flat ragged patches and
the patch of earth and grass at the foot of a piece."""
import math

from mathutils import Vector, noise

from kit import Part

UP = Vector((0, 0, 1))


def rot_to(d):
    """Euler (degrees) turning +Z onto direction d."""
    q = UP.rotation_difference(Vector(d).normalized())
    return tuple(math.degrees(a) for a in q.to_euler("XYZ"))


def side_of(d):
    """A level unit vector square to direction d."""
    s = Vector(d).cross(UP)
    if s.length < 0.1:
        s = Vector((1, 0, 0))
    return s.normalized()


def lump(part, c, r, mat, rng, segs=10, rings=7, rough=0.22, flat=0.35):
    """A rough blob: an ellipsoid pushed in and out by noise, its bottom
    cut flat at `flat` of its height (1 keeps it round)."""
    c = Vector(c)
    seed = Vector((rng.uniform(0, 100), rng.uniform(0, 100), rng.uniform(0, 100)))
    pts = []
    for i in range(rings + 1):
        t = math.pi * i / rings
        row = []
        for s in range(segs):
            a = 2 * math.pi * s / segs
            d = Vector((math.sin(t) * math.cos(a), math.sin(t) * math.sin(a), -math.cos(t)))
            k = 1 + rough * noise.noise(d * 1.4 + seed)
            row.append(c + Vector((d.x * r[0] * k, d.y * r[1] * k, max(d.z * r[2] * k, -r[2] * flat))))
        pts.append(row)
    for i in range(rings):
        for s in range(segs):
            q = (s + 1) % segs
            part.face([pts[i][s], pts[i][q], pts[i + 1][q], pts[i + 1][s]], mat)


def disc(part, r, z, mat, rag, seed, segs=28):
    """A flat round patch facing up, its rim ragged by `rag`."""
    ring = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        rr = r * (1 + rag * noise.noise(Vector((math.cos(a) * 2.0, math.sin(a) * 2.0, seed))))
        ring.append((math.cos(a) * rr, math.sin(a) * rr, z))
    for k in range(segs):
        part.face([(0, 0, z), ring[k], ring[(k + 1) % segs]], mat, up=True)


def limb(part, pts, rs, mat, segs=9):
    """A round limb along a polyline, tapering through radii `rs`, with a
    ball at each bend so the joints do not gape."""
    for k in range(len(pts) - 1):
        d = pts[k + 1] - pts[k]
        part.cylinder(pts[k], rs[k], d.length, mat, segs, caps=False, r_top=rs[k + 1], rot=rot_to(d))
        if k < len(pts) - 2 or rs[k + 1] > 0.03:
            part.ellipsoid(pts[k + 1], (rs[k + 1],) * 3, mat, segs, 5)


def soil(name, M, r, rng):
    """The patch of earth and grass at a tree's foot (a child node)."""
    part = Part(name + "_soil")
    disc(part, r, 0.015, M["soil"], 0.25, rng.uniform(0, 50))
    for _ in range(int(r * 12)):
        a = rng.uniform(0, 2 * math.pi)
        rr = r * rng.uniform(0.45, 1.05)
        part.tuft((math.cos(a) * rr, math.sin(a) * rr, 0.0), rng.uniform(0.16, 0.32), [M["grass_a"], M["grass_b"]], rng)
    for _ in range(3):
        a = rng.uniform(0, 2 * math.pi)
        rr = r * rng.uniform(0.6, 0.95)
        s = rng.uniform(0.06, 0.12)
        lump(part, (math.cos(a) * rr, math.sin(a) * rr, 0.02), (s, s * 0.8, s * 0.6), M["rock"], rng, 8, 5)
    return part
