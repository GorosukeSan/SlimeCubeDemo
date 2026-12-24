"""Minimal MCP client for a locally running UEFN editor: calls one tool and returns what it returned.

    Mcp().call("EditorToolset.AssetToolset", "Exists", {"path": "<asset path>"})
"""
import json
import time
import urllib.request

ENDPOINT = "http://127.0.0.1:8000/mcp"
# What the editor answers while it is saving, building ... The call did nothing and may be sent again
BUSY = "running a slow task"
BUSY_WAIT_SECONDS = 90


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

    def call(self, toolset, tool, args):
        """Call one toolset tool; returns the unwrapped returnValue (JSON strings decoded). Waits while the editor is busy."""
        deadline = time.monotonic() + BUSY_WAIT_SECONDS
        while True:
            try:
                return self._call_once(toolset, tool, args)
            except McpError as error:
                if BUSY not in str(error) or time.monotonic() > deadline:
                    raise
                time.sleep(1.0)

    def _call_once(self, toolset, tool, args):
        msg, _ = self._post({"jsonrpc": "2.0", "id": self._id(), "method": "tools/call",
                             "params": {"name": "call_tool", "arguments": {
                                 "toolset_name": toolset, "tool_name": tool, "arguments": args}}})
        if "error" in msg:
            raise McpError(msg["error"])
        res = msg["result"]
        content = res.get("content", [])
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
