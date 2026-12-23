r"""Diff-push a map JSON into UEFN (used by the editor and from the command line).

    python -I push.py <map.json>                          # dry-run (writes nothing to UEFN; lists add / change / delete)
    python -I push.py <map.json> --apply                  # apply (only when UEFN is open and MCP is reachable)
    python -I push.py <map.json> --apply --save           # after applying, save only that map's package (never the umap)
    python -I push.py <map.json> --apply --profile        # record dirty packages, files and MCP call times before/after applying
    python -I push.py <map.json> --target prefab --apply [--place]   # prefab mode (--place puts one instance in the level)
    Options: --config <push_config.json> --kinds <kinds.json> --offline (do not contact UEFN) --no-class-check

Target (--target; default is target in push_config.json = level):
  - level (default): the map root <prefix>_Map_<MapId> is a top-level entity in the level (no parent, placed at origin). Coordinates are world.
    With UEFN's "save entities as external files" setting on, each top-level entity gets its own file (Content/<mount>/<name>.uasset),
    and adding/moving children or adding components rewrites only that file (the umap is untouched; deleting a top-level entity does change the umap).
  - prefab: one map = one prefab (prefab in push_config.json; default <mount>/MapPrefabs/PF_Map_<MapId>). The prefab's rootEntity is the map root, and
    the root's components go on rootEntity. Coordinates are relative to the prefab origin (origin is where the level instance goes).
    Editing the contents and calling ApplyPrefabEdits rewrites only that prefab's .uasset. An instance is placed in the level only with --place.
  - stage: the two combined. The blocks go into the map's prefab (its root carries no map components), and the map root
    (map_root's components) is a top-level entity in the level that names the prefab's class ({map.stage_prefabs}).
    The game spawns the prefab under the root when a player enters, so no instance is placed in the level.
  - Saving happens only with --save, and only for that map's package (level: save_packages on the top-level entity's outermost package;
    prefab: EditorAssetLibrary.save_asset). Other dirty packages and the umap are not saved.

Flow:
  1. Load and validate the map (--apply is refused if there are errors).
  2. Build the desired state (entity name -> location, rotation, scale, components and values). build_desired()
  3. Decide what to compare with (the current state).
     - If UEFN's MCP is reachable, read the map root's tree back through MCP (FindEntities / GetEntityTransform / GetComponents /
       GetComponentProperty). EntityToolset has read-back tools, so this is preferred.
     - Otherwise compare with the last pushed state <maps>/.pushed/<id>.json (dry-run only).
     - --apply always compares with what is read back from UEFN (it never deletes based on a stale record).
  4. Produce the diff (add / change / delete). diff_states()
  5. With --apply, apply it (prefab: ApplyPrefabEdits at the end), then read back again to check for remaining differences and store the read-back state in .pushed.

Deletes are limited to entities under the map root whose names follow the naming rule (<prefix>_<MapId>_<alphanumerics>; path points are <block name>_<suffix><number>).
Other entities, other maps and the root itself are never deleted.
"""
import argparse
import datetime
import json
import math
import os
import re
import socket
import sys
import time
import urllib.error
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)  # python -I does not put the script's folder on sys.path

import model  # noqa: E402

DEFAULT_CONFIG = os.path.join(HERE, "push_config.json")
DEFAULT_KINDS = os.path.join(HERE, "kinds.json")
E = "ValkyrieToolset.EntityToolset"
P = "ValkyrieToolset.PrefabToolset"
A = "EditorToolset.AssetToolset"
PY = "editor_toolset.toolsets.python_scripting.PythonScriptingTools"
TOL_LOC = 0.5      # cm
TOL_ROT = 0.5      # degrees
TOL_SCALE = 0.001
TOL_VALUE = 1e-4


class PushError(RuntimeError):
    pass


class UefnUnavailable(PushError):
    pass


def load_config(path=None):
    path = path or DEFAULT_CONFIG
    with open(path, encoding="utf-8-sig") as f:
        cfg = json.load(f)
    cfg["_path"] = os.path.abspath(path)
    ITEM_ICON_TEMPLATE[0] = cfg.get("item_icon_template", "{root}/Art/MI_ItemIcon_{name}")
    return cfg


def check_local_endpoint(endpoint):
    """The MCP endpoint must be plain http on this machine. Map data and editor scripts are sent to it,
    so a config file must not be able to point it at another host."""
    u = urllib.parse.urlparse(endpoint or "")
    if u.scheme != "http" or (u.hostname or "").lower() not in ("127.0.0.1", "localhost", "::1"):
        raise PushError("The MCP endpoint must be http on this machine (127.0.0.1 / localhost): %s" % endpoint)


def config_relative(cfg, path):
    """A path from the config. Relative paths resolve from push_config.json's folder (or the cwd when _path is missing, e.g. in tests)."""
    if not path or os.path.isabs(path):
        return path
    base = os.path.dirname(cfg["_path"]) if cfg.get("_path") else os.getcwd()
    return os.path.normpath(os.path.join(base, path))


def short_class(path):
    """'/MyProject/_Verse.Game-Gimmick-bounce_component' -> 'bounce_component'"""
    return re.split(r"[-.]", path)[-1]


# ---------------------------------------------------------------- names


class Naming:
    def __init__(self, cfg, map_id):
        self.prefix = cfg.get("name_prefix", "CD")
        self.guard = cfg.get("name_guard", "_")
        self.map_id = map_id
        self.root = "%s_Map_%s" % (self.prefix, map_id)
        self._block_re = re.compile(r"^%s_%s_([A-Za-z0-9]+)(?:_|$)" % (re.escape(self.prefix), re.escape(map_id)))

    def block(self, bid):
        return "%s_%s_%s" % (self.prefix, self.map_id, bid)

    def child(self, block_name, suffix, index):
        return "%s_%s%d" % (block_name, suffix, index)

    def ue(self, logical):
        """Name passed to UEFN. CreateEntity strips trailing digits, so append the guard when the name ends in a digit."""
        return logical + self.guard if logical[-1:].isdigit() else logical

    @staticmethod
    def matches(display, logical):
        """Whether a UEFN display name (which may carry the guard or a uniquifying suffix) is the entity `logical`."""
        return re.match(r"^%s(?:_|$)" % re.escape(logical), display or "") is not None

    def block_id_of(self, display):
        mm = self._block_re.match(display or "")
        return mm.group(1) if mm else None

    @staticmethod
    def child_index_of(display, block_name, suffix):
        mm = re.match(r"^%s_%s(\d+)(?:_|$)" % (re.escape(block_name), re.escape(suffix)), display or "")
        return int(mm.group(1)) if mm else None


def prefab_paths(cfg, map_id):
    """Paths of the map's prefab. prefab in push_config.json: mount / folder / name ({id} is the map id)."""
    pc = cfg.get("prefab", {})
    mount = pc.get("mount", "/MyProject").rstrip("/")
    folder = pc.get("folder", "MapPrefabs").strip("/")
    name = pc.get("name", "PF_Map_{id}").replace("{id}", map_id)
    package = "%s/%s/%s" % (mount, folder, name)
    return {"folder": folder, "name": name, "package": package, "object": "%s.%s" % (package, name),
            "class": "%s.%s_C" % (package, name)}


# ---------------------------------------------------------------- desired state

