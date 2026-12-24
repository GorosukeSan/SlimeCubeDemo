"""The list of maps: open, save, new, duplicate, rename, reorder, delete."""
from tkinter import messagebox, simpledialog

import model


class MapListPart:
    """Part of App: the list of maps"""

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
