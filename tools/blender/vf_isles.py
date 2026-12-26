"""The islands out on the open sea (two for every biome), rendered with the bay's own terrain, water and light, so their
shallows melt into the deep water around them.

  blender -b --factory-startup --python tools/blender/vf_isles.py -- [River Ocean ...] [--quick]

Output, for each island <biome>_<a|b> in assets/vf/isles/: .png (the island and its shallows, clear where the water is deep),
_top.png (only what stands out of the water: drawn over a boat that sails behind it) and _mask.png (a quarter of the size: red =
water, green = depth, alpha 0 = land, like the scenes' masks).
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402

import vf_kit as K  # noqa: E402
import vf_shop as SH  # noqa: E402
import vf_topdown as T  # noqa: E402
import vf_vendor as V  # noqa: E402
from vf_biomes import crystal, mushroom  # noqa: E402
from vf_kit import cone, cyl, ico, toon, torus  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "vf", "isles")
UNIT = 54.912                    # scene px per unit where the boat floats: islands are drawn at the boats' size
SIZES = {"a": (1000, 860), "b": (680, 600)}
RADIUS = {"a": 3.1, "b": 1.5}
SHELF = {"a": 4.2, "b": 3.0}     # how far out the shallows reach
SURVIVAL = os.path.join(V.DL, "x_kenney_survival", "Models", "GLB format")
F, N, PI, WC, SP = V.FOREST, V.NATURE, V.PIRATE, V.WATERCRAFT, V.SPACE
WHICH = ["a", 0.0]


def isle_height(x, y, P, o):
    """a hump in deep water: a gentle beach, then a slope down to the sea bed"""
    kind, sd = WHICH
    root = math.sqrt if o is T.Num else (lambda v: T.E._op("SQRT", v))
    d = root(x * x + y * y * 1.25 + 0.01)
    a = RADIUS[kind] - d + 0.55 * o.S(1.1 * x + sd) * o.S(0.9 * y + 2.0 * sd) + 0.25 * o.S(2.3 * x - 1.7 * y + sd)
    return o.MAX(o.MAX(a, 0.0) * 0.34 - o.MAX(-a, 0.0) * (P["deep"] / SHELF[kind]), -P["deep"])


def put(name, folder, size, x, y, rot=0.0, z=None, tint=None, hsv=None, tilt=None):
    """one model, its longest side `size` units, standing on the ground (or at height z)"""
    ob = V.place(name, (0, 0, 0), 1.0, rot_z=0.0, folder=folder, tint=tint, hsv=hsv)
    bpy.context.view_layer.update()
    k = size / max(ob.dimensions)
    ob.scale = [v * k for v in ob.scale]
    ob.rotation_euler = [math.radians(v) for v in (tilt or (0, 0))] + [math.radians(rot)]
    ob.location = (0, 0, 0)
    bpy.context.view_layer.update()
    box = [ob.matrix_world @ Vector(c) for c in ob.bound_box]        # (some models stand beside their own origin)
    cx, cy = ((min(q[i] for q in box) + max(q[i] for q in box)) / 2 for i in (0, 1))
    ob.location = (x - cx, y - cy, (T.H(x, y, WHICH_P[0]) if z is None else z) - min(q.z for q in box))
    return [ob]


def puff(p, r):
    """a small round cloud"""
    out = []
    for k in range(3):
        c = ico(loc=(p[0] + (k - 1) * 0.55, p[1] + r.uniform(-0.2, 0.2), -0.1), scale=(r.uniform(0.5, 0.75), r.uniform(0.45, 0.6), r.uniform(0.3, 0.45)), sub=3, mat=toon("#ffffff", shade=0.9), smooth=True)
        c["no_outline"] = True
        out.append(c)
    return out


WHICH_P = [None]


def around(n, r0, r1, fn, rnd, a0=0.0, a1=360.0):
    out = []
    for i in range(n):
        a = math.radians(rnd.uniform(a0, a1))
        r = rnd.uniform(r0, r1)
        x, y = math.cos(a) * r, math.sin(a) * r * 0.85
        out += fn((x, y, T.H(x, y, WHICH_P[0])), rnd)
    return out


def glowing(p, s, col):
    v = ico(loc=p, scale=s, sub=2, mat=toon(col, flat_glow=True), smooth=True)
    v["no_outline"] = True
    return v


def dress(name, kind, P, rnd):
    big = kind == "a"
    parts = []
    grass = T.kn(T.GRASS, 0.9, F)
    bush = T.kn(T.BUSHES, 0.6, F)
    boulder = T.kn(T.BOULDERS, 0.7, F)
    if name == "River":
        if big:                     # somebody's camp. Nobody has ever seen them
            parts += put("tent_smallOpen", N, 2.1, -0.7, 0.9, 200)
            parts += put("campfire_logs", N, 0.9, 0.7, -0.5)
            parts += [glowing((0.7, -0.5, T.H(0.7, -0.5, P) + 0.25), (0.16, 0.16, 0.3), "#ff9a3c")]
            parts += put("log", N, 1.0, 1.7, 0.1, 70)
            parts += put("Tree_1_A", F, 3.0, 1.5, 1.7) + put("Tree_4_B", F, 3.4, -2.0, 1.7) + put("Tree_3_A", F, 2.4, 2.4, 0.9)
            parts += put("canoe", N, 2.2, -1.7, -2.5, 75)
            parts += around(12, 1.2, 2.9, grass, rnd) + around(4, 1.6, 2.5, bush, rnd, 20, 160)
            parts += around(6, 1.0, 2.6, T.kn(["flower_redA", "flower_yellowA", "flower_purpleB"], 3.0), rnd)
        else:
            parts += put("Tree_4_A", F, 2.6, 0.2, 0.5) + put("Rock_3_G", F, 1.3, -0.8, 0.1) + put("sign", N, 0.9, 0.8, -0.4, 200)
            parts += around(6, 0.6, 1.4, grass, rnd)
            parts += [V.place("gull_standing", (-0.8, 0.1, T.H(-0.8, 0.1, P) + 0.75), 0.015, rot_z=math.radians(200), folder=V.GLB)]
        parts += around(8, RADIUS[kind] + 0.5, RADIUS[kind] + 1.4, T.kn(T.GRASS, 1.3, F, hsv=(0.5, 0.8, 0.9)), rnd)
    elif name == "Ocean":
        if big:                     # treasure island, already dug up
            parts += put("palm-detailed-bend", PI, 3.8, -1.4, 0.9, 30) + put("palm-detailed-straight", PI, 3.4, 1.5, 1.4) + put("palm-bend", PI, 2.8, -2.2, 0.2, 200)
            parts += put("hole", PI, 1.2, 0.3, -0.4) + put("tool-shovel", PI, 1.1, 1.2, -0.3, 20) + put("chest", PI, 0.95, -0.7, -0.9, 200)
            parts += put("flag-pirate", PI, 2.4, 0.3, 1.3) + put("barrel", PI, 0.7, 2.2, 0.2)
            parts += around(8, 1.2, 2.6, grass, rnd, 20, 160)
        else:                       # she didn't make it
            parts += put("ship-wreck", PI, 3.9, 0.1, 0.3, 35, z=-0.35)
            parts += put("rocks-a", PI, 1.4, -1.5, -0.5) + put("crate", PI, 0.6, 1.2, -1.0, 20)
        cols = ["#ffb3c7", "#c9a3ff", "#ffd27a", "#7fd6ff", "#ff8a7a"]
        parts += around(6, RADIUS[kind] + 1.2, RADIUS[kind] + 2.4, lambda p, r: T.coral(p, r.uniform(0.5, 0.9), cols, r), rnd)
    elif name == "Volcanic":
        dark = (0.5, 0.55, 0.45)
        if big:                     # a volcano, for beginners
            z = T.H(0, 0.5, P)
            parts += [cone(loc=(0, 0.5, z + 1.0), r1=2.1, r2=0.7, depth=2.3, verts=14, mat=toon("#4a3032"), smooth=False)]
            parts += [torus(loc=(0, 0.5, z + 2.12), R=0.68, r=0.17, mat=toon("#2e2022"))]
            lava = cyl(loc=(0, 0.5, z + 2.14), r=0.62, depth=0.08, mat=toon("#ffb13c", flat_glow=True), verts=20)
            lava["no_outline"] = True
            parts += [lava]
            for a, l in ((-100, 1.5), (-60, 1.0), (-140, 0.9)):
                for i in range(int(l * 6)):
                    d = 0.72 + i * 0.16
                    q = (math.cos(math.radians(a)) * d, 0.5 + math.sin(math.radians(a)) * d, z + 2.2 - (d - 0.7) * 1.62)
                    parts += [glowing(q, (0.17, 0.17, 0.12), "#ff8a2a")]
            parts += around(5, 2.0, 2.8, T.kn(T.BARE, 0.6, F, tint="#2a2024"), rnd)
        else:                       # he has been here longer than the lava
            parts += put("statue_head", N, 2.9, 0.0, 0.3, 200, tint="#8a7a78")
        parts += around(6, RADIUS[kind] * 0.8, RADIUS[kind] + 0.4, T.kn(T.ROCKS, 0.7 if big else 0.4, F, hsv=dark), rnd)
    elif name == "Sky":
        blossom = (0.13, 0.8, 1.7)
        if big:
            parts += put("Tree_1_B", F, 3.6, -0.5, 1.1, hsv=blossom) + put("Tree_3_A", F, 2.5, 1.7, 1.0, hsv=blossom) + put("Tree_1_C", F, 2.5, -2.1, 0.5, hsv=blossom)
            parts += put("bed", N, 1.5, 0.7, -0.7, 200)      # the best nap there is
            parts += around(10, 1.0, 2.8, grass, rnd) + around(6, 1.0, 2.6, T.kn(["flower_purpleA", "flower_yellowC"], 3.0), rnd)
        else:                       # parked on a cloud
            parts += put("boat-row-small", WC, 2.4, 0.2, 0.3, 65, tilt=(0, 8)) + put("sign", N, 0.8, 1.2, -0.4, 200)
        for i in range(12 if big else 8):
            a = math.tau * i / (12 if big else 8)
            r = RADIUS[kind] + rnd.uniform(0.3, 0.7)
            parts += puff((math.cos(a) * r, math.sin(a) * r * 0.88), rnd)
    elif name == "Space":
        moon = (0.75, 0.6, 0.8)
        if big:                     # a small step, then a long wait
            parts += put("craft_speederA", SP, 3.0, -1.0, 0.7, 30, tilt=(12, -8)) + put("astronautA", SP, 1.2, 1.0, -1.0, 20)
            parts += put("flag", PI, 2.2, 1.9, 0.4) + put("crater", SP, 1.7, 0.9, 1.6, tint="#5a4a6e")
            parts += around(5, 2.3, 2.9, T.kn(T.ROCKS, 0.5, F, hsv=moon), rnd)
        else:
            parts += put("meteor_detailed", SP, 1.9, -0.3, 0.3, tint="#7a6a96") + put("alien", SP, 1.0, 1.0, -0.8, 20)
        parts += around(7, RADIUS[kind] * 0.8, RADIUS[kind] + 1.6, lambda p, r: [crystal(p, r.uniform(0.5, 1.3), r.choice(["#c9b3ff", "#7dd6ff", "#ff9cf0"]))], rnd)
    elif name == "Alien":
        cols = ["#7dffcf", "#c77dff", "#5ff2ff", "#b8ff6a"]
        if big:
            for x, y, s, c in ((-1.2, 1.0, 0.95, "#c77dff"), (1.3, 1.4, 0.8, "#7dff9a"), (0.2, 0.3, 0.5, "#c77dff"), (-2.2, 0.0, 0.5, "#7dff9a")):
                parts += mushroom((x, y, T.H(x, y, P)), s, cap=c)
            parts += put("alien", SP, 1.2, 0.8, -1.2, 10) + put("desk_computer", SP, 1.2, 1.9, -0.5, 200)
        else:
            parts += put("statue_ring", N, 2.6, 0, 0.2, 90, tint="#6a5aa0")
        parts += around(8, RADIUS[kind] * 0.7, RADIUS[kind] + 1.6, lambda p, r: [crystal(p, r.uniform(0.5, 1.3), r.choice(cols))], rnd)
    else:                           # the Abyss
        cols = ["#5ff2ff", "#c77dff", "#9fffd0"]
        deep = (0.62, 0.55, 0.5)
        if big:                     # still sailing, if you ask the crew
            parts += put("ship-ghost", PI, 5.4, 0.0, 0.5, 40, z=-0.5, tilt=(0, 12))
            parts += put("chest", PI, 0.9, 1.6, -1.2, 200)
        else:
            parts += put("statue_obelisk", N, 2.6, 0, 0.2, tint="#3a4a6a")
        parts += around(8 if big else 5, RADIUS[kind] * 0.8, RADIUS[kind] + 0.3, T.kn(T.ROCKS, 0.8 if big else 0.45, F, hsv=deep), rnd)
        parts += around(10, RADIUS[kind] + 0.4, RADIUS[kind] + 2.0, lambda p, r: T.weed(p, r.uniform(0.7, 1.3), r.choice(cols)), rnd)
        parts += around(8, RADIUS[kind], RADIUS[kind] + 2.2, lambda p, r: [glowing((p[0], p[1], p[2] + 0.3), 0.08, r.choice(cols))], rnd)
    if name in ("River", "Ocean", "Abyss"):
        parts += around(5, RADIUS[kind] + 0.3, RADIUS[kind] + 1.8, boulder, rnd)
    return parts


def pixels(path):
    im = bpy.data.images.load(path)
    w, h = im.size
    px = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    return px


def save(px, path):
    h, w = px.shape[:2]
    img = bpy.data.images.new("out", w, h, alpha=True)
    img.pixels = px.ravel().tolist()
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def render_isle(name, kind, quick):
    P = T.BIOMES[name]
    w, h = SIZES[kind]
    WHICH[:] = [kind, 1.0 + len(name) * 0.7 + (3.0 if kind == "b" else 0.0)]
    WHICH_P[0] = P
    K.clear_scene()
    V.clear_library()
    K.SOFT[0] = True
    K.FOG.update({"color": None, "amount": 0.0})
    K.setup_render(w, h, samples=8 if quick else 48, transparent=False)
    K.setup_world(P["ambient"], 1.0, sky=[(0, P["water"][1]), (1, P["water"][1])])
    s = K.sun(P["sun"], 1.0)
    s.data.angle = math.radians(7)
    bpy.context.scene.eevee.use_shadows = True
    cam = K.make_camera(T.CAM_ROT, ortho=True)
    cam.data.ortho_scale = w / UNIT
    R = cam.rotation_euler.to_matrix()
    cam.location = R @ Vector((0, 0, 60)) + R @ Vector((0, 0.9 if kind == "a" else 0.7, 0))      # a little above the middle: trees are tall
    rnd = random.Random(len(name) * 10 + ord(kind))
    parts = [T.terrain(P, rnd)] + dress(name, kind, P, rnd)
    parts.append(T.water(P))
    K.outline_all(parts, 0.04)
    path = os.path.join(OUT, "%s_%s.png" % (name.lower(), kind))
    K.render(path)
    sc = bpy.context.scene
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    sc.eevee.taa_render_samples = 8
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.name.startswith("Plane"):
            bpy.data.objects.remove(o)
        elif o.type == "MESH":
            o.is_holdout = True
    T.water(P, mask=True)
    mask_path = path[:-4] + "_mask.png"
    K.render(mask_path)
    K.SOFT[0] = False
    im, m = pixels(path), pixels(mask_path)
    wet = m[..., 3]
    depth = np.where(wet > 0.01, m[..., 1], 0.0)
    lin = np.where(depth <= 0.04045, depth / 12.92, ((depth + 0.055) / 1.055) ** 2.4)      # (the picture holds sRGB: shade the edge by real depth)
    k = np.clip((lin - 0.45) / 0.45, 0, 1)
    k = k * k * (3 - 2 * k)
    top = im.copy()
    top[..., 3] = 1.0 - wet
    im[..., 3] = 1.0 - wet * k
    for q in (top, im):
        q[q[..., 3] < 0.004] = 0.0            # (nothing hiding in the clear part: smaller files)
    save(top, path[:-4] + "_top.png")
    save(im, path)
    hh, ww = m.shape[0] // 4 * 4, m.shape[1] // 4 * 4
    small = m[:hh, :ww].reshape(hh // 4, 4, ww // 4, 4, 4).mean(axis=(1, 3))
    save(small, mask_path)
    land = float((wet < 0.5).mean())
    print("isle %s %s: %dx%d, edge alpha %.3f, land %.2f" % (name, kind, w, h, max(im[0, :, 3].max(), im[-1, :, 3].max(), im[:, 0, 3].max(), im[:, -1, 3].max()), land), flush=True)


T.height = isle_height
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
names = [a for a in args if a in T.BIOMES] or list(T.BIOMES)
os.makedirs(OUT, exist_ok=True)
for nm in names:
    for kd in ("a", "b"):
        render_isle(nm, kd, "--quick" in args)
