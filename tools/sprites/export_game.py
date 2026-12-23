#!/usr/bin/env python3
# Pasa al juego los sprites conectados (suelo, paredes, árboles, muebles, objetos de pared y personajes).
#
#   python3 tools/sprites/export_game.py
#
# Lee los PNG de tools/sprites/art/ (dibujados con Moana, una carpeta por pieza con su manifest.json) y escribe
# assets/tiles/ground.png, assets/sprites/ y data/sprites.json (apoyos; lo lee SpriteLibrary).
# Después: Godot --headless --editor --quit
import json
import os
import shutil
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import sheet  # noqa: E402

sys.path.insert(0, os.path.join(HERE, "art", "characters"))
import _toon_sheets as characters  # noqa: E402

TILE = (128, 64)
VARIANTS = 4
GRASS_FAMILIES = ("plain", "patchy", "lush", "sunny")
# Estilo del juego -> prefijo del sprite (las variantes son _0 … _3).
GROUND = [("bare", "floor_bare"), ("carpet", "floor_carpet"), ("wood", "floor_wood"), ("ceramic", "floor_ceramic")]
GROUND += [("grass_" + f, "ground_grass_" + f) for f in GRASS_FAMILIES]
GROUND += [("outside_" + f, "ground_outside_" + f) for f in GRASS_FAMILIES]
GROUND += [("path", "ground_path"), ("sidewalk", "ground_sidewalk"), ("road", "ground_road"),
           ("road_line_x", "ground_road_line_x"), ("road_line_y", "ground_road_line_y")]

EDGE_KINDS = ("wall", "door", "window", "glass_door")
DOUBLE_HALVES = ("a", "b")
TREES = 8

# Mueble (id de data/furniture.json) -> (sprite, si tiene rotaciones _r0.._r3). Los chicos usan _q.
FURNITURE = {
    "simple_desk": ("desk_simple", True), "executive_desk": ("executive_desk", True),
    "basic_chair": ("chair_basic", True), "ergonomic_chair": ("chair_ergonomic", True),
    "mesh_chair": ("chair_mesh", True), "manager_chair": ("chair_manager", True),
    "executive_chair": ("chair_executive", True), "visitor_chair": ("chair_visitor", True), "stool": ("chair_stool", True),
    "small_plant": ("plant_small_q", False), "large_plant": ("plant_large", False),
    "reception_counter": ("reception_counter", True), "waiting_sofa": ("waiting_sofa", True),
    "trash_can": ("trash_can_q", False), "water_dispenser": ("water_dispenser_q", True),
    "cleaning_closet": ("cleaning_closet", True), "server_rack": ("server_rack", True),
    "long_desk": ("desk_long", True),
    "basic_computer": ("computer_basic", True), "pro_computer": ("computer_pro", True), "laptop": ("computer_laptop", True),
    "meeting_table": ("meeting_table", False), "glass_meeting_table": ("glass_meeting_table", True), "toilet": ("toilet", True), "sink": ("sink", True),
    "coffee_maker": ("coffee_maker", True), "fridge": ("fridge", True), "microwave": ("microwave", True),
    "printer": ("printer", True), "sofa": ("sofa", True), "ping_pong": ("ping_pong", True),
    "vending_machine": ("vending_machine", True), "dining_table": ("dining_table", True),
    "backup_battery": ("backup_battery", True), "filing_cabinet": ("filing_cabinet", True),
    "floor_lamp": ("floor_lamp_q", False), "rug": ("rug", False), "aquarium": ("aquarium", True),
}
# Objeto de pared -> dibujos posibles (uno fijo por casilla), cada uno con _x y _y.
WALL_ITEMS = {
    "air_conditioner": ("air_conditioner",), "painting": ("painting", "painting_abstract", "painting_sea"),
    "wall_clock": ("wall_clock",), "whiteboard": ("whiteboard",), "presentation_screen": ("presentation_screen",),
}
# Pantalla de presentaciones prendida: un dibujo por pantalla (elegido por casilla) con sus cuadros _play_<n> de frente.
SCREENS = {"presentation_screen": ("presentation_screen_chart", "presentation_screen_pie", "presentation_screen_title")}
# Puertas de una hoja que se abren (cuadros <pieza>_tall_<eje>_open_<n>, solo las altas: la baja no tiene hoja).
OPENING_DOORS = ("door", "glass_door")
# Manchas de suciedad (dirt_0 …) y globos de estado (status_<icono>), dibujados en art/ground/dirt y art/icons/status.
DIRT_STAINS = 3
STATUS_ICONS = ("no_station", "tired", "upset", "stressed", "idle")
# Iconos de la barra de la partida (ui_<icono>), dibujados en art/icons/ui.
UI_ICONS = ("build", "frame", "walls", "staff", "projects", "teams", "bank", "company", "ceo", "settings", "shop")
# Escritorio dibujado entero con su computadora -> sprite según las pantallas extra (0, 1, 2).
DESK_SETS = {"long_desk": {"basic_computer": ["desk_long_basic"],
                           "pro_computer": ["desk_long_pro1", "desk_long_pro2", "desk_long_pro3"]}}
