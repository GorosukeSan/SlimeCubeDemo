"""View layer (only draws on tkinter Canvases; editing is done by editor.py through EditSession).

- TopView  : grid seen from above. Screen up = +x (forward), right = +y (right). The current layer is drawn solid, the layers above and below faintly
- SideView : view from the side. Horizontal axis = x or y, vertical axis = z (up)
- IsoView  : simple isometric 3D (painter's algorithm; front/back order can be wrong when boxes of different sizes interlock)

Paths (points props) are drawn as lines in all 3 views. Curved paths (points with curve in kinds.json; Kind path) use
the curve from model.path_line (a line through finely spaced points) in the Kind color; straight paths (mover) join the points with straight lines.
"""
import tkinter as tk

import model

GRID_BG = "#1e1f22"
GRID_LINE = "#2c2e33"
GRID_AXIS = "#56595f"
SEL = "#ffffff"
PATH = "#90caf9"
TEXT = "#c8c8c8"


def shade(hex_color, f):
    """Scale a color by f (<1 darker, >1 lighter)."""
    h = hex_color.lstrip("#")
    if len(h) != 6:
        return hex_color
    r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    if f >= 1:
        r, g, b = (int(c + (255 - c) * (f - 1)) for c in (r, g, b))
    else:
        r, g, b = (int(c * f) for c in (r, g, b))
    return "#%02x%02x%02x" % tuple(max(0, min(255, c)) for c in (r, g, b))


def mix(a, b, t):
    ha, hb = a.lstrip("#"), b.lstrip("#")
    ca = [int(ha[i:i + 2], 16) for i in (0, 2, 4)]
    cb = [int(hb[i:i + 2], 16) for i in (0, 2, 4)]
    return "#%02x%02x%02x" % tuple(int(x + (y - x) * t) for x, y in zip(ca, cb))


def path_lines(sess, blocks=None):
    """Paths to draw: (block, line points (float; same meaning as pos), path points (int), closed, curved, line color, selected)."""
    out = []
    reg = sess.reg
    for b in (sess.map.blocks if blocks is None else blocks):
        kd = reg.get(b.kind)
        if not kd:
            continue
        for pd in kd.points_props():
            line, closed, curved = model.path_line(b, pd)
            if not line:
                continue
            try:
                pts = pd.coerce(b.props.get(pd.name, []))
            except ValueError:
                pts = []
            col = kd.color if curved else PATH
            out.append((b, line, pts, closed, curved, col, b.id in sess.selection))
    return out


