"""Model layer of CubeLevelEditor (no tkinter, so it can be tested without a GUI).

- KindRegistry : kinds.json (Kind names, display colors, props fields and defaults, matching component)
- Block / MapData : reading and writing the map JSON (DESIGN.md chapter 5)
- validate() : map validation (number of starts, overlaps, path points, etc.)
- spline_curve() / path_line() : path lines (curved paths use the same centripetal Catmull-Rom as MoverSystem's mover_spline_route_component)
- EditSession : edit operations (place, erase, paint, select, move, duplicate, rotate, copy / paste) with undo / redo
- MapLibrary : the map folder (list, new, duplicate, rename, reorder, delete)

Coordinates use the same axes as UEFN (x forward, y right, z up). Positions and sizes are in cells (1 cell = map.cell cm).
pos is the minimum corner of the block's bottom face. rot is in 90-degree steps around the vertical axis (0-3, same direction as UEFN yaw = turning from x toward y).
size is the size before rotation. When rot is odd, x and y are swapped in the footprint (the area occupied on the floor).
"""
import contextlib
import copy
import datetime
import json
import math
import os
import re

FORMAT = 1
ID_RE = re.compile(r"^[A-Za-z0-9]+$")
MAX_COORD = 100000  # cells; a sanity limit for positions and sizes read from a file
PROP_TYPES = ("int", "float", "bool", "string", "enum", "points")
BLOCK_KEYS = ("id", "kind", "pos", "size", "rot", "color", "props")
MAP_KEYS = ("format", "id", "name", "order", "origin", "cell", "card", "blocks")
# Map card (info shown in map selection; push writes it to card_info_component on the map root). name and order come from the map's own fields
CARD_KEYS = ("subtitle", "description", "badge", "accent", "thumbnail")
HEX_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")


def normalize_card(d):
    """Reduce a card dict to strings for CARD_KEYS (empty fields are dropped). Unknown keys are kept, not discarded."""
    if not d:
        return {}
    if not isinstance(d, dict):
        raise ValueError("card must be a dict")
    out = {}
    for k, v in d.items():
        if v is None or v == "":
            continue
        out[k] = str(v) if k in CARD_KEYS else v
    return out


def hex_to_rgb(text):
    """"#RRGGBB" -> {"r": ..., "g": ..., "b": ...} (0.0-1.0; the shape of a UEFN color @editable)."""
    if not HEX_RE.match(text or ""):
        raise ValueError("color must be #RRGGBB: %r" % (text,))
    return {"r": round(int(text[1:3], 16) / 255.0, 4), "g": round(int(text[3:5], 16) / 255.0, 4),
            "b": round(int(text[5:7], 16) / 255.0, 4)}


def _read_json(path):
    with open(path, encoding="utf-8-sig") as f:
        return json.load(f)


def _write_text_atomic(path, text):
    folder = os.path.dirname(os.path.abspath(path))
    os.makedirs(folder, exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, path)


def write_json(path, data):
    _write_text_atomic(path, json.dumps(data, ensure_ascii=False, indent=2) + "\n")


# ---------------------------------------------------------------- Kind definitions


class PropDef:
    """One props field of a Kind. type: int / float / bool / string / enum / points (a list of cell points [x,y,z])."""

    def __init__(self, d):
        self.name = d["name"]
        self.type = d.get("type", "string")
        if self.type not in PROP_TYPES:
            raise ValueError("unknown props type: %s (%s)" % (self.type, self.name))
        self.label = d.get("label", self.name)
        self.values = list(d.get("values", []))
        self.min = d.get("min")
        self.max = d.get("max")
        self.min_items = int(d.get("min_items", 0))
        self.required = bool(d.get("required", False))  # validation error when empty ("" or [])
        self.help = d.get("help", "")
        # points only: with {"closed_prop": name of the bool prop that says whether it is closed, "subdivisions": subdivisions per segment}, the points are joined by a curve
        curve = d.get("curve")
        self.curve = dict(curve) if isinstance(curve, dict) else None
        self.default = d.get("default", self._zero())

    def _zero(self):
        return {"int": 0, "float": 0.0, "bool": False, "string": "", "points": [],
                "enum": self.values[0] if self.values else ""}[self.type]

    def default_value(self):
        return copy.deepcopy(self.default)

    def coerce(self, v):
        """Coerce the value to the type. Raises ValueError (with a readable message) when it does not fit."""
        t = self.type
        try:
            if t == "int":
                if isinstance(v, bool):
                    raise ValueError
                if isinstance(v, str):
                    v = v.strip()
                f = float(v)
                if f != int(f):
                    raise ValueError
                v = int(f)
            elif t == "float":
                if isinstance(v, bool):
                    raise ValueError
                v = float(v.strip() if isinstance(v, str) else v)
            elif t == "bool":
                if isinstance(v, str):
                    s = v.strip().lower()
                    if s not in ("true", "false", "1", "0"):
                        raise ValueError
                    v = s in ("true", "1")
                elif not isinstance(v, bool):
                    raise ValueError
            elif t == "string":
                v = str(v)
            elif t == "enum":
                v = str(v)
                if self.values and v not in self.values:
                    raise ValueError
            elif t == "points":
                if not isinstance(v, (list, tuple)):
                    raise ValueError
                pts = []
                for p in v:
                    if not isinstance(p, (list, tuple)) or len(p) != 3:
                        raise ValueError
                    q = []
                    for c in p:
                        if isinstance(c, bool) or float(c) != int(float(c)):
                            raise ValueError
                        q.append(int(float(c)))
                    pts.append(q)
                v = pts
        except (TypeError, ValueError):
            if t == "enum":
                raise ValueError("%s must be one of %s" % (self.label, " / ".join(self.values)))
            if t == "points":
                raise ValueError("%s must be a list of [x, y, z] (integers)" % self.label)
            raise ValueError("%s must be %s" % (self.label, {"int": "an integer", "float": "a number", "bool": "true / false",
                                                             "string": "a string"}[t]))
        if t in ("int", "float"):
            if self.min is not None and v < self.min:
                raise ValueError("%s must be at least %s" % (self.label, self.min))
            if self.max is not None and v > self.max:
                raise ValueError("%s must be at most %s" % (self.label, self.max))
        return v


