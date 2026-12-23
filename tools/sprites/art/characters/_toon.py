"""Modelo de los personajes de Quincena Office en estilo caricatura: cabeza grande, contorno grueso y sombra plana.

Campos de distancia en unidades del cuerpo (lat = derecha del personaje, fwd = su frente, z = alto; 1 unidad de alto = 1 px
del arte de 128), vistos con la cámara del juego (dimétrica, 30°) en un cuadro de 256×256 con los pies en (128, 224).
``render`` devuelve el cuadro como índices de color (SLOTS) y su profundidad; los colores de cada aspecto los da
``palette`` y los pone el juego con un shader. Las hojas las arma ``_toon_sheets.py``.
"""

import math

import numpy as np

CELL, TALL = 256, 288  # ancho y alto del cuadro
FEET = (128, 256)
SS = 3  # muestras por pixel y eje
UNIT = 4.0 / math.sqrt(3.0)  # px del cuadro por unidad del cuerpo
F = np.float32
YAW = math.atan(0.5)  # giro de la cara respecto de la cámara
LINE_OUT = 6  # contorno de la silueta, en muestras (2 px)
LINE_IN = 4  # línea entre piezas
SEAT_Z = 24.0  # sentado: alto del asiento
STAND_UP = 9.0  # de pie: lo que el cuerpo está más arriba que en las medidas del modelo (piernas largas)
SIT_DOWN = 3.0  # sentado: lo que baja el torso; así sentado se ve más chico que de pie
SEAT_KNEE = 24.6  # sentado: rodillas y canillas pasan el canto del asiento (a 19.6 en todas las sillas)
SEAT_TWIST = math.pi / 4.0 - YAW  # sentado: las piernas apuntan al frente de la silla, no a donde mira la cara
HEAD_Z = 74.0

# ---------------------------------------------------------------------- colores

# Índice de cada color en la hoja (0 = transparente).
SLOTS = ("none", "line", "white", "skin", "skin_dark", "blush", "hair", "hair_dark", "hair_light", "shirt", "shirt_dark",
         "pants", "pants_dark", "shoes", "shoes_dark", "accent", "accent_dark", "trim", "trim_dark",
         "stick", "stick_dark", "mop", "mop_dark",
         "shirt_light", "shirt_deep", "pants_light", "pants_deep", "shoes_light", "shoes_deep", "metal", "metal_dark")
SLOT = {name: index for index, name in enumerate(SLOTS)}
LINE_COLOR = (52, 24, 44)
_VIOLET = np.array([70.0, 40.0, 90.0])


def rgb(value):
    return np.array([int(value[i:i + 2], 16) for i in (0, 2, 4)], dtype=float)


def _dark(color, amount=0.80):
    return color * amount * 0.93 + _VIOLET * 0.07


def palette(look):
    """Color (r, g, b) de cada índice de SLOTS para un aspecto de LOOKS."""
    out = {"none": np.zeros(3), "line": np.array(LINE_COLOR, float), "white": np.full(3, 254.0)}
    colors = dict(look, stick="4a8fd8", mop="ded9c8", metal="e2bd5c")
    colors.setdefault("trim", "f4efe6")
    for name in ("skin", "hair", "shirt", "pants", "shoes", "accent", "trim", "stick", "mop", "metal"):
        base = rgb(colors[name])
        out[name] = base
        out[name + "_dark"] = _dark(base, 0.84 if name == "skin" else 0.80)
    out["hair_light"] = out["hair"] * 0.80 + np.array([255.0, 236.0, 205.0]) * 0.20
    for name in ("shirt", "pants", "shoes"):  # luz de los bordes y costuras
        out[name + "_light"] = out[name] * 0.80 + np.array([255.0, 246.0, 228.0]) * 0.20
        out[name + "_deep"] = _dark(out[name], 0.62)
    out["blush"] = out["skin"] * 0.62 + np.array([228.0, 82.0, 78.0]) * 0.38
    return [tuple(int(v) for v in np.clip(np.round(out[name]), 0, 255)) for name in SLOTS]


def _look(skin, hair, shirt, pants, shoes="4a2f28", accent="cf4048", **more):
    return dict(skin=skin, hair=hair, shirt=shirt, pants=pants, shoes=shoes, accent=accent, **more)


_SKIN = ("f3bd92", "8f5638", "fad6b2")
_MAN_HAIR = ("5a3622", "2c2226", "df823d")
_WOMAN_HAIR = ("a34a2c", "2c2226", "e6b04a")
_GREEN = dict(shirt="4f9a63", pants="4f9a63", shoes="3a2a28", trim="7cc08c")
# Tres paletas por conjunto: base, _v1 (piel oscura, pelo negro) y _v2 (piel y pelo claros).
LOOKS = {
    "casual": (_look(_SKIN[0], _MAN_HAIR[0], "e9cf94", "4c6fb4", "ece6da"), _look(_SKIN[1], _MAN_HAIR[1], "45b58a", "8a7852", "ece6da"),
               _look(_SKIN[2], _MAN_HAIR[2], "dc4f5c", "474e74", "ece6da")),
    "office": (_look(_SKIN[0], _MAN_HAIR[0], "8fc4ee", "39446f"), _look(_SKIN[1], _MAN_HAIR[1], "f4efe6", "4a4a56", accent="2f6fb8"),
               _look(_SKIN[2], _MAN_HAIR[2], "ecc6d8", "5a4c42", accent="3a8f6a")),
    "executive": (_look(_SKIN[0], _MAN_HAIR[0], "f4efe6", "39446f"), _look(_SKIN[1], _MAN_HAIR[1], "cfe2f4", "4a4a56", accent="d9a23a"),
                  _look(_SKIN[2], "c9c4bc", "f4efe6", "687089", accent="2f6fb8")),
    "cleaning": tuple(_look(_SKIN[i], _MAN_HAIR[i], **_GREEN) for i in range(3)),
    "woman": (_look(_SKIN[0], _WOMAN_HAIR[0], "3fb0a8", "3fb0a8", "ece6da"), _look(_SKIN[1], _WOMAN_HAIR[1], "e8a63c", "e8a63c", "ece6da"),
              _look(_SKIN[2], _WOMAN_HAIR[2], "b562c4", "b562c4", "ece6da")),
    "woman_office": (_look(_SKIN[0], _WOMAN_HAIR[0], "f4efe6", "45507f", "5a3340"), _look(_SKIN[1], _WOMAN_HAIR[1], "f3c4ce", "39446f", "5a3340"),
                     _look(_SKIN[2], _WOMAN_HAIR[2], "a9dcc8", "5a4c42", "5a3340")),
    "woman_executive": (_look(_SKIN[0], _WOMAN_HAIR[0], "f4efe6", "8a3546", "4a2f38"), _look(_SKIN[1], _WOMAN_HAIR[1], "f4efe6", "39446f", "4a2f38"),
                        _look(_SKIN[2], _WOMAN_HAIR[2], "cfe2f4", "687089", "4a2f38")),
    "woman_cleaning": tuple(_look(_SKIN[i], _WOMAN_HAIR[i], **_GREEN) for i in range(3)),
}
VARIANTS = ("", "_v1", "_v2")