_PH = re.compile(r"\{([A-Za-z0-9_.]+\??(?:\|[A-Za-z0-9_]+)*)\}")


def prefab_class(path):
    """Prefab asset path -> generated class reference. '/P/X/PF_A' -> {"refPath": "/P/X/PF_A.PF_A_C"} (paths ending in _C are kept). None if empty."""
    path = (path or "").strip()
    if not path:
        return None
    if path.endswith("_C"):
        return {"refPath": path}
    if "." in path.rsplit("/", 1)[-1]:
        return {"refPath": path + "_C"}
    name = path.rsplit("/", 1)[-1]
    return {"refPath": "%s.%s_C" % (path, name)}


def asset_ref(path):
    path = (path or "").strip()
    return {"refPath": path} if path else None


def prefab_class_list(paths):
    """List of prefab asset paths -> list of generated class references (empty ones dropped). None stays None (not written; clear_with applies if set)."""
    if paths is None:
        return None
    if isinstance(paths, str):
        paths = [paths]
    return [r for r in (prefab_class(p) for p in paths) if r]


ITEM_ICON_TEMPLATE = ["{root}/Art/MI_ItemIcon_{name}"]  # load_config replaces this with item_icon_template from push_config.json


def item_icon(path):
    """Effect prefab path -> reference to that item's icon material instance.
    Location and name come from item_icon_template in push_config.json ({root} = parent folder of the effect prefab (before /Effects/), {name} = effect name).
    Default '{root}/Art/MI_ItemIcon_{name}': '/P/X/Effects/PF_Effect_SpeedUp' -> {"refPath": "/P/X/Art/MI_ItemIcon_SpeedUp.MI_ItemIcon_SpeedUp"}. None if empty."""
    path = (path or "").strip()
    if not path:
        return None
    name = path.rsplit("/", 1)[-1].split(".")[0]
    if name.startswith("PF_Effect_"):
        name = name[len("PF_Effect_"):]
    root = path.split("/Effects/")[0] if "/Effects/" in path else path.rsplit("/", 1)[0]
    pkg = ITEM_ICON_TEMPLATE[0].replace("{root}", root).replace("{name}", name)
    mi = pkg.rsplit("/", 1)[-1]
    return {"refPath": "%s.%s" % (pkg, mi)}


FILTERS = {"prefab_class": prefab_class, "prefab_class_list": prefab_class_list, "asset": asset_ref, "item_icon": item_icon}


def _lookup(ctx, expr):
    """Filters can be chained after |, as in 'props.effect|prefab_class'."""
    path, *filters = expr.split("|")
    v = _lookup_path(ctx, path)
    for f in filters:
        if f not in FILTERS:
            raise PushError("Unknown filter |%s in push_config.json (known: %s)" % (f, ", ".join(sorted(FILTERS))))
        v = FILTERS[f](v)
    return v


def _lookup_path(ctx, path):
    """A trailing ?, as in 'map.extra.requires?', yields None when missing (not written; clear_with is written if set)."""
    optional = path.endswith("?")
    if optional:
        path = path[:-1]
    cur = ctx
    for part in path.split("."):
        if isinstance(cur, dict) and part in cur:
            cur = cur[part]
        elif optional:
            return None
        else:
            raise PushError("Cannot resolve {%s} in push_config.json" % path)
    return cur


def render(value, ctx):
    if isinstance(value, str):
        mm = _PH.fullmatch(value)
        if mm:
            return _lookup(ctx, mm.group(1))
        return _PH.sub(lambda m2: str(_lookup(ctx, m2.group(1))), value)
    if isinstance(value, dict):
        return {k: render(v, ctx) for k, v in value.items() if not k.startswith("_")}
    if isinstance(value, list):
        return [render(v, ctx) for v in value]
    return value


def _num(v):
    v = float(v)
    return int(v) if v == int(v) else round(v, 4)


def block_transform(pos, size, rot, cell, origin, mesh):
    """Block pos (cells) -> world location, rotation (pitch, yaw, roll) and scale."""
    fx, fy, fz = model.footprint_of(size, rot)
    unit = float(mesh.get("unit_cm", 100))
    x = origin[0] + (pos[0] + fx / 2.0) * cell
    y = origin[1] + (pos[1] + fy / 2.0) * cell
    z = origin[2] + pos[2] * cell
    if mesh.get("pivot", "bottom_center") == "center":
        z += fz * cell / 2.0
    scale = [size[0] * cell / unit, size[1] * cell / unit, size[2] * cell / unit]
    return [_num(x), _num(y), _num(z)], [0, (rot % 4) * 90, 0], [_num(s) for s in scale]


TARGETS = ("level", "prefab", "stage")


def resolve_target(cfg, target=None):
    t = target or cfg.get("target", "level")
    if t not in TARGETS:
        raise PushError("target must be one of %s: %r" % (" / ".join(TARGETS), t))
    return t


