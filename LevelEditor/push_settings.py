"""Settings of the push (push_config.json) and the errors every part of it raises."""
import json
import os
import re
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_CONFIG = os.path.join(HERE, "push_config.json")
DEFAULT_KINDS = os.path.join(HERE, "kinds.json")

# Where the icon of an item is. load_config replaces it with item_icon_template from push_config.json
ITEM_ICON_TEMPLATE = ["{root}/Art/MI_ItemIcon_{name}"]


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