# ---------------------------------------------------------------------- conjuntos y formas

ROBUST, SLIM = 1.20, 0.90
_OUTFITS = {
    "casual": dict(hair="side", stripe=True),
    "office": dict(hair="side", long=True, tie=True, belt=True, collar=True),
    "executive": dict(hair="slick", long=True, tie=True, jacket=True, collar=True),
    "cleaning": dict(hair="crop", belt=True, collar=True, uniform=True),
    "woman": dict(hair="long", woman=True, skirt=True, dress=True),
    "woman_office": dict(hair="bun", woman=True, skirt=True, long=True, buttons=True, collar=True),
    "woman_executive": dict(hair="bob", woman=True, skirt=True, long=True, jacket=True, collar=True),
    "woman_cleaning": dict(hair="ponytail", woman=True, belt=True, collar=True, uniform=True),
}
# _f1 y _f2 cambian peinado, barba o bigote, lentes y complexión.
_FORMS = {
    "casual": (dict(hair="messy", beard=True, build=ROBUST), dict(hair="slick", glasses=True, build=SLIM)),
    "office": (dict(hair="crop", glasses=True, build=SLIM), dict(hair="messy", beard=True, build=ROBUST)),
    "executive": (dict(hair="side", glasses=True, build=ROBUST), dict(hair="crop", mustache=True, build=SLIM)),
    "cleaning": (dict(hair="side", mustache=True, build=ROBUST), dict(hair="messy", glasses=True, build=SLIM)),
    "woman": (dict(hair="bob", glasses=True, build=SLIM), dict(hair="ponytail", build=ROBUST)),
    "woman_office": (dict(hair="long", build=ROBUST), dict(hair="bob", glasses=True, build=SLIM)),
    "woman_executive": (dict(hair="bun", glasses=True, build=ROBUST), dict(hair="long", build=SLIM)),
    "woman_cleaning": (dict(hair="bun", build=ROBUST), dict(hair="bob", glasses=True, build=SLIM)),
}
STYLES = {}  # nombre de la hoja -> opciones (outfit = el conjunto del que toma las paletas)
for _name, _options in _OUTFITS.items():
    STYLES[_name] = dict(_options, outfit=_name)
    for _index, _changes in enumerate(_FORMS[_name]):
        STYLES["%s_f%d" % (_name, _index + 1)] = dict(_options, outfit=_name, **{**{k: v for k, v in _changes.items() if k != "hair"}}) | {"hair": _changes["hair"]}

# ---------------------------------------------------------------------- poses

WALK_FRAMES, IDLE_FRAMES, TYPE_FRAMES, MOP_FRAMES = 8, 4, 4, 4
STRIDE = 7.5  # cuánto se adelanta y se atrasa cada pie
FOOT_LIFT = 4.0
HEEL_UP, TOE_UP = 24.0, 14.0  # grados del zapato al despegar y al pisar
ARM_SWING = (3.0, 7.0, 8.5)  # codo, muñeca y mano: al revés de la pierna de su lado
WALK_BOB = 1.2
_SHOULDER = (9.0, 0.0, 48.0)
_ARM = (_SHOULDER, (13.4, 0.4, 39.5), (15.0, 2.2, 31.5), (15.1, 2.8, 28.5))
_TYPE_ARM = ((9.0, 0.0, 48.0 - SIT_DOWN), (13.6, 6.5, 40.5), (10.6, 16.0, 45.0), (9.6, 19.0, 45.2))


def _arms(base, swing=None, lift=None, up=0.0):
    out = {}
    for sign in (-1, 1):
        moves = (0.0,) + tuple((swing or {}).get(sign, (0.0, 0.0, 0.0)))
        raised = (lift or {}).get(sign, 0.0)
        out[sign] = [(sign * p[0], p[1] + moves[i], p[2] + up + raised * (0.0, 0.2, 0.8, 1.0)[i]) for i, p in enumerate(base)]
    return out


def _reach(sign, hand, out, up=0.0):
    """Brazo que llega con la mano a un punto (el suape), con el codo hacia afuera."""
    a = (sign * _SHOULDER[0], 0.0, _SHOULDER[2] + up)
    elbow = (sign * out, (a[1] + hand[1]) / 2.0 - 1.0, (a[2] + hand[2]) / 2.0 - 4.0)
    return [a, elbow, tuple(hand[i] + (elbow[i] - hand[i]) * 0.25 for i in range(3)), hand]


def _walk(index):
    t = 2.0 * math.pi * index / WALK_FRAMES
    s, c = math.sin(t), math.cos(t)
    feet = {}
    for sign, ahead, air in ((-1, s, c), (1, -s, -c)):
        pitch = 0.0
        if ahead < -0.1:
            pitch = HEEL_UP * (-ahead) ** 1.5
        elif ahead > 0.1:
            pitch = -TOE_UP * ahead * max(1.0 - 2.0 * abs(air), 0.0)
        feet[sign] = (STRIDE * ahead, FOOT_LIFT * max(air, 0.0), pitch)
    bob = STAND_UP + WALK_BOB * abs(c)
    swing = {-1: tuple(-k * s for k in ARM_SWING), 1: tuple(k * s for k in ARM_SWING)}
    lift = {-1: 2.6 * max(-s, 0.0), 1: 2.6 * max(s, 0.0)}
    return dict(feet=feet, bob=bob, arms=_arms(_ARM, swing, lift, bob))


