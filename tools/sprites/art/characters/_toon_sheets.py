"""Hojas de los personajes (modelo en ``_toon.py``) para el juego: una por conjunto y forma, en índices de color.

Cada PNG es de un canal: el valor de un pixel es la posición de su color en la paleta del aspecto (0 = transparente). Los
primeros índices son los de ``_toon.SLOTS`` y siguen los colores de las sillas (iguales para todos). Desde la raíz:

    python3 tools/sprites/art/characters/_toon_sheets.py [--only TEXTO] [--kind POSE]

``export_game.py`` llama a ``section`` para escribir la parte ``characters`` de ``data/sprites.json``.
"""

import argparse
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))
FURNITURE = os.path.join(HERE, "..", "furniture")
OUT = os.path.join(ROOT, "assets", "sprites", "characters")
sys.path.insert(0, HERE)

import _toon as toon  # noqa: E402

WRAP = 27  # cuadros por renglón: la hoja sigue en otras 4 filas (así no pasa de 8192 px de ancho)
PORTRAIT = 124  # lado de la foto de carné
# Mueble del juego -> silla de art/furniture.
CHAIRS = {"basic_chair": "chair_basic", "ergonomic_chair": "chair_ergonomic", "mesh_chair": "chair_mesh",
          "manager_chair": "chair_manager", "executive_chair": "chair_executive", "visitor_chair": "chair_visitor",
          "stool": "chair_stool"}
CHAIR_SHIFT = 16  # el centro de la casilla está 16 px (de 128) más arriba en el lienzo de la silla
CHAIR_BIAS = 8.0 / 64.0  # lo que la silla tiene que estar más cerca para tapar a la persona
DEPTH_SCALE, DEPTH_OFFSET = 10000.0, 1.0  # de <silla>_depth.png, ver furniture/_chair_kit.py


def all_poses():
    """[(pose del juego, cuadros)] en el orden de la hoja."""
    out = list(toon.POSES)
    for item in CHAIRS:
        out += [("%s_%s" % (kind, item), count) for kind, count in toon.POSES if kind in ("sit", "type")]
    return out


def columns(poses):
    table, column = {}, 0
    for name, count in poses:
        table[name] = {"column": column, "frames": count}
        column += count
    return table, column


def _load_chair(base, rotation):
    path = os.path.join(FURNITURE, base, "%s_r%d" % (base, rotation))
    rgba = np.array(Image.open(path + ".png").convert("RGBA"))
    raw = np.array(Image.open(path + "_depth.png"), dtype=float)
    depth = np.where((raw > 0) & (rgba[..., 3] > 0), raw / DEPTH_SCALE - DEPTH_OFFSET, -1e9)
    moved, moved_depth = np.zeros_like(rgba), np.full(depth.shape, -1e9)
    moved[CHAIR_SHIFT:], moved_depth[CHAIR_SHIFT:] = rgba[:-CHAIR_SHIFT], depth[:-CHAIR_SHIFT]
    top = toon.TALL - 2 * rgba.shape[0]  # el cuadro sigue más arriba que el lienzo de la silla

    def fit(a, empty):
        return np.pad(a.repeat(2, 0).repeat(2, 1), [(top, 0)] + [(0, 0)] * (a.ndim - 1), constant_values=empty)
    return fit(moved, 0), fit(moved_depth, -1e9)


def chairs():
    """Sillas en índices: ({(mueble, rotación): (índices, profundidad)}, colores en hex)."""
    loaded = {(item, r): _load_chair(base, r) for item, base in CHAIRS.items() for r in range(4)}
    colors = sorted({tuple(int(v) for v in c) for rgba, _d in loaded.values() for c in np.unique(rgba[rgba[..., 3] > 0][:, :3], axis=0)})
    first = len(toon.SLOTS)
    if first + len(colors) > 256:
        raise SystemExit("personajes: %d colores de silla no caben en la paleta" % len(colors))
    out = {}
    for key, (rgba, depth) in loaded.items():
        index = np.zeros(rgba.shape[:2], np.uint8)
        for i, color in enumerate(colors):
            index[(rgba[..., 3] > 0) & (rgba[..., :3] == color).all(-1)] = first + i
        out[key] = (index, depth)
    return out, ["%02x%02x%02x" % c for c in colors]


def _job(job):
    return toon.render(*job)


