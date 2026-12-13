"""Roofs of the valley's buildings, run inside Blender.

Two kinds, both with concave tiled slopes and upturned corners:
  HipGableRoof - a small gable on top and hips below (the Hall, the family's
                 main house);
  GableRoof    - two slopes with open gable ends (side houses, the gate, the
                 tile coping on top of walls).

A roof works in plan coordinates: x along the ridge, yl across it (0 on the
ridge), z up. `at()` turns them into a point of the finished roof, lifted
at the corners, and adds `origin`; to turn a roof, place its Part instead.
"""
import math

import numpy as np
from mathutils import Vector


def clamp(v, a=0.0, b=1.0):
    return max(a, min(b, v))


def arc_table(fn, a, b, n=400):
    xs = np.linspace(a, b, n)
    zs_ = np.array([fn(x) for x in xs])
    seg = np.sqrt(np.diff(xs) ** 2 + np.diff(zs_) ** 2)
    return xs, np.concatenate([[0.0], np.cumsum(seg)])


class _Slopes:
    """What both kinds share: slope profile, lift and the eave details."""

    def __init__(self, xe, ye, z0, hr, sag, lift, origin):
        self.xe, self.ye, self.z0, self.hr, self.sag, self.lift = xe, ye, z0, hr, sag, lift
        self.ox, self.oy = origin
        self.zr = z0 + hr

    def zf(self, d):
        """Height of the long slopes at horizontal distance d from the ridge."""
        t = d / self.ye
        return self.z0 + self.hr * ((1 - t) - self.sag * t * (1 - t))

    def on(self, x, yl, up=0.0):
        p = self.at(x, yl, self.top_z(x, yl))
        p.z += up
        return p

    def eave_details(self, part, M, rng=None, missing=0.0, step=0.22, rafters=True):
        """Round tile ends along the eaves and rafter ends under them."""
        for pts, o in self.eave_lines(step):
            rot = (90 if o.y < 0 else -90, 0, 0) if abs(o.y) > 0.5 else (0, 90 if o.x > 0 else -90, 0)
            for k, (x, y) in enumerate(pts):
                if rng is not None and rng.random() < missing:
                    continue
                p = self.on(x, y, -0.07)
                part.cylinder(p - o * 0.08, 0.072, 0.13, M["tile_end"], 10, rot=rot)
                if not rafters:
                    continue
                inner = Vector((x, y, 0)) - o * 0.45
                q = self.on(inner.x, inner.y, -0.31)
                part.cylinder(q - o * 0.25, 0.07, 0.34, M["wood_dark"], 8, rot=rot)
                if k % 3 == 0:
                    inner2 = Vector((x, y, 0)) - o * 0.2
                    part.box_at(self.on(inner2.x, inner2.y, -0.25), (0.11, 0.11, 0.11), M["wood_dark"])

    def _grid(self, part, mat, rows, cols, point, uv):
        for i in range(len(rows) - 1):
            a, b = rows[i], rows[i + 1]
            ca, cb = cols(a), cols(b)
            for j in range(len(ca) - 1):
                quad = [(a, ca[j]), (a, ca[j + 1]), (b, cb[j + 1]), (b, cb[j])]
                part.face([point(r, c) for r, c in quad], mat, [uv(r, c) for r, c in quad], up=True)