def pose(kind, index=0):
    """Medidas de un cuadro: arms, feet (adelante, levantado, giro), bob (sube el cuerpo), breath, sit y tool."""
    out = dict(sit=False, feet={-1: (0.0, 0.0, 0.0), 1: (0.0, 0.0, 0.0)}, bob=STAND_UP, breath=0.0, tool=None)
    if kind == "walk":
        out.update(_walk(index))
    elif kind == "idle":
        out["breath"] = (0.0, 0.6, 1.0, 0.6)[index]
        out["arms"] = _arms(_ARM, up=STAND_UP + out["breath"] * 0.7)
    elif kind in ("sit", "type"):
        ups = ({}, ) if kind == "sit" else ({-1: 2.4}, {-1: 0.6, 1: 0.6}, {1: 2.4}, {-1: 0.6, 1: 0.6})
        out.update(sit=True, bob=-SIT_DOWN, arms=_arms(_TYPE_ARM, lift=ups[index]))
    elif kind == "mop":
        swing = 5.5 * math.sin(2.0 * math.pi * index / MOP_FRAMES + math.pi / 4.0)
        top, bottom = (1.0 + 0.2 * swing, 13.0, 50.0 + STAND_UP), (swing, 18.5, 2.6)
        on = lambda t: tuple(top[i] + (bottom[i] - top[i]) * t for i in range(3))  # noqa: E731
        out.update(arms={1: _reach(1, on(0.10), 14.5, STAND_UP), -1: _reach(-1, on(0.36), 14.5, STAND_UP)}, tool=(top, bottom))
    elif kind == "mopwalk":
        out.update(_walk(index))
        hand = (17.0, 5.5, 33.0 + STAND_UP)
        out["arms"][1] = _reach(1, hand, 14.6, out["bob"])
        out["tool"] = ((17.4, 6.0, 54.0 + STAND_UP), (17.4, 9.0, 4.0))
    else:
        out["arms"] = _arms(_ARM, up=STAND_UP)
    return out


POSES = (("stand", 1), ("sit", 1), ("idle", IDLE_FRAMES), ("walk", WALK_FRAMES), ("type", TYPE_FRAMES))
TOOL_POSES = (("mop", MOP_FRAMES), ("mopwalk", WALK_FRAMES))

# ---------------------------------------------------------------------- campos de distancia


def ell(center, radii):
    (cx, cy, cz), (rx, ry, rz) = [[F(v) for v in values] for values in (center, radii)]

    def fn(p):
        # Componente por componente: sum(-1) es varias veces más lento.
        x, y, z = (p[..., 0] - cx) / rx, (p[..., 1] - cy) / ry, (p[..., 2] - cz) / rz
        k0 = np.sqrt(x * x + y * y + z * z)
        x, y, z = x / rx, y / ry, z / rz
        k1 = np.sqrt(x * x + y * y + z * z)
        return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)
    return fn


def cap(a, b, r0, r1=None):
    a = np.array(a, F)
    d = np.array(b, F) - a
    r1 = r0 if r1 is None else r1
    length2 = max(float((d * d).sum()), 1e-6)

    def fn(p):
        x, y, z = p[..., 0] - a[0], p[..., 1] - a[1], p[..., 2] - a[2]
        h = np.minimum(np.maximum((x * d[0] + y * d[1] + z * d[2]) / F(length2), 0), 1)
        x, y, z = x - h * d[0], y - h * d[1], z - h * d[2]
        return np.sqrt(x * x + y * y + z * z) - (F(r0) + F(r1 - r0) * h)
    return fn


def box(center, half, radius):
    c, h = np.array(center, F), np.array(half, F) - radius

    def fn(p):
        q = np.abs(p - c) - h
        return np.sqrt((np.maximum(q, 0) ** 2).sum(-1)) + np.minimum(q.max(-1), 0) - radius
    return fn


def loft(rows, power=2.2):
    """Cuerpo por secciones (z, medio ancho, medio fondo)."""
    table = np.array(rows, F)

    def fn(p):
        z = p[..., 2]
        zz = np.clip(z, table[0, 0], table[-1, 0])
        a, b = (np.interp(zz, table[:, 0], table[:, i]) for i in (1, 2))
        k = (np.abs(p[..., 0] / a) ** power + np.abs(p[..., 1] / b) ** power) ** (1.0 / power)
        return np.maximum((k - 1.0) * np.minimum(a, b), np.maximum(table[0, 0] - z, z - table[-1, 0])) * 0.85
    return fn


def smin(fa, fb, k):
    def fn(p):
        a, b = fa(p), fb(p)
        h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
        return b + (a - b) * h - k * h * (1 - h)
    return fn


def many(fields, k):
    out = fields[0]
    for other in fields[1:]:
        out = smin(out, other, k)
    return out


def cut(fa, fb):
    return lambda p: np.maximum(fa(p), fb(p))


# ---------------------------------------------------------------------- modelo


def _shoe(sign, foot, shift):
    step, lift, pitch = foot
    base = cut(many([ell((sign * 5.0, 3.2, 2.8), (4.0, 6.2, 3.5)), ell((sign * 5.0, -1.0, 3.0), (3.6, 4.0, 3.6))], 1.5),
               lambda p: -p[..., 2])
    angle = math.radians(pitch)
    ca, sa = math.cos(angle), math.sin(angle)
    pivot = 7.5 if pitch > 0 else -3.5

    def local(p):
        y, z = p[..., 1] - shift - step - pivot, p[..., 2] - lift
        return np.stack([p[..., 0], pivot + y * ca - z * sa, y * sa + z * ca], -1)
    y, z = -pivot, 6.5
    return lambda p: base(local(p)), local, (sign * 5.0, shift + step + pivot + y * ca + z * sa, lift - y * sa + z * ca)


