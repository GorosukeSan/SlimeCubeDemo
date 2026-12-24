"""Reads and writes a map's entities in the open UEFN editor through its MCP server (UEFN v44.10 toolsets)."""
import json
import math
import re
import socket
import time
import urllib.error
import urllib.parse

from push_desired import Naming
from push_diff import _find_ref, depth_of
from push_settings import PushError, UefnUnavailable, check_local_endpoint, short_class

SCENE = "EntityEditor.SceneGraphEditorSubsystem"
OBJECT = "EditorToolset.ObjectToolset"
ASSET = "EditorToolset.AssetToolset"
PYTHON = "editor_toolset.toolsets.python_scripting.PythonScriptingTools"
ENTITY_CLASS = "/EntityFramework/_Verse/VNI/Entity.entity"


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
    return {"translation": dict(zip("xyz", loc)), "rotation": {"pitch": rot[0], "yaw": rot[1], "roll": rot[2]},
            "scale3D": dict(zip("xyz", sc))}


def parse_transform(t):
    """A transform as the editor reports it -> (location xyz, rotation (pitch, yaw, roll), scale xyz). None values if unreadable."""
    if not isinstance(t, dict) or "translation" not in t:
        return None, None, None
    rot, sc = t.get("rotation") or {}, t.get("scale3D") or {}
    return ([float(t["translation"].get(k, 0)) for k in "xyz"],
            [float(rot.get(k, 0)) for k in ("pitch", "yaw", "roll")],
            [float(sc.get(k, 1)) for k in "xyz"])


def property_key(name):
    """The name a tool knows an @editable by: the Verse name with a small first letter."""
    return name[:1].lower() + name[1:]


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


def relative_to(parent, spec):
    """The transform of spec as seen from parent: the opposite of compose. Both are entries of a desired state."""
    yaw = math.radians(-parent["rotation"][1])
    c, s = math.cos(yaw), math.sin(yaw)
    x, y, z = (spec["location"][i] - parent["location"][i] for i in range(3))
    scale = parent["scale"]
    return {"location": [(x * c - y * s) / scale[0], (x * s + y * c) / scale[1], z / scale[2]],
            "rotation": [spec["rotation"][i] - parent["rotation"][i] for i in range(3)],
            "scale": [spec["scale"][i] / scale[i] for i in range(3)]}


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


def make_local_transform(spec):
    """The opposite of parse_local_transform: a transform_component.LocalTransform value from a location, rotation and scale."""
    pitch, yaw, roll = (math.radians(v) / 2.0 for v in spec["rotation"])
    sp, cp, sy, cy, sr, cr = math.sin(pitch), math.cos(pitch), math.sin(yaw), math.cos(yaw), math.sin(roll), math.cos(roll)
    x, y, z = spec["location"]
    return {"translation": {"forward": x, "left": -y, "up": z},
            "scale": dict(zip(("forward", "left", "up"), spec["scale"])),
            "rotation": {"quaternion": {"x": cr * sp * sy - sr * cp * cy, "y": -cr * sp * cy - sr * cp * sy,
                                        "z": cr * cp * sy - sr * sp * cy, "w": cr * cp * cy + sr * sp * sy}}}


class ToolFailure:
    """The place of a call that failed in the results of UefnEditor.batch."""

    def __init__(self, message):
        self.message = message


