# Builds

Runnable demos and prototypes by Robert Barcik ([barcik.training](https://barcik.training)).
Each folder is one self-contained build: its own README, its own dependencies, its own way to
start. Pick a folder, follow its README, and nothing else in this repo is needed.

| Build | What it shows | Start | Needs |
|---|---|---|---|
| [`localdesk/`](localdesk/) | An IT service desk with an LLM inside: RAG over a knowledge base, function calling, three layers of guardrails, a human approval gate and voice | `./setup.sh`, then `./run.sh` (port 7860) | Python 3.10+, Ollama, an OpenAI or OpenRouter key |
| [`signal-desk/`](signal-desk/) | Monitoring alerts handled twice by an LLM: live triage of an alert stream into a few incident cards, and an agent that studies a month of history and proposes alert rules, each checked by a plain rule engine | `./setup.sh`, then `./run.sh` (port 7870) | Python 3.12, an OpenRouter key |
| [`ai-customers-workshop/`](ai-customers-workshop/) | How AI agents shop: three agent personas judge pairs of example websites and explain what they could and could not read | `python run.py` (port 8000) | Python 3.8+, an OpenRouter key |
| [`chytrak/`](chytrak/) | A Slovak-speaking chat assistant styled as the internal tool of a fictional Swedish agency: conversations, document upload, model and reasoning choice, a hard spend limit; one serverless function on AWS | `bash deploy/deploy.sh` (local mock: `python3 dev/mock_server.py`, port 7880) | AWS CLI, an OpenRouter key |
| [`pixel-film/`](pixel-film/) | A 21-second pixel-art film drawn and scored entirely in Python code | `python make_film.py film <frames_dir> <out_dir>` | Python with Pillow and numpy, ffmpeg |
| [`hr-agent-demo/`](hr-agent-demo/) | A ten-minute live demo for HR audiences: one instruction to a coding agent turns 30 fictional exit-interview notes into a management overview, a public web page and a Word document on a shared drive | `claude` in the folder, then the prompt from `ZADANIE.md` | Claude Code, AWS CLI, rclone, pandoc |
| [`intent-shop/`](intent-shop/) | A shoe shop with no filters: you say what you want in your own words, a language model builds a full-screen feed around it, and hearts ("interested", not "buying") and passes retune what comes next. Fictional catalog, generated product photos | `python3 server.py` (port 7890) | Python 3.9+, an OpenRouter key |
| [`code-box/`](code-box/) | A coding agent in the browser: opencode on a small AWS server with a cheap DeepSeek model pre-selected, put up and taken down by one script each | `bash launch.sh` | AWS CLI, an OpenRouter key |
| [`infographic-kit/`](infographic-kit/) | One-page "sketchnote" study sheets drawn by code from a content-only JSON spec: style lives in the engine, content in the spec, no image model and no external API | `npm install`, then `npm run render:all` | Node.js 20+, Google Chrome |

## How to use a build

1. Clone this repo and go into the folder of the build you want.
2. Read that folder's README. It lists the setup steps and the keys it expects.
3. Keys go into a `.env` file inside that folder (copy `.env.example`). Never commit it.

Builds that call a language model cost a small amount per session on your own key.

## Elsewhere

- **Browser demos with no setup:** [demos.barcik.training](https://demos.barcik.training)
  (single-page simulations, nothing sent to a model).
- **Publications:** [publications.barcik.training](https://publications.barcik.training)

## AI transparency

These builds were written with substantial help from AI coding agents (Claude) and reviewed
by Robert Barcik. Company names and data inside the demos are fictional; real vendor names
appear for illustration only and imply no affiliation.