class KindDef:
    def __init__(self, d):
        self.name = d["name"]
        if not ID_RE.match(self.name):
            raise ValueError("Kind names must be alphanumeric only: %r" % self.name)
        self.label = d.get("label", self.name)
        self.color = d.get("color", "#cccccc")
        self.component = d.get("component", "")
        self.help = d.get("help", "")
        self.default_size = [int(v) for v in d.get("default_size", [1, 1, 1])]
        count = d.get("count", {})
        self.count_min = count.get("min")
        self.count_max = count.get("max")
        self.props = [PropDef(p) for p in d.get("props", [])]

    def prop(self, name):
        for p in self.props:
            if p.name == name:
                return p
        return None

    def default_props(self):
        return {p.name: p.default_value() for p in self.props}

    def points_props(self):
        return [p for p in self.props if p.type == "points"]


class KindRegistry:
    """Contents of kinds.json. To switch games, replace only kinds.json."""

    def __init__(self, data, path=None):
        self.path = path
        self.data = data
        self.game = data.get("game", "")
        self.default_cell = int(data.get("default_cell", 200))
        self.colors = dict(data.get("colors", {"default": None}))
        self.colors.setdefault("default", None)
        self.kinds = {}
        self.order = []
        for kd in data.get("kinds", []):
            k = KindDef(kd)
            if k.name in self.kinds:
                raise ValueError("duplicate Kind: %s" % k.name)
            self.kinds[k.name] = k
            self.order.append(k.name)
        if not self.order:
            raise ValueError("kinds.json has no Kind")
        self.new_map_template = list(data.get("new_map_template", []))

    @classmethod
    def load(cls, path):
        return cls(_read_json(path), path)

    def get(self, name):
        return self.kinds.get(name)

    def display_color(self, block):
        c = self.colors.get(block.color) if block.color != "default" else None
        if c:
            return c
        k = self.kinds.get(block.kind)
        return k.color if k else "#ff00ff"


# ---------------------------------------------------------------- Path curves


def _dist(a, b):
    return sum((x - y) ** 2 for x, y in zip(a, b)) ** 0.5


def _catmull_rom_point(p0, p1, p2, p3, u):
    """Centripetal Catmull-Rom (Barry–Goldman). The point at parameter u (0-1) on the segment p1 -> p2.
    Same formula as MoverSystem's CatmullRomPoint (MoverSplineRouteComponent.verse)."""
    t1 = max(_dist(p0, p1) ** 0.5, 0.0001)
    t2 = t1 + max(_dist(p1, p2) ** 0.5, 0.0001)
    t3 = t2 + max(_dist(p2, p3) ** 0.5, 0.0001)
    t = t1 + (t2 - t1) * u

    def lerp(a, wa, b, wb):
        return [x * wa + y * wb for x, y in zip(a, b)]

    a1 = lerp(p0, (t1 - t) / t1, p1, t / t1)
    a2 = lerp(p1, (t2 - t) / (t2 - t1), p2, (t - t1) / (t2 - t1))
    a3 = lerp(p2, (t3 - t) / (t3 - t2), p3, (t - t2) / (t3 - t2))
    b1 = lerp(a1, (t2 - t) / t2, a2, t / t2)
    b2 = lerp(a2, (t3 - t) / (t3 - t1), a3, (t - t1) / (t3 - t1))
    return lerp(b1, (t2 - t) / (t2 - t1), b2, (t - t1) / (t2 - t1))


def _control_point(points, i, closed):
    n = len(points)
    if closed:
        return list(points[i % n])
    if 0 <= i < n:
        return list(points[i])
    if i < 0:
        return [2 * a - b for a, b in zip(points[0], points[1])]
    return [2 * a - b for a, b in zip(points[n - 1], points[n - 2])]


def spline_curve(points, closed=False, subdivisions=8):
    """Points of the curve through the given points, split into `subdivisions` straight pieces per segment (a list of float [x, y, z]).
    Same as MoverSystem's mover_spline_route_component: with 2 points or fewer nothing is split (straight line); when closed, last -> first is also a segment
    (the last point equals the first); at open ends a point mirrored about the end is added outside."""
    pts = [[float(c) for c in p] for p in points]
    n = len(pts)
    if n <= 1:
        return pts
    steps = 1 if n <= 2 else max(1, min(64, int(subdivisions)))
    segments = n if closed else n - 1
    out = []
    for k in range(segments):
        p0, p1, p2, p3 = (_control_point(pts, k + d, closed) for d in (-1, 0, 1, 2))
        for j in range(steps):
            out.append(_catmull_rom_point(p0, p1, p2, p3, j / float(steps)))
    out.append(_control_point(pts, segments, closed))
    return out


