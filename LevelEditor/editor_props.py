"""The panel with the properties of the selected blocks and of the map."""
import tkinter as tk
from tkinter import messagebox, ttk


class PropertyPart:
    """Part of App: the property panel"""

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
