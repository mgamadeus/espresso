"""Ray marches a porcelain cup filled with crema; writes the motif as PNG layers with transparency (cup + own shadow)."""
import sys
import numpy as np
from scipy.ndimage import map_coordinates, distance_transform_edt, gaussian_filter
from crema import crema, smooth, N
F = np.float32
def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
def dot(a, b): return (a * b).sum(-1)

class Cup:
    """`wall`: half profile from the foot to the rim (radius, height); `thick`; `handle`: centre line in the plane z = 0."""
    G, SPAN = 700, 2.6
    def __init__(self, wall, thick, handle, handle_radius, flat, level, angle=0.):
        self.thick, self.hr, self.flat, self.level, self.angle = thick, handle_radius, flat, level, angle
        self.wall, self.handle = self.table(wall), self.table(handle)
        w = np.array(wall); self.inner = float(np.interp(level, w[w[:, 1].argsort()][:, 1], w[w[:, 1].argsort()][:, 0])) - thick
    def table(self, points):   # distance to a smooth curve through the points, on a grid
        p = np.array(points, F); t = np.linspace(0, len(p) - 1, 260); i = np.clip(t.astype(int), 0, len(p) - 2); f = (t - i)[:, None]
        q = lambda k: p[np.clip(k, 0, len(p) - 1)]
        c = .5 * (2 * q(i) + (q(i + 1) - q(i - 1)) * f + (2 * q(i - 1) - 5 * q(i) + 4 * q(i + 1) - q(i + 2)) * f ** 2 + (3 * q(i) - q(i - 1) - 3 * q(i + 1) + q(i + 2)) * f ** 3)
        axis = np.linspace(-.6, self.SPAN - .6, self.G, dtype=F); gx, gy = np.meshgrid(axis, axis); d = np.full(gx.shape, 9, F)
        for a, b in zip(c[:-1], c[1:]):
            e = b - a; h = np.clip(((gx - a[0]) * e[0] + (gy - a[1]) * e[1]) / max(float(e @ e), 1e-9), 0, 1); np.minimum(d, np.hypot(gx - a[0] - e[0] * h, gy - a[1] - e[1] * h), out=d)
        return d
    def look(self, table, u, v):
        k = (self.G - 1) / self.SPAN; over = np.hypot(np.maximum(np.abs(u - .7) - 1.29, 0), np.maximum(np.abs(v - .7) - 1.29, 0))
        return map_coordinates(table, [(v + .6) * k, (u + .6) * k], order=1, mode='nearest') + over
    def __call__(self, p):
        c, s = np.cos(self.angle), np.sin(self.angle); x, z = p[..., 0] * c + p[..., 2] * s, -p[..., 0] * s + p[..., 2] * c; y = p[..., 1]
        body = self.look(self.wall, np.hypot(x, z), y) - self.thick
        h = np.hypot(self.look(self.handle, x, y), z / self.flat) * min(self.flat, 1.) - self.hr; k = .07; m = np.clip(.5 + .5 * (body - h) / k, 0, 1)
        return (body * (1 - m) + h * m - k * m * (1 - m)).astype(F)
    def normal(self, p):
        e = .004; g = [self(p + e * np.eye(3, dtype=F)[i]) - self(p - e * np.eye(3, dtype=F)[i]) for i in range(3)]; return unit(np.stack(g, -1))

KEY = unit(np.array([-.55, .95, -.42], F))
def room(d):   # what the glaze mirrors: a soft box above left, a strip right, a warm floor
    up = d[..., 1]; base = .34 + .42 * smooth(-.2, 1, up); a, b = dot(d, unit(np.array([-.62, .74, -.28], F))), d[..., 0] - .25 * d[..., 2]
    return base + 2.6 * smooth(.90, .945, a) + .7 * smooth(.72, .86, b) * smooth(.05, .4, up)

