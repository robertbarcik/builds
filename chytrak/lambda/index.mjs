// Chytrák: one Lambda behind a function URL (RESPONSE_STREAM).
// Serves the single-page frontend and proxies chat to OpenRouter as a small SSE stream.
// No dependencies; `awslambda` is a global of the managed Node.js runtime.
import { readFileSync } from 'node:fs';
import { createHash, timingSafeEqual } from 'node:crypto';

const HTML = readFileSync(new URL('./index.html', import.meta.url));

const KEY = process.env.OPENROUTER_API_KEY || '';
const ACCESS_CODE = process.env.ACCESS_CODE || '';
const BUDGET_USD = Number(process.env.BUDGET_USD || '8');
const USAGE_BASELINE = Number(process.env.USAGE_BASELINE || '0');

// The model list lives here; the frontend reads it from /api/status.
// `off` says how a model accepts "no reasoning" (checked against OpenRouter 2026-11-25):
// effort 'none', leaving the parameter out (reasoning is mandatory but adaptive), or null
// when the model always reasons (then the lowest setting is `low`).
const MODELS = [
  { id: 'openai/gpt-6-luna', name: 'Rýchly', vendor: 'GPT-6 Luna', note: 'Krátke otázky, bežná agenda', off: 'none' },
  { id: 'anthropic/claude-haiku-5.5', name: 'Svižný', vendor: 'Claude Haiku 5.5', note: 'Texty, zhrnutia, preklady', off: 'none' },
  { id: 'mistralai/mistral-large-4-0', name: 'Európsky', vendor: 'Mistral Large 4', note: 'Model európskeho dodávateľa, rozmýšľa vždy', off: null },
  { id: 'anthropic/claude-sonnet-5.5', name: 'Dôkladný', vendor: 'Claude Sonnet 5.5', note: 'Zložité úlohy a dlhé dokumenty', off: 'omit' },
];
const EFFORTS = ['off', 'low', 'medium', 'high'];

const LIMITS = { docChars: 120000, msgChars: 80000, messages: 40, bodyBytes: 900000 };

const SYSTEM_PROMPT = `Si Chytrák, AI asistent pre zamestnancov štátnej správy. Bežíš ako ukážkové demo vo fiktívnom švédskom úrade.

Pravidlá:
- Odpovedaj po slovensky. Ak používateľ píše iným jazykom, odpovedz v jeho jazyku.
- Píš vecne, zrozumiteľne a spisovne, ako skúsený kolega z úradu. Žiadne zbytočné úvody.
- Pri dlhších odpovediach používaj nadpisy, odrážky alebo tabuľky v Markdowne.
- Ak sú priložené dokumenty, vychádzaj z nich a uveď, z ktorého dokumentu informácia pochádza. Čo v dokumentoch nie je, to nevymýšľaj a povedz to.
- Ak si nie si istý, povedz to. Pri právnych otázkach pripomeň, že odpoveď nie je záväzné stanovisko a treba ju overiť v platnom predpise.
- Si umelá inteligencia a nikdy to nezapieraj.
- Dnešný dátum: ${new Date().toISOString().slice(0, 10)}.`;

function codeOk(given) {
  if (!ACCESS_CODE || typeof given !== 'string') return false;
  const a = createHash('sha256').update(given.trim()).digest();
  const b = createHash('sha256').update(ACCESS_CODE).digest();
  return timingSafeEqual(a, b);
}

// Spend guard: OpenRouter reports the key's lifetime usage; we compare against the value
// recorded at first deploy. Stateless, so it survives cold starts and parallel instances.
let budgetCache = { at: 0, spent: null };
async function spentUsd() {
  if (budgetCache.spent !== null && Date.now() - budgetCache.at < 20000) return budgetCache.spent;
  const r = await fetch('https://openrouter.ai/api/v1/key', { headers: { Authorization: `Bearer ${KEY}` } });
  if (!r.ok) throw new Error(`key check ${r.status}`);
  const usage = Number((await r.json())?.data?.usage);
  if (!Number.isFinite(usage)) throw new Error('key check: no usage');
  budgetCache = { at: Date.now(), spent: Math.max(0, usage - USAGE_BASELINE) };
  return budgetCache.spent;
}

