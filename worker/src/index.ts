// Wordplay word server: a Cloudflare Worker that
//   - writes a new word pack with Claude the first time the app asks for a level, then caches it in KV
//   - stores the app's progress so it survives reinstalls
// Every request except GET / needs `Authorization: Bearer <APP_TOKEN>`.

import Anthropic from "@anthropic-ai/sdk";

export interface Env {
  WORDPLAY: KVNamespace;
  APP_TOKEN: string;
  ANTHROPIC_API_KEY: string;
}

type PackWord = { w: string; d: string; s: string[] };
type Pack = { level: number; words: PackWord[] };

const PACK_SIZE = 30;
const MIN_WORDS = 15;

const PACK_SCHEMA = {
  type: "object",
  properties: {
    words: {
      type: "array",
      items: {
        type: "object",
        properties: {
          w: { type: "string" },
          d: { type: "string" },
          s: { type: "array", items: { type: "string" } },
        },
        required: ["w", "d", "s"],
        additionalProperties: false,
      },
    },
  },
  required: ["words"],
  additionalProperties: false,
} as const;

const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json" } });

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (url.pathname === "/" && req.method === "GET") return json({ ok: true, service: "wordplay" });
    if (!authorized(req, env)) return json({ error: "unauthorized" }, 401);

    try {
      if (url.pathname === "/progress" && req.method === "GET") {
        const saved = await env.WORDPLAY.get("progress");
        return new Response(saved ?? "null", { headers: { "content-type": "application/json" } });
      }

      if (url.pathname === "/progress" && req.method === "PUT") {
        const body = await req.text();
        if (body.length > 2_000_000) return json({ error: "progress is too large" }, 413);
        const parsed: unknown = JSON.parse(body);
        if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return json({ error: "progress must be an object" }, 400);
        await env.WORDPLAY.put("progress", body);
        return json({ ok: true });
      }

      if (url.pathname === "/pack" && req.method === "POST") {
        const body = (await req.json()) as { level?: unknown; known?: unknown };
        const level = body.level;
        if (typeof level !== "number" || !Number.isInteger(level) || level < 1 || level > 500) {
          return json({ error: "level must be a whole number from 1 to 500" }, 400);
        }
        const known = Array.isArray(body.known)
          ? body.known.filter((x): x is string => typeof x === "string").slice(0, 20_000)
          : [];
        return json(await getPack(env, level, known));
      }

      return json({ error: "not found" }, 404);
    } catch (err) {
      console.error(err);
      if (err instanceof SyntaxError) return json({ error: "request body is not valid JSON" }, 400);
      if (err instanceof Anthropic.AuthenticationError) return json({ error: "the Worker's ANTHROPIC_API_KEY was rejected" }, 502);
      if (err instanceof Anthropic.RateLimitError) return json({ error: "word generator is rate limited; try again shortly" }, 503);
      if (err instanceof Anthropic.APIError) return json({ error: `word generator error ${err.status ?? ""}`.trim() }, 502);
      return json({ error: err instanceof Error ? err.message : "server error" }, 500);
    }
  },
} satisfies ExportedHandler<Env>;

function authorized(req: Request, env: Env): boolean {
  if (!env.APP_TOKEN) return false;
  const got = req.headers.get("authorization") ?? "";
  const want = `Bearer ${env.APP_TOKEN}`;
  if (got.length !== want.length) return false;
  let diff = 0;
  for (let i = 0; i < want.length; i++) diff |= got.charCodeAt(i) ^ want.charCodeAt(i);
  return diff === 0;
}

async function getPack(env: Env, level: number, known: string[]): Promise<Pack> {
  const cached = await env.WORDPLAY.get<Pack>(`pack:${level}`, "json");
  if (cached) return cached;

  const index = (await env.WORDPLAY.get<string[]>("index", "json")) ?? [];
  const exclude = new Set([...index, ...known].map((w) => w.toLowerCase()));
  const words = await generateWords(env, level, exclude);

  const pack: Pack = { level, words };
  await env.WORDPLAY.put(`pack:${level}`, JSON.stringify(pack));
  await env.WORDPLAY.put("index", JSON.stringify([...new Set([...index, ...words.map((w) => w.w)])]));
  return pack;
}

function difficulty(level: number): string {
  if (level <= 4) return "advanced vocabulary a strong adult reader half-knows (GRE level), a step past words like 'ubiquitous' and 'obsequious'";
  if (level <= 7) return "harder GRE and literary vocabulary that appears in quality journalism and novels";
  if (level <= 10) return "rare, precise words from serious literature and academic writing";
  return "very rare but genuine English words a word lover would enjoy learning; no archaic spellings, slang, or narrow technical jargon";
}

async function generateWords(env: Env, level: number, exclude: Set<string>): Promise<PackWord[]> {
  const client = new Anthropic({ apiKey: env.ANTHROPIC_API_KEY });
  const prompt = `You're writing level ${level} of a vocabulary game played on a phone. The player has mastered the earlier levels and wants to keep growing their vocabulary.

Give ${PACK_SIZE + 10} English words at this difficulty: ${difficulty(level)}.

For each word:
- "w": the word itself: one word, lowercase letters a-z only (no hyphens, spaces or accents), 3 to 14 letters, found in standard dictionaries.
- "d": a short, plain definition under 90 characters that doesn't use the word or an obvious form of it.
- "s": two common synonyms or near-synonyms the player is likely to already know.

Mix nouns, verbs and adjectives. Don't include any of these words, which the player already has:
${[...exclude].sort().join(", ")}`;

  const response = await client.beta.messages.create({
    model: "claude-opus-5-5",
    max_tokens: 16000,
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    output_config: { effort: "low", format: { type: "json_schema", schema: PACK_SCHEMA } },
    messages: [{ role: "user", content: prompt }],
  });

  if (response.stop_reason === "refusal") throw new Error("the word generator declined this request");
  if (response.stop_reason === "max_tokens") throw new Error("the word generator ran out of room; try again");

  const text = response.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("");
  const parsed = JSON.parse(text) as { words?: Partial<PackWord>[] };

  const seen = new Set(exclude);
  const out: PackWord[] = [];
  for (const item of parsed.words ?? []) {
    const w = typeof item.w === "string" ? item.w.trim().toLowerCase() : "";
    const d = typeof item.d === "string" ? item.d.trim() : "";
    const s = Array.isArray(item.s)
      ? item.s.filter((x): x is string => typeof x === "string").map((x) => x.trim()).filter(Boolean).slice(0, 2)
      : [];
    if (!/^[a-z]{3,14}$/.test(w) || seen.has(w) || !d || s.length === 0) continue;
    seen.add(w);
    out.push({ w, d, s });
    if (out.length >= PACK_SIZE) break;
  }
  if (out.length < MIN_WORDS) throw new Error(`only got ${out.length} usable words; try again`);
  return out;
}
