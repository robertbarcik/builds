"""Local stand-in for the Lambda, for working on the frontend without deploying.

Serves web/index.html on http://localhost:7880 and answers the API with a canned,
streamed reply. No model is called and nothing leaves the machine. Access code: test

    python3 dev/mock_server.py
"""
import json
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PORT = 7880
CODE = "test"

MODELS = [
    {"id": "mock/fast", "name": "Rýchly", "vendor": "Mock A", "note": "Krátke otázky, bežná agenda", "off": "none"},
    {"id": "mock/always", "name": "Európsky", "vendor": "Mock B", "note": "Rozmýšľa vždy", "off": None},
    {"id": "mock/deep", "name": "Dôkladný", "vendor": "Mock C", "note": "Zložité úlohy a dlhé dokumenty", "off": "omit"},
]

THINK = "Používateľ sa pýta na lehotu. Pozriem sa do priloženého dokumentu a spočítam pracovné dni. "
ANSWER = """## Zhrnutie

Toto je **ukážková odpoveď** z lokálneho servera. Žiadny model sa nevolal.

- prvý bod s `kódom`
- druhý bod s [odkazom](https://example.org)

| Variant | Termín |
|---|---|
| Bez predĺženia | **12. novembra** |
| S predĺžením | 24. novembra |

> Odpoveď si vždy overte v platnom predpise.

```python
print("hej")
```

Dostal som {n_msgs} správ a {n_docs} dokumentov ({doc_chars} znakov). Posledná správa: „{last}“
"""


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _json(self, status, obj):
        data = json.dumps(obj).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path not in ("/", "/index.html"):
            return self._json(404, {"error": "Nenájdené."})
        data = (ROOT / "web" / "index.html").read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", "0"))) or b"{}")
        if self.headers.get("x-access-code", "").strip() != CODE:
            return self._json(401, {"error": "Nesprávny prístupový kód."})
        if self.path == "/api/status":
            return self._json(200, {"models": MODELS, "efforts": ["off", "low", "medium", "high"],
                                    "limits": {"docChars": 120000}, "budget": {"spent": 1.37, "limit": 8}})
        if self.path != "/api/chat":
            return self._json(404, {"error": "Nenájdené."})
        msgs, docs = body.get("messages", []), body.get("docs", [])
        last = msgs[-1]["content"] if msgs else ""
        if "chyba" in last.lower():
            return self._json(502, {"error": "Model neodpovedal (chyba 502). Skúste iný model."})
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.end_headers()

        def emit(obj):
            self.wfile.write(f"data: {json.dumps(obj)}\n\n".encode())
            self.wfile.flush()

        try:
            emit({"t": "start", "model": body.get("model")})
            if body.get("effort") != "off":
                for word in (THINK * 3).split(" "):
                    emit({"t": "r", "d": word + " "})
                    time.sleep(0.02)
            text = ANSWER.format(n_msgs=len(msgs), n_docs=len(docs),
                                 doc_chars=sum(len(d.get("text", "")) for d in docs), last=last[:80])
            for i in range(0, len(text), 6):
                emit({"t": "c", "d": text[i:i + 6]})
                time.sleep(0.02)
            emit({"t": "usage", "in": 480, "out": 210, "think": 60, "cost": 0.0021})
            emit({"t": "done"})
        except (BrokenPipeError, ConnectionResetError):
            pass


if __name__ == "__main__":
    print(f"Chytrák mock on http://localhost:{PORT}  (access code: {CODE})")
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