def _legs(add, style, now, b, g):
    skirt = style.get("skirt")
    layer = "skin" if skirt else "pants"
    r0, r1 = (3.5 * g, 3.0 * g) if skirt else (5.0 * g, 4.5 * g)
    for sign in (-1, 1):
        shoe, local, ankle = _shoe(sign, now["feet"][sign], SEAT_KNEE - 1.8 if now["sit"] else 0.0)
        add("shoe%d" % sign, "shoes", shoe)
        if now["sit"]:
            hip, knee = (sign * 5.0 * b, 0.0, SEAT_Z + 5.4), (sign * 5.2 * b, SEAT_KNEE, SEAT_Z + 5.0)
            leg = many([cap(hip, knee, r0 + 0.3, r0), cap(knee, ankle, r0, r1)], 1.0)
        else:
            step, lift, _pitch = now["feet"][sign]
            hip = (sign * 4.6 * b, 0.0, 27.0 + now["bob"])
            knee = ((hip[0] + ankle[0]) / 2, (hip[1] + ankle[1]) / 2 + 1.3 * lift + 0.2 * max(-step, 0), (hip[2] + ankle[2]) / 2)
            leg = many([cap(hip, knee, r0, (r0 + r1) / 2), cap(knee, ankle, (r0 + r1) / 2, r1)], 0.15)
        add("leg%d" % sign, layer, leg)
        now["joints"].update({"shoe%d" % sign: local, "leg%d" % sign: (hip, knee, ankle)})
    up = now["bob"]
    if skirt and now["sit"]:
        add("hips", "pants", box((0, 6.0, SEAT_Z + 5.4), (11.2 * b, 13.4, 5.8), 4.6))
    elif skirt:
        wide = 11.8 if style.get("dress") else 10.4
        add("hips", "pants", loft([(13.0 + up, wide * b, wide * 0.82 * g), (25 + up, 10.4 * b, 8.2 * g), (35 + up, 8.4 * b, 6.5 * g)]))
    elif now["sit"]:
        add("hips", "pants", loft([(SEAT_Z, 9.6 * b, 7.2 * g), (SEAT_Z + 5, 10.2 * b, 7.6 * g), (35, 9.6 * b, 7.0 * g)]))
    else:
        add("hips", "pants", loft([(22 + up, 9.4 * b, 7.0 * g), (27 + up, 10 * b, 7.4 * g), (34 + up, 9.6 * b, 7.0 * g)]))
    if style.get("belt"):
        add("belt", "shoes", loft([(33 + up, 10.0 * b, 7.5 * g), (35.6 + up, 9.8 * b, 7.4 * g)]))


def _hair(add, style, h):
    kind = style["hair"]
    shell = ell((0, -1.3, h + 1.7), (18.7, 18.6, 17.6)) if kind != "crop" else ell((0, -1.3, h + 1.2), (18.2, 18.1, 17.0))

    def line(p):
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        t = np.clip((y + 2) / 7, 0, 1)
        side = np.clip((np.abs(x) - 10.4) / 4.7, 0, 1)
        return ((h - 10.4) * (1 - t) + (h + 6.2 - 6.6 * side) * t - z) * 0.7

    parts = [cut(shell, line)]
    if kind == "side":
        parts += [cap((-7.6, 13.7, h + 10.4), (8.5, 13.7, h + 8.5), 3.2, 4.0), cap((7.6, 13.7, h + 8.5), (15.3, 7.1, h + 2.8), 3.8, 2.1),
                  ell((2.8, 0, h + 15), (11.3, 11.3, 5.7))]
    elif kind == "slick":
        parts += [ell((0, 4.7, h + 14.6), (12.3, 12.3, 6.6)), cap((-8.5, 9.4, h + 12.3), (8.5, 10.4, h + 13.2), 3.8, 4.4)]
    elif kind == "messy":
        for i in range(9):
            a = i * 0.7
            parts.append(cap((8.5 * math.cos(a), 6.6 * math.sin(a) + 1.9, h + 13.2),
                             (15 * math.cos(a), 13.2 * math.sin(a) + 1.9, h + 14.2 + 2.8 * (i % 2)), 4.7, 1.5))
        for x0, y0, x1, y1 in ((-8.5, 11.3, -3.8, 16), (0, 12.3, 3.8, 16.5), (7.5, 10.4, 11.3, 13.2)):
            parts.append(cap((x0, y0, h + 11.3), (x1, y1, h + 5.4), 3.8, 1.5))
    elif kind != "crop":
        parts += [cap((-2.8, 13.2, h + 11.3), (-14.2, 9, h + 2.8), 4.0, 2.1), cap((-1.9, 13.4, h + 11.5), (14, 9.4, h + 3.8), 4.2, 2.3),
                  ell((0, 1, h + 13.2), (12.3, 12.3, 6.6))]
    if kind == "bob":
        parts.append(ell((0, -5, h - 4), (19.0, 13.5, 13.0)))
        parts += [many([ell((s * 15.8, 0.5, h - 6), (4.4, 6.8, 9.5)), cap((s * 16.2, 3.5, h - 10), (s * 14.2, 6.8, h - 14), 3.0, 1.4)], 2.0) for s in (-1, 1)]
    elif kind == "long":
        parts.append(ell((0, -7, h - 10), (17.2, 10.8, 19)))
        parts += [many([ell((s * 15.4, -1.5, h - 9), (4.6, 6.4, 13)), cap((s * 14.8, 1.0, h - 16), (s * 11.8, 4.2, h - 25), 3.6, 1.3)], 2.5) for s in (-1, 1)]
    add("hair", "hair", many(parts, 1.6))
    if kind == "bun":
        add("bun", "hair", ell((0, -9.4, h + 19.6), (7.7, 7.5, 7.2)))
    elif kind == "ponytail":
        add("tail", "hair", many([ell((0, -15.5, h + 13.5), (5.4, 5.4, 5.8)), cap((0, -20, h + 13), (0, -25, h + 4), 5.4, 5.0),
                                  cap((0, -25, h + 4), (0, -21.5, h - 14), 5.0, 1.6)], 2.5))


def _turn(p, angle):
    """Los puntos vistos desde el cuerpo girado alrededor de su eje."""
    ca, sa = math.cos(angle), math.sin(angle)
    return np.stack([p[..., 0] * ca + p[..., 1] * sa, p[..., 1] * ca - p[..., 0] * sa, p[..., 2]], -1)


