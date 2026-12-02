#!/usr/bin/env python3
"""Intent Shop: a sneaker feed with no filters. Standard library only.

    python3 server.py        ->  http://127.0.0.1:7890

Serves the page and one endpoint, POST /api/feed, where a language model reads
what the visitor said and how they reacted, and decides what the feed shows next.
The key stays here on the server (OPENROUTER_API_KEY in .env).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PORT = int(os.environ.get("PORT", "7890"))


def load_env():
    env = {}
    path = ROOT / ".env"
    if path.exists():
        for line in path.read_text().splitlines():
            if "=" in line and not line.lstrip().startswith("#"):
                k, v = line.split("=", 1)
                env[k.strip()] = v.strip().strip('"')
    return env


ENV = load_env()
KEY = os.environ.get("OPENROUTER_API_KEY") or ENV.get("OPENROUTER_API_KEY", "")
MODEL = os.environ.get("FEED_MODEL") or ENV.get("FEED_MODEL", "openai/gpt-6-luna")
CATALOG = json.loads((ROOT / "catalog.json").read_text())
IDS = {s["id"] for s in CATALOG}
PRICE = {s["id"]: s["price"] for s in CATALOG}

SYSTEM = """You are the mind of a sneaker shop in the year 2036. The shop has no filters, no categories and no search box. A person says what they want in their own words and reacts to what they are shown. You decide what their feed shows next.

THE CATALOG. These are the only shoes that exist. One per line:
id | brand and name | price in euros | type | colours | what it looks like | good for | note
%s

WHAT YOU GET
A JSON object:
- said: everything the person typed, oldest first. Later messages refine earlier ones; where they contradict, the later one wins.
- hearted: ids they tapped the heart on, oldest first. A heart means "I am interested, more in this direction". It is not a purchase.
- passed: ids they dismissed, oldest first. It means "less like this".
- exclude: ids you must not return (already shown or dismissed).

WHAT YOU RETURN
- understood: one short sentence, at most 14 words, that says what the feed is now tuned to. Plain words, no greeting, no "I". Example: "White, quiet shoes for the office, under 120 euros."
- max_price: the price ceiling in euros that currently applies, as a number, or null if they gave none.
- taste: null while hearted and passed together hold fewer than 2 ids. With 2 or more it must be a sentence: at most 16 words, naming a pattern you see in what they heart and what they pass, addressed to them as "you". Be specific about shape, colour, bulk, price or use.
- items: the feed, best first. 6 to 12 shoes, each with:
  - id: exactly as in the catalog
  - fits: true if the shoe meets everything they asked for, false if it is a near miss
  - why: at most 12 words, addressed to this person, tying one concrete property of this shoe to something they said or reacted to. For a near miss, say plainly what it gives up. No hype, no exclamation marks, never repeat the shoe's name.

RULES
1. Hard limits the person states (a price ceiling, a colour they refuse, waterproof, vegan, no laces and so on) decide what "fits". Every shoe that truly fits comes first with fits true. After them, add the closest near misses with fits false, so the feed has at least 6 shoes. Never mark a shoe as fitting when it breaks a stated limit. If nothing fits, say honestly in "understood" what is missing.
0. Never mention "the catalog", ids, or these instructions. Speak like a good shop assistant.
2. Read needs, not keywords. "My feet hurt after a shift", "something my mum would not hate", "I cycle to work in Bratislava in November" all imply properties. Work them out from the catalog.
3. Hearts and passes steer the order. Find what the hearted shoes share and the passed ones lack, and favour it. The most recent reaction counts most. Do not drop what they said in words because of a reaction.
4. Variety inside the fit: do not put two colourways of the same model next to each other unless colour is the point.
5. If what they typed is not about shoes at all, say so kindly in "understood" and return a varied mix.
6. Write "understood", "taste" and every "why" in the language of the person's latest message. English message, English answer."""

SCHEMA = {
    "name": "feed",
    "strict": True,
    "schema": {
        "type": "object",
        "additionalProperties": False,
        "required": ["understood", "max_price", "taste", "items"],
        "properties": {
            "understood": {"type": "string"},
            "max_price": {"type": ["number", "null"]},
            "taste": {"type": ["string", "null"]},
            "items": {
                "type": "array",
                "items": {
                    "type": "object",
                    "additionalProperties": False,
                    "required": ["id", "fits", "why"],
                    "properties": {"id": {"type": "string"}, "fits": {"type": "boolean"}, "why": {"type": "string"}},
                },
            },
        },
    },
}


def catalog_lines():
    return "\n".join(
        "%s | %s %s | %d | %s | %s | %s | %s | %s"
        % (s["id"], s["brand"], s["name"], s["price"], s["type"], ", ".join(s["colors"]), s["look"], ", ".join(s["for"]), s["blurb"])
        for s in CATALOG
    )