class HipGableRoof(_Slopes):
    def __init__(self, xe, ye, z0, hr, xg, yb, sag=0.35, verge=0.3, lift=0.55,
                 flare=0.45, origin=(0.0, 0.0), droop=1.0):
        super().__init__(xe, ye, z0, hr, sag, lift, origin)
        self.xg, self.yb, self.verge_max, self.flare = xg, yb, verge, flare
        # Lift multiplier of the front-left corner: 1 upturned, below 0 sags.
        self.droop = droop
        self.k = (ye - yb) / (xe - xg)
        self.zb = self.zf(yb)

    def zs(self, x):
        """Height of the hip slopes at |x| >= xg."""
        return self.zf(self.yb + (max(x, self.xg) - self.xg) * self.k)

    def verge(self, d):
        """Overhang of the gable part past the gable, closing at the hip."""
        return self.verge_max * clamp((self.yb - d) / 0.7, 0.002, 1.0)

    def corner(self, x, yl):
        ax, ay = abs(x) / self.xe, abs(yl) / self.ye
        g = lambda a: clamp((a - 0.55) / 0.45) ** 2.5
        h = lambda a: clamp((a - 0.3) / 0.6)
        return max(g(ax) * h(ay), g(ay) * h(ax))

    def at(self, x, yl, z):
        f = self.corner(x, yl)
        mult = self.droop if (x < 0 and yl < 0) else 1.0
        fl = self.flare * f * max(mult, 0.0)
        return Vector((self.ox + x + math.copysign(fl, x), self.oy + yl + math.copysign(fl, yl),
                       z + self.lift * f * mult))

    def top_z(self, x, yl):
        ax, d = abs(x), abs(yl)
        if (d < self.yb and ax <= self.xg + self.verge(d)) or \
                (d >= self.yb and ax <= self.xg + (d - self.yb) / self.k):
            return self.zf(d)
        return self.zs(ax)

    def surface(self, part, mat):
        xg, yb, xe, ye, k = self.xg, self.yb, self.xe, self.ye, self.k
        t = mat.tile
        fd, fs = arc_table(self.zf, 0.0, ye)
        sx_, ss_ = arc_table(lambda x: self.zs(x) if x >= xg else self.zb, xg - 0.15, xe)
        arc_f = lambda d: float(np.interp(d, fd, fs))
        arc_s = lambda x: float(np.interp(x, sx_, ss_))
        n_hip = 16
        lower = [yb + (ye - yb) * i / n_hip for i in range(n_hip + 1)]
        upper = [yb * i / 8 for i in range(9)]
        xh = lambda d: xg + (d - yb) / k
        for sy in (-1, 1):
            self._grid(part, mat, lower, lambda d: np.linspace(-xh(d), xh(d), 37),
                       lambda d, x: self.at(x, sy * d, self.zf(d)), lambda d, x: (x / t, -arc_f(d) / t))

            # Same columns as the lower part where they meet, so the two join;
            # the overhang past the gable narrows to nothing at the hip.
            def top_cols(d):
                o = self.verge(d)
                return np.concatenate([[-(xg + o), -(xg + o / 2)], np.linspace(-xg, xg, 37),
                                       [xg + o / 2, xg + o]])
            self._grid(part, mat, upper, top_cols,
                       lambda d, x: self.at(x, sy * d, self.zf(d)), lambda d, x: (x / t, -arc_f(d) / t))
        xs = [xg + (xe - xg) * i / n_hip for i in range(n_hip + 1)]
        ye_ = lambda x: yb + max(x - xg, 0.0) * k
        for sx in (-1, 1):
            self._grid(part, mat, xs, lambda x: np.linspace(-ye_(x), ye_(x), 25),
                       lambda x, y: self.at(sx * x, y, self.zs(x) if x >= xg else self.zb),
                       lambda x, y: (y / t, -arc_s(x) / t))

    def ridges(self, part, M, curl=1.0, main=(0.42, 0.42, 0.35), hip_r=0.21, roll_r=0.17, foot_r=0.15):
        """Main ridge with curled ends, rolls down the gable edges, the hips
        and across the foot of each gable."""
        R = M["ridge"]
        xg, yb, zr = self.xg, self.yb, self.zr
        end = xg + self.verge_max + 0.15
        part.sweep([self.at(x, 0, zr) for x in np.linspace(-end, end, 12)], *main, R)
        for sx in (-1, 1):
            x = sx * (end + 0.12)
            c = curl
            part.box_at(self.at(x, 0, zr + 0.12 * c), (0.5 * c, 0.48 * c, 0.5 * c), R)
            pts = [(x, zr - 0.1), (x + sx * 0.12, zr + 0.35), (x + sx * 0.12, zr + 0.75),
                   (x - sx * 0.05, zr + 1.05), (x - sx * 0.32, zr + 1.1), (x - sx * 0.5, zr + 0.92),
                   (x - sx * 0.48, zr + 0.72)]
            pts = [(x + (px - x) * c, zr + (pz - zr) * c) for px, pz in pts]
            part.sweep([self.at(px, 0, pz) for px, pz in pts], 0.36 * c, 0.16 * c, 0.16 * c, R,
                       side_axis=(0, 1, 0))
            for sy in (-1, 1):
                pts = [self.at(sx * (xg + self.verge(d)), sy * d, self.zf(d))
                       for d in np.linspace(0.05, yb, 10)]
                part.sweep_round(pts, roll_r, R)
                hip = []
                for i in range(17):
                    d = yb + (self.ye - yb) * i / 16
                    hip.append(self.at(sx * (xg + (d - yb) / self.k), sy * d, self.zf(d)))
                tip_dir = (hip[-1] - hip[-2]).normalized()
                rise = -0.03 if (self.droop < 0 and sx < 0 and sy < 0) else 1.0
                flat = Vector((tip_dir.x, tip_dir.y, 0)).normalized()
                tips = [hip[-1] + flat * 0.18 + Vector((0, 0, 0.06 * rise)),
                        hip[-1] + flat * 0.34 + Vector((0, 0, 0.2 * rise))]
                part.sweep_round(hip + tips, hip_r, R, 10, cap=M["tile_end"])
            pts = [self.at(sx * (xg - 0.05), y, self.zb) for y in np.linspace(-yb, yb, 10)]
            part.sweep_round(pts, foot_r, R)

    def gables(self, part, M, emblem=0.32, emblem_h=None):
        """The two wooden gable triangles, a band at their foot, a gold disc."""
        xg, yb, zb = self.xg, self.yb, self.zb
        for sx in (-1, 1):
            x = sx * (xg - 0.12)
            ys = np.linspace(-yb, yb, 21)
            for a, b in zip(ys[:-1], ys[1:]):
                quad = [(x, a, zb - 0.1), (x, b, zb - 0.1),
                        (x, b, self.zf(abs(b)) - 0.12), (x, a, self.zf(abs(a)) - 0.12)]
                quad = [(px + self.ox, py + self.oy, pz) for px, py, pz in quad]
                if sx < 0:
                    quad.reverse()
                part.face(quad, M["wood"])
            part.box((x - 0.06 + self.ox, self.oy - yb, zb - 0.12),
                     (x + 0.06 + self.ox, self.oy + yb, zb + 0.12), M["wood_dark"])
            if emblem:
                h = emblem_h if emblem_h is not None else (self.zr - zb) * 0.7
                part.cylinder((x + self.ox, self.oy, zb + h), emblem, 0.08, M["gold"], 20,
                              rot=(0, sx * 90, 0))

    def eave_lines(self, step=0.22):
        lines = []
        for sy in (-1, 1):
            xs = np.arange(-self.xe + 0.2, self.xe - 0.2 + 1e-6, step)
            lines.append(([(x, sy * self.ye) for x in xs], Vector((0, sy, 0))))
        for sx in (-1, 1):
            ys = np.arange(-self.ye + 0.2, self.ye - 0.2 + 1e-6, step)
            lines.append(([(sx * self.xe, y) for y in ys], Vector((sx, 0, 0))))
        return lines