def polyline_length(line):
    return sum(_dist(a, b) for a, b in zip(line, line[1:]))


def path_line(block, pd):
    """Line of a block's path (a points prop): (points (float; same meaning as pos), whether it is closed, whether it is curved).
    With pd.curve it is a curve (closed or not comes from the bool prop named by curve.closed_prop); otherwise the points are joined by straight lines as is."""
    try:
        pts = pd.coerce(block.props.get(pd.name, []))
    except ValueError:
        return [], False, False
    if not pd.curve:
        return [[float(c) for c in p] for p in pts], False, False
    cp = pd.curve.get("closed_prop")
    closed = bool(block.props.get(cp, False)) if cp else bool(pd.curve.get("closed", False))
    if isinstance(block.props.get(cp), str):
        closed = block.props.get(cp).strip().lower() in ("true", "1")
    return spline_curve(pts, closed, pd.curve.get("subdivisions", 8)), closed and len(pts) >= 2, True


# ---------------------------------------------------------------- Blocks and maps


def box_intersects(a, b):
    """a, b = (x0, y0, z0, x1, y1, z1) (x1 etc. are exclusive)."""
    return a[0] < b[3] and b[0] < a[3] and a[1] < b[4] and b[1] < a[4] and a[2] < b[5] and b[2] < a[5]


def footprint_of(size, rot):
    sx, sy, sz = size
    return (sy, sx, sz) if rot % 2 else (sx, sy, sz)


class Block:
    __slots__ = ("id", "kind", "pos", "size", "rot", "color", "props", "extra")

    def __init__(self, id, kind, pos, size=(1, 1, 1), rot=0, color="default", props=None, extra=None):
        self.id = str(id)
        self.kind = str(kind)
        self.pos = [int(v) for v in pos]
        self.size = [int(v) for v in size]
        self.rot = int(rot) % 4
        self.color = color or "default"
        self.props = copy.deepcopy(props) if props else {}
        self.extra = copy.deepcopy(extra) if extra else {}

    @property
    def footprint(self):
        return footprint_of(self.size, self.rot)

    @property
    def box(self):
        fx, fy, fz = self.footprint
        x, y, z = self.pos
        return (x, y, z, x + fx, y + fy, z + fz)

    def box_at(self, pos):
        fx, fy, fz = self.footprint
        return (pos[0], pos[1], pos[2], pos[0] + fx, pos[1] + fy, pos[2] + fz)

    def contains(self, x, y, z):
        b = self.box
        return b[0] <= x < b[3] and b[1] <= y < b[4] and b[2] <= z < b[5]

    def on_layer(self, z):
        return self.pos[2] <= z < self.pos[2] + self.footprint[2]

    def to_dict(self):
        d = {"id": self.id, "kind": self.kind, "pos": list(self.pos), "size": list(self.size), "rot": self.rot,
             "color": self.color, "props": copy.deepcopy(self.props)}
        d.update(copy.deepcopy(self.extra))
        return d

    @classmethod
    def from_dict(cls, d):
        if not isinstance(d, dict):
            raise ValueError("block is not a dict: %r" % (d,))
        for k in ("id", "kind", "pos"):
            if k not in d:
                raise ValueError("block has no %s: %r" % (k, d))
        pos, size = d["pos"], d.get("size", [1, 1, 1])
        if len(pos) != 3 or len(size) != 3:
            raise ValueError("block %s: pos / size must be 3 numbers" % d.get("id"))
        if any(abs(v) > MAX_COORD for v in pos) or any(abs(v) > MAX_COORD for v in size):
            raise ValueError("block %s: pos / size out of range (limit %d cells)" % (d.get("id"), MAX_COORD))
        extra = {k: v for k, v in d.items() if k not in BLOCK_KEYS}
        return cls(d["id"], d["kind"], pos, size, d.get("rot", 0), d.get("color", "default"), d.get("props") or {}, extra)

    def clone(self, new_id=None):
        b = Block.from_dict(self.to_dict())
        if new_id:
            b.id = new_id
        return b


