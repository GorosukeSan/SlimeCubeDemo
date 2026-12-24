"""--profile: what a push touched and how long it took (dirty packages, files, tool calls)."""
import datetime
import os

import model
from push_diff import count_ops
from push_settings import config_relative

def scan_files(folder, extensions=None):
    """Files under folder -> [mtime, size]."""
    out = {}
    if not folder or not os.path.isdir(folder):
        return out
    exts = tuple(e.lower() for e in (extensions or []))
    for dirpath, _dirs, files in os.walk(folder):
        for fn in files:
            if exts and not fn.lower().endswith(exts):
                continue
            p = os.path.join(dirpath, fn)
            try:
                st = os.stat(p)
            except OSError:
                continue
            out[os.path.relpath(p, folder).replace("\\", "/")] = [round(st.st_mtime, 3), st.st_size]
    return out


def compare_scans(before, after):
    changed = [{"path": p, "before": before[p], "after": after[p]} for p in sorted(before)
               if p in after and before[p] != after[p]]
    return {"changed": changed, "added": sorted(set(after) - set(before)), "removed": sorted(set(before) - set(after))}


def summarize_calls(calls):
    out = {}
    for c in calls:
        s = out.setdefault(c["tool"], {"count": 0, "total_seconds": 0.0, "max_seconds": 0.0, "failed": 0})
        s["count"] += 1
        s["total_seconds"] = round(s["total_seconds"] + c["seconds"], 4)
        s["max_seconds"] = max(s["max_seconds"], c["seconds"])
        s["failed"] += 0 if c["ok"] else 1
    return out


class Profile:
    """Compares dirty packages (editor) and Content files before and after applying.
    Checks that only that map's package (the top-level level entity's file / the prefab) was dirtied or rewritten by the apply,
    and puts anything else into warnings. Also records whether the umap (level_package) became dirty (e.g. when blocks are deleted)."""

    def __init__(self, cfg, map_id, maps_dir, target):
        pc = cfg.get("profile", {})
        self.folder = config_relative(cfg, pc.get("content_dir", "Content"))  # relative paths resolve from push_config.json's folder
        self.exts = pc.get("extensions", [])
        self.mount = pc.get("mount", "/MyProject")
        self.level_package = pc.get("level_package", "/MyProject/MyProject")
        self.map_id = map_id
        self.maps_dir = maps_dir
        self.package = None
        self.data = {"map": map_id, "target": target, "content_dir": self.folder, "level_package": self.level_package,
                     "started": datetime.datetime.now().isoformat(timespec="seconds"), "warnings": []}
        self.before = {}

    def _dirty(self, uefn, key):
        try:
            self.data[key] = uefn.dirty_packages()
        except Exception as ex:
            self.data[key] = None
            self.data[key + "_error"] = str(ex)[:300]
        return self.data[key]

    def package_file(self, package):
        """'<mount>/X/Y' -> 'X/Y.uasset' (path relative to content_dir)."""
        if not package or not package.startswith(self.mount + "/"):
            return None
        return package[len(self.mount) + 1:] + ".uasset"

    def start(self, uefn):
        self.before = scan_files(self.folder, self.exts)
        self.data["files_before"] = len(self.before)
        self._dirty(uefn, "dirty_before")

    def after_apply(self, uefn, package, ops):
        """Right after applying (before place/save). package = that map's package."""
        self.package = package
        self.data["package"] = package
        self.data["ops"] = count_ops(ops)
        after = self._dirty(uefn, "dirty_after_apply")
        before = self.data.get("dirty_before")
        if before is None or after is None:
            self.data["warnings"].append("Could not read the dirty packages, so cannot confirm that only the map's package changed")
            return
        new = sorted(set(after) - set(before))
        self.data["dirty_new_by_apply"] = new
        self.data["umap_dirty_by_apply"] = self.level_package in new
        if self.data["umap_dirty_by_apply"]:
            self.data["warnings"].append("Applying dirtied the level (%s) (%d deletes)" % (self.level_package, self.data["ops"]["delete"]))
        others = [p for p in new if p not in (package, self.level_package)]
        if others:
            self.data["warnings"].append("Applying dirtied packages other than the map: %s" % ", ".join(others))
        if ops and package not in after:
            self.data["warnings"].append("Applied, but the map's package %s is not dirty" % package)

    def finish(self, uefn, ops, errors, placed=None, saved=None):
        self.data.setdefault("ops", count_ops(ops))
        after = scan_files(self.folder, self.exts)
        self.data["finished"] = datetime.datetime.now().isoformat(timespec="seconds")
        self.data["files_after"] = len(after)
        self.data["files"] = compare_scans(self.before, after)
        self._dirty(uefn, "dirty_end")
        self.data["placed_instance"] = placed
        self.data["saved"] = saved
        if saved and self.data.get("dirty_end") and self.package in self.data["dirty_end"]:
            self.data["warnings"].append("Saved, but the map's package is still dirty")
        changed = [c["path"] for c in self.data["files"]["changed"]] + self.data["files"]["added"] + self.data["files"]["removed"]
        mine = self.package_file(self.package)
        others = [f for f in changed if f != mine]
        self.data["files_changed_other_than_map"] = others
        if others:
            self.data["warnings"].append("Files other than the map's file (%s) were rewritten: %s" % (mine, ", ".join(others[:20])))
        self.data["errors"] = errors
        self.data["calls"] = uefn.calls
        self.data["call_summary"] = summarize_calls(uefn.calls)
        stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        path = os.path.join(self.maps_dir, ".pushed", "profile_%s_%s.json" % (self.map_id, stamp))
        model.write_json(path, self.data)
        return path
