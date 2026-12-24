"""The differences between two states of a map (what it should be, what is there), and the record of the last push (.pushed)."""
import datetime
import json
import os

import model
from push_settings import short_class

TOL_LOC = 0.5      # cm
TOL_ROT = 0.5      # degrees
TOL_SCALE = 0.001
TOL_VALUE = 1e-4

# ---------------------------------------------------------------- diff


def norm_value(v):
    """Normalize for comparison. MCP read-back returns numbers and enums as strings ("3", "\\"PingPong\\""), so re-parse them as JSON."""
    if isinstance(v, str):
        s = v.strip()
        if s[:1] in '{["-0123456789' or s in ("true", "false", "null"):
            try:
                return norm_value(json.loads(s))
            except ValueError:
                pass
        return s
    if isinstance(v, bool) or v is None:
        return v
    if isinstance(v, (int, float)):
        return round(float(v), 4)
    if isinstance(v, dict):
        ref = _find_ref(v)
        if ref is not None:
            return ("ref", ref)
        return tuple(sorted((k, norm_value(x)) for k, x in v.items()))
    if isinstance(v, (list, tuple)):
        return tuple(norm_value(x) for x in v)
    return v


def _find_ref(v):
    """Asset references read back in several shapes ({"refPath":...}, assetForEditor inside a wrapper, etc.). Find the refPath."""
    if isinstance(v, dict):
        if isinstance(v.get("refPath"), str):
            return v["refPath"]
        for x in v.values():
            r = _find_ref(x)
            if r:
                return r
    return None


def values_equal(a, b):
    na, nb = norm_value(a), norm_value(b)
    if isinstance(na, float) and isinstance(nb, float):
        return abs(na - nb) <= TOL_VALUE * max(1.0, abs(na))
    if isinstance(na, tuple) and len(na) == 2 and na[0] == "ref" and isinstance(nb, tuple) and nb[:1] == ("ref",):
        return na[1].split(".")[0] == nb[1].split(".")[0]
    return na == nb


def _fmt_vec(v):
    return "(%s)" % ", ".join("%g" % x for x in v)


def _close(a, b, tol, angle=False):
    for x, y in zip(a, b):
        d = abs(float(x) - float(y))
        if angle:
            d = d % 360.0
            d = min(d, 360.0 - d)
        if d > tol:
            return False
    return True


class Op:
    def __init__(self, action, name, spec=None, kind=""):
        self.action = action  # add / change / delete
        self.name = name
        self.spec = spec
        self.kind = kind
        self.notes = []
        self.transform = False
        self.comp_add = []
        self.comp_remove = []
        self.prop_set = {}

    def __repr__(self):
        return "Op(%s %s)" % (self.action, self.name)


def depth_of(name, ents):
    d = 0
    p = ents.get(name, {}).get("parent")
    while p and p in ents and d < 50:
        d += 1
        p = ents[p].get("parent")
    return d


def diff_states(desired, current, managed):
    """Compare desired with current (empty if None) and return the list of Ops (delete -> add -> change)."""
    want = desired["entities"]
    have = (current or {}).get("entities", {})
    adds, changes, deletes = [], [], []
    for name in sorted(want, key=lambda n: (depth_of(n, want), n)):
        spec = want[name]
        if name not in have:
            op = Op("add", name, spec, spec.get("kind", ""))
            op.notes.append("pos %s scale %s yaw %g" % (_fmt_vec(spec["location"]), _fmt_vec(spec["scale"]),
                                                     spec["rotation"][1]))
            adds.append(op)
            continue
        cur = have[name]
        op = Op("change", name, spec, spec.get("kind", ""))
        if not spec.get("fixed"):  # the root's transform (prefab rootEntity) is not compared
            if cur.get("location") is None or not _close(spec["location"], cur["location"], TOL_LOC):
                op.transform = True
                op.notes.append("pos %s -> %s" % (_fmt_vec(cur.get("location") or []), _fmt_vec(spec["location"])))
            if cur.get("rotation") is None or not _close(spec["rotation"], cur["rotation"], TOL_ROT, angle=True):
                op.transform = True
                op.notes.append("rot %s -> %s" % (_fmt_vec(cur.get("rotation") or []), _fmt_vec(spec["rotation"])))
            if cur.get("scale") is None or not _close(spec["scale"], cur["scale"], TOL_SCALE):
                op.transform = True
                op.notes.append("scale %s -> %s" % (_fmt_vec(cur.get("scale") or []), _fmt_vec(spec["scale"])))
        cur_comps = cur.get("components", {})
        for c, props in spec["components"].items():
            if c not in cur_comps:
                op.comp_add.append(c)
                op.notes.append("add component %s" % short_class(c))
                continue
            for k, v in props.items():
                if k not in cur_comps[c] or not values_equal(v, cur_comps[c][k]):
                    op.prop_set.setdefault(c, {})[k] = v
                    op.notes.append("%s.%s: %s -> %s" % (short_class(c), k, json.dumps(cur_comps[c].get(k), ensure_ascii=False),
                                                        json.dumps(v, ensure_ascii=False)))
        for c in cur_comps:
            if c in managed and c not in spec["components"]:
                op.comp_remove.append(c)
                op.notes.append("remove component %s" % short_class(c))
        if op.notes:
            changes.append(op)
    root = desired.get("root")
    deleted = set()
    for name in sorted(have, key=lambda n: (depth_of(n, have), n)):
        if name in want or name == root:
            continue
        parent = have[name].get("parent")
        if parent in deleted:  # deleting the parent deletes its children too (DeleteEntity)
            deleted.add(name)
            continue
        op = Op("delete", name, have[name], have[name].get("kind", ""))
        deletes.append(op)
        deleted.add(name)
    return deletes + adds + changes


def count_ops(ops):
    out = {"add": 0, "change": 0, "delete": 0}
    for o in ops:
        out[o.action] += 1
    return out


# ---------------------------------------------------------------- last pushed state


def snapshot_path(maps_dir, map_id):
    return os.path.join(maps_dir, ".pushed", map_id + ".json")


def load_snapshot(path):
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8-sig") as f:
        return json.load(f)


def save_snapshot(path, state, note=""):
    data = dict(state)
    data["pushed_at"] = datetime.datetime.now().isoformat(timespec="seconds")
    if note:
        data["note"] = note
    model.write_json(path, data)