class MapData:
    def __init__(self, id, name="", order=0, origin=(0, 0, 0), cell=200, blocks=None, extra=None, card=None):
        self.id = str(id)
        self.name = name
        self.order = int(order)
        self.card = normalize_card(card)
        self.origin = [float(v) if float(v) != int(float(v)) else int(float(v)) for v in origin]
        self.cell = int(cell)
        self.blocks = list(blocks or [])
        self.extra = copy.deepcopy(extra) if extra else {}
        self.path = None

    # ---- JSON
    @classmethod
    def from_dict(cls, d):
        if not isinstance(d, dict):
            raise ValueError("map JSON is not a dict")
        fmt = d.get("format", FORMAT)
        if fmt != FORMAT:
            raise ValueError("cannot read format %s (only %s)" % (fmt, FORMAT))
        if "id" not in d:
            raise ValueError("map has no id")
        # The id becomes part of file names (<maps>/<id>.json, .pushed/<id>.json), so refuse anything else at load time
        if not isinstance(d["id"], str) or not ID_RE.match(d["id"]):
            raise ValueError("map id must be alphanumeric only: %r" % (d["id"],))
        origin = d.get("origin", [0, 0, 0])
        if len(origin) != 3:
            raise ValueError("origin must be 3 numbers")
        extra = {k: v for k, v in d.items() if k not in MAP_KEYS}
        return cls(d["id"], d.get("name", ""), d.get("order", 0), origin, d.get("cell", 200),
                   [Block.from_dict(b) for b in d.get("blocks", [])], extra, d.get("card"))

    def to_dict(self):
        d = {"format": FORMAT, "id": self.id, "name": self.name, "order": self.order, "origin": list(self.origin),
             "cell": self.cell}
        if self.card:
            d["card"] = copy.deepcopy(self.card)
        d.update(copy.deepcopy(self.extra))
        d["blocks"] = [b.to_dict() for b in self.blocks]
        return d

    def to_json(self):
        """One block per line, for readability and clean diffs."""
        d = self.to_dict()
        blocks = d.pop("blocks")
        lines = ["{"]
        for k, v in d.items():
            lines.append("  %s: %s," % (json.dumps(k), json.dumps(v, ensure_ascii=False)))
        if blocks:
            lines.append('  "blocks": [')
            lines.append(",\n".join("    " + json.dumps(b, ensure_ascii=False) for b in blocks))
            lines.append("  ]")
        else:
            lines.append('  "blocks": []')
        lines.append("}")
        return "\n".join(lines) + "\n"

    @classmethod
    def load(cls, path):
        m = cls.from_dict(_read_json(path))
        m.path = path
        return m

    def save(self, path=None):
        path = path or self.path
        if not path:
            raise ValueError("no save path")
        _write_text_atomic(path, self.to_json())
        self.path = path

    def copy(self):
        m = MapData.from_dict(self.to_dict())
        m.path = self.path
        return m

    # ---- Queries
    def block(self, bid):
        for b in self.blocks:
            if b.id == bid:
                return b
        return None

    def next_block_id(self, prefix="b", taken=()):
        used = {b.id for b in self.blocks} | set(taken)
        n = 0
        pat = re.compile(r"^%s(\d+)$" % re.escape(prefix))
        for i in used:
            mm = pat.match(i)
            if mm:
                n = max(n, int(mm.group(1)))
        while True:
            n += 1
            cand = "%s%04d" % (prefix, n)
            if cand not in used:
                return cand

    def blocks_at(self, x, y, z):
        return [b for b in self.blocks if b.contains(x, y, z)]

    def is_free(self, box, ignore=()):
        return not any(box_intersects(box, b.box) for b in self.blocks if b.id not in ignore)

    def bounds(self, blocks=None):
        bs = self.blocks if blocks is None else blocks
        if not bs:
            return None
        boxes = [b.box for b in bs]
        return (min(b[0] for b in boxes), min(b[1] for b in boxes), min(b[2] for b in boxes),
                max(b[3] for b in boxes), max(b[4] for b in boxes), max(b[5] for b in boxes))


# ---------------------------------------------------------------- Validation


class Issue:
    def __init__(self, level, message, block_id=None):
        self.level = level  # "error" / "warning"
        self.message = message
        self.block_id = block_id

    def __repr__(self):
        return "%s: %s" % ("Error" if self.level == "error" else "Warning", self.message)


