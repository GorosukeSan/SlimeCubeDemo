"""Validation, the push to UEFN and the thumbnail."""
import os
import queue
import threading
import time
import traceback

import tkinter as tk
from tkinter import messagebox, ttk

import model
import push
import thumbnail


class PushPart:
    """Part of App: everything that checks the map or talks to UEFN"""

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
            return thumbnail.import_to_uefn(push.UefnEditor(cfg), png, cfg, map_id)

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
