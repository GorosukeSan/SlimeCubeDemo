r"""Map thumbnails: draw a map as the editor's simple 3D picture, write it as a PNG, and (optionally) import it into UEFN.

Used by the editor's "Export thumbnail" button and from the command line:

    python -I thumbnail.py                      # every map in the maps folder -> <thumbnails>/T_Map_<id>.png
    python -I thumbnail.py m01 m03              # only these maps
    python -I thumbnail.py --import             # also import the PNGs into UEFN as textures and set each map's card.thumbnail
    options: --config <editor_config.json>  --out <folder>  --size 480x270

The picture is drawn by this file alone (no window, no screenshot): the same projection and colours as the editor's
simple 3D view (upper left = forward +X, upper right = +Y), on a dark background tinted with the map card's accent colour.
The texture goes to push_config.json's "thumbnail_asset" (default "<mount>/Thumbnails/T_Map_{id}", {id} = map id), and
the map's card.thumbnail is set to it. Push the map afterwards to put the card on the map root in UEFN.
"""
import os
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import model  # noqa: E402

SIZE = (480, 270)
SUPERSAMPLE = 3
BACKGROUND_BASE = "#10131c"


def _rgb(hex_color):
    h = hex_color.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) if len(h) == 6 else (255, 0, 255)


def _shade(rgb, f):
    if f >= 1:
        return tuple(max(0, min(255, int(c + (255 - c) * (f - 1)))) for c in rgb)
    return tuple(max(0, min(255, int(c * f))) for c in rgb)


def _mix(a, b, t):
    return tuple(int(x + (y - x) * t) for x, y in zip(a, b))