class GableRoof(_Slopes):
    """Two slopes meeting on a ridge along x, open gable ends at x = +-xe."""

    def __init__(self, xe, ye, z0, hr, sag=0.3, lift=0.3, origin=(0.0, 0.0)):
        super().__init__(xe, ye, z0, hr, sag, lift, origin)

    def corner(self, x, yl):
        ax, ay = abs(x) / self.xe, abs(yl) / self.ye
        return clamp((ax - 0.62) / 0.38) ** 2 * (0.35 + 0.65 * ay)

    def at(self, x, yl, z):
        return Vector((self.ox + x, self.oy + yl, z + self.lift * self.corner(x, yl)))

    def top_z(self, x, yl):
        return self.zf(abs(yl))

    def surface(self, part, mat, rows=12, step=0.35):
        t = mat.tile
        fd, fs = arc_table(self.zf, 0.0, self.ye)
        arc = lambda d: float(np.interp(d, fd, fs))
        n = max(4, int(2 * self.xe / step))
        rows_ = [self.ye * i / rows for i in range(rows + 1)]
        cols = np.linspace(-self.xe, self.xe, n + 1)
        for sy in (-1, 1):
            self._grid(part, mat, rows_, lambda d: cols,
                       lambda d, x: self.at(x, sy * d, self.zf(d)), lambda d, x: (x / t, -arc(d) / t))

    def ridges(self, part, M, main=(0.34, 0.3, 0.25), roll_r=0.13, tips=True, barge=0.24):
        """Ridge, rolls down the gable edges and (barge > 0) a dark board of
        that depth under each gable edge."""
        R = M["ridge"]
        pts = [self.at(x, 0, self.zr) for x in np.linspace(-self.xe - 0.05, self.xe + 0.05, 16)]
        part.sweep(pts, *main, R)
        for sx in (-1, 1):
            if tips:
                base = self.at(sx * (self.xe + 0.05), 0, self.zr)
                part.sweep([base, base + Vector((sx * 0.22, 0, 0.12)), base + Vector((sx * 0.32, 0, 0.32))],
                           main[0] * 0.8, main[1] * 0.7, main[2] * 0.5, R)
            for sy in (-1, 1):
                pts = [self.at(sx * self.xe, sy * d, self.zf(d)) for d in np.linspace(0.05, self.ye, 9)]
                part.sweep_round(pts, roll_r, R, 12, cap=M["tile_end"])
                if barge:
                    board = [self.at(sx * (self.xe - 0.02), sy * d, self.zf(d) - 0.04)
                             for d in np.linspace(0.0, self.ye + 0.02, 9)]
                    part.sweep(board, 0.07, 0.0, barge, M["wood_dark"])

    def gable_wall(self, part, mat, x, half_depth, z_base, below=0.12):
        """A wall triangle (and the wall under it) at x, up under the roof."""
        sx = 1 if x > 0 else -1
        ys = np.linspace(-half_depth, half_depth, 13)
        for a, b in zip(ys[:-1], ys[1:]):
            quad = [(x, a, z_base), (x, b, z_base),
                    (x, b, self.zf(abs(b)) - below), (x, a, self.zf(abs(a)) - below)]
            quad = [(px + self.ox, py + self.oy, pz) for px, py, pz in quad]
            if sx < 0:
                quad.reverse()
            part.face(quad, mat)

    def eave_lines(self, step=0.22):
        xs = np.arange(-self.xe + 0.15, self.xe - 0.15 + 1e-6, step)
        return [([(x, sy * self.ye) for x in xs], Vector((0, sy, 0))) for sy in (-1, 1)]
