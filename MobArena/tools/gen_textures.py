#!/usr/bin/env python3
"""Generates seamless ground textures (albedo + normal map) into assets/textures."""
import pathlib

import numpy as np
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "textures"
N = 512


def noise(rng, octaves=(4, 8, 16, 32, 64, 128)):
    """Seamless value noise in 0..1."""
    out = np.zeros((N, N))
    amp, total = 1.0, 0.0
    for f in octaves:
        g = rng.random((f, f))
        t = np.arange(N) * f / N
        i = t.astype(int)
        s = (t - i) ** 2 * (3 - 2 * (t - i))
        a = g[i % f][:, i % f]
        b = g[i % f][:, (i + 1) % f]
        c = g[(i + 1) % f][:, i % f]
        d = g[(i + 1) % f][:, (i + 1) % f]
        top = a + (b - a) * s[None, :]
        bot = c + (d - c) * s[None, :]
        out += amp * (top + (bot - top) * s[:, None])
        total += amp
        amp *= 0.55
    return out / total


def cobbles(rng, cells=7):
    """Rounded paving stones: returns height and a per-stone random value."""
    step = N / cells
    pts = np.array([[(i + 0.15 + 0.7 * rng.random()) * step, (j + 0.15 + 0.7 * rng.random()) * step]
                    for j in range(cells) for i in range(cells)])
    tone = rng.random(len(pts))
    y, x = np.mgrid[0:N, 0:N].astype(float)
    wobble = (noise(rng, (16, 32)) - 0.5) * 14
    first = np.full((N, N), 1e9)
    second = np.full((N, N), 1e9)
    ident = np.zeros((N, N), int)
    for k, (px, py) in enumerate(pts):
        dx = np.minimum(np.abs(x + wobble - px), N - np.abs(x + wobble - px))
        dy = np.minimum(np.abs(y - wobble - py), N - np.abs(y - wobble - py))
        d = np.hypot(dx, dy)
        closer = d < first
        second = np.where(closer, first, np.minimum(second, d))
        ident = np.where(closer, k, ident)
        first = np.where(closer, d, first)
    edge = np.clip((second - first - 3.0) / 14.0, 0, 1)
    return np.sqrt(edge), tone[ident]


def save(name, rgb, height, strength):
    Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8)).save(OUT / (name + ".png"), optimize=True)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-gx, gy, np.ones_like(gx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(OUT / (name + "_n.png"), optimize=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(7)
    fine = noise(rng, (32, 64, 128, 256))
    broad = noise(rng, (4, 8, 16))

    h, tone = cobbles(rng)
    lum = 0.78 + 0.2 * tone + 0.22 * (fine - 0.5) + 0.12 * (broad - 0.5)
    lum = np.where(h < 0.25, 0.5 + 0.3 * fine, lum)
    save("cobble", np.dstack([lum, lum * 0.98, lum * 0.95]), h + fine * 0.12, 3.0)

    ripple = 0.5 + 0.5 * np.sin((np.mgrid[0:N, 0:N][0] / N * 9 + broad * 3.5) * 2 * np.pi)
    lum = 0.86 + 0.08 * ripple + 0.2 * (fine - 0.5) + 0.14 * (broad - 0.5)
    save("sand", np.dstack([lum, lum * 0.97, lum * 0.92]), ripple * 0.3 + fine * 0.25, 2.5)

    blades = noise(rng, (64, 128, 256))
    lum = 0.8 + 0.55 * (blades - 0.5) + 0.3 * (broad - 0.5)
    warm = noise(rng, (4, 8))
    save("grass", np.dstack([lum * (0.9 + 0.25 * warm), lum, lum * (0.85 - 0.1 * warm)]), blades, 2.0)
    print("textures written to", OUT)


if __name__ == "__main__":
    main()