# Sillas (las dibuja Moana en art/furniture/chair_*): asiento y respaldo aparte (<base>_seat_r0,
# <base>_back_r0); el respaldo va delante o detrás de quien se sienta según la rotación.
PARTS = ("chair_basic", "chair_ergonomic", "chair_mesh", "chair_manager", "chair_executive", "chair_visitor",
         "chair_stool")


def bleed(tile):
    """Repite 1 px hacia afuera el color del borde del rombo (evita rendijas con zoom no entero)."""
    arr = np.array(tile)
    alpha = arr[..., 3] > 0
    out = arr.copy()
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        moved = np.roll(arr, (dy, dx), axis=(0, 1))
        ok = np.roll(alpha, (dy, dx), axis=(0, 1))
        if dy == 1:
            ok[0, :] = False
        if dy == -1:
            ok[-1, :] = False
        if dx == 1:
            ok[:, 0] = False
        if dx == -1:
            ok[:, -1] = False
        take = ok & ~(out[..., 3] > 0)
        out[take] = moved[take]
    return Image.fromarray(out)


def main():
    art = sheet.art_sprites()

    def load(name):
        if name + ".png" not in art:
            raise SystemExit("Falta %s.png en tools/sprites/art/: corre su build.py" % name)
        return Image.open(art[name + ".png"][0]).convert("RGBA")

    # ---- suelo
    atlas = Image.new("RGBA", (TILE[0] * VARIANTS, TILE[1] * len(GROUND)), (0, 0, 0, 0))
    styles = {}
    for row, (style, prefix) in enumerate(GROUND):
        for column in range(VARIANTS):
            tile = load("%s_%d" % (prefix, column)).crop((0, 64, 128, 128))
            atlas.paste(bleed(tile), (column * TILE[0], row * TILE[1]))
        styles[style] = {"row": row, "count": VARIANTS}
    tiles_dir = os.path.join(ROOT, "assets", "tiles")
    os.makedirs(tiles_dir, exist_ok=True)
    atlas.save(os.path.join(tiles_dir, "ground.png"))

    # ---- piezas sueltas
    sprites = {}

    def anchor(name):
        return art[name + ".png"][1].get("anchor") if name + ".png" in art else None

    def copy(name, folder):
        target = os.path.join(ROOT, "assets", "sprites", folder)
        os.makedirs(target, exist_ok=True)
        image = load(name)
        source, entry = art[name + ".png"]
        shutil.copyfile(source, os.path.join(target, name + ".png"))
        if "anchor" not in entry:
            raise SystemExit("%s no tiene anchor en el manifiesto" % name)
        sprites[name] = {"file": "%s/%s.png" % (folder, name), "anchor": [float(v) for v in entry["anchor"]],
                         "size": list(image.size)}

    for kind in EDGE_KINDS:
        for height in ("tall", "low"):
            for axis in ("x", "y"):
                copy("%s_%s_%s" % (kind, height, axis), "walls")
    # Puerta de vidrio doble: dos bordes, cada uno con su mitad (a = el de menor x o y).
    for half in DOUBLE_HALVES:
        for height in ("tall", "low"):
            for axis in ("x", "y"):
                copy("glass_door_double_%s_%s_%s" % (half, height, axis), "walls")
    # Cuadros de abrir de las puertas y sombra de la pared alta en el piso de adentro.
    door_frames = 0
    for kind in OPENING_DOORS:
        for axis in ("x", "y"):
            base = "%s_tall_%s" % (kind, axis)
            door_frames = int(art[base + "_open_1.png"][1]["frames"])
            for frame in range(1, door_frames + 1):
                copy("%s_open_%d" % (base, frame), "walls")
    # La doble abre sus dos mitades con los mismos cuadros.
    for half in DOUBLE_HALVES:
        for axis in ("x", "y"):
            for frame in range(1, door_frames + 1):
                copy("glass_door_double_%s_tall_%s_open_%d" % (half, axis, frame), "walls")
    for axis in ("x", "y"):
        copy("wall_tall_%s_shadow" % axis, "walls")
    # Postes de toda unión (art/walls/posts/): el juego arma el nombre con sus vecinos.
    for name in sorted(n[:-4] for n in art if n.startswith("wall_post_")):
        copy(name, "walls")
    for index in range(TREES):
        copy("tree_%d" % index, "trees")
        copy("tree_%d_shadow" % index, "trees")

    furniture = {}
    for item, (base, rotated) in FURNITURE.items():
        parts = base in PARTS
        for suffix in (["_r%d" % r for r in range(4)] if rotated else [""]):
            if parts:
                copy(base + "_seat" + suffix, "furniture")
                copy(base + "_back" + suffix, "furniture")
            else:
                copy(base + suffix, "furniture")
            shadow = base + suffix + "_shadow"
            if shadow + ".png" in art:
                copy(base + suffix + "_shadow", "furniture")
        furniture[item] = {"base": base, "rotated": rotated, "parts": parts}
    for item, by_computer in DESK_SETS.items():
        for names in by_computer.values():
            for base in names:
                for rotation in range(4):
                    copy("%s_r%d" % (base, rotation), "furniture")
                    copy("%s_r%d_shadow" % (base, rotation), "furniture")
        furniture[item]["sets"] = by_computer
    seats = dict((name, round(value, 4)) for name, value in sheet.art_seats().items())
    edges = dict((name, [round(v, 4) for v in value]) for name, value in sheet.art_edges().items())

    wall_items = {}
    for item, bases in WALL_ITEMS.items():
        for base in bases:
            for axis in ("x", "y"):
                copy("%s_%s" % (base, axis), "wall_items")
                copy("%s_back_%s" % (base, axis), "wall_items")
        first = bases[0] + "_x.png"
        entry = art[first][1]
        wall_items[item] = {"sprites": list(bases), "base_z": entry["base_z"]}
    for item, screens in SCREENS.items():
        frames = int(art[screens[0] + "_x_play_1.png"][1]["frames"])
        for screen in screens:
            for axis in ("x", "y"):
                copy("%s_%s" % (screen, axis), "wall_items")
                copy("%s_back_%s" % (screen, axis), "wall_items")
                for frame in range(1, frames + 1):
                    copy("%s_%s_play_%d" % (screen, axis, frame), "wall_items")
        wall_items[item]["on"] = list(screens)
        wall_items[item]["play_frames"] = frames

    # ---- manchas de suciedad y globos de estado
    for index in range(DIRT_STAINS):
        copy("dirt_%d" % index, "overlays")
    for icon in STATUS_ICONS:
        copy("status_" + icon, "overlays")
    for icon in UI_ICONS:
        copy("ui_" + icon, "ui")

    # ---- personajes (las hojas las dibuja art/characters/_toon_sheets.py)
    copy("character_stand_shadow", "characters")
    copy("mop_bucket", "characters")
    copy("mop_bucket_shadow", "characters")

    data = {
        "_comentario": "Sprites conectados al juego (lo escribe tools/sprites/export_game.py; no editar a mano). scale = "
                       "px de sprite por px del mundo. ground: atlas del suelo, una fila por estilo (row) con count "
                       "variantes de tile px cada una. sprites: archivo dentro de assets/sprites, punto de apoyo "
                       "(anchor, en px del sprite) y tamaño. furniture: mueble del juego -> base del nombre de su sprite, "
                       "si tiene rotaciones (_r0.._r3) y si va en partes (_seat y _back antes de la rotación); "
                       "la sombra es el nombre sin parte más _shadow; sets = el mueble se dibuja entero con lo que "
                       "lleva encima: computadora -> base del sprite según las pantallas extra (0, 1, 2). seats: "
                       "base de un sprite de escritorio o de computadora -> a qué altura del modelo queda el teclado, "
                       "en casillas a lo largo del mueble desde su punta −x (ahí se dibuja quien se sienta). edges: base de "
                       "un sprite de mesa -> hueco en casillas entre su planta y el canto del tablero por lado del "
                       "modelo (frente −y, +x, fondo +y, −x): hasta ahí se arriman las sillas. wall_items: objeto de pared -> dibujos "
                       "(sprites, cada uno con _x y _y según el eje del borde, y _back_x y _back_y de espaldas) y a cuántos px de sprite del piso "
                       "empieza (base_z); on = dibujos de la pantalla prendida con play_frames cuadros <dibujo>_<eje>_play_<n>. doors: piezas cuyo "
                       "tramo alto se abre en frames cuadros <pieza>_tall_<eje>_open_<n>. wall_shadow: sombra de la pared alta en "
                       "la casilla de adentro (%s = eje). dirt: manchas de suciedad (sprites de una casilla). ui_icons: icono de la barra -> sprite. status_icons: icono -> sprite del "
                       "globo. characters: hojas de personajes en índices de color (looks: aspecto -> archivo; una fila por "
                       "dirección r0..r3, y cada wrap cuadros la hoja sigue en otras 4 filas; palettes: colores de cada "
                       "aspecto por índice, seguidos de shared_colors, los de las sillas; poses: columna del primer cuadro "
                       "y cuántos tiene; sit_<silla> y type_<silla> = sentado en esa silla, con la silla dibujada; "
                       "portraits: recorte [x, y, lado] de la foto de carné; tool_poses y tool_looks: poses del suape "
                       "(mop, mopwalk) en una hoja aparte, solo del personal de limpieza; bucket: el cubo que se dibuja "
                       "junto a quien trapea; cell y anchor en px de la hoja; scale = px de la hoja por px del mundo).",
        "scale": 2,
        "ground": {"file": "res://assets/tiles/ground.png", "tile": list(TILE), "styles": styles},
        "characters": characters.section(),
        "furniture": furniture,
        "seats": seats,
        "edges": edges,
        "dirt": ["dirt_%d" % index for index in range(DIRT_STAINS)],
        "doors": {"opening": list(OPENING_DOORS) + ["glass_door_double"], "frames": door_frames},
        "wall_shadow": "wall_tall_%s_shadow",
        "status_icons": dict((icon, "status_" + icon) for icon in STATUS_ICONS),
        "ui_icons": dict((icon, "ui_" + icon) for icon in UI_ICONS),
        "sprites": sprites,
        "wall_items": wall_items,
    }
    with open(os.path.join(ROOT, "data", "sprites.json"), "w") as handle:
        json.dump(data, handle, indent="\t", sort_keys=True, ensure_ascii=False)
        handle.write("\n")
    print("suelo: %d estilos · muebles: %d · aspectos: %d · piezas: %d" % (len(styles), len(furniture), len(data["characters"]["looks"]), len(sprites)))


if __name__ == "__main__":
    main()