def validate(m, reg):
    """Validate the map and return a list of Issue (errors first)."""
    out = []

    def err(msg, bid=None):
        out.append(Issue("error", msg, bid))

    def warn(msg, bid=None):
        out.append(Issue("warning", msg, bid))

    if not ID_RE.match(m.id):
        err('Map id "%s" must be alphanumeric only (it is used in entity names)' % m.id)
    if not str(m.name).strip():
        warn("Map name is empty")
    if m.cell <= 0:
        err("cell (cm per cell) must be 1 or more")
    accent = (m.card or {}).get("accent")
    if accent and not HEX_RE.match(accent):
        err('Card color "%s" must be #RRGGBB' % accent)

    seen = {}
    counts = {}
    for b in m.blocks:
        tag = "Block %s" % b.id
        if not ID_RE.match(b.id):
            err("%s: id must be alphanumeric only" % tag, b.id)
        if b.id in seen:
            err("%s: duplicate id" % tag, b.id)
        seen[b.id] = b
        kd = reg.get(b.kind)
        if kd is None:
            err('%s: Kind "%s" is not in kinds.json' % (tag, b.kind), b.id)
            continue
        counts[b.kind] = counts.get(b.kind, 0) + 1
        if any(s < 1 for s in b.size):
            err("%s: size must be 1 or more" % tag, b.id)
        if b.color not in reg.colors:
            warn('%s: color "%s" is not in the colors of kinds.json' % (tag, b.color), b.id)
        for name, val in b.props.items():
            pd = kd.prop(name)
            if pd is None:
                warn('%s: prop "%s" is not a field of %s (push ignores it)' % (tag, name, b.kind), b.id)
                continue
            try:
                v = pd.coerce(val)
            except ValueError as ex:
                err("%s: %s" % (tag, ex), b.id)
                continue
            if pd.type == "points" and len(v) < pd.min_items:
                err("%s: %s has %d point(s) (needs at least %d)" % (tag, pd.label, len(v), pd.min_items), b.id)
        for pd in kd.props:
            if pd.name not in b.props and pd.type == "points" and pd.min_items > 0:
                err("%s: %s is missing (needs at least %d point(s))" % (tag, pd.label, pd.min_items), b.id)
            elif pd.required and b.props.get(pd.name, pd.default_value()) in ("", None, []):
                err("%s: %s is empty (required)" % (tag, pd.label), b.id)

    for name in reg.order:
        kd = reg.kinds[name]
        n = counts.get(name, 0)
        if kd.count_min is not None and kd.count_max is not None and kd.count_min == kd.count_max and n != kd.count_min:
            err("%s (%s): exactly %d required (now %d)" % (kd.label, name, kd.count_min, n))
        else:
            if kd.count_min is not None and n < kd.count_min:
                err("%s (%s): at least %d required (now %d)" % (kd.label, name, kd.count_min, n))
            if kd.count_max is not None and n > kd.count_max:
                err("%s (%s): at most %d allowed (now %d)" % (kd.label, name, kd.count_max, n))

    # Overlaps (sweep along x)
    blocks = sorted(m.blocks, key=lambda b: b.box[0])
    active = []
    for b in blocks:
        bb = b.box
        active = [a for a in active if a.box[3] > bb[0]]
        for a in active:
            if box_intersects(a.box, bb):
                err("Blocks %s and %s overlap each other" % (a.id, b.id), b.id)
        active.append(b)

    # Paths (points): first point vs. block position, and whether any point overlaps another block.
    # Blocks are bucketed on a coarse x/y grid so each point is only compared with the blocks near it
    # (same result as comparing with every block, in map order).
    cell = 8
    order = {o.id: n for n, o in enumerate(m.blocks)}
    buckets = {}
    for o in m.blocks:
        ob = o.box
        for gx in range(int(math.floor(ob[0] / cell)), int(math.floor((ob[3] - 1e-9) / cell)) + 1):
            for gy in range(int(math.floor(ob[1] / cell)), int(math.floor((ob[4] - 1e-9) / cell)) + 1):
                buckets.setdefault((gx, gy), []).append(o)

    def hits(box, skip_id):
        found = {}
        for gx in range(int(math.floor(box[0] / cell)), int(math.floor((box[3] - 1e-9) / cell)) + 1):
            for gy in range(int(math.floor(box[1] / cell)), int(math.floor((box[4] - 1e-9) / cell)) + 1):
                for o in buckets.get((gx, gy), ()):
                    if o.id != skip_id and o.id not in found and box_intersects(box, o.box):
                        found[o.id] = order[o.id]
        return sorted(found, key=found.get)

    for b in m.blocks:
        kd = reg.get(b.kind)
        if kd is None:
            continue
        for pd in kd.points_props():
            try:
                pts = pd.coerce(b.props.get(pd.name, []))
            except ValueError:
                continue
            if pts and list(pts[0]) != list(b.pos):
                warn("Block %s: %s first point %s differs from the block position %s (the block jumps from where it starts to the first point)"
                     % (b.id, pd.label, pts[0], b.pos), b.id)
            for i, p in enumerate(pts):
                box = b.box_at(p)
                hit = hits(box, b.id)
                if hit:
                    warn("Block %s: %s point %d %s overlaps %s" % (b.id, pd.label, i + 1, p, ", ".join(hit)), b.id)
            if pd.curve:
                line, closed, _ = path_line(b, pd)
                cp = pd.curve.get("closed_prop")
                if cp and b.props.get(cp) and len(pts) == 2:
                    warn("Block %s: closed with 2 points (it only goes back and forth on a line; use 3 or more for a loop)" % b.id, b.id)
                hit = []
                for q in line:
                    for oid in hits(b.box_at(q), b.id):
                        if oid not in hit:
                            hit.append(oid)
                if hit:
                    warn("Block %s: the path curve overlaps %s along the way" % (b.id, ", ".join(hit)), b.id)

    out.sort(key=lambda i: 0 if i.level == "error" else 1)
    return out


def has_errors(issues):
    return any(i.level == "error" for i in issues)


# ---------------------------------------------------------------- Editing (with undo / redo)


class Clipboard:
    """Kept outside the session so blocks can be pasted across maps. blocks are dicts with the bbox minimum corner moved to 0."""

    def __init__(self):
        self.blocks = []


SHARED_CLIPBOARD = Clipboard()


def _rotate_box(box, ox, oy, w, h, turns):
    """Rotate box (x0,y0,z0,x1,y1,z1) by 90 degrees x turns (x -> y direction), together with the area whose minimum corner is (ox, oy) and size is w x h.
    The area's minimum corner does not move (4 turns return to the start; no half cells appear)."""
    x0, y0, z0, x1, y1, z1 = box
    for _ in range(turns % 4):
        # Coordinates inside the area: (x, y) -> (h - y, x). After the turn the area is h x w
        lx0, lx1, ly0, ly1 = x0 - ox, x1 - ox, y0 - oy, y1 - oy
        x0, x1 = ox + h - ly1, ox + h - ly0
        y0, y1 = oy + lx0, oy + lx1
        w, h = h, w
    return (x0, y0, z0, x1, y1, z1)


