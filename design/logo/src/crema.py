"""Procedural espresso crema: colours and a height map on the square [-1, 1]^2. Marbling = noise carried along by a flow."""
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
N = 2048

def noise(seed, beta, low, high=1e9, n=N):
    rng = np.random.default_rng(seed); k = np.hypot(np.fft.fftfreq(n)[:, None], np.fft.rfftfreq(n)[None]) * n
    amplitude = np.where((k >= low) & (k <= high), np.maximum(k, 1) ** -beta, 0)
    f = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((n, n))) * amplitude, s=(n, n)); f -= f.mean(); return (f / f.std()).astype(np.float32)
def sample(field, x, y): return map_coordinates(field, [(y + 1) * N / 2 - .5, (x + 1) * N / 2 - .5], order=1, mode='grid-wrap')
def smooth(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def equalise(v, mask):
    q = np.quantile(v[mask], np.linspace(0, 1, 256)); return np.interp(v, q, np.linspace(0, 1, 256)).astype(np.float32)
AXIS = (np.arange(N, dtype=np.float32) + .5) / N * 2 - 1
X, Y = np.meshgrid(AXIS, AXIS); R = np.hypot(X, Y); T = np.arctan2(Y, X)

def flow(seed, swirl, turbulence, scale, steps=70):
    psi = noise(seed, 1.6, scale, scale * 7); vy, vx = np.gradient(psi); norm = np.hypot(vx, vy).std()
    vx, vy = vy / norm * turbulence, -vx / norm * turbulence
    x, y = X.copy(), Y.copy()
    for _ in range(steps):
        r2 = x * x + y * y; w = swirl * np.exp(-r2 * 2.2) + swirl * .22
        x, y = x - (sample(vx, x, y) - y * w) / steps, y - (sample(vy, x, y) + x * w) / steps
    return x, y

RAMP = np.array([(0, 0x2A, 0x0F, 0x05), (.10, 0x4A, 0x1E, 0x0A), (.26, 0x7E, 0x3A, 0x12), (.45, 0xB0, 0x62, 0x20), (.64, 0xD0, 0x88, 0x38), (.82, 0xE8, 0xB4, 0x66), (1, 0xFC, 0xE0, 0xA4)], np.float32)
def ramp(v): return np.stack([np.interp(v, RAMP[:, 0], RAMP[:, i] / 255) for i in (1, 2, 3)], -1).astype(np.float32) ** 2.2

def bubbles(rng, albedo, height, groups):
    for count, small, large, inner, outer in groups:
        for _ in range(count):
            radius = small * (large / small) ** rng.random() ** 1.6; r = np.sqrt(rng.uniform(inner ** 2, outer ** 2)); a = rng.uniform(0, 6.283)
            cx, cy = (r * np.cos(a) + 1) * N / 2, (r * np.sin(a) + 1) * N / 2; m = int(radius * 1.35) + 2
            x0, y0 = int(cx) - m, int(cy) - m
            if x0 < 0 or y0 < 0 or x0 + 2 * m >= N or y0 + 2 * m >= N: continue
            yy, xx = np.mgrid[y0:y0 + 2 * m, x0:x0 + 2 * m]; dx, dy = (xx - cx) / radius, (yy - cy) / radius; d = np.hypot(dx, dy)
            soft = 1.2 / radius; inside = 1 - smooth(1 - soft, 1 + soft, d); ring = np.exp(-((d - .96) / (.10 + soft * .5)) ** 2)
            patch = albedo[y0:y0 + 2 * m, x0:x0 + 2 * m]; light = np.clip(-(dx + dy) * .7, -1, 1)
            patch *= (1 - .55 * ring * smooth(-.5, .9, -light) - .16 * inside)[..., None]
            glow = inside * smooth(.35, 1, d) * smooth(.1, 1, light) * .5 + np.exp(-(((dx + .38) ** 2 + (dy + .42) ** 2) / .022)) * .95 * inside
            patch += glow[..., None] * np.array([1, .86, .6], np.float32) * .75
            height[y0:y0 + 2 * m, x0:x0 + 2 * m] += inside * np.sqrt(np.clip(1 - d * d, 0, 1)) * radius * .25

def crema(kind, seed=3):
    rng = np.random.default_rng(seed); disc = R < .985
    conf = {'tiger': (1.5, .15, 3), 'vortex': (7.5, .24, 2), 'iris': (.42, .013, 3)}[kind]
    x, y = flow(seed, *conf); r, t = np.hypot(x, y), np.arctan2(y, x)
    broad, fine, thread = sample(noise(seed + 1, 1.7, 2, 40), x, y), sample(noise(seed + 2, 1.1, 14, 220), x, y), sample(noise(seed + 3, .5, 70, 700), x, y)
    if kind == 'tiger':
        stripes = np.sin(r * 23 + broad * 1.7 + 1.5 * np.sin(t * 2 + 1)); flecks = smooth(.9, 2.1, sample(noise(seed + 5, .7, 22, 120), x * .55 + .2 * r, y * 1.0))
        v = .75 * broad + .50 * stripes + .40 * fine + .22 * thread - 1.3 * flecks
        v = equalise(v, disc) ** .85; tone = .12 + .84 * v + .10 * np.exp(-(R / .45) ** 2)
        tone -= .20 * smooth(.62, 1.0, R + .05 * broad)
    elif kind == 'vortex':
        arms = np.sin(2 * t + 5.5 * r + broad * 1.3); threads = np.sin(r * 34 + 3 * t + broad * 4 + fine * 1.6)
        v = .85 * arms + .42 * broad + .34 * threads + .32 * fine + .18 * thread
        v = equalise(v, disc); tone = .05 + .90 * v ** 1.02
        tone = tone + .30 * np.exp(-(R / .20) ** 2) - .24 * smooth(.60, 1.0, R + .05 * broad)
    else:
        # the crema runs outwards like the fibres of an iris; in the middle the dark coffee shows
        rr = np.hypot(x, y); u = t / np.pi
        fibre = sample(noise(seed + 6, .75, 9, 170), u * 2 + .035 * broad, rr * .42 + .02 * fine); long = sample(noise(seed + 7, 1.0, 5, 40), u * 2 + .02 * broad, rr * .20)
        v = equalise(.75 * fibre + .55 * long + .30 * fine + .30 * broad + .15 * thread, disc)
        tone = .16 + .72 * v ** .95; tone += .26 * np.exp(-((rr - .34 - .03 * long) / .075) ** 2) + .05 * np.exp(-((rr - .62) / .2) ** 2)
        tone -= .34 * smooth(.70, 1.0, rr + .03 * long)
        pupil = 1 - smooth(-.022, .022, rr - .215 - .008 * long - .009 * fibre)
        tone = tone * (1 - pupil) + pupil * (.02 + .05 * smooth(-1, 2, broad)); tone -= .30 * np.exp(-((rr - .240) / .022) ** 2) * (1 - pupil)
    # foam: the finest threads melt into each other
    tone = .55 * gaussian_filter(tone, 1.4) + .45 * gaussian_filter(tone, 4.5)
    tone = np.clip(tone, 0, 1); albedo = ramp(tone)
    grain = gaussian_filter(noise(seed + 9, .15, 200), .8); grain /= grain.std(); albedo *= np.exp(.075 * grain)[..., None]
    if kind == 'iris': albedo += (.85 * np.exp(-(((X + .075) / .034) ** 2 + ((Y + .080) / .026) ** 2) ** 1.6))[..., None] * np.array([1, .90, .72], np.float32)
    height = (gaussian_filter(tone, 3) * 9 + grain * .20 * smooth(.02, .30, tone) + gaussian_filter(noise(seed + 8, .6, 40, 400), 1) * .5 * smooth(.02, .30, tone)).astype(np.float32)
    bubbles(rng, albedo, height, [(2600, 1.6, 4.5, .25 if kind == 'iris' else .0, .97), (700, 3, 9, .55, .975), (150, 7, 19, .80, .965), (26, 14, 30, .84, .95)] + ([(260, 2, 8, .24, .31), (34, 6, 12, .23, .27)] if kind == 'iris' else []))
    return np.clip(albedo, 0, 1.4).astype(np.float32), height

if __name__ == '__main__':
    import sys
    from PIL import Image
    a, h = crema(sys.argv[1]); gy, gx = np.gradient(h); shade = 1 - .10 * (gx + gy); img = np.clip(a * shade[..., None], 0, 1) ** (1 / 2.2); img[R > .985] = 1
    Image.fromarray((img * 255).astype('uint8')).resize((900, 900), 1).save(sys.argv[2])
