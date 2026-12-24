"""Editing in the views: layers, mouse and keyboard."""
import tkinter as tk
from tkinter import ttk

from editor_widgets import ScrollFrame, TOOL_KEYS


class CanvasPart:
    """Part of App: what the mouse and the keys do"""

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