class EditSession:
    """Editing of one map. Every change goes through here and is recorded for undo / redo."""

    def __init__(self, map_data, registry, clipboard=None, undo_limit=200):
        self.map = map_data
        self.reg = registry
        self.clipboard = clipboard or SHARED_CLIPBOARD
        self.selection = set()
        self.undo_stack = []
        self.redo_stack = []
        self.undo_limit = undo_limit
        self.dirty = False
        self._depth = 0
        self._before = None

    # ---- Undo / redo
    def _snap(self):
        return (self.map.to_dict(), sorted(self.selection))

    def _restore(self, s):
        path = self.map.path
        self.map = MapData.from_dict(s[0])
        self.map.path = path
        self.selection = {i for i in s[1] if self.map.block(i)}

    @contextlib.contextmanager
    def batch(self):
        """Group the changes made inside into a single undo step (can be nested). Nothing is recorded if nothing changed."""
        if self._depth == 0:
            self._before = self._snap()
        self._depth += 1
        try:
            yield
        finally:
            self._depth -= 1
            if self._depth == 0:
                if self._before[0] != self.map.to_dict():
                    self.undo_stack.append(self._before)
                    del self.undo_stack[:-self.undo_limit]
                    self.redo_stack.clear()
                    self.dirty = True
                self._before = None

    def can_undo(self):
        return bool(self.undo_stack)

    def can_redo(self):
        return bool(self.redo_stack)

    def undo(self):
        if not self.undo_stack:
            return False
        self.redo_stack.append(self._snap())
        self._restore(self.undo_stack.pop())
        self.dirty = True
        return True

    def redo(self):
        if not self.redo_stack:
            return False
        self.undo_stack.append(self._snap())
        self._restore(self.redo_stack.pop())
        self.dirty = True
        return True

    def mark_saved(self):
        self.dirty = False

    # ---- Selection
    def select(self, ids, add=False):
        ids = {i for i in ids if self.map.block(i)}
        self.selection = (self.selection | ids) if add else ids

    def toggle(self, bid):
        if bid in self.selection:
            self.selection.discard(bid)
        elif self.map.block(bid):
            self.selection.add(bid)

    def select_rect(self, x0, y0, x1, y1, z=None, add=False):
        """Select blocks touching cells (x0..x1, y0..y1) (inclusive). With z, only those on that layer."""
        xa, xb = sorted((x0, x1))
        ya, yb = sorted((y0, y1))
        box = (xa, ya, -10 ** 9 if z is None else z, xb + 1, yb + 1, 10 ** 9 if z is None else z + 1)
        self.select([b.id for b in self.map.blocks if box_intersects(box, b.box)], add)

    def selected_blocks(self):
        return [b for b in self.map.blocks if b.id in self.selection]

    def clear_selection(self):
        self.selection = set()

    # ---- Place, paint, erase
    def make_block(self, kind, pos, size=None, rot=0, color="default", props=None, taken=()):
        kd = self.reg.get(kind)
        if kd is None:
            raise ValueError('Kind "%s" is not in kinds.json' % kind)
        p = kd.default_props()
        if props:
            p.update(copy.deepcopy(props))
        b = Block(self.map.next_block_id(taken=taken), kind, pos, size or kd.default_size, rot, color, p)
        for pd in kd.points_props():
            if not b.props.get(pd.name) and pd.min_items:
                # Default path: the current position and 3 cells forward
                b.props[pd.name] = [list(b.pos), [b.pos[0] + 3, b.pos[1], b.pos[2]]]
        return b

    def place(self, kind, x, y, z, size=None, rot=0):
        """Place if the space is free. Returns the placed block (None when it would overlap)."""
        b = self.make_block(kind, (x, y, z), size, rot)
        if not self.map.is_free(b.box):
            return None
        with self.batch():
            self.map.blocks.append(b)
        return b

    def fill_rect(self, kind, x0, y0, x1, y1, z):
        """Fill the free cells of the rectangle (inclusive) on layer z with boxes as large as possible (height 1)."""
        xa, xb = sorted((x0, x1))
        ya, yb = sorted((y0, y1))
        free = {(x, y) for x in range(xa, xb + 1) for y in range(ya, yb + 1)
                if not self.map.blocks_at(x, y, z)}
        made = []
        with self.batch():
            for x in range(xa, xb + 1):
                for y in range(ya, yb + 1):
                    if (x, y) not in free:
                        continue
                    w = 1
                    while (x, y + w) in free:
                        w += 1
                    h = 1
                    while all((x + h, y + k) in free for k in range(w)):
                        h += 1
                    for i in range(h):
                        for k in range(w):
                            free.discard((x + i, y + k))
                    b = self.make_block(kind, (x, y, z), (h, w, 1), 0, taken=[m.id for m in made])
                    self.map.blocks.append(b)
                    made.append(b)
        return made

    def erase(self, ids):
        ids = set(ids)
        if not ids:
            return 0
        with self.batch():
            before = len(self.map.blocks)
            self.map.blocks = [b for b in self.map.blocks if b.id not in ids]
            self.selection -= ids
        return before - len(self.map.blocks)

    def erase_at(self, x, y, z):
        return self.erase([b.id for b in self.map.blocks_at(x, y, z)])

    def erase_rect(self, x0, y0, x1, y1, z):
        xa, xb = sorted((x0, x1))
        ya, yb = sorted((y0, y1))
        box = (xa, ya, z, xb + 1, yb + 1, z + 1)
        return self.erase([b.id for b in self.map.blocks if box_intersects(box, b.box)])

    # ---- Move, duplicate, rotate
    def _shift_points(self, b, dx, dy, dz):
        kd = self.reg.get(b.kind)
        if not kd:
            return
        for pd in kd.points_props():
            pts = b.props.get(pd.name)
            if isinstance(pts, list):
                b.props[pd.name] = [[p[0] + dx, p[1] + dy, p[2] + dz] for p in pts]

    def move(self, ids, dx, dy, dz=0):
        bs = [b for b in self.map.blocks if b.id in set(ids)]
        if not bs or (dx, dy, dz) == (0, 0, 0):
            return False
        with self.batch():
            for b in bs:
                b.pos = [b.pos[0] + dx, b.pos[1] + dy, b.pos[2] + dz]
                self._shift_points(b, dx, dy, dz)
        return True

    def duplicate(self, ids, offset=None):
        """Duplicate and select the copies. Without offset, they go to the right (+y) of the selected area."""
        bs = [b for b in self.map.blocks if b.id in set(ids)]
        if not bs:
            return []
        if offset is None:
            bb = self.map.bounds(bs)
            offset = (0, bb[4] - bb[1], 0)
        new = []
        with self.batch():
            for b in bs:
                c = b.clone(self.map.next_block_id(taken=[n.id for n in new]))
                c.pos = [c.pos[0] + offset[0], c.pos[1] + offset[1], c.pos[2] + offset[2]]
                self._shift_points(c, *offset)
                self.map.blocks.append(c)
                new.append(c)
            self.selection = {c.id for c in new}
        return [c.id for c in new]

    def rotate(self, ids, turns=1):
        """Rotate the selected blocks together by 90 degrees x turns (the area's minimum corner does not move; path points rotate too)."""
        bs = [b for b in self.map.blocks if b.id in set(ids)]
        if not bs or turns % 4 == 0:
            return False
        bb = self.map.bounds(bs)
        ox, oy, w, h = bb[0], bb[1], bb[3] - bb[0], bb[4] - bb[1]
        with self.batch():
            for b in bs:
                nb = _rotate_box(b.box, ox, oy, w, h, turns)
                kd = self.reg.get(b.kind)
                if kd:
                    for pd in kd.points_props():
                        pts = b.props.get(pd.name)
                        if isinstance(pts, list):
                            b.props[pd.name] = [list(_rotate_box(b.box_at(p), ox, oy, w, h, turns)[:3]) for p in pts]
                b.rot = (b.rot + turns) % 4
                b.pos = [nb[0], nb[1], nb[2]]
        return True

    # ---- Changing values
    def update_block(self, bid, **fields):
        """Change pos / size / rot / color / kind / props (replaces all props). Raises ValueError when a value does not fit."""
        b = self.map.block(bid)
        if b is None:
            raise ValueError("block %s does not exist" % bid)
        new = b.clone()
        if "kind" in fields and fields["kind"] != b.kind:
            kd = self.reg.get(fields["kind"])
            if kd is None:
                raise ValueError('Kind "%s" is not in kinds.json' % fields["kind"])
            props = kd.default_props()
            for k, v in b.props.items():
                if kd.prop(k):
                    props[k] = v
            new.kind = kd.name
            new.props = props
            for pd in kd.points_props():
                if not new.props.get(pd.name) and pd.min_items:
                    new.props[pd.name] = [list(new.pos), [new.pos[0] + 3, new.pos[1], new.pos[2]]]
        if "pos" in fields:
            p = [int(v) for v in fields["pos"]]
            if len(p) != 3:
                raise ValueError("position must be 3 integers")
            d = [p[i] - b.pos[i] for i in range(3)]
            new.pos = p
            if "props" not in fields:
                self._shift_points(new, *d)
        if "size" in fields:
            s = [int(v) for v in fields["size"]]
            if len(s) != 3 or any(v < 1 for v in s):
                raise ValueError("size must be 3 integers of 1 or more")
            new.size = s
        if "rot" in fields:
            r = int(fields["rot"])
            if not 0 <= r <= 3:
                raise ValueError("rotation must be 0-3 (90-degree steps)")
            new.rot = r
        if "color" in fields:
            new.color = fields["color"] or "default"
        if "props" in fields:
            kd = self.reg.get(new.kind)
            props = {}
            for k, v in fields["props"].items():
                pd = kd.prop(k) if kd else None
                props[k] = pd.coerce(v) if pd else v
            new.props = props
        with self.batch():
            i = self.map.blocks.index(b)
            self.map.blocks[i] = new
        return new

    def set_prop(self, bid, name, value):
        b = self.map.block(bid)
        props = dict(b.props)
        props[name] = value
        return self.update_block(bid, props=props)

    def update_map(self, **fields):
        with self.batch():
            if "name" in fields:
                self.map.name = str(fields["name"])
            if "order" in fields:
                self.map.order = int(fields["order"])
            if "card" in fields:
                card = normalize_card(fields["card"])
                if card.get("accent"):
                    hex_to_rgb(card["accent"])  # check the format
                self.map.card = card
            if "origin" in fields:
                o = [float(v) for v in fields["origin"]]
                if len(o) != 3:
                    raise ValueError("origin must be 3 numbers")
                self.map.origin = [int(v) if v == int(v) else v for v in o]
            if "cell" in fields:
                c = int(fields["cell"])
                if c < 1:
                    raise ValueError("cell must be 1 or more")
                self.map.cell = c

    # ---- Copy / paste
    def copy(self, ids=None):
        bs = [b for b in self.map.blocks if b.id in set(self.selection if ids is None else ids)]
        if not bs:
            return 0
        bb = self.map.bounds(bs)
        out = []
        for b in bs:
            c = b.clone()
            d = (-bb[0], -bb[1], -bb[2])
            c.pos = [c.pos[0] + d[0], c.pos[1] + d[1], c.pos[2] + d[2]]
            self._shift_points(c, *d)
            out.append(c.to_dict())
        self.clipboard.blocks = out
        return len(out)

    def paste(self, x, y, z):
        """Paste with the minimum corner of the clipboard area at (x, y, z). Selects what was pasted."""
        if not self.clipboard.blocks:
            return []
        new = []
        with self.batch():
            for d in self.clipboard.blocks:
                c = Block.from_dict(d)
                if not self.reg.get(c.kind):
                    continue
                c.id = self.map.next_block_id(taken=[n.id for n in new])
                c.pos = [c.pos[0] + x, c.pos[1] + y, c.pos[2] + z]
                self._shift_points(c, x, y, z)
                self.map.blocks.append(c)
                new.append(c)
            self.selection = {c.id for c in new}
        return [c.id for c in new]


