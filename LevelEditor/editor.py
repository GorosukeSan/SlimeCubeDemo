"""CubeLevelEditor (tkinter). An editor for maps built only from cubes.

    python -I editor.py                        # uses maps_dir from editor_config.json (relative paths resolve from that file's folder; default: maps)
    python -I editor.py --maps <folder> --kinds <kinds.json> --push-config <push_config.json>
    python -I editor.py --smoke                # start, try a few operations, close after a few seconds (nothing is saved)

Layers: model.py (data, editing, validation) / views.py (drawing only) / push.py (pushing diffs to UEFN) / this file (UI and input).
"""
import argparse
import json
import os
import queue
import sys
import threading
import time
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)  # with python -I the script's folder is not on sys.path

import tkinter as tk  # noqa: E402
from tkinter import messagebox, simpledialog, ttk  # noqa: E402
from tkinter import font as tkfont  # noqa: E402

import model  # noqa: E402
import push  # noqa: E402
import thumbnail  # noqa: E402
import views  # noqa: E402

DEFAULT_EDITOR_CONFIG = os.path.join(HERE, "editor_config.json")
TOOLS = [("select", "Select (S)"), ("place", "Place (P)"), ("erase", "Erase (E)"), ("paint", "Fill (F)"),
         ("path", "Path points (W)")]
TOOL_KEYS = {"s": "select", "p": "place", "e": "erase", "f": "paint", "w": "path"}


def enable_dpi_awareness():
    """Keep text sharp under Windows display scaling (call before creating tk)."""
    if sys.platform != "win32":
        return
    try:
        import ctypes
        ctypes.windll.shcore.SetProcessDpiAwareness(1)
    except (AttributeError, OSError):
        pass


def load_editor_config(path):
    cfg = {"maps_dir": "maps", "kinds": "kinds.json", "push_config": "push_config.json", "thumbnails_dir": "thumbnails",
           "origin_spacing": 20000}
    if path and os.path.exists(path):
        with open(path, encoding="utf-8-sig") as f:
            cfg.update(json.load(f))
    base = os.path.dirname(os.path.abspath(path)) if path else HERE
    for k in ("maps_dir", "kinds", "push_config", "thumbnails_dir"):  # relative paths resolve from this config file's folder
        if cfg.get(k) and not os.path.isabs(cfg[k]):
            cfg[k] = os.path.join(base, cfg[k])
    return cfg


class ScrollFrame(ttk.Frame):
    """A panel whose content (`inner`) scrolls vertically when it is taller than the panel.
    The scrollbar is shown only while it is needed. The mouse wheel is handled by App.on_global_wheel."""

    def __init__(self, master, padding=4):
        super().__init__(master)
        bg = ttk.Style().lookup("TFrame", "background") or self.winfo_toplevel().cget("background")
        self.canvas = tk.Canvas(self, highlightthickness=0, borderwidth=0, background=bg)
        self.bar = ttk.Scrollbar(self, orient="vertical", command=self.canvas.yview)
        self.canvas.configure(yscrollcommand=self._on_scroll)
        self.canvas.grid(row=0, column=0, sticky="nsew")
        self.rowconfigure(0, weight=1)
        self.columnconfigure(0, weight=1)
        self.inner = ttk.Frame(self.canvas, padding=padding)
        self._win = self.canvas.create_window(0, 0, window=self.inner, anchor="nw")
        self.inner.bind("<Configure>", self._on_inner)
        self.canvas.bind("<Configure>", self._on_canvas)

    def _on_inner(self, _e=None):
        # The panel asks for the width of its content; the height is whatever the window gives it.
        self.canvas.configure(width=self.inner.winfo_reqwidth(), scrollregion=(0, 0, self.inner.winfo_reqwidth(), self.inner.winfo_reqheight()))

    def _on_canvas(self, e):
        self.canvas.itemconfigure(self._win, width=max(e.width, self.inner.winfo_reqwidth()))

    def _on_scroll(self, lo, hi):
        if float(lo) <= 0.0 and float(hi) >= 1.0:
            self.bar.grid_remove()
        else:
            self.bar.grid(row=0, column=1, sticky="ns")
        self.bar.set(lo, hi)

    def can_scroll(self):
        lo, hi = self.canvas.yview()
        return lo > 0.0 or hi < 1.0

    def scroll(self, units):
        if self.can_scroll():
            self.canvas.yview_scroll(units, "units")