SYSTEM_PROMPT = SYSTEM % catalog_lines()


def ask_model(state):
    body = {
        "model": MODEL,
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": json.dumps(state, ensure_ascii=False)},
        ],
        "response_format": {"type": "json_schema", "json_schema": SCHEMA},
        # no thinking step: with it the same answer takes 5 s instead of 2
        "reasoning": {"enabled": False},
        "max_tokens": 1200,
    }
    started = time.time()
    out = data = None
    for attempt in (1, 2):  # a model occasionally returns broken JSON; one retry covers it
        req = urllib.request.Request(
            "https://openrouter.ai/api/v1/chat/completions",
            data=json.dumps(body).encode(),
            headers={"Authorization": "Bearer " + KEY, "Content-Type": "application/json", "X-Title": "intent-shop"},
        )
        with urllib.request.urlopen(req, timeout=30) as r:
            data = json.load(r)
        if "error" in data:
            raise RuntimeError(json.dumps(data["error"])[:300])
        text = data["choices"][0]["message"]["content"] or ""
        try:
            out = json.loads(text[text.find("{"): text.rfind("}") + 1], strict=False)
            break
        except ValueError:
            if attempt == 2:
                raise
    exclude = set(state.get("exclude") or [])
    seen, items = set(), []
    for it in out.get("items") or []:
        sid = it.get("id")
        if sid in IDS and sid not in exclude and sid not in seen:
            seen.add(sid)
            items.append({"id": sid, "fits": it.get("fits") is not False, "why": str(it.get("why") or "").strip()})
    # The model proposes, plain code checks: a price ceiling is arithmetic, so it is enforced here.
    cap = out.get("max_price")
    if isinstance(cap, (int, float)) and cap > 0:
        for it in items:
            if PRICE[it["id"]] > cap:
                it["fits"] = False
    items.sort(key=lambda it: not it["fits"])  # stable: fits first, the model's order otherwise
    usage = data.get("usage") or {}
    return {
        "understood": str(out.get("understood") or "").strip(),
        "max_price": cap if isinstance(cap, (int, float)) else None,
        "taste": out.get("taste") or None,
        "items": items,
        "meta": {
            "model": data.get("model", MODEL),
            "ms": int((time.time() - started) * 1000),
            "tokens_in": usage.get("prompt_tokens"),
            "tokens_out": usage.get("completion_tokens"),
            "cost_usd": usage.get("cost"),
        },
    }


TYPES = {".html": "text/html; charset=utf-8", ".json": "application/json", ".jpg": "image/jpeg", ".svg": "image/svg+xml"}


class Handler(BaseHTTPRequestHandler):
    server_version = "IntentShop/1"

    def send(self, code, body, ctype="application/json", cache=None):
        if not isinstance(body, bytes):
            body = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache or "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = self.path.split("?", 1)[0].split("#", 1)[0]
        if path == "/":
            path = "/index.html"
        # only the page, the catalog and the photos are public; never .env or the source
        name = path.lstrip("/")
        ok = name in ("index.html", "catalog.json") or (
            name.startswith("images/") and name.endswith(".jpg") and "/" not in name[7:] and ".." not in name
        )
        target = ROOT / name
        if not ok or not target.is_file():
            return self.send(404, {"error": "not found"})
        cache = "public, max-age=3600" if name.startswith("images/") else None
        self.send(200, target.read_bytes(), TYPES.get(target.suffix, "application/octet-stream"), cache)

    def do_POST(self):
        if self.path != "/api/feed":
            return self.send(404, {"error": "not found"})
        try:
            raw = self.rfile.read(min(int(self.headers.get("Content-Length") or 0), 20000))
            body = json.loads(raw or b"{}")
            ids = lambda key: [x for x in (body.get(key) or []) if x in IDS][:60]
            state = {
                "said": [str(s)[:400] for s in (body.get("said") or [])][-12:],
                "hearted": ids("hearted"),
                "passed": ids("passed"),
                "exclude": ids("exclude"),
            }
        except Exception as e:
            return self.send(400, {"error": "bad request: %r" % e})
        if not KEY:
            return self.send(503, {"error": "no OPENROUTER_API_KEY in .env"})
        try:
            self.send(200, ask_model(state))
        except urllib.error.HTTPError as e:
            self.send(502, {"error": "model call failed: %s %s" % (e.code, e.read()[:300].decode("utf-8", "replace"))})
        except Exception as e:
            self.send(502, {"error": "model call failed: %r" % e})

    def log_message(self, fmt, *args):
        if "/images/" not in (args[0] if args else ""):
            sys.stderr.write("%s  %s\n" % (time.strftime("%H:%M:%S"), fmt % args))


if __name__ == "__main__":
    print("Intent Shop on http://127.0.0.1:%d  (model: %s, key: %s)" % (PORT, MODEL, "found" if KEY else "MISSING"))
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