# ---------------------------------------------------------------- Map folder


class MapLibrary:
    """The map folder. <folder>/<id>.json. Entries starting with '.' (.pushed / .trash) are not listed."""

    def __init__(self, folder, registry=None, origin_spacing=20000):
        self.folder = folder
        self.reg = registry
        self.origin_spacing = origin_spacing
        self.load_errors = []

    def path_for(self, map_id):
        return os.path.join(self.folder, map_id + ".json")

    def list(self):
        """Return maps sorted by order, then id (files that could not be read go to load_errors)."""
        self.load_errors = []
        out = []
        if not os.path.isdir(self.folder):
            return out
        for fn in sorted(os.listdir(self.folder)):
            if fn.startswith(".") or not fn.lower().endswith(".json"):
                continue
            path = os.path.join(self.folder, fn)
            try:
                loaded = MapData.load(path)
                if any(o.id == loaded.id for o in out):
                    raise ValueError("duplicate map id %s (already loaded from another file)" % loaded.id)
                out.append(loaded)
            except (OSError, ValueError, KeyError, TypeError) as ex:
                self.load_errors.append("%s: %s" % (fn, ex))
        out.sort(key=lambda m: (m.order, m.id))
        return out

    def load(self, map_id):
        return MapData.load(self.path_for(map_id))

    def exists(self, map_id):
        return os.path.exists(self.path_for(map_id))

    def _check_new_id(self, map_id):
        if not ID_RE.match(map_id or ""):
            raise ValueError("map id must be alphanumeric only: %r" % map_id)
        if self.exists(map_id):
            raise ValueError("map %s already exists" % map_id)

    def next_id(self, prefix="m"):
        n = 0
        for m in self.list():
            mm = re.match(r"^%s(\d+)$" % re.escape(prefix), m.id)
            if mm:
                n = max(n, int(mm.group(1)))
        while True:
            n += 1
            cand = "%s%02d" % (prefix, n)
            if not self.exists(cand):
                return cand

    def next_origin(self):
        maps = self.list()
        if not maps:
            return [0, 0, 0]
        far = max(maps, key=lambda m: m.origin[0])
        return [far.origin[0] + self.origin_spacing, far.origin[1], far.origin[2]]

    def next_order(self):
        maps = self.list()
        return max([m.order for m in maps] or [0]) + 1

    def new_map(self, map_id=None, name="New Map"):
        map_id = map_id or self.next_id()
        self._check_new_id(map_id)
        cell = self.reg.default_cell if self.reg else 200
        m = MapData(map_id, name, self.next_order(), self.next_origin(), cell)
        if self.reg:
            sess = EditSession(m, self.reg, clipboard=Clipboard())
            for t in self.reg.new_map_template:
                if self.reg.get(t.get("kind")):
                    b = sess.make_block(t["kind"], t.get("pos", [0, 0, 0]), t.get("size"), t.get("rot", 0))
                    m.blocks.append(b)
        m.save(self.path_for(map_id))
        return m

    def duplicate(self, src_id, new_id=None):
        new_id = new_id or self.next_id()
        self._check_new_id(new_id)
        m = self.load(src_id)
        m.id = new_id
        m.name = (m.name or src_id) + " copy"
        m.origin = self.next_origin()
        m.order = self.next_order()
        m.save(self.path_for(new_id))
        return m

    def rename(self, map_id, name):
        m = self.load(map_id)
        m.name = name
        m.save()
        return m

    def move_order(self, map_id, delta):
        """Shift the position by delta and renumber every map's order as 1, 2, 3... (only changed files are saved)."""
        maps = self.list()
        ids = [m.id for m in maps]
        if map_id not in ids:
            raise ValueError("map %s does not exist" % map_id)
        i = ids.index(map_id)
        j = max(0, min(len(maps) - 1, i + delta))
        maps.insert(j, maps.pop(i))
        for n, m in enumerate(maps, start=1):
            if m.order != n:
                m.order = n
                m.save()
        return [m.id for m in maps]

    def delete(self, map_id):
        """Does not delete permanently; moves it to <folder>/.trash/<id>_<datetime>.json (the UEFN entities stay as they are)."""
        src = self.path_for(map_id)
        if not os.path.exists(src):
            raise ValueError("map %s does not exist" % map_id)
        trash = os.path.join(self.folder, ".trash")
        os.makedirs(trash, exist_ok=True)
        dst = os.path.join(trash, "%s_%s.json" % (map_id, datetime.datetime.now().strftime("%Y%m%d_%H%M%S")))
        os.replace(src, dst)
        return dst