def model(style, now, twist=0.0):
    """Piezas del personaje: [(nombre, capa, campo)] y el alto del centro de la cabeza. twist = giro de cadera y piernas."""
    parts = []
    add = lambda name, layer, fn: parts.append((name, layer, fn))  # noqa: E731
    b = style.get("build", 1.0)
    now.update(joints={}, twist=twist)  # medidas que usa _clothes para ubicar los detalles
    g = 1.0 + (b - 1.0) * 0.7
    up = now["bob"] + now["breath"] * 0.7
    _legs(add, style, now, b, g)
    if twist:
        parts[:] = [(name, layer, (lambda p, fn=fn: fn(_turn(p, twist)))) for name, layer, fn in parts]
    jacket = style.get("jacket")
    cloth = "pants" if jacket else "shirt"
    k = (0.9 if style.get("woman") else 1.0) * b
    belly = max(b - 1.0, 0.0) * 8.0
    low = 30.0 if jacket else 34.0
    if now["sit"]:
        low = 33.0
    add("torso", cloth, loft([(low + now["bob"], 10.5 * k, 7.9 * g + belly), (38 + up, 10.2 * k, 7.6 * g + belly), (45 + up, 10.0 * k, 7.4 * g + belly * 0.4),
                              (50 + up, 8.6 * k, 6.4 * g), (53.5 + up, 5.0, 4.4)]))
    for sign in (-1, 1):
        spread = sign * ((k - 1.0) * 9.0)
        shoulder, elbow, wrist, hand = [(p[0] + spread * f, p[1], p[2]) for p, f in
                                        zip(now["arms"][sign], (1, 1, 0, 0) if now["sit"] or now["tool"] else (1, 1, 1, 1))]
        now["joints"]["arm%d" % sign] = (shoulder, elbow, wrist)
        thumb = (hand[0] - sign * 0.8, hand[1] + 2.8, hand[2] + 1.4)
        add("hand%d" % sign, "skin", many([cap(shoulder, elbow, 3.0 * g, 2.9 * g), cap(elbow, wrist, 2.9 * g, 2.7 * g),
                                           ell(hand, (3.1, 3.4, 3.4)), ell(thumb, (1.3, 1.5, 1.8))], 1.0))
        if style.get("long"):
            sleeve = many([cap(shoulder, elbow, 4.2 * g, 3.9 * g), cap(elbow, wrist, 3.9 * g, 3.7 * g)], 1.0)
        else:
            hem = tuple(shoulder[i] + (elbow[i] - shoulder[i]) * 0.85 for i in range(3))
            sleeve = cap(shoulder, hem, 4.4 * g, 4.5 * g)
        add("arm%d" % sign, cloth, sleeve)
    if now["tool"]:
        top, bottom = now["tool"]
        add("stick", "stick", cap(top, bottom, 1.4))
        add("mop", "mop", ell((bottom[0], bottom[1] + 0.5, 2.9), (9.5, 6.0, 3.6)))
    h = HEAD_Z + now["bob"] + now["breath"]
    add("neck", "skin", cap((0, 0, 50 + up), (0, 0, 59 + up), 3.6))
    add("head", "skin", smin(ell((0, 0, h), (17.2, 16.6, 15.7)), ell((0, 2.4, h - 5.7), (13.7, 12.7, 9.9)), 3.8))
    for sign in (-1, 1) if style["hair"] != "long" else ():  # la melena larga las tapa
        add("ear", "skin", ell((sign * 17.0, -0.5, h - 3.0), (2.5, 2.8, 3.8)))
    _hair(add, style, h)
    if style.get("beard"):
        jaw = smin(ell((0, 0.5, h - 0.4), (17.6, 17.3, 16.4)), ell((0, 2.9, h - 6.2), (14.3, 13.5, 10.4)), 3.8)
        add("beard", "hair", cut(jaw, lambda p: np.maximum(p[..., 2] - (h - 8.6 + 6.8 * np.clip((np.abs(p[..., 0]) - 9.4) / 5.6, 0, 1)),
                                                           -2 - p[..., 1])))
    return parts, h


# ---------------------------------------------------------------------- detalles pintados


SEAM = 0.32  # medio ancho de una costura, en unidades del cuerpo


