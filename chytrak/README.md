# Chytrák

A chatbot dressed as the internal AI assistant of a fictional Swedish government agency
("Exempelverket"), in the colours of the Swedish flag. It answers in Slovak. Built as a
classroom demo of what a public-sector chat assistant looks like from the inside.

What it does:

- **Conversations** in a sidebar: new, search, rename, delete, export to Markdown. They are
  stored only in the visitor's browser (`localStorage`); the server keeps nothing.
- **Documents**: PDF, DOCX and plain-text files are read in the browser and their text is sent
  along with the conversation (60 000 characters per document, 120 000 per conversation).
  Scanned PDFs without a text layer are refused with a message.
- **Model choice**: four models from fast to thorough, plus a reasoning switch
  (off / low / medium / high). The model's reasoning is shown in a collapsible box.
- **Streaming** answers with Markdown, tables and code; stop, copy and retry.
- **A spend guard**: a shared access code, a hard budget in dollars, at most 5 parallel chats.

## How it is built

One AWS Lambda (Node.js 22, no dependencies) behind a public function URL with response
streaming. The same function serves the single-page frontend (`web/index.html`) and the API
(`lambda/index.mjs`), and forwards chats to [OpenRouter](https://openrouter.ai). Nothing runs
between visits, so an idle demo costs nothing.

```
browser ──► Lambda function URL ──► OpenRouter ──► chosen model
              GET /            the page
              POST /api/status models, remaining budget
              POST /api/chat   streamed answer (SSE)
```

The budget works without a database: OpenRouter reports the key's total usage, the deploy
script records that number once (`USAGE_BASELINE`), and the Lambda refuses new chats when
usage minus baseline reaches `BUDGET_USD`. Anything else spent on the same key counts too,
so the guard errs on the careful side.

## Deploy

Needs the AWS CLI with a profile that may create Lambda functions and pass an execution role
(here: profile `mim-lab`, role `mim-lambda-exec`, region eu-central-1), and an OpenRouter key.

```bash
cp .env.example .env        # fill in the key and an access code
bash deploy/deploy.sh       # creates or updates everything, prints the URL
bash deploy/teardown.sh     # removes the function, its URL and its logs
```

Change the model list in `lambda/index.mjs` (`MODELS`); the frontend reads it from the server.
To start a fresh budget, delete the `USAGE_BASELINE` line from `.env` and deploy again.

## Work on the frontend locally

```bash
python3 dev/mock_server.py   # http://localhost:7880, access code: test
```

The mock streams a canned answer; no model is called and nothing leaves the machine.

## Honest limits

- The access code is one shared secret, not user accounts. Anyone who has it can spend the budget.
- Chats go to the model provider through OpenRouter. The page says so and asks visitors not to
  paste real personal or official data.
- Markdown, PDF and DOCX libraries load from cdnjs. On a network that blocks it, answers show
  as plain text and only text files can be attached.
- "Exempelverket" is invented and has no connection to any real institution.