class App:
    def __init__(self, root, maps_dir, kinds_path, push_config_path, origin_spacing=20000, smoke=False, thumbnails_dir=None):
        self.root = root
        self.thumbnails_dir = thumbnails_dir or os.path.join(os.path.dirname(os.path.abspath(maps_dir)), "thumbnails")
        self.smoke = smoke
        self.kinds_path = kinds_path
        self.push_config_path = push_config_path
        self.reg = model.KindRegistry.load(kinds_path)
        os.makedirs(maps_dir, exist_ok=True)
        self.lib = model.MapLibrary(maps_dir, self.reg, origin_spacing)
        self.session = None
        self.layer = 0
        self.tool = tk.StringVar(value="select")
        self.kind = tk.StringVar(value=self.reg.order[0])
        self.show_ghost = tk.BooleanVar(value=True)
        self.side_axis = tk.StringVar(value="x")
        self.iso_cut = tk.BooleanVar(value=False)
        self.drag = None
        self.drag_rect = None
        self.hover_cell = None
        self.issues = []
        self.jobs = queue.Queue()
        self.busy = False
        self._redraw_pending = False
        self._build()
        self.refresh_map_list()
        maps = self.lib.list()
        if maps:
            self.open_map(maps[0].id)
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)
        self.root.after(100, self._poll_jobs)

    # ================================================================ UI construction
    def _build(self):
        r = self.root
        r.title("CubeLevelEditor")
        sw, sh = r.winfo_screenwidth(), r.winfo_screenheight()
        r.geometry("%dx%d+20+20" % (min(sw - 40, int(1500 * r.tk.call("tk", "scaling") / 1.33)), min(sh - 80, int(900 * r.tk.call("tk", "scaling") / 1.33))))
        self.px = max(1.0, float(r.tk.call("tk", "scaling")) / 1.333)  # display scale (multiplies pixel widths and wrap lengths)
        # Below this size the toolbar buttons and the views start to be cut off
        r.minsize(int(1000 * self.px), int(600 * self.px))
        style = ttk.Style()
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass
        # The default Treeview row height is a fixed pixel count, so text gets clipped vertically at high display
        # scaling or with tall (e.g. CJK) fonts.
        # Derive it from the font's line height (same for the headings).
        body_font = tkfont.nametofont("TkDefaultFont")
        line = body_font.metrics("linespace")
        style.configure("Treeview", rowheight=int(line * 1.5), font=body_font)
        style.configure("Treeview.Heading", font=body_font, padding=(4, int(line * 0.2)))

        # ---- Top: map list
        top = ttk.Frame(r, padding=4)
        top.pack(side="top", fill="x")
        self.map_tree = ttk.Treeview(top, columns=("order", "id", "name", "blocks"), show="headings", height=6,
                                     selectmode="browse")
        # Column widths come from the character width, with a minwidth so they never get too narrow (only the name column stretches)
        ch = tkfont.nametofont("TkDefaultFont").measure("0")
        for col, text, chars, stretch in (("order", "Order", 5, False), ("id", "ID", 8, False), ("name", "Name", 28, True), ("blocks", "Blocks", 8, False)):
            self.map_tree.heading(col, text=text, anchor="w")
            self.map_tree.column(col, width=ch * chars + 16, minwidth=ch * chars + 16, anchor="w", stretch=stretch)
        self.map_tree.pack(side="left", fill="x")
        map_bar = ttk.Scrollbar(top, orient="vertical", command=self.map_tree.yview)
        map_bar.pack(side="left", fill="y")
        self.map_tree.configure(yscrollcommand=map_bar.set)
        self.map_tree.bind("<<TreeviewSelect>>", self.on_map_selected)
        mb = ttk.Frame(top)
        mb.pack(side="left", padx=6, anchor="n")
        for i, (text, cmd) in enumerate((("New", self.map_new), ("Duplicate", self.map_duplicate), ("Rename", self.map_rename),
                                         ("↑ Up", lambda: self.map_move(-1)), ("↓ Down", lambda: self.map_move(1)),
                                         ("Delete", self.map_delete))):
            ttk.Button(mb, text=text, command=cmd, width=9).grid(row=i // 3, column=i % 3, padx=1, pady=1)
        act = ttk.Frame(top)
        act.pack(side="right")
        row1 = ttk.Frame(act)
        row1.pack(anchor="e")
        for text, cmd in (("Undo", self.undo), ("Redo", self.redo), ("Save (Ctrl+S)", self.save)):
            ttk.Button(row1, text=text, command=cmd).pack(side="left", padx=2)
        row2 = ttk.Frame(act)
        row2.pack(anchor="e", pady=4)
        for text, cmd in (("Validate", self.run_validate), ("Show diff", self.show_diff), ("Push…", self.apply_push)):
            ttk.Button(row2, text=text, command=cmd).pack(side="left", padx=2)
        row3 = ttk.Frame(act)
        row3.pack(anchor="e")
        ttk.Button(row3, text="Export thumbnail", command=self.export_thumbnail).pack(side="left", padx=2)

        # ---- Bottom: validation results and status
        bottom = ttk.Frame(r, padding=(4, 0, 4, 4))
        bottom.pack(side="bottom", fill="x")
        self.status = ttk.Label(bottom, text="", anchor="w")
        self.status.pack(side="bottom", fill="x")
        ttk.Label(bottom, text="Validation (click to select the block)").pack(anchor="w")
        issue_frame = ttk.Frame(bottom)
        issue_frame.pack(fill="x")
        self.issue_list = tk.Listbox(issue_frame, height=5, activestyle="none")
        issue_bar = ttk.Scrollbar(issue_frame, orient="vertical", command=self.issue_list.yview)
        issue_bar.pack(side="right", fill="y")
        self.issue_list.pack(side="left", fill="x", expand=True)
        self.issue_list.configure(yscrollcommand=issue_bar.set)
        self.issue_list.bind("<<ListboxSelect>>", self.on_issue_selected)

        # ---- Middle: left (palette), center (top / side / 3D), right (properties)
        body = ttk.PanedWindow(r, orient="horizontal")
        body.pack(side="top", fill="both", expand=True)

        # Left and right panels scroll when the window is too short to show everything
        left_panel = ScrollFrame(body)
        body.add(left_panel, weight=0)
        left = left_panel.inner
        ttk.Label(left, text="Tools").pack(anchor="w")
        for val, text in TOOLS:
            ttk.Radiobutton(left, text=text, value=val, variable=self.tool, command=self.redraw).pack(anchor="w")
        ttk.Separator(left).pack(fill="x", pady=6)
        ttk.Label(left, text="Kind (1-9)").pack(anchor="w")
        for i, name in enumerate(self.reg.order):
            kd = self.reg.kinds[name]
            f = ttk.Frame(left)
            f.pack(anchor="w", fill="x")
            sw = tk.Canvas(f, width=14, height=14, highlightthickness=0)
            sw.create_rectangle(1, 1, 13, 13, fill=kd.color, outline="#333")
            sw.pack(side="left", padx=(0, 4))
            ttk.Radiobutton(f, text="%s %s" % (i + 1 if i < 9 else " ", kd.label), value=name, variable=self.kind,
                            command=self._kind_picked).pack(side="left")
        ttk.Separator(left).pack(fill="x", pady=6)
        lf = ttk.Frame(left)
        lf.pack(anchor="w", fill="x")
        ttk.Label(lf, text="Layer z").pack(side="left")
        ttk.Button(lf, text="▼", width=3, command=lambda: self.set_layer(self.layer - 1)).pack(side="left", padx=2)
        self.layer_label = ttk.Label(lf, text="0", width=4, anchor="center")
        self.layer_label.pack(side="left")
        ttk.Button(lf, text="▲", width=3, command=lambda: self.set_layer(self.layer + 1)).pack(side="left", padx=2)
        ttk.Label(left, text="PageUp / PageDown: change layer").pack(anchor="w")
        ttk.Checkbutton(left, text="Ghost adjacent layers", variable=self.show_ghost, command=self.redraw).pack(anchor="w")
        ttk.Label(left, text="Side view axis").pack(anchor="w", pady=(6, 0))
        af = ttk.Frame(left)
        af.pack(anchor="w")
        ttk.Radiobutton(af, text="X (forward)", value="x", variable=self.side_axis, command=self.redraw).pack(side="left")
        ttk.Radiobutton(af, text="Y (right)", value="y", variable=self.side_axis, command=self.redraw).pack(side="left")
        ttk.Checkbutton(left, text="3D: hide above current layer", variable=self.iso_cut, command=self.redraw).pack(anchor="w")
        ttk.Button(left, text="Fit view", command=self.fit_view).pack(anchor="w", pady=6)
        help_text = ("Left drag: current tool / Right button: erase\nMiddle drag: pan / Wheel: zoom\n"
                     "Arrows: move selection\nShift+PageUp/Down: move up/down\nR: rotate / Ctrl+D: duplicate / Del: erase\n"
                     "Ctrl+C / V / X / Z / Y / A / S")
        ttk.Label(left, text=help_text, foreground="#666", justify="left").pack(anchor="w", pady=6)

        center = ttk.PanedWindow(body, orient="horizontal")
        body.add(center, weight=1)
        self.top_canvas = tk.Canvas(center, background=views.GRID_BG, highlightthickness=0, cursor="crosshair")
        center.add(self.top_canvas, weight=3)
        right_views = ttk.PanedWindow(center, orient="vertical")
        center.add(right_views, weight=2)
        self.side_canvas = tk.Canvas(right_views, background=views.GRID_BG, highlightthickness=0, height=260)
        self.iso_canvas = tk.Canvas(right_views, background=views.GRID_BG, highlightthickness=0, height=360)
        right_views.add(self.side_canvas, weight=1)
        right_views.add(self.iso_canvas, weight=1)
        self.top_view = views.TopView(self.top_canvas, self)
        self.side_view = views.SideView(self.side_canvas, self)
        self.iso_view = views.IsoView(self.iso_canvas, self)

        right_panel = ScrollFrame(body)
        body.add(right_panel, weight=0)
        right = right_panel.inner
        self.prop_frame = ttk.Frame(right)
        self.prop_frame.pack(side="top", fill="x")
        ttk.Separator(right).pack(fill="x", pady=8)
        self.map_frame = ttk.Frame(right)
        self.map_frame.pack(side="top", fill="x")

        # ---- Input
        c = self.top_canvas
        c.bind("<Button-1>", self.on_press)
        c.bind("<B1-Motion>", self.on_drag)
        c.bind("<ButtonRelease-1>", self.on_release)
        c.bind("<Button-3>", self.on_right)
        c.bind("<B3-Motion>", self.on_right)
        c.bind("<ButtonRelease-3>", self.on_right_release)
        c.bind("<Button-2>", self.on_pan_start)
        c.bind("<B2-Motion>", self.on_pan)
        c.bind("<Motion>", self.on_motion)
        c.bind("<Leave>", lambda e: self._set_hover(None))
        c.bind("<MouseWheel>", self.on_wheel)
        for cv in (self.top_canvas, self.side_canvas, self.iso_canvas):
            cv.bind("<Configure>", lambda e: self.redraw())
        self.side_canvas.bind("<Button-1>", self.on_side_click)
        r.bind_all("<Key>", self.on_key)
        r.unbind_class("TCombobox", "<MouseWheel>")
        r.bind_all("<MouseWheel>", self.on_global_wheel, add="+")
        r.bind_all("<Control-s>", lambda e: (self.save(), "break")[1])
        r.bind_all("<Control-S>", lambda e: (self.save(), "break")[1])

    # ================================================================ Status display
    def redraw(self, *_):
        if self._redraw_pending:
            return
        self._redraw_pending = True
        self.root.after_idle(self._redraw_now)

    def _redraw_now(self):
        self._redraw_pending = False
        self.top_view.draw()
        self.side_view.draw()
        self.iso_view.draw()
        self._update_status()

    def _update_status(self):
        s = self.session
        self.layer_label.configure(text=str(self.layer))
        if s is None:
            self.status.configure(text="No maps (create one with \"New\")  Folder: %s" % self.lib.folder)
            self.root.title("CubeLevelEditor")
            return
        m = s.map
        hv = "(%d, %d, %d)" % (self.hover_cell[0], self.hover_cell[1], self.layer) if self.hover_cell else ""
        ne = sum(1 for i in self.issues if i.level == "error")
        nw = sum(1 for i in self.issues if i.level == "warning")
        self.status.configure(text="Map %s  Blocks %d  Selected %d  Layer %d  %s   Validation: %d errors / %d warnings   %s" % (
            m.id, len(m.blocks), len(s.selection), self.layer, hv, ne, nw, "● Unsaved" if s.dirty else "Saved"))
        self.root.title("CubeLevelEditor - %s %s%s" % (m.id, m.name, " *" if s.dirty else ""))

    def changed(self, selection_only=False):
        """Call after changing the model (redraw, validation, property panel)."""
        if not selection_only:
            self.run_validate(quiet=True)
        self.build_props()
        self.redraw()

    def set_status(self, text):
        self.status.configure(text=text)

    # ================================================================ Map list
    def refresh_map_list(self):
        t = self.map_tree
        t.delete(*t.get_children())
        for m in self.lib.list():
            t.insert("", "end", iid=m.id, values=(m.order, m.id, m.name, len(m.blocks)))
        if self.lib.load_errors:
            messagebox.showwarning("Unreadable maps", "\n".join(self.lib.load_errors))
        if self.session and t.exists(self.session.map.id):
            self._tree_select_silent(self.session.map.id)

    def _tree_select_silent(self, iid):
        self._ignore_tree = True
        self.map_tree.selection_set(iid)
        self.map_tree.see(iid)
        self.root.after_idle(lambda: setattr(self, "_ignore_tree", False))

    def on_map_selected(self, _e=None):
        if getattr(self, "_ignore_tree", False):
            return
        sel = self.map_tree.selection()
        if not sel or (self.session and sel[0] == self.session.map.id):
            return
        if not self.confirm_discard():
            self._tree_select_silent(self.session.map.id)
            return
        self.open_map(sel[0])

    def confirm_discard(self):
        """Ask whether to save unsaved changes. Returns True if it is OK to continue."""
        if not self.session or not self.session.dirty or self.smoke:
            return True
        ans = messagebox.askyesnocancel("Unsaved changes", "Save changes to map %s?" % self.session.map.id)
        if ans is None:
            return False
        if ans:
            return self.save()
        return True

    def open_map(self, map_id):
        try:
            m = self.lib.load(map_id)
        except (OSError, ValueError, KeyError) as ex:
            messagebox.showerror("Cannot open", "%s: %s" % (map_id, ex))
            return
        self.session = model.EditSession(m, self.reg)
        self.layer = 0
        start = [b for b in m.blocks if self.reg.get(b.kind) and self.reg.get(b.kind).count_max == 1]
        if start:
            self.layer = start[0].pos[2]
        self._tree_select_silent(map_id)
        self.root.after(50, self.fit_view)
        self.build_map_props()
        self.changed()

    def save(self):
        if not self.session:
            return False
        try:
            self.session.map.save(self.lib.path_for(self.session.map.id))
        except OSError as ex:
            messagebox.showerror("Cannot save", str(ex))
            return False
        self.session.mark_saved()
        self.refresh_map_list()
        self.set_status("Saved: %s" % self.session.map.path)
        self.root.after(1500, self._update_status)
        return True

    def _save_if_dirty(self):
        if self.session and self.session.dirty:
            return self.save()
        return True

    def map_new(self):
        mid = simpledialog.askstring("New map", "Map ID (alphanumeric)", initialvalue=self.lib.next_id(), parent=self.root)
        if not mid:
            return
        name = simpledialog.askstring("New map", "Name", initialvalue="New map", parent=self.root) or "New map"
        if not self.confirm_discard():
            return
        try:
            m = self.lib.new_map(mid.strip(), name)
        except ValueError as ex:
            messagebox.showerror("Cannot create", str(ex))
            return
        self.refresh_map_list()
        self.open_map(m.id)

    def map_duplicate(self):
        if not self.session or not self._save_if_dirty():
            return
        mid = simpledialog.askstring("Duplicate", "New ID (alphanumeric)", initialvalue=self.lib.next_id(), parent=self.root)
        if not mid:
            return
        try:
            m = self.lib.duplicate(self.session.map.id, mid.strip())
        except ValueError as ex:
            messagebox.showerror("Cannot duplicate", str(ex))
            return
        self.refresh_map_list()
        self.open_map(m.id)

    def map_rename(self):
        if not self.session:
            return
        name = simpledialog.askstring("Rename", "Name of map %s" % self.session.map.id, initialvalue=self.session.map.name,
                                      parent=self.root)
        if name is None:
            return
        self.session.update_map(name=name)
        self.save()
        self.build_map_props()
        self.changed()

    def map_move(self, delta):
        if not self.session or not self._save_if_dirty():
            return
        self.lib.move_order(self.session.map.id, delta)
        self.session.map.order = self.lib.load(self.session.map.id).order
        self.refresh_map_list()
        self.build_map_props()

    def map_delete(self):
        if not self.session:
            return
        mid = self.session.map.id
        if not messagebox.askyesno("Delete", "Delete map %s \"%s\"?\n(The file moves to %s\\.trash. Entities already pushed to UEFN are kept.)"
                                   % (mid, self.session.map.name, self.lib.folder)):
            return
        dst = self.lib.delete(mid)
        self.session = None
        self.refresh_map_list()
        maps = self.lib.list()
        if maps:
            self.open_map(maps[0].id)
        else:
            self.build_props()
            self.build_map_props()
            self.redraw()
        self.set_status("Deleted (%s)" % dst)

    # ================================================================ Layer and view
    def set_layer(self, z):
        self.layer = z
        self.redraw()

    def fit_view(self):
        if self.session:
            self.top_view.fit(self.session.map.bounds())
        self.redraw()

    def _kind_picked(self):
        if self.tool.get() not in ("place", "paint"):
            self.tool.set("place")
        self.redraw()

    # ================================================================ Mouse (top view)
    def _set_hover(self, cell):
        if cell != self.hover_cell:
            self.hover_cell = cell
            self.redraw()

    def on_motion(self, e):
        self._set_hover(self.top_view.cell_at(e.x, e.y))

    def on_wheel(self, e):
        self.top_view.zoom(1.15 if e.delta > 0 else 1 / 1.15, e.x, e.y)
        self.redraw()

    def on_global_wheel(self, e):
        """Wheel over a side panel scrolls that panel. Lists and text boxes keep their own scrolling."""
        try:
            w = self.root.winfo_containing(e.x_root, e.y_root)
        except (KeyError, tk.TclError):
            return
        if isinstance(w, (tk.Listbox, tk.Text, ttk.Treeview)):
            return
        while w is not None:
            if isinstance(w, ScrollFrame):
                w.scroll(-1 if e.delta > 0 else 1)
                return
            w = getattr(w, "master", None)

    def on_pan_start(self, e):
        self._pan = (e.x, e.y)

    def on_pan(self, e):
        px, py = self._pan
        self.top_view.pan(e.x - px, e.y - py)
        self._pan = (e.x, e.y)
        self.redraw()

    def _begin_batch(self):
        self._batch = self.session.batch()
        self._batch.__enter__()

    def _end_batch(self):
        b = getattr(self, "_batch", None)
        if b is not None:
            self._batch = None
            b.__exit__(None, None, None)

    def on_press(self, e):
        s = self.session
        if not s:
            return
        self.top_canvas.focus_set()
        x, y = self.top_view.cell_at(e.x, e.y)
        z = self.layer
        tool = self.tool.get()
        shift = bool(e.state & 0x0001)
        if tool == "select":
            hit = [b for b in s.map.blocks_at(x, y, z)]
            if hit:
                bid = hit[0].id
                if shift:
                    s.toggle(bid)
                    self.changed(selection_only=True)
                    return
                if bid not in s.selection:
                    s.select([bid])
                self._begin_batch()
                self.drag = {"mode": "move", "last": (x, y)}
                self.changed(selection_only=True)
            else:
                self.drag = {"mode": "rect", "add": shift}
                self.drag_rect = {"cells": [x, y, x, y], "color": "#ffeb3b"}
                self.redraw()
        elif tool == "place":
            self._begin_batch()
            self.drag = {"mode": "place", "last": None}
            self._place_at(x, y)
        elif tool == "erase":
            self._begin_batch()
            self.drag = {"mode": "erase"}
            s.erase_at(x, y, z)
            self.changed()
        elif tool == "paint":
            self.drag = {"mode": "paint"}
            self.drag_rect = {"cells": [x, y, x, y], "color": self.reg.get(self.kind.get()).color}
            self.redraw()
        elif tool == "path":
            self._add_path_point(x, y, z)

    def _place_at(self, x, y):
        if self.drag.get("last") == (x, y):
            return
        self.drag["last"] = (x, y)
        b = self.session.place(self.kind.get(), x, y, self.layer)
        if b:
            self.session.select([b.id])
            self.changed()

    def on_drag(self, e):
        if not self.drag or not self.session:
            return
        x, y = self.top_view.cell_at(e.x, e.y)
        self.hover_cell = (x, y)
        mode = self.drag["mode"]
        if mode == "move":
            lx, ly = self.drag["last"]
            if (x, y) != (lx, ly):
                self.session.move(self.session.selection, x - lx, y - ly, 0)
                self.drag["last"] = (x, y)
                self.changed()
        elif mode in ("rect", "paint"):
            self.drag_rect["cells"][2:] = [x, y]
            self.redraw()
        elif mode == "place":
            self._place_at(x, y)
        elif mode == "erase":
            if self.session.erase_at(x, y, self.layer):
                self.changed()

    def on_release(self, e):
        if not self.drag or not self.session:
            self.drag = None
            return
        mode = self.drag["mode"]
        if mode == "rect":
            x0, y0, x1, y1 = self.drag_rect["cells"]
            self.session.select_rect(x0, y0, x1, y1, self.layer, add=self.drag["add"])
            self.drag_rect = None
            self.changed(selection_only=True)
        elif mode == "paint":
            x0, y0, x1, y1 = self.drag_rect["cells"]
            made = self.session.fill_rect(self.kind.get(), x0, y0, x1, y1, self.layer)
            self.session.select([b.id for b in made])
            self.drag_rect = None
            self.changed()
        self._end_batch()
        self.drag = None
        self.changed()

    def on_right(self, e):
        if not self.session:
            return
        if getattr(self, "_batch", None) is None:
            self._begin_batch()
        x, y = self.top_view.cell_at(e.x, e.y)
        if self.session.erase_at(x, y, self.layer):
            self.changed()

    def on_right_release(self, e):
        self._end_batch()
        self.changed()

    def _single_points_block(self):
        s = self.session
        if not s or len(s.selection) != 1:
            return None, None
        b = s.map.block(next(iter(s.selection)))
        kd = self.reg.get(b.kind) if b else None
        pps = kd.points_props() if kd else []
        return (b, pps[0]) if pps else (b, None)

    def _add_path_point(self, x, y, z):
        b, pd = self._single_points_block()
        if not pd:
            self.set_status("Path points: select one block that has a path (e.g. mover), then click")
            return
        pts = list(b.props.get(pd.name) or [])
        pts.append([x, y, z])
        self.session.set_prop(b.id, pd.name, pts)
        self.changed()

    # ================================================================ Side view
    def on_side_click(self, e):
        if not self.session:
            return
        bid = self.side_view.hit(e.x, e.y)
        if bid:
            self.session.select([bid])
            self.layer = self.session.map.block(bid).pos[2]
            self.changed(selection_only=True)
        else:
            self.set_layer(self.side_view.z_at(e.y))

    # ================================================================ Keyboard
    def _typing(self):
        w = self.root.focus_get()
        return isinstance(w, (tk.Entry, ttk.Entry, ttk.Combobox, tk.Text, tk.Spinbox, ttk.Spinbox))

    def on_key(self, e):
        s = self.session
        ctrl = bool(e.state & 0x0004)
        shift = bool(e.state & 0x0001)
        key = e.keysym
        if self._typing():
            return
        if s is None:
            return
        low = key.lower()
        if ctrl:
            if low == "z" and not shift:
                self.undo()
            elif low == "y" or (low == "z" and shift):
                self.redo()
            elif low == "c":
                n = s.copy()
                self.set_status("Copied: %d" % n)
            elif low == "x":
                n = s.copy()
                s.erase(list(s.selection))
                self.set_status("Cut: %d" % n)
                self.changed()
            elif low == "v":
                self.paste()
            elif low == "d":
                s.duplicate(list(s.selection))
                self.changed()
            elif low == "a":
                s.select([b.id for b in s.map.blocks])
                self.changed(selection_only=True)
            return "break"
        moves = {"Up": (1, 0, 0), "Down": (-1, 0, 0), "Right": (0, 1, 0), "Left": (0, -1, 0)}
        if key in moves and s.selection:
            s.move(s.selection, *moves[key])
            self.changed()
            return "break"
        if key in ("Prior", "Next"):
            dz = 1 if key == "Prior" else -1
            if shift and s.selection:
                s.move(s.selection, 0, 0, dz)
                self.layer += dz
                self.changed()
            else:
                self.set_layer(self.layer + dz)
            return "break"
        if key in ("Delete", "BackSpace") and s.selection:
            s.erase(list(s.selection))
            self.changed()
            return "break"
        if low == "r" and s.selection:
            s.rotate(list(s.selection), 3 if shift else 1)
            self.changed()
            return "break"
        if key == "Escape":
            s.clear_selection()
            self.drag_rect = None
            self.changed(selection_only=True)
            return "break"
        if low in TOOL_KEYS and not shift:
            self.tool.set(TOOL_KEYS[low])
            self.redraw()
            return "break"
        if key.isdigit() and key != "0":
            i = int(key) - 1
            if i < len(self.reg.order):
                self.kind.set(self.reg.order[i])
                self._kind_picked()
            return "break"
        return None

    def undo(self):
        if self.session and self.session.undo():
            self.changed()
            self.build_map_props()

    def redo(self):
        if self.session and self.session.redo():
            self.changed()
            self.build_map_props()

    def paste(self):
        s = self.session
        if not s.clipboard.blocks:
            return
        cell = self.hover_cell
        if cell is None:
            bb = s.map.bounds(s.selected_blocks()) or (0, 0, self.layer, 0, 0, 0)
            cell = (bb[0], bb[4])
        ids = s.paste(cell[0], cell[1], self.layer)
        self.set_status("Pasted: %d" % len(ids))
        self.changed()

    # ================================================================ Property panel
    def _clear(self, frame):
        for w in frame.winfo_children():
            w.destroy()

    def build_props(self):
        f = self.prop_frame
        self._clear(f)
        s = self.session
        ttk.Label(f, text="Block", font=("Segoe UI", 10, "bold")).pack(anchor="w")
        if not s or not s.selection:
            ttk.Label(f, text="(nothing selected)").pack(anchor="w")
            return
        if len(s.selection) > 1:
            self._build_multi_props(f)
            return
        b = s.map.block(next(iter(s.selection)))
        if b is None:
            return
        kd = self.reg.get(b.kind)
        self.pv = {}
        g = ttk.Frame(f)
        g.pack(anchor="w", fill="x")
        row = 0

        def label(text):
            nonlocal row
            ttk.Label(g, text=text).grid(row=row, column=0, sticky="w", pady=1)

        label("id")
        ttk.Label(g, text=b.id).grid(row=row, column=1, sticky="w")
        row += 1
        label("Kind")
        v = tk.StringVar(value=b.kind)
        ttk.Combobox(g, textvariable=v, values=self.reg.order, state="readonly", width=14).grid(row=row, column=1, sticky="w")
        self.pv["kind"] = v
        row += 1
        for key, text in (("pos", "Position x y z"), ("size", "Size x y z")):
            label(text)
            fr = ttk.Frame(g)
            fr.grid(row=row, column=1, sticky="w")
            vs = []
            for i in range(3):
                vv = tk.StringVar(value=str(getattr(b, key)[i]))
                ttk.Entry(fr, textvariable=vv, width=5).pack(side="left", padx=1)
                vs.append(vv)
            self.pv[key] = vs
            row += 1
        label("Rotation (×90°)")
        v = tk.StringVar(value=str(b.rot))
        ttk.Combobox(g, textvariable=v, values=["0", "1", "2", "3"], state="readonly", width=4).grid(row=row, column=1, sticky="w")
        self.pv["rot"] = v
        row += 1
        label("Color")
        v = tk.StringVar(value=b.color)
        ttk.Combobox(g, textvariable=v, values=list(self.reg.colors), state="readonly", width=12).grid(row=row, column=1, sticky="w")
        self.pv["color"] = v
        row += 1
        self.pv["props"] = {}
        if kd:
            for pd in kd.props:
                if pd.type == "points":
                    continue
                label(pd.label)
                cur = b.props.get(pd.name, pd.default_value())
                if pd.type == "bool":
                    vv = tk.BooleanVar(value=bool(cur))
                    ttk.Checkbutton(g, variable=vv).grid(row=row, column=1, sticky="w")
                elif pd.type == "enum":
                    vv = tk.StringVar(value=str(cur))
                    ttk.Combobox(g, textvariable=vv, values=pd.values, state="readonly", width=12).grid(row=row, column=1, sticky="w")
                else:
                    vv = tk.StringVar(value=str(cur))
                    ttk.Entry(g, textvariable=vv, width=30 if pd.type == "string" else 12).grid(row=row, column=1, sticky="w")
                self.pv["props"][pd.name] = (pd, vv)
                row += 1
        ttk.Button(f, text="Apply (Enter)", command=self.apply_props).pack(anchor="w", pady=4)
        for w in g.winfo_children():
            for ww in [w] + list(w.winfo_children()):
                if isinstance(ww, (ttk.Entry, ttk.Combobox)):
                    ww.bind("<Return>", lambda e: self.apply_props())
        if kd:
            for pd in kd.points_props():
                self._build_points(f, b, pd)
        if kd and kd.help:
            ttk.Label(f, text=kd.help, foreground="#666", wraplength=int(270 * self.px), justify="left").pack(anchor="w", pady=4)

    def _build_points(self, f, b, pd):
        ttk.Label(f, text="%s (click with the W tool to add)" % pd.label).pack(anchor="w", pady=(6, 0))
        pts = list(b.props.get(pd.name) or [])
        lf = ttk.Frame(f)
        lf.pack(anchor="w", fill="x")
        lb = tk.Listbox(lf, height=min(8, max(3, len(pts))), exportselection=False)
        for i, p in enumerate(pts):
            lb.insert("end", "%d: (%d, %d, %d)" % (i + 1, p[0], p[1], p[2]))
        if len(pts) > 8:
            lbar = ttk.Scrollbar(lf, orient="vertical", command=lb.yview)
            lbar.pack(side="right", fill="y")
            lb.configure(yscrollcommand=lbar.set)
        lb.pack(side="left", fill="x", expand=True)
        ef = ttk.Frame(f)
        ef.pack(anchor="w", fill="x", pady=2)
        ev = [tk.StringVar() for _ in range(3)]
        for v in ev:
            ttk.Entry(ef, textvariable=v, width=5).pack(side="left", padx=1)

        def on_sel(_e=None):
            sel = lb.curselection()
            if sel:
                for v, c in zip(ev, pts[sel[0]]):
                    v.set(str(c))
        lb.bind("<<ListboxSelect>>", on_sel)

        def commit(new_pts, select=None):
            try:
                self.session.set_prop(b.id, pd.name, new_pts)
            except ValueError as ex:
                messagebox.showerror("Path points", str(ex))
                return
            self.changed()

        def read_entry():
            try:
                return [int(v.get()) for v in ev]
            except ValueError:
                messagebox.showerror("Path points", "x y z must be integers")
                return None

        def upd():
            sel = lb.curselection()
            p = read_entry()
            if sel and p:
                q = list(pts)
                q[sel[0]] = p
                commit(q)

        def add():
            p = read_entry() if all(v.get().strip() for v in ev) else None
            if p is None:
                p = [pts[-1][0] + 3, pts[-1][1], pts[-1][2]] if pts else list(b.pos)
            commit(pts + [p])

        def delete():
            sel = lb.curselection()
            if sel:
                commit([p for i, p in enumerate(pts) if i != sel[0]])

        def shift(d):
            sel = lb.curselection()
            if sel and 0 <= sel[0] + d < len(pts):
                q = list(pts)
                i = sel[0]
                q[i], q[i + d] = q[i + d], q[i]
                commit(q)

        ttk.Button(ef, text="Update point", command=upd).pack(side="left", padx=2)
        bf = ttk.Frame(f)
        bf.pack(anchor="w")
        for i, (text, cmd) in enumerate((("Add", add), ("Delete", delete), ("↑", lambda: shift(-1)), ("↓", lambda: shift(1)),
                                         ("Current pos as first", lambda: commit([list(b.pos)] + pts[1:] if pts else [list(b.pos)])))):
            ttk.Button(bf, text=text, command=cmd).grid(row=i // 3, column=i % 3, columnspan=2 if i == 4 else 1, sticky="we",
                                                        padx=1, pady=1)

    def _build_multi_props(self, f):
        s = self.session
        ttk.Label(f, text="%d selected" % len(s.selection)).pack(anchor="w")
        g = ttk.Frame(f)
        g.pack(anchor="w")
        kv = tk.StringVar(value="")
        cv = tk.StringVar(value="")
        ttk.Label(g, text="Kind (all)").grid(row=0, column=0, sticky="w")
        ttk.Combobox(g, textvariable=kv, values=self.reg.order, state="readonly", width=12).grid(row=0, column=1)
        ttk.Label(g, text="Color (all)").grid(row=1, column=0, sticky="w")
        ttk.Combobox(g, textvariable=cv, values=list(self.reg.colors), state="readonly", width=12).grid(row=1, column=1)

        def apply_multi():
            with s.batch():
                for bid in list(s.selection):
                    fields = {}
                    if kv.get():
                        fields["kind"] = kv.get()
                    if cv.get():
                        fields["color"] = cv.get()
                    if fields:
                        s.update_block(bid, **fields)
            self.changed()
        ttk.Button(f, text="Apply", command=apply_multi).pack(anchor="w", pady=4)

    def apply_props(self):
        s = self.session
        if not s or len(s.selection) != 1:
            return
        bid = next(iter(s.selection))
        pv = self.pv
        try:
            b = s.map.block(bid)
            with s.batch():
                if pv["kind"].get() != b.kind:
                    s.update_block(bid, kind=pv["kind"].get())
                    b = s.map.block(bid)
                fields = {"pos": [int(v.get()) for v in pv["pos"]], "size": [int(v.get()) for v in pv["size"]],
                          "rot": int(pv["rot"].get()), "color": pv["color"].get()}
                props = dict(b.props)
                kd = self.reg.get(b.kind)
                for name, (pd, vv) in pv["props"].items():
                    if kd and kd.prop(name):
                        props[name] = pd.coerce(vv.get())
                s.update_block(bid, **fields)
                s.update_block(bid, props=props)
        except ValueError as ex:
            messagebox.showerror("Invalid value", str(ex))
            return
        self.changed()

    def build_map_props(self):
        f = self.map_frame
        self._clear(f)
        ttk.Label(f, text="Map", font=("Segoe UI", 10, "bold")).pack(anchor="w")
        s = self.session
        if not s:
            return
        m = s.map
        g = ttk.Frame(f)
        g.pack(anchor="w")
        self.mv = {}
        ttk.Label(g, text="id").grid(row=0, column=0, sticky="w")
        ttk.Label(g, text=m.id).grid(row=0, column=1, sticky="w")
        for r, (key, text) in enumerate((("name", "Name"), ("order", "Order"), ("cell", "Cell size (cm)")), start=1):
            ttk.Label(g, text=text).grid(row=r, column=0, sticky="w")
            v = tk.StringVar(value=str(getattr(m, key)))
            ttk.Entry(g, textvariable=v, width=22 if key == "name" else 8).grid(row=r, column=1, sticky="w")
            self.mv[key] = v
        ttk.Label(g, text="origin (cm)").grid(row=4, column=0, sticky="w")
        fr = ttk.Frame(g)
        fr.grid(row=4, column=1, sticky="w")
        self.mv["origin"] = []
        for i in range(3):
            v = tk.StringVar(value=str(m.origin[i]))
            ttk.Entry(fr, textvariable=v, width=7).pack(side="left", padx=1)
            self.mv["origin"].append(v)
        # Card (info shown on the map-select screen; name and order come from the fields above)
        ttk.Label(f, text="Card (map select)", font=("Segoe UI", 9, "bold")).pack(anchor="w", pady=(6, 0))
        cg = ttk.Frame(f)
        cg.pack(anchor="w")
        self.cv = {}
        card = m.card or {}
        for r, (key, text, width) in enumerate((("subtitle", "Subtitle", 24), ("badge", "Badge (difficulty)", 12),
                                                 ("accent", "Color #RRGGBB", 10), ("description", "Description", 30))):
            ttk.Label(cg, text=text).grid(row=r, column=0, sticky="w")
            v = tk.StringVar(value=str(card.get(key, "")))
            ttk.Entry(cg, textvariable=v, width=width).grid(row=r, column=1, sticky="w")
            self.cv[key] = v
        ttk.Label(cg, text="Thumbnail").grid(row=4, column=0, sticky="w")
        ttk.Label(cg, text=card.get("thumbnail", "(none; create with make_thumbnails.py)"), foreground="#666",
                  wraplength=int(200 * self.px)).grid(row=4, column=1, sticky="w")
        ttk.Button(f, text="Apply to map", command=self.apply_map_props).pack(anchor="w", pady=4)
        ttk.Label(f, text="Space origins apart so maps do not overlap (new maps are offset by %d cm)" % self.lib.origin_spacing,
                  foreground="#666", wraplength=int(270 * self.px)).pack(anchor="w")

    def apply_map_props(self):
        try:
            card = dict(self.session.map.card or {})  # keep fields not shown in the UI, such as the thumbnail
            for key, v in self.cv.items():
                card[key] = v.get().strip()
            self.session.update_map(name=self.mv["name"].get(), order=int(self.mv["order"].get()),
                                    cell=int(self.mv["cell"].get()), origin=[float(v.get()) for v in self.mv["origin"]],
                                    card=card)
        except ValueError as ex:
            messagebox.showerror("Invalid value", str(ex))
            return
        self.changed()

    # ================================================================ Validation
    def run_validate(self, quiet=False):
        lb = self.issue_list
        lb.delete(0, "end")
        self.issues = model.validate(self.session.map, self.reg) if self.session else []
        for i in self.issues:
            lb.insert("end", repr(i))
            lb.itemconfigure("end", foreground="#c62828" if i.level == "error" else "#ef6c00")
        if not self.issues and self.session:
            lb.insert("end", "No issues")
        if not quiet:
            self._update_status()

    def on_issue_selected(self, _e=None):
        sel = self.issue_list.curselection()
        if not sel or sel[0] >= len(self.issues) or not self.session:
            return
        bid = self.issues[sel[0]].block_id
        b = self.session.map.block(bid) if bid else None
        if b:
            self.session.select([bid])
            self.layer = b.pos[2]
            self.changed(selection_only=True)

    # ================================================================ Push (to UEFN)
    def _run_bg(self, title, fn, done):
        """Run fn on a worker thread, then call done(result, exception) on the UI thread."""
        if self.busy:
            messagebox.showinfo("Busy", "Please wait for the previous operation to finish")
            return
        self.busy = True
        self.set_status(title + "…")

        def work():
            try:
                res = fn()
                self.jobs.put((done, res, None))
            except Exception as ex:  # shown on the UI thread
                self.jobs.put((done, None, ex))
        threading.Thread(target=work, daemon=True).start()

    def _poll_jobs(self):
        try:
            while True:
                done, res, ex = self.jobs.get_nowait()
                self.busy = False
                try:
                    done(res, ex)
                except Exception:
                    traceback.print_exc()
                self._update_status()
        except queue.Empty:
            pass
        self._watch_maps()
        self.root.after(100, self._poll_jobs)

    def _maps_signature(self):
        """Names and modification times of the map files, to notice changes made outside the editor."""
        try:
            return sorted((fn, os.path.getmtime(os.path.join(self.lib.folder, fn))) for fn in os.listdir(self.lib.folder)
                          if fn.lower().endswith(".json") and not fn.startswith("."))
        except OSError:
            return []

    def _watch_maps(self):
        """About once a second: if map files were added, removed or rewritten on disk (a generator script, git, another editor),
        refresh the list, and reload the open map when it has no unsaved changes."""
        now = time.monotonic()
        if now - getattr(self, "_maps_checked", 0.0) < 1.0 or self.busy:
            return
        self._maps_checked = now
        sig = self._maps_signature()
        old = getattr(self, "_maps_seen", None)
        self._maps_seen = sig
        if old is None or sig == old:
            return
        self.refresh_map_list()
        if self.session and not self.session.dirty:
            mid = self.session.map.id
            before = dict(old).get(mid + ".json")
            after = dict(sig).get(mid + ".json")
            if after is not None and after != before:
                self.open_map(mid)
                self.set_status("Reloaded %s (changed on disk)" % mid)

    def _text_window(self, title, text):
        w = tk.Toplevel(self.root)
        w.title(title)
        w.geometry("900x560")
        t = tk.Text(w, wrap="none", font=("Consolas", 10))
        sy = ttk.Scrollbar(w, orient="vertical", command=t.yview)
        sx = ttk.Scrollbar(w, orient="horizontal", command=t.xview)
        t.configure(yscrollcommand=sy.set, xscrollcommand=sx.set)
        sy.pack(side="right", fill="y")
        sx.pack(side="bottom", fill="x")
        t.pack(fill="both", expand=True)
        t.insert("1.0", text)
        t.configure(state="disabled")
        return w

    def _plan(self, require_uefn=False, offline=False):
        m = self.session.map.copy()
        m.path = self.lib.path_for(m.id)
        return push.plan_map(m, self.push_config_path, self.kinds_path, offline=offline, maps_dir=self.lib.folder,
                             require_uefn=require_uefn)

    def show_diff(self):
        if not self.session:
            return

        def done(r, ex):
            if ex:
                messagebox.showerror("Show diff", str(ex))
                return
            self._text_window("Diff (dry run; nothing written to UEFN)", push.format_plan(r))
        self._run_bg("Computing diff", lambda: self._plan(), done)

    def apply_push(self):
        if not self.session:
            return
        if model.has_errors(model.validate(self.session.map, self.reg)):
            messagebox.showerror("Push", "Cannot push: there are validation errors. Fix them using the list below.")
            return
        if self.session.dirty:
            if not messagebox.askyesno("Push", "There are unsaved changes. Save and then push?"):
                return
            if not self.save():
                return

        def planned(r, ex):
            if isinstance(ex, push.UefnUnavailable):
                messagebox.showerror("Cannot connect to UEFN", str(ex))
                return
            if ex:
                messagebox.showerror("Push", str(ex))
                return
            c = push.count_ops(r.ops)
            need_place = r.target == "prefab" and not r.instances
            where = {"prefab": "prefab %s" % r.prefab["package"],
                     "stage": "prefab %s and level entity %s" % (r.prefab["package"], r.naming.root)}.get(r.target, "level entity %s" % r.naming.root)
            if not r.ops and not need_place:
                messagebox.showinfo("Push", "Already matches UEFN (nothing to push)")
                return
            win = self._text_window("Push plan", push.format_plan(r))
            ok = messagebox.askyesno("Confirm push", "Push to %s in UEFN?\nAdd %d / Change %d / Delete %d\n"
                                     "(only items under the root of this map that match the naming rule are deleted)"
                                     % (where, c["add"], c["change"], c["delete"]), parent=win)
            if not ok:
                return
            save = messagebox.askyesno("Save", "After pushing, save only the package of this map?\n"
                                       "(the umap and other packages are not saved)", parent=win)
            place = need_place and messagebox.askyesno(
                "Place in level", "The level has no instance of this prefab. Place one at origin %s?\n(this changes the umap)"
                % (r.map.origin,), parent=win)
            logs = []

            def run():
                return push.apply_plan(r, log=logs.append, save=save, place=place)

            def applied(res, ex2):
                if ex2:
                    messagebox.showerror("Push failed", "%s\n\nLog so far:\n%s" % (ex2, "\n".join(logs[-20:])))
                    return
                text = "\n".join(logs)
                if res.errors:
                    text += "\n\nFailed to write:\n" + "\n".join(res.errors)
                if res.warnings:
                    text += "\n\nWarnings:\n" + "\n".join(res.warnings)
                text += "\n\nDiffs remaining after push: %s" % ("?" if res.remaining is None else len(res.remaining))
                text += "\nMap package: %s" % res.package
                if not save:
                    text += "\nNote: not saved yet"
                self._text_window("Push result", text)
            self._run_bg("Pushing", run, applied)
        self._run_bg("Reading back from UEFN", lambda: self._plan(require_uefn=True), planned)

    # ================================================================ Thumbnail
    def export_thumbnail(self):
        """Draw the current map as the simple 3D picture and write <thumbnails>/T_Map_<id>.png.
        If UEFN is reachable and the user agrees, also import it as a texture and make it the map card's image."""
        if not self.session:
            return
        m = self.session.map
        png = os.path.join(self.thumbnails_dir, thumbnail.file_name(m.id))
        try:
            thumbnail.render(m, self.reg, png)
        except (OSError, ValueError) as ex:
            messagebox.showerror("Export thumbnail", str(ex))
            return
        self.set_status("Thumbnail written: %s" % png)
        if self.smoke:
            return
        if not messagebox.askyesno("Export thumbnail", "Thumbnail written:\n%s\n\nAlso import it into UEFN as a texture and use it as "
                                   "this map's card image?\n(UEFN must be open. Push the map afterwards to apply the card.)" % png):
            return
        map_id = m.id

        def work():
            cfg = push.load_config(self.push_config_path)
            return thumbnail.import_to_uefn(push.Uefn(cfg), png, cfg, map_id)

        def done(obj, ex):
            if isinstance(ex, push.UefnUnavailable):
                messagebox.showerror("Cannot connect to UEFN", str(ex))
                return
            if ex:
                messagebox.showerror("Export thumbnail", str(ex))
                return
            if self.session and self.session.map.id == map_id:
                card = dict(self.session.map.card or {})
                if card.get("thumbnail") != obj:
                    self.session.map.card = model.normalize_card(dict(card, thumbnail=obj))
                    self.session.dirty = True
                    self.changed()
                    self.build_map_props()
            messagebox.showinfo("Export thumbnail", "Imported as\n%s\n\nSave and push the map to show it on the map card." % obj)
        self._run_bg("Importing the thumbnail into UEFN", work, done)

    # ================================================================ Exit
    def on_close(self):
        if self.confirm_discard():
            self.root.destroy()


def run_smoke(app, root, seconds):
    """Startup check: try a few operations, draw, and close after a few seconds. Maps are not saved; UEFN is not contacted (offline)."""
    report = []

    def step():
        try:
            s = app.session
            if s is None:
                report.append("no map")
            else:
                n0 = len(s.map.blocks)
                bb = s.map.bounds() or (0, 0, 0, 0, 0, 0)
                b = s.place(app.reg.order[0], bb[3] + 2, bb[4] + 2, 0)
                assert b is not None
                s.select([b.id])
                s.move(s.selection, 1, 0, 0)
                s.rotate(list(s.selection))
                s.duplicate(list(s.selection))
                s.copy()
                s.paste(bb[3] + 10, bb[4] + 10, 0)
                app.changed()
                app.root.update()
                assert len(s.map.blocks) == n0 + 3
                while s.undo():
                    pass
                assert len(s.map.blocks) == n0
                # Place a Kind with a curved path (e.g. path) and draw a closed curve in all three views
                curve_kinds = [k for k in app.reg.order if any(pd.curve for pd in app.reg.get(k).points_props())]
                if curve_kinds:
                    kd = app.reg.get(curve_kinds[0])
                    pd = [q for q in kd.points_props() if q.curve][0]
                    x0, y0 = bb[3] + 4, bb[4] + 4
                    cb = s.place(kd.name, x0, y0, 0)
                    assert cb is not None
                    s.set_prop(cb.id, pd.name, [[x0, y0, 0], [x0 + 4, y0 + 4, 0], [x0 + 8, y0, 1]])
                    if pd.curve.get("closed_prop"):
                        s.set_prop(cb.id, pd.curve["closed_prop"], True)
                    s.select([cb.id])
                    line, closed, curved = model.path_line(s.map.block(cb.id), pd)
                    assert curved and closed and len(line) > 3, (curved, closed, len(line))
                    for axis in ("x", "y"):
                        app.side_axis.set(axis)
                        app._redraw_now()
                    report.append("curved path %s: %d line points" % (kd.name, len(line)))
                    while s.undo():
                        pass
                    assert len(s.map.blocks) == n0
                s.dirty = False
                for axis in ("x", "y"):
                    app.side_axis.set(axis)
                    app._redraw_now()
                app.iso_cut.set(True)
                app._redraw_now()
                r = app._plan(offline=True)
                report.append("map %s blocks %d issues %d diff (offline) %s" % (s.map.id, n0, len(app.issues),
                                                                                push.count_ops(r.ops)))
            report.append("smoke ok")
        except Exception:
            report.append("smoke failed:\n" + traceback.format_exc())
        print("\n".join(report))
        root.after(int(seconds * 1000), root.destroy)

    root.after(800, step)


def running_inside_unreal():
    """Whether this is running inside the Python of UEFN (Unreal Editor)."""
    if "unreal" in sys.modules:
        return True
    try:
        import unreal  # noqa: F401
        return True
    except ImportError:
        return False


def launch_outside_unreal(argv):
    """When launched inside UEFN, open the UI in an external process (regular Python) and return immediately.
    Running the tkinter mainloop inside UEFN freezes the whole editor (including MCP handling and live edit);
    this has actually happened."""
    import shutil
    import subprocess
    exe = shutil.which("python") or shutil.which("py")
    if not exe:
        print("[CubeLevelEditor] Cannot open inside UEFN. Run `python -I %s` from a regular terminal" % os.path.abspath(__file__))
        return 1
    flags = getattr(subprocess, "DETACHED_PROCESS", 0) | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
    subprocess.Popen([exe, "-I", os.path.abspath(__file__)] + list(argv or []), creationflags=flags, close_fds=True)
    print("[CubeLevelEditor] Opened in a process outside UEFN (inside UEFN the mainloop would freeze the editor)")
    return 0


def main(argv=None):
    if running_inside_unreal():
        return launch_outside_unreal(sys.argv[1:] if argv is None else argv)
    ap = argparse.ArgumentParser(description="CubeLevelEditor (cube map editor)")
    ap.add_argument("--config", default=DEFAULT_EDITOR_CONFIG, help="editor_config.json")
    ap.add_argument("--maps", help="maps folder (overrides maps_dir in editor_config.json)")
    ap.add_argument("--kinds", help="kinds.json")
    ap.add_argument("--push-config", help="push_config.json")
    ap.add_argument("--smoke", action="store_true", help="start, try a few operations, close after a few seconds (nothing is saved)")
    a = ap.parse_args(argv)
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except (AttributeError, ValueError):
        pass
    cfg = load_editor_config(a.config)
    enable_dpi_awareness()
    root = tk.Tk()
    app = App(root, a.maps or cfg["maps_dir"], a.kinds or cfg["kinds"], a.push_config or cfg["push_config"],
              int(cfg.get("origin_spacing", 20000)), smoke=a.smoke, thumbnails_dir=cfg.get("thumbnails_dir"))
    if a.smoke:
        run_smoke(app, root, 1.5)
    root.mainloop()
    return 0


if __name__ == "__main__":
    sys.exit(main())
