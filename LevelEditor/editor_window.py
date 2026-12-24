"""The editor window: its layout, drawing and the status line."""
import tkinter as tk
from tkinter import ttk
from tkinter import font as tkfont

import views
from editor_widgets import ScrollFrame, TOOLS


class WindowPart:
    """Part of App: builds the window and keeps it up to date"""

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