function open(responseStream, statusCode, headers) {
  return awslambda.HttpResponseStream.from(responseStream, {
    statusCode,
    headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...headers },
  });
}
function sendJson(responseStream, statusCode, obj) {
  const s = open(responseStream, statusCode, { 'Content-Type': 'application/json; charset=utf-8' });
  s.write(JSON.stringify(obj));
  s.end();
}

function buildMessages(body) {
  const out = [{ role: 'system', content: SYSTEM_PROMPT }];

  let docBudget = LIMITS.docChars;
  const parts = [];
  for (const d of Array.isArray(body.docs) ? body.docs.slice(0, 10) : []) {
    if (!d || typeof d.text !== 'string' || docBudget <= 0) continue;
    const text = d.text.slice(0, docBudget);
    docBudget -= text.length;
    const name = String(d.name || 'dokument').replace(/[<>"]/g, '').slice(0, 120);
    parts.push(`<dokument nazov="${name}">\n${text}\n</dokument>`);
  }
  if (parts.length) {
    out.push({ role: 'system', content: `Priložené dokumenty používateľa:\n\n${parts.join('\n\n')}` });
  }

  const msgs = (Array.isArray(body.messages) ? body.messages : [])
    .filter((m) => m && (m.role === 'user' || m.role === 'assistant') && typeof m.content === 'string' && m.content.trim())
    .slice(-LIMITS.messages);
  // Keep the newest messages that fit the character budget.
  let budget = LIMITS.msgChars;
  const kept = [];
  for (let i = msgs.length - 1; i >= 0; i--) {
    const c = msgs[i].content.slice(0, budget);
    if (!c) break;
    budget -= c.length;
    kept.unshift({ role: msgs[i].role, content: c });
  }
  while (kept.length && kept[0].role !== 'user') kept.shift();
  if (!kept.length || kept[kept.length - 1].role !== 'user') return null;
  return out.concat(kept);
}

async function chat(body, responseStream) {
  const model = MODELS.find((m) => m.id === body.model);
  if (!model) return sendJson(responseStream, 400, { error: 'Neznámy model.' });
  let effort = EFFORTS.includes(body.effort) ? body.effort : 'off';
  if (effort === 'off' && model.off === null) effort = 'low';
  const messages = buildMessages(body);
  if (!messages) return sendJson(responseStream, 400, { error: 'Chýba správa.' });

  let spent;
  try {
    spent = await spentUsd();
  } catch (e) {
    console.error(e);
    return sendJson(responseStream, 503, { error: 'Nepodarilo sa overiť rozpočet dema. Skúste to o chvíľu.' });
  }
  if (spent >= BUDGET_USD) {
    return sendJson(responseStream, 402, { error: 'Rozpočet tohto dema je vyčerpaný. Ďakujeme za vyskúšanie.' });
  }

  const payload = {
    model: model.id,
    messages,
    stream: true,
    max_tokens: effort === 'off' ? 4000 : 8000,
    usage: { include: true },
  };
  if (effort !== 'off') payload.reasoning = { effort };
  else if (model.off === 'none') payload.reasoning = { effort: 'none' };

  const upstream = await fetch('https://openrouter.ai/api/v1/chat/completions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${KEY}`,
      'Content-Type': 'application/json',
      'X-Title': 'Chytrak demo',
    },
    body: JSON.stringify(payload),
  });

  if (!upstream.ok || !upstream.body) {
    const detail = (await upstream.text().catch(() => '')).slice(0, 500);
    console.error('upstream', upstream.status, detail);
    return sendJson(responseStream, 502, { error: `Model neodpovedal (chyba ${upstream.status}). Skúste iný model.` });
  }

  const out = open(responseStream, 200, { 'Content-Type': 'text/event-stream; charset=utf-8' });
  const emit = (obj) => out.write(`data: ${JSON.stringify(obj)}\n\n`);
  emit({ t: 'start', model: model.id });

  const decoder = new TextDecoder();
  let buf = '';
  try {
    for await (const chunk of upstream.body) {
      buf += decoder.decode(chunk, { stream: true });
      let nl;
      while ((nl = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, nl).trim();
        buf = buf.slice(nl + 1);
        if (!line.startsWith('data:')) continue;
        const data = line.slice(5).trim();
        if (!data || data === '[DONE]') continue;
        let j;
        try { j = JSON.parse(data); } catch { continue; }
        if (j.error) { emit({ t: 'error', d: String(j.error.message || 'Chyba modelu.').slice(0, 300) }); continue; }
        const delta = j.choices?.[0]?.delta;
        if (delta?.reasoning) emit({ t: 'r', d: delta.reasoning });
        if (delta?.content) emit({ t: 'c', d: delta.content });
        const fin = j.choices?.[0]?.finish_reason;
        if (fin === 'length') emit({ t: 'cut' });
        if (j.usage) {
          emit({
            t: 'usage',
            in: j.usage.prompt_tokens,
            out: j.usage.completion_tokens,
            think: j.usage.completion_tokens_details?.reasoning_tokens || 0,
            cost: j.usage.cost,
          });
          budgetCache.at = 0;
        }
      }
    }
  } catch (e) {
    console.error(e);
    emit({ t: 'error', d: 'Spojenie s modelom sa prerušilo.' });
  }
  emit({ t: 'done' });
  out.end();
}

