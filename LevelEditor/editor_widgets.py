"""What the editor window is built from: the tools, a scrolling frame, the window settings."""
import json
import os
import sys

import tkinter as tk
from tkinter import ttk

HERE = os.path.dirname(os.path.abspath(__file__))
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