def render(name, kind, seed, cup, colour, camera, target, focal, size=1400, spin=0., gloss=1.):
    albedo, height = crema(kind, seed); cup.level_radius = cup.inner
    eye = np.array(camera, F); ahead = unit(np.array(target, F) - eye); right = unit(np.cross(ahead, np.array([0, 0, -1], F) if abs(ahead[1]) > .98 else np.array([0, 1, 0], F))); up = np.cross(right, ahead)
    axis = ((np.arange(size, dtype=F) + .5) / size * 2 - 1) / focal; u, v = np.meshgrid(axis, -axis)
    d = unit(ahead + u[..., None] * right + v[..., None] * up).reshape(-1, 3).astype(F); count = len(d)
    t = np.full(count, np.linalg.norm(eye) - 2.4, F); alive = np.arange(count); hit = np.zeros(count, bool); near = np.full(count, 9, F)
    for _ in range(90):
        s = cup(eye + d[alive] * t[alive, None]); np.minimum.at(near, alive, s / t[alive]); t[alive] += s * .9
        done = s < .0012; hit[alive[done]] = True; alive = alive[~done & (t[alive] < np.linalg.norm(eye) + 3)]
        if not len(alive): break
    plane = (cup.level - eye[1]) / np.minimum(d[:, 1], -1e-6); q = eye + d * plane[:, None]; rq = np.hypot(q[:, 0], q[:, 2])
    wet = (rq < cup.inner + cup.thick) & (plane < np.where(hit, t, 1e9)); solid = hit & ~wet
    rgb, alpha = np.zeros((count, 3), F), (hit | wet).astype(F); half = lambda p, light, n: march(cup, p + n * .012, light)
    # porcelain
    i = np.flatnonzero(solid); p = eye + d[i] * t[i, None]; n = cup.normal(p); lit = np.clip(dot(n, KEY), 0, 1) * half(p, KEY, n)
    ao = np.ones(len(i), F)
    for k in (.05, .12, .24, .4): ao -= .75 * np.clip(k - cup(p + n * k), 0, 1)
    inside = (np.hypot(p[:, 0], p[:, 2]) < cup.inner + cup.thick * 1.05) & (p[:, 1] > cup.level - .02); warm = np.exp(-np.maximum(p[:, 1] - cup.level, 0) / .13) * inside
    base = np.array(colour(p, n, inside), F) if callable(colour) else np.broadcast_to(np.array(colour, F), p.shape)
    sky = .5 + .5 * n[:, 1]; light = (.86 * lit + .30 * sky + .06)[:, None] * np.clip(ao, .25, 1)[:, None]
    m = d[i] - 2 * dot(d[i], n)[:, None] * n; fresnel = .045 + .955 * (1 - np.clip(-dot(d[i], n), 0, 1)) ** 5
    rgb[i] = base * light * (1 - .55 * warm[:, None] * np.array([.35, .62, .9], F)) + (room(m) * fresnel * gloss * np.clip(ao, .3, 1))[:, None]
    # crema
    j = np.flatnonzero(wet); c, s = np.cos(spin), np.sin(spin); x, z = q[j, 0] / cup.inner, -q[j, 2] / cup.inner; edge = cup.inner - rq[j]
    a, b = (x * c - z * s) * .985, (x * s + z * c) * .985; at = [(1 - b) * N / 2 - .5, (a + 1) * N / 2 - .5]; at = [np.clip(k, 0, N - 1) for k in at]
    skin = np.stack([map_coordinates(albedo[..., k], at, order=1) for k in range(3)], -1); gy, gx = np.gradient(height); gx, gy = (map_coordinates(g, at, order=1) for g in (gx, gy))
    meniscus = .9 * np.exp(-np.maximum(edge, 0) / .02); radial = q[j][:, [0, 2]] / np.maximum(rq[j], 1e-6)[:, None]; ex, ez = gx * c - gy * s, gx * s + gy * c
    n = unit(np.stack([-ex * .30 - radial[:, 0] * meniscus, np.ones(len(j), F), -ez * .30 - radial[:, 1] * meniscus], -1)); q[j, 1] = cup.level
    shadow = half(q[j], KEY, np.array([0, 1, 0], F)); wall = 1 - .50 * np.exp(-np.maximum(edge, 0) / .10) - .16 * np.exp(-np.maximum(edge, 0) / .32)
    lit = np.clip(dot(n, KEY), 0, 1) / KEY[1]; m = d[j] - 2 * dot(d[j], n)[:, None] * n; fresnel = .03 + .97 * (1 - np.clip(-dot(d[j], n), 0, 1)) ** 5
    h = unit(KEY - d[j]); sheen = .07 * np.clip(dot(n, h), 0, 1) ** 26 + .55 * np.clip(dot(n, h), 0, 1) ** 240
    rgb[j] = skin * ((.92 * lit * (.35 + .65 * shadow) + .26) * wall)[:, None] + ((room(m) * fresnel * .30 + sheen * shadow * .55) * wall)[:, None] * np.array([1, .93, .82], F)
    rgb = np.clip(rgb, 0, None); peak = rgb.max(-1, keepdims=True); shoulder = np.where(peak < .75, peak, .75 + .25 * (1 - np.exp(-(peak - .75) / .25)))
    image = np.clip(rgb * shoulder / np.maximum(peak, 1e-6), 0, 1) ** (1 / 2.2)   # the hue stays, only the brightness bends
    return np.dstack([image.reshape(size, size, 3), alpha.reshape(size, size)])