def _clothes(style, names, pos, now, paint):
    x, y, z = pos.T
    z = z - now["bob"] - now["breath"] * 0.7
    front, wide = y > 0, np.abs(x)
    torso = names == "torso"
    chest, back = torso & front, torso & ~front
    jacket, uniform = style.get("jacket"), style.get("uniform")
    cloth = "pants" if jacket else "shirt"
    pocket = -x - 5.0  # desde el centro del bolsillo del pecho, a la izquierda del personaje
    seam = lambda mask, d, slot=cloth + "_deep", half=SEAM: paint(mask & (np.abs(d) < half), slot)  # noqa: E731
    # Pliegues de la cintura y costura del costado.
    for height, slope in ((36.6, 0.45), (39.2, 0.30)):
        seam(torso & (wide > 5.6) & (wide < 9.0), z - height - (wide - 5.6) * slope)
    if jacket:
        lapel = (z - 38.0) * 0.42
        flap = lapel + np.minimum((z - 38.0) * 0.45, 2.7)
        paint(chest & (wide < flap) & (z > 38), "pants_light")
        seam(chest & (z > 38), wide - flap)
        seam(chest & (wide > lapel) & (wide < flap + 0.6), z - 46.4 - (wide - lapel) * 0.35)  # muesca
        paint(chest & (wide < lapel) & (z > 38), "shirt")
        paint(chest & (np.abs(wide - lapel) < 0.40) & (z > 38), "line")
        paint(chest & (wide < 0.4) & (z < 38), "line")
        for button in (32.8, 36.0):
            paint(chest & ((x - 1.8) ** 2 + (z - button) ** 2 < 0.75), "metal")
        flaps = chest & (np.abs(wide - 5.8) < 2.4)
        seam(flaps, z - 35.4)
        seam(flaps, z - 33.4)
        paint(chest & (np.abs(pocket - 1.0) < 1.7) & (z > 43.4) & (z < 45.2 - np.abs(pocket - 1.0) * 0.5), "white")
        seam(chest & (np.abs(pocket - 1.0) < 2.1), z - 43.2)
        seam(back & (z < 47), x)
    elif not style.get("dress"):
        seam(back, z - 46.6 + wide * 0.10)  # canesú
    if style.get("collar"):
        ring = torso & (np.hypot(x, y) < 9.0)
        paint(ring & (z > 49.8) & ~(front & (wide < (z - 48.4) * 0.35)), "trim" if uniform else "white")
        if not jacket:
            seam(ring, z - 49.6)
    if style.get("tie"):
        low = 39.0 if jacket else 37.0
        tie = chest & (wide < 1.5 + 0.10 * (51 - z)) & (z > low + wide * 0.8) & (z < 51)
        paint(tie, "accent")
        paint(tie & (z < 47.6) & ((z + x * 0.8) % 3.2 < 1.0), "accent_dark")
        paint(chest & (np.abs(z - 48.2) < 0.35) & (wide < 1.9), "line")
        if not jacket:
            paint(tie & (np.abs(z - 42.6) < 0.45), "metal")
            seam(chest & (np.abs(pocket) < 2.2), z - 45.0)
            seam(chest & (np.abs(z - 43.0) < 2.0), np.abs(pocket) - 2.2)
            seam(chest & (np.abs(pocket) < 2.2), z - 41.0 - np.abs(pocket) * 0.35)
            paint(chest & (np.abs(pocket + 1.0) < 0.45) & (z > 45.0) & (z < 47.0), "accent")
    if style.get("buttons"):
        seam(chest & (z < 49), wide - 1.5)
        for button in (37.5, 41.5, 45.5):
            paint(chest & (x ** 2 + (z - button) ** 2 < 0.65), "line")
    if uniform:
        for side in (pocket, x - 5.0):
            seam(chest & (np.abs(side) < 2.6), z - 45.5, "line", 0.38)
            seam(chest & (np.abs(side) < 2.6), z - 44.0)
            seam(chest & (np.abs(side) < 2.6), z - 40.8)
            seam(chest & (z < 45.5) & (z > 40.8), np.abs(side) - 2.6)
        paint(chest & (np.abs(x - 5.0) < 2.0) & (np.abs(z - 47.3) < 0.9), "white")  # gafete
        paint(chest & (wide < 0.45), "metal")
        paint(back & (np.abs(z - 43.0) < 1.0), "trim")
    if style.get("dress"):
        paint(torso & (np.abs(z - 35.5) < 1.3), "trim")
        paint(chest & (wide < 1.5) & (np.abs(z - 35.5) < 1.3), "metal")
        paint(torso & (z > 51.0) & (np.hypot(x, y) < 7.4), "trim")
        for side in (-1, 1):
            seam(chest & (z > 37) & (z < 43), x - side * (4.6 + (z - 37) * 0.12))
    if style.get("stripe"):
        paint(torso & (np.abs(z - 42.5) < 1.6), "trim")
        paint(torso & (np.abs(z - 39.5) < 0.45), "trim")
        paint(torso & (z > 51.2), "shirt_deep")
        seam(torso, z - 35.6)
    if style.get("belt"):
        belt = names == "belt"
        paint(belt & front & (wide < 2.0), "metal")
        paint(belt & front & (wide < 1.0) & (np.abs(z - 34.3) < 0.55), "line")
        paint(belt & (np.abs(wide - 6.0) < 0.55), "pants_dark")  # presillas
    for sign in (-1, 1):
        _sleeve(style, names == "arm%d" % sign, pos, now["joints"]["arm%d" % sign], cloth, paint)
    _trousers(style, names, _turn(pos, now["twist"]) if now["twist"] else pos, now, paint)


def _along(p, a, b):
    """Lo recorrido de a hacia b por cada punto y lo que falta para b."""
    a, b = np.array(a, F), np.array(b, F)
    length = float(np.linalg.norm(b - a))
    done = ((p - a) * ((b - a) / length)).sum(-1)
    return done, length - done


def _sleeve(style, mine, pos, joints, cloth, paint):
    shoulder, elbow, wrist = joints
    if style.get("long"):
        bend, left = _along(pos, elbow, wrist)
        if style.get("jacket"):
            paint(mine & (left < 0.2), "white")  # puño de la camisa
            paint(mine & (np.abs(left - 0.5) < 0.35), "pants_deep")
        else:
            paint(mine & (left < 1.9), "shirt_light")
            paint(mine & (np.abs(left - 2.1) < SEAM), "shirt_deep")
        inner = mine & (np.abs(pos[:, 0]) < abs(elbow[0]) + 1.0)
        for at in (-0.6, 1.2):
            paint(inner & (np.abs(bend - at) < SEAM), cloth + "_deep")
        return
    _done, left = _along(pos, shoulder, elbow)
    edge = float(np.linalg.norm(np.array(elbow) - np.array(shoulder))) * 0.15
    if style.get("uniform") or style.get("dress"):
        paint(mine & (left - edge < -2.2), "trim")
    paint(mine & (np.abs(left - edge + 1.9) < SEAM), "shirt_deep")