def _paste(page, image, column, rotation):
    x, y = column % WRAP * toon.CELL, (column // WRAP * 4 + rotation) * toon.TALL
    page[y:y + toon.TALL, x:x + toon.CELL] = image


def _page(count):
    return np.zeros((((count - 1) // WRAP + 1) * 4 * toon.TALL, min(count, WRAP) * toon.CELL), np.uint8)


def _start_page(name, count, kind):
    """Hoja vacía o, si solo se rehace una pose, la que ya existe."""
    return np.array(Image.open(os.path.join(OUT, name + ".png"))) if kind else _page(count)


def build(only="", only_kind=""):
    """Dibuja las hojas de assets/sprites/characters (o solo una pose de ellas); avisa si algo se sale de su cuadro."""
    seats, _colors = chairs()
    table, count = columns(all_poses())
    tools, tool_count = columns(toon.TOOL_POSES)
    names = [n for n in toon.STYLES if only in n]
    jobs = []
    for name in names:
        kinds = toon.POSES + (toon.TOOL_POSES if toon.STYLES[name].get("uniform") else ())
        jobs += [(name, r, kind, i) for kind, frames in kinds if only_kind in ("", kind) for r in range(4) for i in range(frames)]
    pages = {n: _start_page(n, count, only_kind) for n in names}
    tool_pages = {n: _start_page(n + "_tools", tool_count, only_kind) for n in names if toon.STYLES[n].get("uniform")}
    problems = 0
    with ProcessPoolExecutor() as pool:
        for (name, r, kind, i), (image, depth) in zip(jobs, pool.map(_job, jobs, chunksize=4)):
            if image[0].any() or image[-1].any() or image[:, 0].any() or image[:, -1].any():
                print("FALLO: %s %s_r%d_%d se sale del cuadro" % (name, kind, r, i))
                problems += 1
            if kind in tools:
                _paste(tool_pages[name], image, tools[kind]["column"] + i, r)
                continue
            _paste(pages[name], image, table[kind]["column"] + i, r)
            if kind in ("sit", "type"):
                for item in CHAIRS:
                    chair, chair_depth = seats[(item, r)]
                    front = (chair > 0) & (chair_depth > depth + CHAIR_BIAS)
                    _paste(pages[name], np.where((image > 0) & ~front, image, chair), table["%s_%s" % (kind, item)]["column"] + i, r)
    for suffix, group in (("", pages), ("_tools", tool_pages)):
        for name, page in group.items():
            Image.fromarray(page).save(os.path.join(OUT, name + suffix + ".png"), optimize=True)
    print("%d hojas, %d cuadros, %d fallos" % (len(pages) + len(tool_pages), len(jobs), problems))
    return problems


def _portrait(name):
    """Recorte [x, y, lado] de la foto: la cabeza del cuadro de pie de frente, dentro de la hoja."""
    page = np.array(Image.open(os.path.join(OUT, name + ".png")))[toon.TALL:2 * toon.TALL, :toon.CELL]
    ys, xs = np.nonzero(page)
    return [int(toon.FEET[0]) - PORTRAIT // 2, toon.TALL + int(ys.min()) - 6, PORTRAIT]


def picture(look, rotation, kind="stand"):
    """Cuadro de un aspecto con sus colores (RGBA, a la resolución de la hoja), para las vistas previas."""
    name, variant = look, 0
    if look[-3:] in toon.VARIANTS:
        name, variant = look[:-3], toon.VARIANTS.index(look[-3:])
    column = columns(all_poses())[0][kind]["column"]
    x, y = column % WRAP * toon.CELL, (column // WRAP * 4 + rotation) * toon.TALL
    index = np.array(Image.open(os.path.join(OUT, name + ".png")))[y:y + toon.TALL, x:x + toon.CELL]
    table = np.zeros((256, 4), np.uint8)
    colors = toon.palette(toon.LOOKS[toon.STYLES[name]["outfit"]][variant])
    table[1:len(colors)] = [c + (255,) for c in colors[1:]]
    return Image.fromarray(table[index])


def section():
    """La parte ``characters`` de data/sprites.json."""
    _seats, colors = chairs()
    table, _count = columns(all_poses())
    tools, _tool_count = columns(toon.TOOL_POSES)
    looks, tool_looks, palettes, portraits = {}, {}, {}, {}
    for name, style in toon.STYLES.items():
        portraits["characters/%s.png" % name] = _portrait(name)
        for suffix, look in zip(toon.VARIANTS, toon.LOOKS[style["outfit"]]):
            looks[name + suffix] = "characters/%s.png" % name
            if style.get("uniform"):
                tool_looks[name + suffix] = "characters/%s_tools.png" % name
            palettes[name + suffix] = ["%02x%02x%02x" % c for c in toon.palette(look)]
    return {"cell": [toon.CELL, toon.TALL], "anchor": list(toon.FEET), "scale": 4, "wrap": WRAP, "poses": table, "looks": looks,
            "tool_poses": tools, "tool_looks": tool_looks, "palettes": palettes, "shared_colors": colors, "portraits": portraits,
            "bucket": "mop_bucket", "shadow": "character_stand_shadow"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Genera las hojas de los personajes.")
    parser.add_argument("--only", default="", help="solo las hojas que contengan esto")
    parser.add_argument("--kind", default="", help="solo esa pose (stand, sit, idle, walk, type, mop, mopwalk)")
    args = parser.parse_args()
    failed = build(args.only, args.kind)
    data_path = os.path.join(ROOT, "data", "sprites.json")
    with open(data_path) as handle:
        data = json.load(handle)
    data["characters"] = section()
    with open(data_path, "w") as handle:
        json.dump(data, handle, indent="\t", sort_keys=True, ensure_ascii=False)
        handle.write("\n")
    sys.exit(1 if failed else 0)
