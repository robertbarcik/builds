# chytrak

Slovak-speaking chatbot demo in Swedish colours; one Lambda + function URL. See `README.md`.

- **Not deployed** (torn down 2026-11-25 after the audience demo). `bash deploy/deploy.sh`
  creates Lambda `mim-chytrak` again (profile `mim-lab`, eu-central-1, role `mim-lambda-exec`)
  with a NEW function URL, and updates it in place on later runs. `deploy/teardown.sh` removes
  it; run teardown only when Robert says the demo is over.
- **`.env`** holds the OpenRouter key, the access code and `USAGE_BASELINE` (the budget's zero
  point). Do not delete the baseline line unless Robert wants a fresh budget.
- **No Node on the Macs.** The Lambda code cannot be run locally; after a change, deploy and
  test with `curl` against `/api/chat`. Frontend changes: `python3 dev/mock_server.py`
  (port 7880, code `test`) and a real browser.
- **Reasoning switch differs per model** (`off` field in `MODELS`): some take effort `none`,
  Claude Sonnet needs the parameter left out, Mistral Large always reasons. When adding a
  model, test "off" with curl first; a wrong value is a 400 from the provider.
- No `alert`/`confirm`/`prompt` in the frontend (they block browser automation); deletes use
  the two-click button.
- Slovak UI copy: no em-dashes, one idea per sentence.