def _trousers(style, names, pos, now, paint):
    """Pantalón o falda y zapatos; pos ya mira al frente de las piernas."""
    x, y, z = pos.T
    wide, up, sit = np.abs(x), z - now["bob"], now["sit"]
    hips = names == "hips"
    deep = lambda mask, d, slot="pants_deep": paint(mask & (np.abs(d) < SEAM), slot)  # noqa: E731
    jeans, uniform = style.get("stripe"), style.get("uniform")
    for sign in (-1, 1):
        local = now["joints"]["shoe%d" % sign](pos)
        shoe = names == "shoe%d" % sign
        sneaker = jeans or uniform or style.get("dress")
        paint(shoe & (local[:, 2] < 1.5), "shoes_deep")
        dx = local[:, 0] - sign * 5.0
        if sneaker:
            for lace in (2.2, 4.0):
                deep(shoe & (np.abs(dx) < 1.7) & (local[:, 2] > 3), local[:, 1] - lace, "shoes_deep")
        else:
            deep(shoe & (local[:, 2] > 1.5), local[:, 1] - 5.6 + dx * dx * 0.10, "shoes_deep")
        paint(shoe & ((dx + 1.2) ** 2 + (local[:, 1] - 7.0) ** 2 < 1.1) & (local[:, 2] > 3.2), "shoes_light")
        if style.get("skirt"):
            continue
        leg = names == "leg%d" % sign
        hip, knee, ankle = now["joints"]["leg%d" % sign]
        _done, before = _along(pos, hip, knee)
        after, left = _along(pos, knee, ankle)
        lower = after > 0 if sit else before < 0
        for a, b, part in ((hip, knee, leg & ~lower), (knee, ankle, leg & lower)):
            a, b = np.array(a, F), np.array(b, F)
            done = np.clip(_along(pos, a, b)[0] / float(np.linalg.norm(b - a)), 0, 1)
            center = a + done[:, None] * (b - a)
            ahead = np.array([-(b - a)[2], (b - a)[1]], F)  # hacia adelante, en (y, z)
            ahead /= np.linalg.norm(ahead)
            face = (pos[:, 1] - center[:, 1]) * ahead[0] + (pos[:, 2] - center[:, 2]) * ahead[1]
            side = x - center[:, 0]
            deep(part & (side * sign > 0), face)  # costura del costado
            if not jeans and not uniform:
                paint(part & (face > 1) & (np.abs(side) < SEAM), "pants_light")  # raya
            else:
                near = np.abs(np.where(lower, after, before))
                patch = part & (face > 1.5) & (np.abs(side) < 2.9) & (near < 3.2)
                paint(patch, "pants_light")
                if uniform:
                    paint(patch & ((np.abs(side) > 2.3) | (near > 2.6)), "pants_deep")
        for at in (0.9, -1.0):  # pliegues detrás de la rodilla
            deep(leg & (x * sign < abs(knee[0])), after - at)
        if jeans:
            paint(leg & lower & (left < 2.4), "pants_light")
        deep(leg & lower, left - 2.6)
    if style.get("skirt"):
        if sit:
            deep(hips, y - 17.6)
        else:
            deep(hips, up - 15.0)
            if style.get("dress"):
                for fold in (-7.6, -3.8, 0.0, 3.8, 7.6):
                    deep(hips & (up < 30.5) & (up > 15.0), x - fold * (1.0 + (30.5 - up) * 0.022))
            else:
                deep(hips & (y > 0) & (up > 28), wide - 4.6)
                deep(hips & (y < 0), x)
                deep(hips & (y > 0) & (up < 20), x + 4.4)
        if not style.get("dress"):
            deep(hips, up - 33.0)
    elif not sit:
        deep(hips & (y > 0) & (up < 33) & (up > 26), x)  # bragueta
        deep(hips & (y > 0) & (up > 26), np.hypot(wide - 10.0, up - 34.0) - 5.0)  # bolsillos
        if jeans or uniform:
            rear = hips & (y < 0) & (np.abs(wide - 4.9) < 2.8) & (up < 31.6) & (up > 26.0)
            deep(rear, up - 31.2)
            deep(rear, up - 26.6 - np.abs(wide - 4.9) * 0.3)
            deep(rear, np.abs(wide - 4.9) - 2.5)
        else:
            deep(hips & (y < 0) & (np.abs(wide - 4.9) < 2.4), up - 30.0)


def _face(style, names, pos, h, glint, paint):
    x, _y, z = pos.T
    head = (names == "head") & (pos[:, 1] > 2)
    wide = np.abs(x)
    eye_z = h - 3.4
    for sign in (-1, 1):
        dx = x - sign * 6.6
        paint(head & (np.abs(dx) < 2.5) & (np.abs(z - (h + 2.1 - 0.08 * dx * dx)) < (0.5 if style.get("woman") else 0.72)), "hair")
        paint(head & (((x - sign * 10.0) / 2.1) ** 2 + ((z - (h - 7.8)) / 1.2) ** 2 < 1), "blush")
        paint(head & ((dx / 1.7) ** 2 + ((z - eye_z) / 2.75) ** 2 < 1), "line")
        if style.get("woman"):
            paint(head & (np.abs(dx * sign - 2.0) < 0.95) & (np.abs(z - eye_z - 2.0 - (dx * sign - 1.9) * 0.5) < 0.48), "line")
        paint(head & ((dx - 0.5 * glint) ** 2 + (z - eye_z - 1.1) ** 2 < 0.58), "white")
        if style.get("glasses"):
            paint(head & (np.abs(np.hypot(dx / 4.4, (z - eye_z) / 4.4) - 1) < 0.13), "line")
    if style.get("glasses"):
        paint(head & (wide < 2.3) & (np.abs(z - eye_z - 0.8) < 0.5), "line")
    if style.get("mustache"):
        paint(head & (wide < 3.9) & (np.abs(z - (h - 7.4) + 0.10 * wide) < 1.15), "hair")
    mouth = np.isin(names, ("head", "beard")) & (pos[:, 1] > 2)
    paint(mouth & (wide < 2.2) & (np.abs(z - (h - 9.3) - 0.16 * x * x) < 0.42), "line")


# ---------------------------------------------------------------------- dibujo

# Piezas que se funden sin línea entre ellas.
_JOINED = ({"hips", "leg-1"}, {"hips", "leg1"})


def _spread(mask, radius):
    """La máscara crecida `radius` muestras en redondo."""
    out = np.zeros_like(mask)
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            if dx * dx + dy * dy <= radius * radius + 1:
                out |= np.roll(mask, (dy, dx), (0, 1))
    return out