class TopView:
    def __init__(self, canvas, app):
        self.c = canvas
        self.app = app
        self.cs = 24          # pixels per cell
        self.ox = 80          # pixel x of +y = 0
        self.oy = 500         # pixel y of +x = 0 (the x = 0 cell is just above it)

    # Screen <-> cell
    def cell_at(self, px, py):
        y = int((px - self.ox) // self.cs)
        x = int((self.oy - py) // self.cs)
        return x, y

    def rect_of(self, x0, y0, x1, y1):
        """Cell range [x0,x1) x [y0,y1) -> pixel rectangle."""
        return (self.ox + y0 * self.cs, self.oy - x1 * self.cs, self.ox + y1 * self.cs, self.oy - x0 * self.cs)

    def zoom(self, factor, px, py):
        old = self.cs
        self.cs = max(6, min(80, int(round(self.cs * factor))))
        if self.cs != old:
            k = self.cs / float(old)
            self.ox = px - (px - self.ox) * k
            self.oy = py - (py - self.oy) * k

    def pan(self, dx, dy):
        self.ox += dx
        self.oy += dy

    def fit(self, bounds):
        w = max(200, self.c.winfo_width())
        h = max(200, self.c.winfo_height())
        if not bounds:
            self.cs = 24
            self.ox, self.oy = 80, h - 80
            return
        x0, y0, _, x1, y1, _ = bounds
        nx, ny = (x1 - x0) + 4, (y1 - y0) + 4
        self.cs = max(6, min(48, int(min(w / float(ny), h / float(nx)))))
        self.ox = (w - (y1 - y0) * self.cs) / 2.0 - y0 * self.cs
        self.oy = (h + (x1 - x0) * self.cs) / 2.0 + x0 * self.cs

    def draw(self):
        c, app = self.c, self.app
        c.delete("all")
        w, h = c.winfo_width(), c.winfo_height()
        c.create_rectangle(0, 0, w, h, fill=GRID_BG, outline="")
        sess = app.session
        if sess is None:
            return
        cs = self.cs
        # Grid
        ya, xb = self.cell_at(0, 0)[1], self.cell_at(0, 0)[0]
        yb, xa = self.cell_at(w, h)[1], self.cell_at(w, h)[0]
        if cs >= 8:
            for y in range(ya, yb + 2):
                px = self.ox + y * cs
                c.create_line(px, 0, px, h, fill=GRID_AXIS if y == 0 else GRID_LINE)
            for x in range(xa - 1, xb + 2):
                py = self.oy - x * cs
                c.create_line(0, py, w, py, fill=GRID_AXIS if x == 0 else GRID_LINE)
        layer = app.layer
        reg = sess.reg
        ghost = app.show_ghost.get()
        # Layer below (faint fill) -> current layer -> layer above (dashed outline)
        below, here, above = [], [], []
        for b in sess.map.blocks:
            if b.on_layer(layer):
                here.append(b)
            elif ghost and b.on_layer(layer - 1):
                below.append(b)
            elif ghost and b.on_layer(layer + 1):
                above.append(b)
        for b in below:
            bx = b.box
            c.create_rectangle(*self.rect_of(bx[0], bx[1], bx[3], bx[4]), fill=mix(reg.display_color(b), GRID_BG, 0.75),
                               outline="")
        for b in here:
            bx = b.box
            col = reg.display_color(b)
            sel = b.id in sess.selection
            c.create_rectangle(*self.rect_of(bx[0], bx[1], bx[3], bx[4]), fill=col,
                               outline=SEL if sel else shade(col, 0.55), width=3 if sel else 1)
            if cs >= 14:
                r = self.rect_of(bx[0], bx[1], bx[3], bx[4])
                label = b.kind[:1].upper() + ("" if b.rot == 0 else "↻%d" % b.rot)
                c.create_text(r[0] + 3, r[1] + 2, text=label, anchor="nw", fill=shade(col, 0.35),
                              font=("Segoe UI", max(7, cs // 3)))
        for b in above:
            bx = b.box
            c.create_rectangle(*self.rect_of(bx[0], bx[1], bx[3], bx[4]), outline=mix(reg.display_color(b), GRID_BG, 0.3),
                               dash=(3, 3))
        # Selected blocks that are not on the current layer
        for b in sess.selected_blocks():
            if not b.on_layer(layer):
                bx = b.box
                c.create_rectangle(*self.rect_of(bx[0], bx[1], bx[3], bx[4]), outline=SEL, dash=(2, 4), width=2)
        # Paths (points). Curved paths use finely spaced points; straight paths join the points directly
        for b, line, pts, closed, curved, col, hl in path_lines(sess):
            fx, fy, _ = b.footprint

            def px_of(q):
                return self.ox + (q[1] + fy / 2.0) * cs, self.oy - (q[0] + fx / 2.0) * cs

            if len(line) > 1:
                flat = [v for q in line for v in px_of(q)]
                lc = col if hl else mix(col, GRID_BG, 0.45)
                c.create_line(*flat, fill=lc, width=2 if hl else 1, dash=() if (hl or curved) else (4, 3),
                              arrow="" if closed else "last")
                if closed:  # for a loop, an arrow on the first segment shows the direction
                    c.create_line(*px_of(line[0]), *px_of(line[1]), fill=lc, width=2 if hl else 1, arrow="last")
            for i, p in enumerate(pts):
                px, py = px_of(p)
                rr = 7 if hl else 4
                c.create_oval(px - rr, py - rr, px + rr, py + rr, fill=col if hl else GRID_BG, outline=col)
                if hl:
                    c.create_text(px, py, text=str(i + 1), fill="#0d47a1", font=("Segoe UI", 8, "bold"))
                    if p[2] != layer:
                        c.create_text(px + 9, py - 9, text="z%d" % p[2], fill=col, anchor="sw", font=("Segoe UI", 8))
        # Rectangle being dragged
        dr = app.drag_rect
        if dr:
            x0, y0, x1, y1 = dr["cells"]
            xa_, xb_ = sorted((x0, x1))
            ya_, yb_ = sorted((y0, y1))
            c.create_rectangle(*self.rect_of(xa_, ya_, xb_ + 1, yb_ + 1), outline=dr.get("color", "#ffeb3b"), dash=(5, 3), width=2)
        # Preview before placing
        hv = app.hover_cell
        if hv and app.tool.get() in ("place", "paint") and not dr:
            kd = reg.get(app.kind.get())
            if kd:
                fx, fy = (kd.default_size[0], kd.default_size[1]) if app.tool.get() == "place" else (1, 1)
                c.create_rectangle(*self.rect_of(hv[0], hv[1], hv[0] + fx, hv[1] + fy), outline=kd.color, width=2)
        # Orientation caption
        c.create_text(10, 10, text="Top: up = forward (+X), right = +Y, layer z = %d" % layer, anchor="nw", fill=TEXT, font=("Segoe UI", 9))


class SideView:
    def __init__(self, canvas, app):
        self.c = canvas
        self.app = app
        self.boxes = []  # (pixel rect, block id, depth)

    def draw(self):
        c, app = self.c, self.app
        c.delete("all")
        w, h = max(50, c.winfo_width()), max(50, c.winfo_height())
        c.create_rectangle(0, 0, w, h, fill=GRID_BG, outline="")
        self.boxes = []
        sess = app.session
        if sess is None:
            return
        axis = app.side_axis.get()  # "x" or "y"
        hi = 0 if axis == "x" else 1   # horizontal axis
        dp = 1 if axis == "x" else 0   # depth axis
        bb = sess.map.bounds()
        if not bb:
            bb = (0, 0, 0, 4, 4, 4)
        h0, h1 = bb[hi] - 1, bb[hi + 3] + 1
        z0, z1 = min(bb[2], app.layer) - 1, max(bb[5], app.layer + 1) + 1
        cs = max(3, min(28, int(min((w - 20) / float(h1 - h0), (h - 30) / float(z1 - z0)))))
        ox = 10 - h0 * cs
        oy = h - 20 + z0 * cs
        self.geom = (cs, ox, oy, hi)
        for z in range(z0, z1 + 1):
            py = oy - z * cs
            c.create_line(0, py, w, py, fill=GRID_AXIS if z == 0 else GRID_LINE)
        # Current layer
        c.create_rectangle(0, oy - (app.layer + 1) * cs, w, oy - app.layer * cs, outline="", fill="#2a3340")
        # Back to front (larger depth first)
        order = sorted(sess.map.blocks, key=lambda b: -(b.box[dp] + b.box[dp + 3]))
        for b in order:
            bx = b.box
            r = (ox + bx[hi] * cs, oy - bx[5] * cs, ox + bx[hi + 3] * cs, oy - bx[2] * cs)
            col = app.session.reg.display_color(b)
            sel = b.id in sess.selection
            c.create_rectangle(*r, fill=col, outline=SEL if sel else shade(col, 0.5), width=3 if sel else 1)
            self.boxes.append((r, b.id, (bx[dp] + bx[dp + 3]) / 2.0))
        # Paths (the line followed by the center of the block's top face)
        for b, line, pts, closed, curved, pcol, hl in path_lines(sess):
            fp = b.footprint

            def px_of(q):
                return ox + (q[hi] + fp[hi] / 2.0) * cs, oy - (q[2] + fp[2]) * cs

            lc = pcol if hl else mix(pcol, GRID_BG, 0.35)
            if len(line) > 1:
                c.create_line(*[v for q in line for v in px_of(q)], fill=lc, width=2 if hl else 1,
                              arrow="" if closed else "last")
            for p in pts:
                px, py = px_of(p)
                c.create_oval(px - 3, py - 3, px + 3, py + 3, fill=lc, outline="")
        c.create_text(6, 4, text="Side (horizontal %s, vertical z). Click to select; click empty space to change layer" % axis.upper(), anchor="nw", fill=TEXT,
                      font=("Segoe UI", 8))

    def hit(self, px, py):
        """Id of the block at the click position (the nearest one). None if there is none."""
        hits = [(d, bid) for (r, bid, d) in self.boxes if r[0] <= px <= r[2] and r[1] <= py <= r[3]]
        if not hits:
            return None
        return min(hits)[1]

    def z_at(self, py):
        cs, ox, oy, hi = self.geom
        return int((oy - py) // cs)


class IsoView:
    def __init__(self, canvas, app):
        self.c = canvas
        self.app = app

    def draw(self):
        c, app = self.c, self.app
        c.delete("all")
        w, h = max(50, c.winfo_width()), max(50, c.winfo_height())
        c.create_rectangle(0, 0, w, h, fill=GRID_BG, outline="")
        sess = app.session
        if sess is None:
            return
        blocks = sess.map.blocks
        if app.iso_cut.get():
            blocks = [b for b in blocks if b.pos[2] <= app.layer]
        if not blocks:
            c.create_text(w / 2, h / 2, text="(no blocks)", fill=TEXT)
            return
        bb = sess.map.bounds(blocks)

        # x forward -> upper left of the screen, y right -> upper right, z up -> up
        def proj(x, y, z):
            return (y - x) * 0.866, -(x + y) * 0.5 - z

        corners = [proj(x, y, z) for x in (bb[0], bb[3]) for y in (bb[1], bb[4]) for z in (bb[2], bb[5])]
        minx, maxx = min(p[0] for p in corners), max(p[0] for p in corners)
        miny, maxy = min(p[1] for p in corners), max(p[1] for p in corners)
        s = max(1.0, min((w - 20) / max(1e-6, maxx - minx), (h - 30) / max(1e-6, maxy - miny)))
        ox = 10 - minx * s + ((w - 20) - (maxx - minx) * s) / 2.0
        oy = 20 - miny * s + ((h - 30) - (maxy - miny) * s) / 2.0

        def P(x, y, z):
            px, py = proj(x, y, z)
            return ox + px * s, oy + py * s

        # Farthest first (larger x + y), then lowest first
        for b in sorted(blocks, key=lambda b: (-(b.box[0] + b.box[3] + b.box[1] + b.box[4]), b.box[2])):
            x0, y0, z0, x1, y1, z1 = b.box
            col = sess.reg.display_color(b)
            sel = b.id in sess.selection
            ol = SEL if sel else shade(col, 0.4)
            wd = 2 if sel else 1
            # The 2 near faces (x = x0 and y = y0) and the top face
            c.create_polygon(*P(x0, y0, z0), *P(x0, y1, z0), *P(x0, y1, z1), *P(x0, y0, z1), fill=shade(col, 0.75),
                             outline=ol, width=wd)
            c.create_polygon(*P(x0, y0, z0), *P(x1, y0, z0), *P(x1, y0, z1), *P(x0, y0, z1), fill=shade(col, 0.55),
                             outline=ol, width=wd)
            c.create_polygon(*P(x0, y0, z1), *P(x1, y0, z1), *P(x1, y1, z1), *P(x0, y1, z1), fill=shade(col, 1.15),
                             outline=ol, width=wd)
        # Paths (the line followed by the center of the block's top face; drawn over the boxes)
        for b, line, pts, closed, curved, pcol, hl in path_lines(sess, blocks):
            fx, fy, fz = b.footprint

            def px_of(q):
                return P(q[0] + fx / 2.0, q[1] + fy / 2.0, q[2] + fz)

            lc = pcol if hl else mix(pcol, GRID_BG, 0.25)
            if len(line) > 1:
                c.create_line(*[v for q in line for v in px_of(q)], fill=lc, width=2 if hl else 1,
                              arrow="" if closed else "last")
            for p in pts:
                px, py = px_of(p)
                c.create_oval(px - 3, py - 3, px + 3, py + 3, fill=lc, outline="")
        c.create_text(6, 4, text="Simple 3D (upper left = forward +X, upper right = +Y)", anchor="nw", fill=TEXT, font=("Segoe UI", 8))
