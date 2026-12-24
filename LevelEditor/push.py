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
     - If UEFN's MCP is reachable, read the map root's tree back through it (uefn_editor.py). This is preferred.
     - Otherwise compare with the last pushed state <maps>/.pushed/<id>.json (dry-run only).
     - --apply always compares with what is read back from UEFN (it never deletes based on a stale record).
  4. Produce the diff (add / change / delete). diff_states()
  5. With --apply, apply it (prefab: ApplyPrefabEdits at the end), then read back again to check for remaining differences and store the read-back state in .pushed.

Deletes are limited to entities under the map root whose names follow the naming rule (<prefix>_<MapId>_<alphanumerics>; path points are <block name>_<suffix><number>).
Other entities, other maps and the root itself are never deleted.
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)  # python -I does not put the script's folder on sys.path

import model  # noqa: E402
from push_desired import TARGETS, Naming, build_desired, managed_classes, prefab_paths, resolve_target  # noqa: E402
from push_diff import TOL_LOC, _close, _fmt_vec, count_ops, diff_states, load_snapshot, save_snapshot, snapshot_path  # noqa: E402
from push_profile import Profile  # noqa: E402
from push_settings import DEFAULT_KINDS, PushError, UefnUnavailable, load_config  # noqa: E402
from uefn_editor import UefnEditor, parse_transform  # noqa: E402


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
            r.uefn = uefn or UefnEditor(cfg)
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