def render(style_name, rotation, kind, index=0):
    """(índices de SLOTS, profundidad) del cuadro, los dos de TALL×CELL. La profundidad es la del arte de las sillas: u + v + z/64
    en casillas, con el personaje en (0.5, 0.5)."""
    style = STYLES[style_name]
    now = pose(kind, index)
    parts, h = model(style, now, SEAT_TWIST * (-1, 1, -1, 1)[rotation] if now["sit"] else 0.0)
    yaw = (math.pi - YAW, YAW, -YAW, YAW - math.pi)[rotation]
    cy, sy = math.cos(yaw), math.sin(yaw)
    right = np.array([-cy, sy, 0], F)
    toward = np.array([sy, cy, 0], F)
    eye = toward * math.cos(math.pi / 6) + np.array([0, 0, 0.5], F)
    up = -toward * 0.5 + np.array([0, 0, math.cos(math.pi / 6)], F)
    wide, high, unit = CELL * SS, TALL * SS, UNIT * SS
    ys, xs = np.mgrid[0:high, 0:wide]
    px = (xs + 0.5 - FEET[0] * SS) / unit
    py = -(ys + 0.5 - FEET[1] * SS) / unit
    field = lambda p: np.stack([fn(p) for _n, _l, fn in parts])  # noqa: E731

    def march(rays, touch):
        """Avanza cada rayo hasta quedar a `touch` del cuerpo: (origen, distancia, si llegó)."""
        origin = (px.ravel()[rays, None] * right + py.ravel()[rays, None] * up + eye * 70).astype(F)
        t, hit, live = np.zeros(len(rays), F), np.zeros(len(rays), bool), np.arange(len(rays))
        for _ in range(80):
            if not len(live):
                break
            d = field(origin[live] - t[live, None] * eye).min(0)
            close = d < touch
            hit[live[close]] = True
            t[live] += np.maximum(d, touch) * 0.85 * ~close
            live = live[~close & (t[live] < 135)]
        return origin, t, hit

    # Primero una pasada gruesa (1 de cada 8×8 muestras) para no seguir los rayos que no tocan nada.
    window = (np.abs(px) < 36) & (py > -14) & (py < 112)
    coarse = np.nonzero((window & (ys % 8 == 4) & (xs % 8 == 4)).ravel())[0]
    reached = np.zeros(high * wide, bool)
    reached[coarse[march(coarse, 2.0)[2]]] = True
    reached = reached.reshape(high, wide)[4::8, 4::8]
    rays = np.nonzero((reached.repeat(8, 0).repeat(8, 1) & window).ravel())[0]
    origin, t, hit = march(rays, 0.04)
    where = rays[hit]
    pos = origin[hit] - t[hit][:, None] * eye
    part = field(pos).argmin(0)
    normal = np.zeros_like(pos)
    for i in np.unique(part):
        mine = part == i
        for axis in range(3):
            step = np.zeros(3, F)
            step[axis] = 0.3
            normal[mine, axis] = parts[i][2](pos[mine] + step) - parts[i][2](pos[mine] - step)
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-6)
    sun = -right * 0.55 + up * 0.6 + eye * 0.6
    light = (normal * (sun / np.linalg.norm(sun))).sum(1)
    names = np.array([name for name, _l, _f in parts])[part]
    base = np.array([SLOT[layer] for _n, layer, _f in parts])[part]

    def paint(mask, slot):
        base[mask] = SLOT[slot]

    _clothes(style, names, pos, now, paint)
    _face(style, names, pos, h, 1 if right[0] < 0 else -1, paint)
    # Dos tonos: base y sombra; el pelo suma un brillo y la cara casi no se oscurece.
    shade = light <= 0.30
    face = np.isin(names, ("head", "ear"))
    shade[face] = light[face] <= -0.22
    shade[names == "neck"] = True
    dark = {SLOT[n]: SLOT[n + "_dark"] for n in SLOTS if n + "_dark" in SLOT}
    color = base.copy()
    for slot, darker in dark.items():
        color[shade & (base == slot)] = darker
    color[np.isin(names, ("hair", "bun", "tail")) & (light > 0.93)] = SLOT["hair_light"]
    for cloth in ("shirt", "pants", "shoes"):  # luz en los bordes que miran al sol
        color[(base == SLOT[cloth]) & (light > 0.95)] = SLOT[cloth + "_light"]
    color[(base == SLOT["white"]) & shade & (names == "torso")] = SLOT["trim_dark"]

    image = np.zeros(high * wide, np.uint8)
    image[where] = color
    ids = np.full(high * wide, -1)
    ids[where] = part
    near = np.full(high * wide, -1e3)
    near[where] = -t[hit]
    image, ids, near = (a.reshape(high, wide) for a in (image, ids, near))
    solid = ids >= 0
    outline = _spread(solid, LINE_OUT) & ~solid
    # Línea interior: del lado de la pieza que está delante.
    label = {name: i for i, name in enumerate(dict.fromkeys(n for n, _l, _f in parts))}
    group = np.array([label[n] for n, _l, _f in parts] + [-1])[ids]
    joined = np.zeros((len(label) + 1, len(label) + 1), bool)
    for pair in _JOINED:
        a, b = [label[n] for n in pair]
        joined[a, b] = joined[b, a] = True
    inner = np.zeros_like(solid)
    border = np.zeros_like(solid)
    for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
        border |= group != np.roll(group, shift, axis)
    ys, xs = np.nonzero(solid & _spread(border, LINE_IN))  # solo cerca de un cambio de pieza
    mine, mine_near, marked = group[ys, xs], near[ys, xs], np.zeros(len(ys), bool)
    for dy in range(-LINE_IN, LINE_IN + 1):
        for dx in range(-LINE_IN, LINE_IN + 1):
            if dx * dx + dy * dy <= LINE_IN * LINE_IN:
                yy, xx = np.clip(ys + dy, 0, high - 1), np.clip(xs + dx, 0, wide - 1)
                other = group[yy, xx]
                marked |= (other != mine) & solid[yy, xx] & ~joined[other, mine] & (mine_near - near[yy, xx] > 0.9)
    inner[ys[marked], xs[marked]] = True
    image[outline | inner] = SLOT["line"]

    # De muestras a pixeles: el color que más se repite.
    blocks = image.reshape(TALL, SS, CELL, SS).transpose(0, 2, 1, 3).reshape(TALL, CELL, SS * SS)
    votes = np.stack([(blocks == i).sum(-1) for i in range(len(SLOTS))])
    votes[0] = np.where(votes[0] * 2 > SS * SS, 99, -1)
    # El brillo del ojo es chico: gana con un tercio de las muestras.
    votes[SLOT["white"]] = np.where(votes[SLOT["white"]] >= 4, votes[SLOT["white"]] + 3, votes[SLOT["white"]])
    out = votes.argmax(0).astype(np.uint8)
    depth = np.full(high * wide, -1e9)
    depth[where] = 1.0 + 0.018042 * (pos * toward).sum(1) + pos[:, 2] / 64.0
    depth = depth.reshape(TALL, SS, CELL, SS).max((1, 3))
    return out, depth
