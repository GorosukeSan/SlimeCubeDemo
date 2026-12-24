"""What a map should look like in UEFN: entity names, transforms, components and values, worked out from the map JSON,
kinds.json and push_config.json. Nothing here talks to UEFN."""
import re

import model
from push_settings import ITEM_ICON_TEMPLATE, PushError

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
