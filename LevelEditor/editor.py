"""CubeLevelEditor (tkinter). An editor for maps built only from cubes.

    python -I editor.py                        # uses maps_dir from editor_config.json (relative paths resolve from that file's folder; default: maps)
    python -I editor.py --maps <folder> --kinds <kinds.json> --push-config <push_config.json>
    python -I editor.py --smoke                # start, try a few operations, close after a few seconds (nothing is saved)

Layers: model.py (data, editing, validation) / views.py (drawing only) / push.py (pushing diffs to UEFN) / editor_*.py (the window, one part per file) / this file (start).
"""
import argparse
import os
import queue
import sys
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)  # with python -I the script's folder is not on sys.path

import tkinter as tk  # noqa: E402

import model  # noqa: E402
import push  # noqa: E402
from editor_canvas import CanvasPart  # noqa: E402
from editor_maps import MapListPart  # noqa: E402
from editor_props import PropertyPart  # noqa: E402
from editor_push import PushPart  # noqa: E402
from editor_widgets import enable_dpi_awareness, load_editor_config  # noqa: E402
from editor_window import WindowPart  # noqa: E402

DEFAULT_EDITOR_CONFIG = os.path.join(HERE, "editor_config.json")


class App(WindowPart, MapListPart, CanvasPart, PropertyPart, PushPart):
    """The editor. Each part is in its own editor_*.py; the state they share is made here"""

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