def march(cup, p, light):
    t = np.full(len(p), .02, F); shade = np.ones(len(p), F)
    for _ in range(26): s = cup(p + light * t[:, None]); shade = np.minimum(shade, np.clip(7 * s / t, 0, 1)); t += np.clip(s, .02, .12)
    return shade

def save(image, path, size=1024, fit=None):
    """Scales the motif (premultiplied), centred on `fit` = width of the motif in the 1024 canvas."""
    from PIL import Image
    a = image[..., 3]; ys, xs = np.nonzero(a > .5); cx, cy, span = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2, max(np.ptp(xs), np.ptp(ys))
    k = (span / fit) if fit else image.shape[0] / size; grid = (np.arange(size * 2) + .5) / 2 - size / 2
    if not fit: cx = cy = image.shape[0] / 2
    gx, gy = np.meshgrid(cx + grid * k, cy + grid * k); pre = image.copy(); pre[..., :3] *= a[..., None]
    out = np.stack([map_coordinates(pre[..., c], [gy, gx], order=1, mode='constant') for c in range(4)], -1); out = out.reshape(size, 2, size, 2, 4).mean((1, 3))
    out[..., :3] /= np.maximum(out[..., 3:], 1e-4); Image.fromarray((np.clip(out, 0, 1) * 255 + .5).astype('uint8'), 'RGBA').save(path, optimize=True)

BOWL = [(0, .04), (.34, .04), (.62, .16), (.85, .46), (.96, .82), (1.0, 1.12)]
EAR = [(1.03, .95), (1.22, 1.02), (1.44, .92), (1.45, .66), (1.24, .44), (.93, .40)]
WHITE = (.95, .93, .89)
def two_tone(p, n, inside): return np.where(inside[:, None] | (p[:, 1] > 1.10)[:, None], np.array([.95, .92, .86], F), np.array(GLAZE, F))
GLAZE = (.020, .115, .125)
DRAFTS = {
    # from above, a wide view of the crema with tiger stripes, white porcelain
    'd': dict(kind='tiger', seed=11, cup=(BOWL, .055, EAR, .085, 1.5, .93, -.72), colour=WHITE, camera=(0, 9.0, .001), target=(0, 0, 0), focal=5.2, fit=880),
    # from a slant, dark petrol glaze, the vortex of a fresh shot
    'e': dict(kind='vortex', seed=4, cup=(BOWL, .06, EAR, .085, 1.45, .97, -.42), colour=two_tone, camera=(0, 6.6, 5.2), target=(.12, .72, 0), focal=5.0, fit=880),
    # from above in a black cup: the crema as the iris of a wide-awake eye
    'f': dict(kind='iris', seed=7, cup=(BOWL, .06, EAR, .085, 1.5, .98, .62), colour=(.022, .020, .021), camera=(0, 9.0, .001), target=(0, 0, 0), focal=5.2, fit=880),
}
if __name__ == '__main__':
    key, size = sys.argv[1], int(sys.argv[2]); c = dict(DRAFTS[key]); fit = c.pop('fit'); image = render(key, c.pop('kind'), c.pop('seed'), Cup(*c.pop('cup')), size=size, **c); save(image, f'out/cup-{key}.png', fit=fit)