def build_desired(m, reg, cfg, target=None, part=None):
    """Map -> desired state {"map", "root", "target", "entities": {name: spec}}. spec = parent / kind / location / rotation / scale / components.
    target = level: the root is a top-level entity in the level (placed at origin); coordinates are world.
    target = prefab: the root is the prefab's rootEntity (transform untouched); coordinates are relative to the prefab origin (origin is the instance location).
    part (the two halves of target = stage; target is then prefab or level):
      "blocks": the prefab holds only the blocks. Its root gets stage_root's components (none by default), not map_root's
      "root"  : the level entity holds only map_root's components (no blocks). {map.stage_prefabs} is the prefab's class"""
    target = resolve_target(cfg, target)
    naming = Naming(cfg, m.id)
    comp_paths = {k: v for k, v in cfg.get("components", {}).items() if not k.startswith("_")}
    mesh = cfg.get("mesh", {})
    materials = {k: v for k, v in cfg.get("materials", {}).items() if not k.startswith("_")}

    def cls(name):
        if name not in comp_paths:
            raise PushError("%s is missing from components in push_config.json" % name)
        return comp_paths[name]

    def add_components(target, entries, ctx):
        for c in entries:
            # only_if: attach the component only while that path is present (e.g. "map.extra.show_in"; a managed component is removed again once the key is gone)
            if c.get("only_if") and _lookup_path(ctx, c["only_if"].rstrip("?") + "?") is None:
                continue
            # Empty (None) values are not written, unless clear_with has a default; then that is written (so a color/thumbnail cleared in the editor does not linger in UEFN)
            clear = c.get("clear_with", {})
            props = {}
            for k, v in render(c.get("props", {}), ctx).items():
                if v is not None:
                    props[k] = v
                elif k in clear:
                    props[k] = clear[k]
            target.setdefault(cls(c["component"]), {}).update(props)

    card = m.card or {}
    map_ctx = {"id": m.id, "name": m.name, "order": m.order, "cell": m.cell, "extra": m.extra,
               # the stage prefab's class when the blocks live in a prefab that the game spawns; empty otherwise (clears an old value)
               "stage_prefabs": [{"refPath": prefab_paths(cfg, m.id)["class"]}] if part == "root" else [],
               "card": {"subtitle": card.get("subtitle", ""), "description": card.get("description", ""),
                        "badge": card.get("badge", ""),
                        "accent": model.hex_to_rgb(card["accent"]) if card.get("accent") else None,
                        "thumbnail": {"refPath": card["thumbnail"]} if card.get("thumbnail") else None}}
    ents = {}
    root_comps = {}
    add_components(root_comps, cfg.get("stage_root" if part == "blocks" else "map_root", {}).get("components", []), {"map": map_ctx})
    if target == "prefab":
        ents[naming.root] = {"parent": None, "kind": "(map)", "location": [0, 0, 0], "rotation": [0, 0, 0], "scale": [1, 1, 1],
                             "components": root_comps, "fixed": True}
        local = [0, 0, 0]
    else:
        ents[naming.root] = {"parent": None, "kind": "(map)", "location": [_num(v) for v in m.origin], "rotation": [0, 0, 0],
                             "scale": [1, 1, 1], "components": root_comps}
        local = m.origin

    for b in ([] if part == "root" else m.blocks):
        kd = reg.get(b.kind)
        if kd is None:
            raise PushError("Block %s: kind \"%s\" is not in kinds.json" % (b.id, b.kind))
        kcfg = cfg.get("kinds", {}).get(b.kind)
        if kcfg is None:  # a kind missing from push_config passes its props, under the same names, to the component in kinds.json
            kcfg = {"components": [{"component": kd.component,
                                    "props": {p.name: "{props.%s}" % p.name for p in kd.props if p.type != "points"}}]
                    if kd.component else []}
        props = kd.default_props()
        for k, v in b.props.items():
            pd = kd.prop(k)
            props[k] = pd.coerce(v) if pd else v
        ctx = {"map": map_ctx, "block": {"id": b.id}, "kind": b.kind, "props": props,
               "mesh": {"pivot_at_bottom": mesh.get("pivot", "bottom_center") == "bottom_center"}}
        name = naming.block(b.id)
        loc, rot, scale = block_transform(b.pos, b.size, b.rot, m.cell, local, mesh)
        comps = {}
        if kcfg.get("mesh", True) and mesh.get("component"):
            mprops = {}
            # Per-kind mesh (mesh_component = a name in components, or a class path). Per-slot materials are set through mesh_props
            #   If the kind has material_property, the color material goes into that slot
            own_mesh = kcfg.get("mesh_component")
            slot = kcfg.get("material_property") if own_mesh else mesh.get("material_property")
            if slot:
                # The kind's material key may use placeholders (e.g. "gravity_{props.direction}": one material per direction)
                key = b.color if b.color != "default" else render(kcfg.get("material", b.kind), ctx)
                mat = materials.get(key)
                if mat:
                    mprops[slot] = {"refPath": mat}
            mprops.update(render(kcfg.get("mesh_props", {}), ctx))
            comps[cfg.get("components", {}).get(own_mesh, own_mesh) if own_mesh else mesh["component"]] = mprops
        add_components(comps, cfg.get("block_components", []) + kcfg.get("components", []), ctx)
        ents[name] = {"parent": naming.root, "kind": b.kind, "location": loc, "rotation": rot, "scale": scale,
                      "components": comps}
        for ch in kcfg.get("children", []):
            pts = props.get(ch["from_prop"]) or []
            base = int(ch.get("index_base", 1))
            for i, p in enumerate(pts):
                cname = naming.child(name, ch.get("suffix", "P"), i + base)
                cloc, _, _ = block_transform(p, b.size, b.rot, m.cell, local, mesh)
                cctx = dict(ctx, index=i + base, point=list(p))
                ccomps = {}
                add_components(ccomps, ch.get("components", []), cctx)
                ents[cname] = {"parent": name, "kind": "%s.%s" % (b.kind, ch["from_prop"]), "location": cloc,
                               "rotation": [0, 0, 0], "scale": [1, 1, 1], "components": ccomps,
                               "child_suffix": ch.get("suffix", "P")}
    return {"format": 1, "map": m.id, "root": naming.root, "target": target, "origin": [_num(v) for v in m.origin],
            "entities": ents}


def managed_classes(cfg):
    out = {v for k, v in cfg.get("components", {}).items() if not k.startswith("_")}
    if cfg.get("mesh", {}).get("component"):
        out.add(cfg["mesh"]["component"])
    for k in cfg.get("kinds", {}).values():
        if isinstance(k, dict) and k.get("mesh_component"):
            out.add(cfg.get("components", {}).get(k["mesh_component"], k["mesh_component"]))
    # Retired components (removed when found, e.g. a mesh from an older version; an entity can hold only one mesh, so a leftover blocks the new one)
    out |= {v for k, v in cfg.get("retired_components", {}).items() if not k.startswith("_")}
    return out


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


# ---------------------------------------------------------------- UEFN (MCP)


def check_reachable(endpoint, timeout=1.5):
    u = urllib.parse.urlparse(endpoint)
    host, port = u.hostname or "127.0.0.1", u.port or 80
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        raise UefnUnavailable("Cannot connect to UEFN's MCP (%s:%s). Open UEFN, make sure the MCP server is "
                              "running, then try again." % (host, port))


def _xf(spec):
    loc, rot, sc = spec["location"], spec["rotation"], spec["scale"]
    return {"location": dict(zip("xyz", loc)), "rotation": {"pitch": rot[0], "yaw": rot[1], "roll": rot[2]},
            "scale": dict(zip("xyz", sc))}


def parse_transform(t):
    if isinstance(t, dict) and "location" not in t and isinstance(t.get("transform"), dict):
        t = t["transform"]
    if not isinstance(t, dict) or "location" not in t:
        return None, None, None
    loc = t.get("location") or {}
    rot = t.get("rotation") or {}
    sc = t.get("scale") or {}
    return ([float(loc.get(k, 0)) for k in "xyz"],
            [float(rot.get(k, 0)) for k in ("pitch", "yaw", "roll")],
            [float(sc.get(k, 1)) for k in "xyz"])


def compose(parent, local):
    """Parent's prefab-space transform composed with the child's local -> child's prefab-space transform (only yaw is rotated properly; scale multiplies per component, as in UE).
    parent / local = (location, rotation(pitch, yaw, roll), scale)."""
    (pl, pr, ps), (ll, lr, ls) = parent, local
    yaw = math.radians(pr[1])
    c, s = math.cos(yaw), math.sin(yaw)
    v = [ll[i] * ps[i] for i in range(3)]
    loc = [pl[0] + v[0] * c - v[1] * s, pl[1] + v[0] * s + v[1] * c, pl[2] + v[2]]
    rot = [pr[i] + lr[i] for i in range(3)]
    sc = [ps[i] * ls[i] for i in range(3)]
    return loc, rot, sc


