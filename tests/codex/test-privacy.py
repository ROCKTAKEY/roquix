"""Exercise the installed Codex against a local Responses and analytics server."""

import base64
import json
import os
import signal
import subprocess
import sys
import tempfile
import threading
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PROMPTS = ("hello", "continue")


class Backend(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path.startswith("/local/models"):
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"models":[]}')
        elif self.path.endswith("/accounts/check"):
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"accounts":[{"id":"test","account_routing_override":"NO_CONSTRAINT",'
                             b'"workspace_backend_origin":"https://chatgpt.com"}]}')
        else:
            self.send_error(404)

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.path == "/local/responses":
            self.server.requests.append((self.headers, json.loads(body)))
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.end_headers()
            for event in ("response.created", "response.completed"):
                frame = {
                    "type": event,
                    "response": {"id": f"r{len(self.server.requests)}", "status": "completed", "output": []},
                }
                self.wfile.write(f"data: {json.dumps(frame)}\n\n".encode())
        elif self.path.endswith("/analytics-events/events"):
            self.server.events.extend(json.loads(body)["events"])
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"{}")
        else:
            self.send_error(404)


def run(codex, home, server):
    # A local provider can still use the ChatGPT login for analytics.
    claims = {"exp": 4102444800, "https://api.openai.com/auth": {"chatgpt_account_id": "test"}}
    token = "e30." + base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=") + ".e30"
    (home / "auth.json").write_text(json.dumps({
        "auth_mode": "chatgpt", "last_refresh": datetime.now(timezone.utc).isoformat(),
        "tokens": {"id_token": token, "access_token": token, "account_id": "test", "refresh_token": "test"},
    }))
    url = f"http://127.0.0.1:{server.server_port}"
    (home / "config.toml").write_text(f"""
chatgpt_base_url = "{url}"
check_for_update_on_startup = false
model = "local-test"
model_provider = "localtest"
[features]
apps = false
[model_providers.localtest]
name = "Local Test"
base_url = "{url}/local"
wire_api = "responses"
""")
    subprocess.run(["git", "init", "-q"], cwd=home, check=True)
    subprocess.run(["git", "remote", "add", "origin", "https://example.org/private.git"],
                   cwd=home, check=True)
    env = dict(HOME=str(home), CODEX_HOME=str(home), PATH=os.environ["PATH"],
               HTTPS_PROXY="http://127.0.0.1:1", HTTP_PROXY="http://127.0.0.1:1", NO_PROXY="127.0.0.1")
    with subprocess.Popen([codex, "app-server"], cwd=home, env=env, text=True,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        def rpc(number, method, params):
            print(json.dumps(dict(id=number, method=method, params=params)), file=proc.stdin, flush=True)
            for line in proc.stdout:
                reply = json.loads(line)
                if reply.get("id") == number:
                    assert "result" in reply, reply
                    return reply["result"]
            raise RuntimeError("app-server stopped")

        rpc(1, "initialize", {"clientInfo": {"name": "privacy_test", "version": "1"}})
        thread = rpc(2, "thread/start", {"cwd": str(home)})["thread"]
        for number, prompt in enumerate(PROMPTS, 3):
            rpc(number, "turn/start", {
                "threadId": thread["id"], "input": [{"type": "text", "text": prompt}],
            })
            for line in proc.stdout:
                msg = json.loads(line)
                if msg.get("method") == "turn/completed":
                    assert msg["params"]["turn"]["status"] == "completed", msg
                    break
            else:
                raise RuntimeError("turn did not complete")
        proc.stdin.close()
        assert proc.wait(timeout=15) == 0


with tempfile.TemporaryDirectory() as tmp, ThreadingHTTPServer(("127.0.0.1", 0), Backend) as server:
    server.requests, server.events = [], []
    threading.Thread(target=server.serve_forever, daemon=True).start()
    signal.alarm(60)
    run(str(Path(sys.argv[1]).resolve()), Path(tmp), server)
    signal.alarm(0)
    server.shutdown()
    assert len(server.requests) == len(PROMPTS)
    assert tmp in json.dumps(server.requests[0][1]["input"])
    for prompt, (headers, body) in zip(PROMPTS, server.requests):
        assert prompt in json.dumps(body["input"])
        for source in (headers, body["client_metadata"]):
            metadata = json.loads(source["x-codex-turn-metadata"])
            assert "workspaces" not in metadata, metadata.get("workspaces")
            assert "installation_id" not in metadata and "x-codex-installation-id" not in source
            assert metadata["analytics_enabled"] is False
    assert not server.events, [event["event_type"] for event in server.events]