class UefnEditor:
    """The open editor. The duration of each call is kept in self.calls.

    Level entities (target = level): the transform of a parented CreateEntity is parent-relative -> after creating, re-place with SetEntityTransform (always world).
    GetEntityTransform is world.

    Inside a prefab (target = prefab) nothing is in a world. GetEntityTransform reports identity, and what SetEntityTransform stores depends on whether
    the parent was touched before (seen on v44.10). So both directions use the stored parent-relative value itself, transform_component.LocalTransform:
    read_state composes it with the parent's (compose), _place writes it (relative_to).
    """

    def __init__(self, cfg, mcp=None):
        self.cfg = cfg
        self.calls = []
        self.refs = {}       # name -> entity reference ({"refPath": ...})
        self.comp_refs = {}  # name -> {class path: component reference}
        self.prefab = None   # result of GetPrefab / CreatePrefab (prefab / rootEntity / generatedClass)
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
    def call(self, tool, args, toolset=SCENE):
        t0 = time.perf_counter()
        ok = False
        try:
            r = self.m.call(toolset, tool, args)
            ok = True
            return r
        finally:
            self.calls.append({"tool": tool, "seconds": round(time.perf_counter() - t0, 4), "ok": ok})

    def python(self, code):
        """Run editor Python and return what it printed."""
        # The tool returns the value of the last expression, not the output
        code = ("import contextlib, io\nout = io.StringIO()\nwith contextlib.redirect_stdout(out):\n"
                "    exec(compile(%r, 'level_editor', 'exec'), {})\nout.getvalue()" % code)
        r = self.call("execute_python", {"script": {"language": "Python", "content": code}}, toolset=PYTHON)
        return r if isinstance(r, str) else json.dumps(r, ensure_ascii=False)

    def batch(self, calls):
        """Many tool calls [(toolset, tool, arguments), ...] in one trip to the editor. Returns what each returned; a call that failed gives a ToolFailure.
        Each trip waits for the editor's next frame, so reading a map one call at a time takes a minute and this takes a second."""
        code = ("import json\nfrom toolset_registry import execute_tool\nresults = []\n"
                "for toolset, tool, arguments in json.loads(%r):\n"
                "    try:\n"
                "        got = await execute_tool(toolset, tool, arguments)\n"
                "        got = json.loads(got) if isinstance(got, str) and got else got\n"
                "        results.append({'value': got.get('returnValue', got) if isinstance(got, dict) else got})\n"
                "    except Exception as error:\n"
                "        results.append({'error': str(error)[:300]})\n"
                "json.dumps(results)" % json.dumps(calls))
        out = []
        for one in self.call("execute_python", {"script": {"language": "Python", "content": code}}, toolset=PYTHON):
            value = one.get("value")
            if isinstance(value, str) and value[:1] in "[{":
                value = json.loads(value)
            out.append(ToolFailure(one["error"]) if "error" in one else value)
        return out

    def find(self, parent_ref, name_filter, recursive=False):
        args = {"bRecursive": recursive, "nameFilter": name_filter}
        if parent_ref is not None:
            args["rootEntity"] = parent_ref
        return self.call("ListEntities", args).get("entities", [])

    # ---- top-level entity in the level (target = level)
    def open_level_root(self, naming, desired, create=False):
        """Find the map root (a top-level entity in the level, of the plain entity class). If missing, create it at origin only when create is set.
        Returns (reference or None, created). A prefab instance with the same name (placed with target = prefab) does not count."""
        entity_class = self.cfg.get("entity_class", ENTITY_CLASS)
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
        r = self.call("Exists", {"path": pp["package"]}, toolset=ASSET)
        return r is True or str(r).strip().lower() == "true"

    def open_prefab(self, pp, create=False):
        """Open the map's prefab (CreatePrefab only when it is missing and create is set). None if missing and not created."""
        if self.prefab_exists(pp):
            self.prefab = self.call("GetPrefab", {"prefab": {"refPath": pp["object"]}})
            self.prefab["_created"] = False
        elif create:
            self.prefab = self.call("CreatePrefab", {"folderPath": pp["folder"], "assetName": pp["name"]})
            self.prefab["_created"] = True
        else:
            self.prefab = None
        return self.prefab

    def apply_prefab_edits(self):
        return self.call("ApplyPrefabEdits", {"prefab": self.prefab["prefab"]})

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
    def read_state(self, naming, desired, managed, root_ref):
        """Read the tree under the map root (a top-level level entity or the prefab's rootEntity) and return a state shaped like desired
        (empty if root_ref is None): transforms in the space desired uses, and the components of managed classes with the values desired has."""
        want = desired["entities"]
        in_prefab = desired.get("target") == "prefab"
        self.refs, self.comp_refs = {}, {}
        state = {"format": 1, "map": naming.map_id, "root": naming.root, "entities": {}, "source": "uefn"}
        if root_ref is None:
            return state
        parents = self._find_map_entities(naming, want, root_ref)
        components = self._read_components(want, managed)
        transforms = self._read_transforms(components, in_prefab)
        values = self._read_values(want)
        for name in sorted(parents, key=lambda n: (n != naming.root, n.count("_"), n)):
            parent = parents[name]
            transform = transforms[name]
            if in_prefab and transform[0] is not None and parent in state["entities"]:
                # Stored values are relative to the parent
                above = state["entities"][parent]
                transform = compose((above["location"], above["rotation"], above["scale"]), transform)
            location, rotation, scale = transform
            spec = {"location": location and [round(v, 3) for v in location],
                    "rotation": rotation and [round(v, 3) for v in rotation],
                    "scale": scale and [round(v, 5) for v in scale],
                    "components": values[name], "parent": parent}
            if parent is None:
                spec["kind"] = "(map)"
                if in_prefab:
                    spec["fixed"] = True
            elif parent == naming.root:
                spec["kind"] = (want.get(name) or {}).get("kind", "(UEFN only)")
            else:
                spec.update(kind="(child)", child_suffix=name[len(parent) + 1:].rstrip("0123456789"))
            state["entities"][name] = spec
        return state

    def _find_map_entities(self, naming, want, root_ref):
        """Fill self.refs with the map root, its blocks and their children (path points etc.). Returns {name: parent name}."""
        self.refs[naming.root] = root_ref
        parents = {naming.root: None}
        suffixes = sorted({spec["child_suffix"] for spec in want.values() if spec.get("child_suffix")})
        prefix = "%s_%s_" % (naming.prefix, naming.map_id)
        blocks = self.find(root_ref, prefix)
        for entity in blocks:
            block_id = naming.block_id_of(entity.get("displayName"))
            if not block_id:
                continue
            name = naming.block(block_id)
            if name in self.refs:
                raise PushError("Entity \"%s\" exists two or more times. Reduce it to one in UEFN before applying" % name)
            self.refs[name] = entity["entity"]
            parents[name] = naming.root
        block_refs = {entity["entity"]["refPath"] for entity in blocks}
        for entity in self.find(root_ref, prefix, recursive=True) if suffixes else []:
            if entity["entity"]["refPath"] in block_refs:
                continue
            shown = entity.get("displayName") or ""
            for block in [n for n in parents if parents[n] == naming.root and shown.startswith(n + "_")]:
                for suffix in suffixes:
                    index = Naming.child_index_of(shown, block, suffix)
                    if index is not None:
                        name = naming.child(block, suffix, index)
                        self.refs[name] = entity["entity"]
                        parents[name] = block
        return parents

    def _read_components(self, want, managed):
        """Fill self.comp_refs with the components of managed classes. Returns {name: its transform_component or None}."""
        names = list(self.refs)
        transform_components = {}
        for name, found in zip(names, self.batch([(SCENE, "GetComponents", {"entity": self.refs[name]}) for name in names])):
            if isinstance(found, ToolFailure):
                raise PushError("%s: cannot read its components: %s" % (name, found.message))
            classes = {(c.get("componentClass") or {}).get("refPath", ""): c["component"] for c in found or []}
            transform_components[name] = next((c for path, c in classes.items() if path.endswith(".transform_component")), None)
            wanted = set(managed) | set((want.get(name) or {}).get("components", {}))
            self.comp_refs[name] = {path: c for path, c in classes.items() if path in wanted}
        return transform_components

    def _read_transforms(self, transform_components, in_prefab):
        """{name: (location, rotation, scale)}: relative to the parent inside a prefab, world in the level."""
        names = list(transform_components)
        if in_prefab:
            calls = [(OBJECT, "GetProperties", {"instance": transform_components[n] or self.refs[n], "properties": ["localTransform"]}) for n in names]
            results = self.batch(calls)
            return {n: IDENTITY if isinstance(got, ToolFailure) else parse_local_transform((got or {}).get("localTransform"))
                    for n, got in zip(names, results)}
        results = self.batch([(SCENE, "GetEntityTransform", {"entity": self.refs[n]}) for n in names])
        return {n: parse_transform(got) for n, got in zip(names, results)}

    def _read_values(self, want):
        """{name: {class path: {property: value}}} of self.comp_refs. A value that is missing or unreadable counts as different (it is written again)."""
        asked = [(name, path, prop) for name, components in self.comp_refs.items() for path in components
                 for prop in (want.get(name) or {}).get("components", {}).get(path, {})]
        results = self.batch([(OBJECT, "GetProperties", {"instance": self.comp_refs[name][path], "properties": [property_key(prop)]})
                              for name, path, prop in asked])
        out = {name: {path: {} for path in components} for name, components in self.comp_refs.items()}
        for (name, path, prop), got in zip(asked, results):
            out[name][path][prop] = ("<unreadable: %s>" % got.message[:80] if isinstance(got, ToolFailure)
                                     else (got or {}).get(property_key(prop)))
        assets = self._resolve_verse_assets([value for components in out.values() for props in components.values() for value in props.values()])
        for name, path, prop in asked:
            ref = _find_ref(out[name][path][prop])
            if assets.get(ref):
                out[name][path][prop] = {"refPath": assets[ref]}
        return out

    def _resolve_verse_assets(self, values):
        """An asset @editable (a material, an optional texture ...) reads back as a reference to a wrapper inside the component.
        Returns {wrapper path: path of the real asset}."""
        refs = sorted({ref for ref in map(_find_ref, values) if ref and ("__verse_0x" in ref or ".Assets_" in ref)})
        if not refs:
            return {}
        text = self.python(
            "import json, unreal\nout = {}\nfor ref in json.loads(%r):\n    o = unreal.find_object(None, ref)\n"
            "    a = o.get_editor_property('asset_for_editor') if o else None\n    out[ref] = a.get_path_name() if a else ''\n"
            "print(json.dumps(out))" % json.dumps(refs))
        return json.loads(text) if not isinstance(text, dict) else text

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
        if not props:
            return
        results = self.batch([(OBJECT, "SetProperties", {"instance": comp_ref, "values": json.dumps({property_key(k): v})}) for k, v in props.items()])
        for k, got in zip(props, results):
            if isinstance(got, ToolFailure) or got is False:
                why = got.message if isinstance(got, ToolFailure) else "the editor refused the value"
                errors.append("%s: cannot write %s.%s: %s" % (name, short_class(cls_path), k, why[:200]))

    def _add_component(self, name, ent_ref, cls_path, props, errors):
        try:
            c = self.call("AddComponent", {"entity": ent_ref, "componentClass": {"refPath": cls_path}})["component"]
        except Exception as ex:
            errors.append("%s: cannot add component %s: %s" % (name, short_class(cls_path), str(ex)[:200]))
            return
        self.comp_refs.setdefault(name, {})[cls_path] = c
        self._set_props(name, c, cls_path, props, errors)

    def _place(self, ref, spec, ents, in_level):
        """Give the entity the transform of spec: world in the level, the stored parent-relative value inside a prefab."""
        if in_level:
            self.call("SetEntityTransform", {"entity": ref, "transform": _xf(spec)})
            return
        parent = ents.get(spec.get("parent"))
        value = {"localTransform": make_local_transform(spec if parent is None else relative_to(parent, spec))}
        found = self.call("GetComponents", {"entity": ref}) or []
        component = next(c["component"] for c in found if c["componentClass"]["refPath"].endswith(".transform_component"))
        got = self.batch([(OBJECT, "SetProperties", {"instance": component, "values": json.dumps(value)})])[0]
        if isinstance(got, ToolFailure) or got is False:
            raise PushError("Cannot place %s: %s" % (ref["refPath"].rsplit(".", 1)[-1], got.message if got else "the editor refused the value"))

    def apply(self, ops, desired, naming, log=print):
        """Apply ops (the caller prepares the root and puts it in self.refs; the caller also calls ApplyPrefabEdits).
        Stops if an entity cannot be created. Failed value writes are collected and returned."""
        in_level = desired.get("target") != "prefab"
        errors = []
        ents = desired["entities"]
        root = desired["root"]
        entity_class = {"refPath": self.cfg.get("entity_class", ENTITY_CLASS)}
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
                    self._place(self.refs[name], spec, ents, in_level)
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
                    e = self.call("CreateEntity", args)["entity"]
                except Exception as ex:
                    raise PushError("Cannot create %s: %s" % (name, ex))
                self._place(e, spec, ents, in_level)  # CreateEntity does not take the transform in the space of spec
                self.refs[name] = e
                for cls_path, props in spec["components"].items():
                    self._add_component(name, e, cls_path, props, errors)
                log("added  %s" % name)
                continue
            ref = self.refs[name]
            if (op.transform or parent_moved) and not spec.get("fixed"):
                self._place(ref, spec, ents, in_level)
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