IDENTITY = ([0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [1.0, 1.0, 1.0])


def parse_local_transform(lt):
    """transform_component.LocalTransform as the editor reports it (translation / scale in forward-left-up, rotation as a quaternion)
    -> (location xyz, rotation (pitch, yaw, roll) in degrees, scale xyz), the same shape as parse_transform. None values if unreadable."""
    try:
        t, sc, q = lt["translation"], lt["scale"], lt["rotation"]["quaternion"]
        x, y, z, w = (float(q[k]) for k in "xyzw")
        loc = [float(t["forward"]), -float(t["left"]), float(t["up"])]
        scale = [float(sc["forward"]), float(sc["left"]), float(sc["up"])]
    except (KeyError, TypeError, ValueError):
        return None, None, None
    pitch = math.degrees(math.asin(max(-1.0, min(1.0, 2.0 * (z * x - w * y)))))
    yaw = math.degrees(math.atan2(2.0 * (w * z + x * y), 1.0 - 2.0 * (y * y + z * z)))
    roll = math.degrees(math.atan2(-2.0 * (w * x + y * z), 1.0 - 2.0 * (x * x + y * y)))
    return loc, [pitch, yaw, roll], scale


class Uefn:
    """Uses MCP (EntityToolset / PrefabToolset / AssetToolset / editor Python). The duration of each call is kept in self.calls.

    Level entities (target = level): the transform of a parented CreateEntity is parent-relative -> after creating, re-place with SetEntityTransform (always world).
    GetEntityTransform is world.

    Transforms of entities inside a prefab (target = prefab; measured on UEFN 43.00, 2026-11-08):
      - CreateEntity (parentEntity = an entity inside the prefab) takes a "prefab space" transform (unlike the level, where it is parent-relative)
      - SetEntityTransform also takes "prefab space" values
      - GetEntityTransform returns parent-relative values -> read_state composes them with the parent's to get prefab space
    """

    def __init__(self, cfg, mcp=None):
        self.cfg = cfg
        self.calls = []
        self.refs = {}       # name -> entity reference ({"refPath": ...})
        self.comp_refs = {}  # name -> {class path: component reference}
        self.prefab = None   # result of GetPrefab / CreatePrefab (prefab / rootEntity / generatedClass)
        self.in_prefab = False  # set by read_state: whether transforms are read from the prefab's stored local transforms
        if mcp is not None:  # replaceable for tests
            self.m = mcp
            return
        mc = cfg.get("mcp", {})
        endpoint = mc.get("endpoint", "http://127.0.0.1:8000/mcp")
        check_local_endpoint(endpoint)
        check_reachable(endpoint, float(mc.get("connect_timeout_seconds", 1.5)))
        check_local_endpoint(endpoint)
        try:
            import uefn_mcp  # noqa: WPS433 (minimal MCP client; always the one next to push.py, never a configurable folder)
        except ImportError as ex:
            raise PushError("Cannot load the MCP client uefn_mcp.py (expected next to push.py): %s" % ex)
        try:
            self.m = uefn_mcp.Mcp(endpoint)
        except (OSError, urllib.error.URLError, ValueError) as ex:
            raise UefnUnavailable("Cannot connect to UEFN's MCP (%s): %s" % (endpoint, ex))

    # ---- calls
    def call(self, tool, args, toolset=E):
        t0 = time.perf_counter()
        ok = False
        try:
            r = self.m.call(toolset, tool, args)
            ok = True
            return r
        finally:
            self.calls.append({"tool": tool, "seconds": round(time.perf_counter() - t0, 4), "ok": ok})

    def python(self, code):
        """Run editor Python and return its output string."""
        r = self.call("execute_python", {"script": {"language": "Python", "content": code}}, toolset=PY)
        return r if isinstance(r, str) else json.dumps(r, ensure_ascii=False)

    def find(self, parent_ref, name_filter, recursive=False):
        args = {"bRecursive": recursive, "nameFilter": name_filter}
        if parent_ref is not None:
            args["rootEntity"] = parent_ref
        r = self.call("FindEntities", args)
        return r if isinstance(r, list) else (r or {}).get("entities", [])

    # ---- top-level entity in the level (target = level)
    def open_level_root(self, naming, desired, create=False):
        """Find the map root (a top-level entity in the level, of the plain entity class). If missing, create it at origin only when create is set.
        Returns (reference or None, created). A prefab instance with the same name (placed with target = prefab) does not count."""
        entity_class = self.cfg.get("entity_class", "/EntityFramework/_Verse/VNI/Entity.entity")
        hits = [e for e in self.find(None, naming.root) if Naming.matches(e.get("displayName"), naming.root)
                and (e.get("entityClass") or {}).get("refPath", entity_class) == entity_class]
        if len(hits) > 1:
            raise PushError("Entity \"%s\" exists %d times. Reduce it to one in UEFN before applying" % (naming.root, len(hits)))
        if hits:
            return hits[0]["entity"], False
        if not create:
            return None, False
        spec = desired["entities"][naming.root]
        e = self.call("CreateEntity", {"entityClass": {"refPath": entity_class}, "transform": _xf(spec),
                                       "name": naming.ue(naming.root)})["entity"]
        return e, True

    def entity_package(self, ref):
        """The package containing the entity (with the external-files setting on, the package of its top-level entity)."""
        text = self.python("import unreal\no = unreal.find_object(None, %r)\n"
                           "print('CLE_PKG=' + (o.get_outermost().get_name() if o else '?'))\n" % ref["refPath"])
        mm = re.search(r"CLE_PKG=([^\s\"\\]+)", text)
        if not mm or mm.group(1) == "?":
            raise PushError("Cannot read the entity's package: %s" % text[:200])
        return mm.group(1)

    def save_package_of(self, ref, forbidden=()):
        """Save only the entity's package (never a package in forbidden, i.e. the umap). Returns (saved, package name)."""
        pkg = self.entity_package(ref)
        if pkg in forbidden:
            raise PushError("Package %s is the level (umap), so it is not saved (is \"save entities as external files\" off? If the project keeps entities in the level, set \"save_level_package\": true in push_config.json)" % pkg)
        text = self.python("import unreal\no = unreal.find_object(None, %r)\npkg = o.get_outermost()\n"
                           "ok = unreal.EditorLoadingAndSavingUtils.save_packages([pkg], True)\n"
                           "print('CLE_SAVED=' + str(bool(ok)))\n" % ref["refPath"])
        mm = re.search(r"CLE_SAVED=(True|False)", text)
        if not mm:
            raise PushError("Cannot read the save result: %s" % text[:200])
        return mm.group(1) == "True", pkg

    # ---- prefab
    def prefab_exists(self, pp):
        r = self.call("Exists", {"path": pp["package"]}, toolset=A)
        return r is True or str(r).strip().lower() == "true"

    def open_prefab(self, pp, create=False):
        """Open the map's prefab (CreatePrefab only when it is missing and create is set). None if missing and not created."""
        if self.prefab_exists(pp):
            self.prefab = self.call("GetPrefab", {"prefab": {"refPath": pp["object"]}}, toolset=P)
            self.prefab["_created"] = False
        elif create:
            self.prefab = self.call("CreatePrefab", {"folderPath": pp["folder"], "assetName": pp["name"]}, toolset=P)
            self.prefab["_created"] = True
        else:
            self.prefab = None
        return self.prefab

    def apply_prefab_edits(self):
        return self.call("ApplyPrefabEdits", {"prefab": self.prefab["prefab"]}, toolset=P)

    def find_instances(self, pp):
        """Instances of this prefab placed in the level (entities with the same generated class, excluding the prefab's own contents)."""
        out = []
        for e in self.find(None, "", recursive=True):
            cls_path = (e.get("entityClass") or {}).get("refPath", "")
            ref = (e.get("entity") or {}).get("refPath", "")
            if cls_path == pp["class"] and not ref.startswith(pp["package"] + "."):
                out.append(e)
        return out

    def place_instance(self, pp, naming, origin):
        """Place one instance in the level (rewrites the umap; only with --place)."""
        loc = [float(v) for v in origin]
        args = {"entityClass": {"refPath": pp["class"]}, "name": naming.ue(naming.root),
                "transform": _xf({"location": loc, "rotation": [0, 0, 0], "scale": [1, 1, 1]})}
        return self.call("CreateEntity", args)["entity"]

    def save_prefab(self, pp):
        """Save only that prefab's package (other dirty packages are not saved)."""
        text = self.python("import unreal\nok = unreal.EditorAssetLibrary.save_asset(%r, only_if_is_dirty=True)\n"
                           "print('CLE_SAVED=' + str(ok))\n" % pp["package"])
        mm = re.search(r"CLE_SAVED=(True|False)", text)
        if not mm:
            raise PushError("Cannot read the prefab save result: %s" % text[:200])
        return mm.group(1) == "True"

    def dirty_packages(self):
        text = self.python("import json, unreal\n"
                           "u = unreal.EditorLoadingAndSavingUtils\n"
                           "names = [p.get_name() for p in u.get_dirty_content_packages() + u.get_dirty_map_packages()]\n"
                           "print('CLE_DIRTY=' + json.dumps(names))\n")
        mm = re.search(r"CLE_DIRTY=(\[.*?\])", text.replace('\\"', '"'))
        if not mm:
            raise PushError("Cannot read the list of dirty packages: %s" % text[:200])
        return json.loads(mm.group(1))

    # ---- read-back
    def read_entity(self, ent_ref, want_components, parent_world):
        """Read the transform (converted to prefab space) and the components of managed classes (including values of the props in want_components)."""
        found = self.call("GetComponents", {"entity": ent_ref}) or []
        loc = rot = sc = None
        if self.in_prefab:
            # Inside a prefab GetEntityTransform reports identity (the template entity is not in a world; seen on UEFN v43.00),
            # so read the stored parent-relative transform from the transform_component instead
            for c in found:
                if (c.get("componentClass") or {}).get("refPath", "").endswith(".transform_component"):
                    try:
                        lt = self.m.call("EditorToolset.ObjectToolset", "GetProperties",
                                         {"instance": c["component"], "properties": ["LocalTransform"]})
                        loc, rot, sc = parse_local_transform((lt or {}).get("LocalTransform"))
                    except Exception:
                        pass
                    break
        if loc is None:
            loc, rot, sc = parse_transform(self.call("GetEntityTransform", {"entity": ent_ref}))
        if loc is not None:
            loc, rot, sc = compose(parent_world, (loc, rot, sc))
            loc = [round(v, 3) for v in loc]
            rot = [round(v, 3) for v in rot]
            sc = [round(v, 5) for v in sc]
        comps, comp_refs = {}, {}
        for c in found:
            cls_path = (c.get("componentClass") or {}).get("refPath", "")
            if cls_path not in want_components:
                continue
            comp_refs[cls_path] = c["component"]
            vals = {}
            for prop in want_components[cls_path]:
                try:
                    vals[prop] = self.resolve_verse_asset(
                        self.call("GetComponentProperty", {"component": c["component"], "propertyName": prop}))
                except Exception as ex:  # missing/unreadable values count as "different" (written again)
                    vals[prop] = "<unreadable: %s>" % str(ex)[:80]
            comps[cls_path] = vals
        return {"location": loc, "rotation": rot, "scale": sc, "components": comps}, comp_refs

    def resolve_verse_asset(self, value):
        """A Verse asset-typed @editable (material etc.) reads back as a reference to a wrapper inside the component (VerseAssetPtr,
        with `__verse_0x` in its path) (confirmed in the editor, v43.00). Optional assets (?texture etc.) come back as a wrapper named
        `Assets_<type>_0`. Either way, resolve the real asset path from the wrapper's asset_for_editor."""
        ref = _find_ref(value)
        if not ref or ("__verse_0x" not in ref and ".Assets_" not in ref):
            return value
        cache = self.__dict__.setdefault("_asset_cache", {})
        if ref not in cache:
            out = json.dumps(self.call("execute_python", {"script": {"language": "Python", "content":
                "import unreal\no=unreal.find_object(None, %r)\na=o.get_editor_property('asset_for_editor') if o else None\n"
                "print('CLE_ASSET=' + (a.get_path_name() if a else ''))\n" % ref}}, toolset=PY), ensure_ascii=False)
            m = re.search(r"CLE_ASSET=([^\\\"\s]*)", out)
            cache[ref] = m.group(1) if m and m.group(1) else None
        return {"refPath": cache[ref]} if cache[ref] else value

    def read_state(self, naming, desired, managed, root_ref):
        """Read the tree under the map root (a top-level level entity or the prefab's rootEntity) and return a state shaped like desired (empty if root_ref is None).
        Inside a prefab GetEntityTransform is parent-relative, so compose with the parent's values to get prefab space."""
        nested_local = desired.get("target") == "prefab"
        self.in_prefab = nested_local
        self.refs, self.comp_refs = {}, {}
        want = desired["entities"]

        def want_for(name):
            spec = want.get(name)
            out = {c: [] for c in managed}
            if spec:
                for c, props in spec["components"].items():
                    out[c] = list(props)
            return out

        state = {"format": 1, "map": naming.map_id, "root": naming.root, "entities": {}, "source": "uefn"}
        if root_ref is None:
            return state
        self.refs[naming.root] = root_ref
        spec, crefs = self.read_entity(root_ref, want_for(naming.root), IDENTITY)
        spec.update(parent=None, kind="(map)")
        if nested_local:
            spec["fixed"] = True
        state["entities"][naming.root] = spec
        self.comp_refs[naming.root] = crefs
        suffixes = sorted({s.get("child_suffix") for s in want.values() if s.get("child_suffix")})
        for e in self.find(root_ref, "%s_%s_" % (naming.prefix, naming.map_id)):
            bid = naming.block_id_of(e.get("displayName"))
            if not bid:
                continue
            name = naming.block(bid)
            if name in state["entities"]:
                raise PushError("Entity \"%s\" exists two or more times. Reduce it to one in UEFN before applying" % name)
            self.refs[name] = e["entity"]
            spec, crefs = self.read_entity(e["entity"], want_for(name), IDENTITY)
            spec.update(parent=naming.root, kind=(want.get(name) or {}).get("kind", "(UEFN only)"))
            state["entities"][name] = spec
            self.comp_refs[name] = crefs
            # In a prefab, child values are parent-relative, so compose them with the block's. In the level they are world values, so do not compose
            nested = nested_local and spec["location"] is not None
            block_world = (spec["location"], spec["rotation"], spec["scale"]) if nested else IDENTITY
            for suffix in suffixes:  # children (path points etc.)
                for ch in self.find(e["entity"], "%s_%s" % (name, suffix)):
                    idx = Naming.child_index_of(ch.get("displayName"), name, suffix)
                    if idx is None:
                        continue
                    cname = naming.child(name, suffix, idx)
                    self.refs[cname] = ch["entity"]
                    cspec, ccrefs = self.read_entity(ch["entity"], want_for(cname), block_world)
                    cspec.update(parent=name, kind="(child)", child_suffix=suffix)
                    state["entities"][cname] = cspec
                    self.comp_refs[cname] = ccrefs
        return state

    def missing_classes(self, classes):
        """Check with ListComponentClasses that the classes exist in the editor (stops an apply made before Verse is built)."""
        missing = []
        for c in sorted(classes):
            try:
                r = self.call("ListComponentClasses", {"nameFilter": short_class(c)})
            except Exception as ex:
                raise PushError("ListComponentClasses failed: %s" % ex)
            if c not in json.dumps(r, ensure_ascii=False):
                missing.append(c)
        return missing

    # ---- writes (prefab contents)
    def _set_props(self, name, comp_ref, cls_path, props, errors):
        for k, v in props.items():
            try:
                self.call("SetComponentProperty", {"component": comp_ref, "propertyName": k, "value": json.dumps(v)})
            except Exception as ex:
                errors.append("%s: cannot write %s.%s: %s" % (name, short_class(cls_path), k, str(ex)[:200]))

    def _add_component(self, name, ent_ref, cls_path, props, errors):
        try:
            c = self.call("AddComponent", {"entity": ent_ref, "componentClass": {"refPath": cls_path}})["component"]
        except Exception as ex:
            errors.append("%s: cannot add component %s: %s" % (name, short_class(cls_path), str(ex)[:200]))
            return
        self.comp_refs.setdefault(name, {})[cls_path] = c
        self._set_props(name, c, cls_path, props, errors)

    def apply(self, ops, desired, naming, log=print):
        """Apply ops (the caller prepares the root and puts it in self.refs; the caller also calls ApplyPrefabEdits).
        Stops if an entity cannot be created. Failed value writes are collected and returned."""
        in_level = desired.get("target") != "prefab"
        errors = []
        ents = desired["entities"]
        root = desired["root"]
        entity_class = {"refPath": self.cfg.get("entity_class", "/EntityFramework/_Verse/VNI/Entity.entity")}
        for op in [o for o in ops if o.action == "delete"]:
            self.call("DeleteEntity", {"entity": self.refs[op.name]})
            self.refs.pop(op.name, None)
            log("deleted  %s" % op.name)
        # Adds and changes run together in parent -> child order. Changing a parent's transform moves its children too, so
        # after moving a parent, re-place its children (even those with no op) at their desired positions
        by_name = {o.name: o for o in ops if o.action != "delete"}
        moved = set()
        for name in sorted(ents, key=lambda n: (depth_of(n, ents), n)):
            spec = ents[name]
            op = by_name.get(name)
            parent_moved = spec.get("parent") in moved
            if op is None:
                if parent_moved and name in self.refs:
                    self.call("SetEntityTransform", {"entity": self.refs[name], "transform": _xf(spec)})
                    moved.add(name)
                continue
            if op.action == "add":
                if name == root:  # the root already exists (top-level level entity / prefab rootEntity); only attach components
                    for cls_path, props in spec["components"].items():
                        self._add_component(name, self.refs[root], cls_path, props, errors)
                    log("attached to root  %s" % name)
                    continue
                if spec.get("parent") not in self.refs:
                    raise PushError("%s: parent %s does not exist" % (name, spec.get("parent")))
                args = {"entityClass": entity_class, "transform": _xf(spec), "name": naming.ue(name),
                        "parentEntity": self.refs[spec["parent"]]}
                try:
                    e = self.call("CreateEntity", args)["entity"]  # inside a prefab the transform is prefab space
                except Exception as ex:
                    raise PushError("Cannot create %s: %s" % (name, ex))
                if in_level:  # in the level, a parented CreateEntity's transform is parent-relative; re-place in world space
                    self.call("SetEntityTransform", {"entity": e, "transform": _xf(spec)})
                self.refs[name] = e
                for cls_path, props in spec["components"].items():
                    self._add_component(name, e, cls_path, props, errors)
                log("added  %s" % name)
                continue
            ref = self.refs[name]
            if (op.transform or parent_moved) and not spec.get("fixed"):
                self.call("SetEntityTransform", {"entity": ref, "transform": _xf(spec)})
                moved.add(name)
            for cls_path in op.comp_remove:
                try:
                    self.call("RemoveComponent", {"entity": ref, "componentClass": {"refPath": cls_path}})
                except Exception as ex:
                    errors.append("%s: cannot remove component %s: %s" % (name, short_class(cls_path), str(ex)[:200]))
            for cls_path in op.comp_add:
                self._add_component(name, ref, cls_path, spec["components"][cls_path], errors)
            for cls_path, props in op.prop_set.items():
                cref = self.comp_refs.get(name, {}).get(cls_path)
                if cref is None:
                    errors.append("%s: component %s not found" % (name, short_class(cls_path)))
                    continue
                self._set_props(name, cref, cls_path, props, errors)
            log("changed  %s" % name)
        return errors


# ---------------------------------------------------------------- --profile (before/after applying)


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


# ---------------------------------------------------------------- top level (also used by the editor)


class PlanResult:
    def __init__(self):
        self.map = None
        self.issues = []
        self.desired = None
        self.current = None
        self.source = ""
        self.ops = []
        self.uefn = None
        self.naming = None
        self.cfg = None
        self.target = "level"
        self.snapshot_path = ""
        self.prefab = None          # prefab_paths() (target = prefab)
        self.container_exists = None  # True / False only when UEFN was checked (root entity / prefab)
        self.instances = None       # level instances (only when UEFN was checked with target = prefab)
        self.parts = None           # target = stage: [plan of the prefab (blocks), plan of the level root]


class ApplyResult:
    def __init__(self):
        self.remaining = None   # differences left after applying (list of Ops; None if read-back failed)
        self.errors = []        # values that could not be written, etc.
        self.profile_path = None
        self.warnings = []
        self.created = False    # whether the root entity / prefab was created
        self.package = None     # that map's package
        self.placed = None      # the placed instance (--place, target = prefab)
        self.saved = None       # result of --save


def _resolve_kinds(cfg, kinds_path):
    if kinds_path:
        return kinds_path
    k = cfg.get("kinds_file")
    if k:
        return k if os.path.isabs(k) else os.path.join(os.path.dirname(cfg["_path"]), k)
    return DEFAULT_KINDS


def plan_stage(m, cfg, reg, offline, maps_dir, require_uefn, uefn):
    """target = stage: the blocks go into the map's prefab, the map root stays a top-level entity in the level.
    Two ordinary plans (prefab, then level), kept in r.parts. apply_plan applies them in that order."""
    blocks = plan_map(m, offline=offline, maps_dir=maps_dir, require_uefn=require_uefn, cfg=cfg, reg=reg, uefn=uefn,
                      target="prefab", part="blocks")
    root = plan_map(m, offline=offline, maps_dir=maps_dir, require_uefn=require_uefn, cfg=cfg, reg=reg, uefn=uefn,
                    target="level", part="root")
    r = PlanResult()
    r.parts = [blocks, root]
    r.target = "stage"
    r.map, r.cfg, r.issues = m, cfg, blocks.issues
    r.desired = blocks.desired
    r.ops = blocks.ops + root.ops
    r.uefn = blocks.uefn or root.uefn
    r.naming, r.prefab = root.naming, blocks.prefab
    r.snapshot_path = root.snapshot_path
    r.source = "prefab: %s\n  level root: %s" % (blocks.source, root.source)
    if blocks.container_exists is not None and root.container_exists is not None:
        r.container_exists = blocks.container_exists and root.container_exists
    return r


def plan_map(map_data_or_path, config_path=None, kinds_path=None, offline=False, maps_dir=None, require_uefn=False,
             cfg=None, reg=None, uefn=None, target=None, part=None):
    """Compute the diff (writes nothing to UEFN). Compares with the UEFN read-back when reachable, otherwise with .pushed."""
    r = PlanResult()
    r.cfg = cfg = cfg or load_config(config_path)
    r.target = resolve_target(cfg, target)
    if r.target == "stage":
        reg = reg or model.KindRegistry.load(_resolve_kinds(cfg, kinds_path))
        m = map_data_or_path if isinstance(map_data_or_path, model.MapData) else model.MapData.load(map_data_or_path)
        return plan_stage(m, cfg, reg, offline, maps_dir, require_uefn, uefn)
    reg = reg or model.KindRegistry.load(_resolve_kinds(cfg, kinds_path))
    m = map_data_or_path if isinstance(map_data_or_path, model.MapData) else model.MapData.load(map_data_or_path)
    r.map = m
    r.prefab = prefab_paths(cfg, m.id)
    maps_dir = maps_dir or (os.path.dirname(os.path.abspath(m.path)) if m.path else os.getcwd())
    r.snapshot_path = snapshot_path(maps_dir, m.id)
    if part == "blocks":  # the prefab half of target = stage keeps its own record next to the level half's
        r.snapshot_path = r.snapshot_path[:-len(".json")] + ".stage.json"
    r.issues = model.validate(m, reg)
    try:
        r.desired = build_desired(m, reg, cfg, r.target, part)
    except (PushError, ValueError) as ex:
        if not model.has_errors(r.issues):
            raise
        r.source = "cannot build the desired state: %s" % ex  # even for a broken map, show as much as can be built
        return r
    r.naming = Naming(cfg, m.id)
    managed = managed_classes(cfg)
    note = ""
    if not offline:
        try:
            r.uefn = uefn or Uefn(cfg)
            if r.target == "prefab":
                info = r.uefn.open_prefab(r.prefab, create=False)
                root_ref = info["rootEntity"] if info else None
                r.instances = r.uefn.find_instances(r.prefab)
                what = "prefab %s" % r.prefab["package"]
            else:
                root_ref, _ = r.uefn.open_level_root(r.naming, r.desired, create=False)
                what = "level entity %s" % r.naming.root
            r.container_exists = root_ref is not None
            r.current = r.uefn.read_state(r.naming, r.desired, managed, root_ref)
            r.source = ("state read back from %s in UEFN (MCP)" % what) if root_ref else "UEFN (%s does not exist yet)" % what
        except UefnUnavailable as ex:
            if require_uefn:
                raise
            note = str(ex)
    if r.current is None:
        if require_uefn:
            raise UefnUnavailable("Cannot apply with --offline (UEFN is not contacted)")
        snap = load_snapshot(r.snapshot_path)
        if snap and snap.get("target", "level") == r.target:
            r.current = snap
            r.source = "last pushed state (%s, %s)" % (r.snapshot_path, snap.get("pushed_at", "?"))
        elif snap:
            r.source = "nothing to compare with (.pushed was written for target = %s; its coordinate basis differs, so it is not used)" % snap.get("target", "level")
        else:
            r.source = "nothing to compare with (not in UEFN or .pushed, so everything counts as an add)"
        if note:
            r.source += "\n  Note: " + note
    r.ops = diff_states(r.desired, r.current, managed)
    return r


def format_plan(r):
    if r.parts:
        return ("Target: stage (the blocks in a prefab that the game spawns; the map root in the level)\n\n"
                "== Stage prefab (blocks)\n%s\n\n== Map root (level)\n%s" % (format_plan(r.parts[0]), format_plan(r.parts[1])))
    lines = []
    m = r.map
    lines.append("Map %s \"%s\": %d blocks, origin %s, cell %d cm" % (m.id, m.name, len(m.blocks), _fmt_vec(m.origin), m.cell))
    state = {True: "exists", False: "missing, created on apply", None: "not checked"}[r.container_exists]
    if r.target == "prefab":
        lines.append("Target: prefab %s (%s). Coordinates are relative to the prefab origin" % (r.prefab["package"], state))
        if r.instances is not None:
            lines.append("Level instances: %d%s" % (len(r.instances), " (--place can put one)" if not r.instances else ""))
    else:
        lines.append("Target: top-level level entity %s (%s). Coordinates are world" % (r.naming.root if r.naming else "?", state))
    lines.append("Compared with: %s" % r.source)
    errs = [i for i in r.issues if i.level == "error"]
    warns = [i for i in r.issues if i.level == "warning"]
    if errs or warns:
        lines.append("Validation: %d errors / %d warnings%s" % (len(errs), len(warns), " (cannot apply while there are errors)" if errs else ""))
        for i in errs + warns:
            lines.append("  %s" % i)
    if r.desired is None:
        return "\n".join(lines)
    c = count_ops(r.ops)
    lines.append("add %d / change %d / delete %d" % (c["add"], c["change"], c["delete"]))
    mark = {"add": "+", "change": "~", "delete": "-"}
    for op in r.ops:
        head = "%s %-24s %s" % (mark[op.action], op.name, op.kind)
        if op.action == "delete":
            lines.append(head)
        elif op.action == "add":
            lines.append("%s  %s" % (head, "; ".join(op.notes)))
        else:
            lines.append(head)
            for n in op.notes:
                lines.append("      %s" % n)
    if not r.ops:
        lines.append("No differences")
    return "\n".join(lines)


def apply_plan(r, log=print, profile=False, class_check=True, place=False, save=False):
    """Apply the result of plan_map(require_uefn=True).
    level : 1. find the root (top-level level entity), creating it at origin if missing -> 2. add/change/delete children -> 3. read back and store in .pushed
            -> 4. with save, save only that top-level entity's package (never the umap)
    prefab: 1. open the prefab, creating it if missing -> 2. apply the contents -> ApplyPrefabEdits -> 3. read back -> 4. with place, put an instance only if none exists
            -> 5. with save, save only that prefab"""
    if r.uefn is None:
        raise UefnUnavailable("Not connected to UEFN")
    if model.has_errors(r.issues):
        raise PushError("Not applying: the map has validation errors")
    if r.parts:
        # target = stage: the prefab first (the root refers to its class), then the level root. No instance is placed: the game spawns it
        if place:
            log("--place is ignored with target = stage (the game spawns the stage prefab)")
        res = ApplyResult()
        res.remaining = []
        packages, saved = [], []
        for part in r.parts:
            one = apply_plan(part, log=log, profile=profile, class_check=class_check, place=False, save=save)
            res.errors += one.errors
            res.warnings += one.warnings
            res.created = res.created or one.created
            left = one.remaining if (one.remaining is not None or part.ops) else []
            res.remaining = None if (res.remaining is None or left is None) else res.remaining + left
            packages.append(one.package)
            saved.append(one.saved)
            res.profile_path = one.profile_path or res.profile_path
        res.package = ", ".join(str(p) for p in packages if p)
        res.saved = saved if save else None
        return res
    res = ApplyResult()
    managed = managed_classes(r.cfg)
    in_prefab = r.target == "prefab"
    if class_check and r.ops:
        used = set()
        for spec in r.desired["entities"].values():
            used |= set(spec["components"])
        missing = r.uefn.missing_classes(used)
        if missing:
            raise PushError("Component classes missing in UEFN (build Verse or fix push_config.json first):\n  "
                            + "\n  ".join(missing))
    level_package = r.cfg.get("profile", {}).get("level_package", "/MyProject/MyProject")
    prof = None
    if profile:
        prof = Profile(r.cfg, r.map.id, os.path.dirname(os.path.dirname(r.snapshot_path)), r.target)
        prof.start(r.uefn)
    root_ref = None
    try:
        # ---- prepare the root
        if in_prefab:
            if r.ops or save:
                info = r.uefn.open_prefab(r.prefab, create=bool(r.ops))
                if info:
                    root_ref = info["rootEntity"]
                    res.created = bool(info.get("_created"))
                    res.package = r.prefab["package"]
        else:
            root_ref, res.created = r.uefn.open_level_root(r.naming, r.desired, create=bool(r.ops))
            if root_ref:
                res.package = r.uefn.entity_package(root_ref)
                if res.package == level_package and not r.cfg.get("save_level_package", False):
                    res.warnings.append("The map entity is inside the level (umap). \"Save entities as external files\" may be off")
        if res.created:
            log("created  %s" % (r.prefab["package"] if in_prefab else r.naming.root))
        # ---- apply the contents
        if r.ops:
            r.uefn.refs[r.desired["root"]] = root_ref
            try:
                res.errors = r.uefn.apply(r.ops, r.desired, r.naming, log)
            finally:
                if in_prefab:
                    r.uefn.apply_prefab_edits()
                    log("ApplyPrefabEdits  %s" % r.prefab["package"])
                # Even if it stopped midway, store what could be read back in .pushed (the baseline for the next comparison)
                try:
                    after = r.uefn.read_state(r.naming, r.desired, managed, root_ref)
                    after["target"] = r.target
                    res.remaining = diff_states(r.desired, after, managed)
                    save_snapshot(r.snapshot_path, after, note="read back from UEFN")
                except Exception as ex:
                    log("Read-back after applying failed: %s" % ex)
                    save_snapshot(r.snapshot_path, r.desired, note="read-back failed, so the desired state was recorded (unverified)")
            if prof:
                prof.after_apply(r.uefn, res.package, r.ops)
        # ---- place in the level (prefab only)
        if place:
            if not in_prefab:
                res.warnings.append("--place only works with --target prefab (with level, the map entity itself is in the level)")
            else:
                inst = r.uefn.find_instances(r.prefab)
                if inst:
                    loc, _, _ = parse_transform(r.uefn.call("GetEntityTransform", {"entity": inst[0]["entity"]}))
                    if loc and not _close(loc, r.map.origin, TOL_LOC):
                        res.warnings.append("The instance is at %s, which differs from the map origin %s (not moved, to leave the umap untouched)"
                                            % (_fmt_vec(loc), _fmt_vec(r.map.origin)))
                    log("An instance is already in the level, so none was placed (%d found)" % len(inst))
                elif root_ref or r.uefn.prefab_exists(r.prefab):
                    res.placed = r.uefn.place_instance(r.prefab, r.naming, r.map.origin)
                    log("placed an instance in the level  %s (the umap changes)" % _fmt_vec(r.map.origin))
        # ---- save (only that map's package)
        if save:
            if in_prefab:
                res.saved = r.uefn.save_prefab(r.prefab)
            elif root_ref:
                # Projects that keep entities inside the level file (no one-file-per-entity) can only save the map root with the level:
                # set "save_level_package": true in push_config.json to allow that. Otherwise the umap is never saved
                allow_level = bool(r.cfg.get("save_level_package", False))
                res.saved, _ = r.uefn.save_package_of(root_ref, forbidden=() if allow_level else (level_package,))
            log("saved  %s -> %s" % (res.package, res.saved))
    finally:
        if prof:
            res.profile_path = prof.finish(r.uefn, r.ops, res.errors, placed=res.placed, saved=res.saved)
            res.warnings.extend(prof.data["warnings"])
    return res


def main(argv=None):
    ap = argparse.ArgumentParser(description="Diff-push a map JSON into UEFN (dry-run by default)")
    ap.add_argument("map", help="map JSON (e.g. maps\\m01.json)")
    ap.add_argument("--apply", action="store_true", help="apply to UEFN (default is dry-run)")
    ap.add_argument("--target", choices=TARGETS, help="target: level = top-level entity in the level / prefab = the map's prefab / "
                    "stage = blocks in the prefab, map root in the level (the game spawns the prefab). Default: target in push_config.json")
    ap.add_argument("--save", action="store_true", help="after applying, save only that map's package (never the umap)")
    ap.add_argument("--place", action="store_true", help="(--target prefab) place one instance in the level if none exists (the umap changes)")
    ap.add_argument("--config", help="push_config.json (default: this folder)")
    ap.add_argument("--kinds", help="kinds.json (default: kinds_file in push_config, or this folder)")
    ap.add_argument("--offline", action="store_true", help="do not contact UEFN; compare with .pushed (dry-run only)")
    ap.add_argument("--profile", action="store_true", help="record dirty packages, files and MCP call times before/after applying, and warn if anything but the map changed")
    ap.add_argument("--no-class-check", action="store_true", help="skip checking that component classes exist before applying")
    a = ap.parse_args(argv)
    if sys.stdout.encoding and sys.stdout.encoding.lower() not in ("utf-8", "utf8"):
        try:
            sys.stdout.reconfigure(encoding="utf-8")
        except (AttributeError, ValueError):
            pass
    if (a.apply or a.place or a.save) and a.offline:
        print("--apply / --place / --save cannot be combined with --offline")
        return 2
    if (a.place or a.save) and not a.apply:
        print("--place / --save require --apply")
        return 2
    try:
        r = plan_map(a.map, a.config, a.kinds, offline=a.offline, require_uefn=a.apply, target=a.target)
    except UefnUnavailable as ex:
        print("Stopped: %s" % ex)
        return 3
    except (PushError, ValueError, OSError) as ex:
        print("Stopped: %s" % ex)
        return 1
    print(format_plan(r))
    if not a.apply:
        print("\n(dry-run: nothing was written to UEFN. Use --apply to apply)")
        return 2 if model.has_errors(r.issues) else 0
    if model.has_errors(r.issues):
        print("\nNot applying: the map has validation errors")
        return 2
    if not r.ops and not a.place and not a.save:
        print("\nNothing to apply")
        return 0
    print("")
    try:
        res = apply_plan(r, profile=a.profile, class_check=not a.no_class_check, place=a.place, save=a.save)
    except (PushError, ValueError) as ex:
        print("Stopped: %s" % ex)
        return 1
    for e in res.errors:
        print("!! " + e)
    for w in res.warnings:
        print("Warning: " + w)
    if res.remaining is not None:
        print("Differences left after applying: %d" % len(res.remaining))
        for op in res.remaining[:30]:
            print("  %s %s %s" % (op.action, op.name, "; ".join(op.notes)[:160]))
    if res.package:
        print("Map package: %s" % res.package)
    if res.profile_path:
        print("profile: %s" % res.profile_path)
    print("Last pushed state: %s" % r.snapshot_path)
    if not a.save and r.ops:
        print("Note: not saved yet (--save saves only that map's package)")
    bad = res.errors or res.remaining or res.warnings
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
