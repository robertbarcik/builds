# Intent Shop ("krok.")

A shoe shop from 2036 with no filters in it. There is no category tree, no price slider, no
search box. You say what you want the way you would say it to a friend, a language model works
out what you mean, and the shop becomes a full-screen feed built around that. Then you react:

- **Heart** means "I am interested", not "I am buying". It costs nothing, the shoe stays where
  it is, and the feed quietly retunes towards it.
- **Not this** removes the shoe and steers the feed away from things like it.
- **Typing or speaking again** refines what you said before. Tap the line at the top to see
  everything you told the shop and take any of it back.

After two or three reactions the shop tells you what it noticed about your taste.

## Run it

```
cp .env.example .env      # put your OpenRouter key in it
python3 server.py         # http://127.0.0.1:7890
```

Python 3.9+ and nothing else: the server uses only the standard library. A session costs a
fraction of a cent (about $0.00015 per feed with the default model).

For presenting, a link can replay sentences on load:
`http://127.0.0.1:7890/#say=white and quiet, for the office|not over 120`

## What is real and what is not

- **The understanding is a real model call.** `server.py` sends the whole catalog, everything
  the visitor said, and their hearts and passes to a model on OpenRouter and gets back the feed:
  which shoes, in what order, and one sentence per shoe on why it is there for this person.
  Any language works. The `{ } what the model saw` button (wide screens) shows the exact
  request, the answer, the latency and the cost.
- **Plain code checks the model.** The model also reports the price ceiling it understood;
  the server then marks anything above it as "close, not exact" and moves it behind the real
  fits. Unknown or repeated shoes are dropped. If the model cannot be reached, the page falls
  back to simple word matching and says so.
- **The shop is fictional.** 38 made-up shoes from made-up brands in `catalog.json`.
- **The photos are generated.** Every image in `images/` was made by an image model from the
  shoe's description (`tools/make_images.py`). They are not photos of real products, and any
  resemblance to a real shoe is the model's doing.

## Files

| File | What it is |
|---|---|
| `index.html` | The whole interface, one file, no build step |
| `server.py` | Static files plus `POST /api/feed`; the prompt and the output check live here |
| `catalog.json` | The shoes: price, type, colours, what it looks like, what it is good for |
| `images/` | One generated photo per shoe |
| `tools/make_images.py` | Regenerates photos (all missing ones, or the ids you name); about $0.04 each, uses macOS `sips` |

## Settings (`.env`)

- `OPENROUTER_API_KEY` (required)
- `FEED_MODEL` (optional, default `openai/gpt-6-luna`). The model must support structured
  output. Reasoning is switched off in the request on purpose: with it on, the same answer
  takes about 5 seconds instead of 2.
- `IMAGE_MODEL` (optional, for `tools/make_images.py`, default `google/gemini-nano-banana-2.1`)

## Adding a shoe

Add an entry to `catalog.json` (the `look` and `bg` fields drive the photo), run
`python3 tools/make_images.py <id>`, look at the result, restart the server.