class _Canvas:
    """A tiny RGB raster with polygon fill and lines (even-odd scanline; enough for convex quads)."""

    def __init__(self, w, h, background):
        self.w, self.h = w, h
        self.rows = [bytearray(bytes(background) * w) for _ in range(h)]

    def polygon(self, pts, color):
        ys = [p[1] for p in pts]
        y0, y1 = max(0, int(min(ys))), min(self.h - 1, int(max(ys)) + 1)
        n = len(pts)
        fill = bytes(color)
        for y in range(y0, y1 + 1):
            yc = y + 0.5
            xs = []
            for i in range(n):
                (xa, ya), (xb, yb) = pts[i], pts[(i + 1) % n]
                if (ya <= yc < yb) or (yb <= yc < ya):
                    xs.append(xa + (yc - ya) * (xb - xa) / (yb - ya))
            xs.sort()
            for j in range(0, len(xs) - 1, 2):
                a, b = max(0, int(xs[j] + 0.5)), min(self.w, int(xs[j + 1] + 0.5))
                if b > a:
                    self.rows[y][a * 3:b * 3] = fill * (b - a)

    def line(self, p, q, color, width):
        (x0, y0), (x1, y1) = p, q
        steps = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        half = width / 2.0
        fill = bytes(color)
        for i in range(steps + 1):
            t = i / steps
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            for yy in range(max(0, int(y - half)), min(self.h, int(y + half) + 1)):
                a, b = max(0, int(x - half)), min(self.w, int(x + half) + 1)
                if b > a:
                    self.rows[yy][a * 3:b * 3] = fill * (b - a)

    def downsample(self, k):
        w, h = self.w // k, self.h // k
        out = []
        for y in range(h):
            row = bytearray(w * 3)
            src = self.rows[y * k:(y + 1) * k]
            for x in range(w):
                r = g = b = 0
                for s in src:
                    for dx in range(k):
                        o = (x * k + dx) * 3
                        r += s[o]
                        g += s[o + 1]
                        b += s[o + 2]
                n = k * k
                row[x * 3:x * 3 + 3] = bytes((r // n, g // n, b // n))
            out.append(bytes(row))
        return w, h, out


def write_png(path, w, h, rows):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = b"".join(b"\x00" + r for r in rows)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def render(m, reg, path, size=SIZE):
    """Draw map m (model.MapData) as the simple 3D picture and write it to path as a PNG of the given size."""
    k = SUPERSAMPLE
    w, h = size[0] * k, size[1] * k
    accent = _rgb((m.card or {}).get("accent") or "#5FD8FF")
    cv = _Canvas(w, h, _mix(accent, _rgb(BACKGROUND_BASE), 0.82))
    blocks = list(m.blocks)
    if blocks:
        bb = m.bounds(blocks)

        def proj(x, y, z):  # x forward -> upper left, y right -> upper right, z up -> up (same as the editor's simple 3D)
            return (y - x) * 0.866, -(x + y) * 0.5 - z

        corners = [proj(x, y, z) for x in (bb[0], bb[3]) for y in (bb[1], bb[4]) for z in (bb[2], bb[5])]
        minx, maxx = min(p[0] for p in corners), max(p[0] for p in corners)
        miny, maxy = min(p[1] for p in corners), max(p[1] for p in corners)
        pad = 22 * k
        s = min((w - 2 * pad) / max(1e-6, maxx - minx), (h - 2 * pad) / max(1e-6, maxy - miny))
        ox = pad - minx * s + ((w - 2 * pad) - (maxx - minx) * s) / 2.0
        oy = pad - miny * s + ((h - 2 * pad) - (maxy - miny) * s) / 2.0

        def P(x, y, z):
            px, py = proj(x, y, z)
            return ox + px * s, oy + py * s

        edge = max(1.0, k * 0.8)
        # Farthest first (larger x + y), then lowest first
        for b in sorted(blocks, key=lambda b: (-(b.box[0] + b.box[3] + b.box[1] + b.box[4]), b.box[2])):
            x0, y0, z0, x1, y1, z1 = b.box
            col = _rgb(reg.display_color(b))
            line = _shade(col, 0.45)
            faces = [([P(x0, y0, z0), P(x0, y1, z0), P(x0, y1, z1), P(x0, y0, z1)], _shade(col, 0.75)),
                     ([P(x0, y0, z0), P(x1, y0, z0), P(x1, y0, z1), P(x0, y0, z1)], _shade(col, 0.55)),
                     ([P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1)], _shade(col, 1.15))]
            for pts, fill in faces:
                cv.polygon(pts, fill)
                for i in range(4):
                    cv.line(pts[i], pts[(i + 1) % 4], line, edge)
    ow, oh, rows = cv.downsample(k)
    write_png(path, ow, oh, rows)
    return path


def file_name(map_id):
    return "T_Map_%s.png" % map_id


def asset_path(cfg, map_id):
    """Where the texture goes in UEFN: push_config.json "thumbnail_asset" ({id} = map id). Returns (package, object path)."""
    mount = (cfg.get("prefab") or {}).get("mount", "/MyProject").rstrip("/")
    pkg = cfg.get("thumbnail_asset", mount + "/Thumbnails/T_Map_{id}").replace("{id}", map_id)
    name = pkg.rsplit("/", 1)[-1]
    return pkg, "%s.%s" % (pkg, name)


def import_to_uefn(uefn, png, cfg, map_id):
    """Import the PNG as a UI texture (replacing an existing one) and save only that asset. Returns the object path
    to store in the map's card.thumbnail. uefn is a push.UefnEditor (connected)."""
    pkg, obj = asset_path(cfg, map_id)
    folder, name = pkg.rsplit("/", 1)
    script = "\n".join([
        "import unreal",
        "t = unreal.AssetImportTask()",
        "t.filename = %r" % os.path.abspath(png).replace("\\", "/"),
        "t.destination_path = %r" % folder,
        "t.destination_name = %r" % name,
        "t.automated = True",
        "t.save = False",
        "t.replace_existing = True",
        "unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([t])",
        "tex = unreal.load_asset(%r)" % obj,
        "tex.set_editor_property('compression_settings', unreal.TextureCompressionSettings.TC_EDITOR_ICON)",
        "tex.set_editor_property('lod_group', unreal.TextureGroup.TEXTUREGROUP_UI)",
        "tex.set_editor_property('mip_gen_settings', unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS)",
        "tex.set_editor_property('srgb', True)",
        "ok = unreal.EditorAssetLibrary.save_asset(%r, only_if_is_dirty=False)" % obj,
        "print('CLE_THUMB=' + str(bool(ok)))",
    ])
    out = str(uefn.python(script))
    if "CLE_THUMB=True" not in out:
        raise RuntimeError("Importing or saving the thumbnail texture failed: %s" % out[-300:])
    return obj


def main(argv=None):
    import argparse
    import editor  # only for load_editor_config (no window is opened)
    import push
    ap = argparse.ArgumentParser(description="Draw map thumbnails (the editor's simple 3D picture) as PNG files")
    ap.add_argument("maps", nargs="*", help="map ids (default: every map in the maps folder)")
    ap.add_argument("--config", default=editor.DEFAULT_EDITOR_CONFIG, help="editor_config.json")
    ap.add_argument("--out", help="output folder (default: thumbnails_dir in editor_config.json, or 'thumbnails')")
    ap.add_argument("--size", default="%dx%d" % SIZE, help="width x height in pixels")
    ap.add_argument("--import", dest="do_import", action="store_true",
                    help="import into UEFN as textures and set each map's card.thumbnail (UEFN must be open)")
    a = ap.parse_args(argv)
    cfg = editor.load_editor_config(a.config)
    reg = model.KindRegistry.load(cfg["kinds"])
    lib = model.MapLibrary(cfg["maps_dir"], reg, int(cfg.get("origin_spacing", 20000)))
    out = a.out or cfg["thumbnails_dir"]
    size = tuple(int(v) for v in a.size.lower().split("x"))
    wanted = set(a.maps)
    uefn = pcfg = None
    if a.do_import:
        pcfg = push.load_config(cfg["push_config"])
        uefn = push.UefnEditor(pcfg)
    for m in lib.list():
        if wanted and m.id not in wanted:
            continue
        png = render(m, reg, os.path.join(out, file_name(m.id)), size)
        note = ""
        if uefn is not None:
            obj = import_to_uefn(uefn, png, pcfg, m.id)
            if (m.card or {}).get("thumbnail") != obj:
                m.card = model.normalize_card(dict(m.card or {}, thumbnail=obj))
                m.save()
                note = "  card.thumbnail updated (push the map to apply)"
            note = "  -> %s%s" % (obj, note)
        print("%s %s%s" % (m.id, png, note))
    for e in lib.load_errors:
        print("skipped:", e)
    return 0


if __name__ == "__main__":
    sys.exit(main())