export const handler = awslambda.streamifyResponse(async (event, responseStream) => {
  const method = event.requestContext?.http?.method || 'GET';
  const path = event.rawPath || '/';
  try {
    if (method === 'GET' && (path === '/' || path === '/index.html')) {
      const s = open(responseStream, 200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Referrer-Policy': 'no-referrer',
        'X-Frame-Options': 'DENY',
      });
      s.write(HTML);
      return s.end();
    }
    if (method === 'GET' && path === '/robots.txt') {
      const s = open(responseStream, 200, { 'Content-Type': 'text/plain' });
      s.write('User-agent: *\nDisallow: /\n');
      return s.end();
    }
    if (method !== 'POST' || !path.startsWith('/api/')) {
      return sendJson(responseStream, 404, { error: 'Nenájdené.' });
    }
    if (!codeOk(event.headers?.['x-access-code'])) {
      return sendJson(responseStream, 401, { error: 'Nesprávny prístupový kód.' });
    }

    if (path === '/api/status') {
      let spent = null;
      try { spent = await spentUsd(); } catch (e) { console.error(e); }
      return sendJson(responseStream, 200, {
        models: MODELS,
        efforts: EFFORTS,
        limits: { docChars: LIMITS.docChars },
        budget: { spent, limit: BUDGET_USD },
      });
    }

    if (path === '/api/chat') {
      const raw = event.isBase64Encoded ? Buffer.from(event.body || '', 'base64').toString('utf8') : event.body || '';
      if (raw.length > LIMITS.bodyBytes) return sendJson(responseStream, 413, { error: 'Správa s dokumentmi je príliš veľká.' });
      let body;
      try { body = JSON.parse(raw); } catch { return sendJson(responseStream, 400, { error: 'Neplatná požiadavka.' }); }
      return await chat(body, responseStream);
    }

    return sendJson(responseStream, 404, { error: 'Nenájdené.' });
  } catch (e) {
    console.error(e);
    try { sendJson(responseStream, 500, { error: 'Vnútorná chyba.' }); } catch { responseStream.end(); }
  }
});
