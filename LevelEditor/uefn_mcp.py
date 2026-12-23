"""Minimal MCP client for a locally running UEFN editor: tool calls, optional offscreen capture to PNG.

Usage from another script:
    from uefn_mcp import Mcp
    m = Mcp()
    m.call("EditorToolset.MaterialToolset", "Recompile", {...})
    m.capture_png(world, camera, "Lit", "out.png", 768, 768)
"""
import base64
import json
import urllib.request

ENDPOINT = "http://127.0.0.1:8000/mcp"


class McpError(RuntimeError):
    pass


def _parse(raw, ctype):
    if "text/event-stream" in ctype:
        msg = None
        for line in raw.decode("utf-8").splitlines():
            if line.startswith("data:"):
                msg = json.loads(line[5:].strip())
        return msg
    return json.loads(raw)


class Mcp:
    def __init__(self, endpoint=ENDPOINT):
        self.endpoint = endpoint
        self.session = None
        self.n = 0
        res, hdr = self._post({"jsonrpc": "2.0", "id": self._id(), "method": "initialize",
                               "params": {"protocolVersion": "2025-06-18", "capabilities": {},
                                          "clientInfo": {"name": "cube-level-editor", "version": "1"}}})
        self.session = hdr.get("Mcp-Session-Id")
        self._post({"jsonrpc": "2.0", "method": "notifications/initialized"})

    def _id(self):
        self.n += 1
        return self.n

    def _post(self, body):
        h = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream"}
        if self.session:
            h["Mcp-Session-Id"] = self.session
        req = urllib.request.Request(self.endpoint, json.dumps(body).encode(), h)
        with urllib.request.urlopen(req, timeout=300) as r:
            raw = r.read()
            if not raw:
                return None, r.headers
            return _parse(raw, r.headers.get("Content-Type", "")), r.headers

    def call(self, toolset, tool, args, images=None):
        """Call one toolset tool; returns the unwrapped returnValue (JSON strings decoded).

        Image results come back as separate MCP image content blocks (the returnValue only holds
        a urn); pass a list as `images` to collect their base64 data.
        """
        msg, _ = self._post({"jsonrpc": "2.0", "id": self._id(), "method": "tools/call",
                             "params": {"name": "call_tool", "arguments": {
                                 "toolset_name": toolset, "tool_name": tool, "arguments": args}}})
        if "error" in msg:
            raise McpError(msg["error"])
        res = msg["result"]
        content = res.get("content", [])
        if images is not None:
            images.extend(c["data"] for c in content if c.get("type") == "image")
        text = "".join(c.get("text", "") for c in content if c.get("type") == "text")
        if res.get("isError"):
            raise McpError(text)
        try:
            v = json.loads(text)
        except ValueError:
            return text
        v = v.get("returnValue", v) if isinstance(v, dict) else v
        if isinstance(v, str) and v[:1] in "[{":
            try:
                v = json.loads(v)
            except ValueError:
                pass  # plain text that happens to start with a bracket (e.g. Python print output)
        return v

    def script(self, source):
        """Run a ProgrammaticToolset script (must define async def run())."""
        return self.call("editor_toolset.toolsets.programmatic.ProgrammaticToolset",
                         "execute_tool_script",
                         {"script": {"language": "Python", "content": source}})

    def capture_png(self, world, camera, mode, path, w=768, h=768):
        """Offscreen render with SceneCaptureToolset.Capture and write the PNG. Returns metadata."""
        imgs = []
        r = self.call("SceneCaptureToolset.SceneCaptureToolset", "Capture",
                      {"world": world, "camera": camera, "mode": mode,
                       "options": {"width": w, "height": h, "screenPercentage": 1}}, images=imgs)
        if not imgs:
            raise McpError("empty capture: %s" % r.get("warnings"))
        with open(path, "wb") as f:
            f.write(base64.b64decode(imgs[0]))
        return {"w": r["width"], "h": r["height"], "warnings": r.get("warnings", []),
                "time": r["metadata"].get("worldTimeSeconds")}


def cam(x, y, z, pitch=0.0, yaw=0.0, fov=60.0):
    return {"location": {"x": x, "y": y, "z": z},
            "rotation": {"pitch": pitch, "yaw": yaw, "roll": 0},
            "projectionMode": "Perspective", "fOV": fov}
