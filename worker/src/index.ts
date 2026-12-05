// Wordplay word server: a Cloudflare Worker that
//   - writes a new word pack with Claude the first time the app asks for a level, then caches it in KV
//   - does the same for grammar questions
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
type GrammarEntry = { topic: string; kind: "blank" | "pick"; prompt: string; answer: string; wrong: string[]; why: string };
type GrammarPack = { level: number; items: GrammarEntry[] };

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

const GRAMMAR_SIZE = 30;
const GRAMMAR_MIN = 12;

const GRAMMAR_SCHEMA = {
  type: "object",
  properties: {
    items: {
      type: "array",
      items: {
        type: "object",
        properties: {
          topic: { type: "string" },
          kind: { type: "string", enum: ["blank", "pick"] },
          prompt: { type: "string" },
          answer: { type: "string" },
          wrong: { type: "array", items: { type: "string" } },
          why: { type: "string" },
        },
        required: ["topic", "kind", "prompt", "answer", "wrong", "why"],
        additionalProperties: false,
      },
    },
  },
  required: ["items"],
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

      if (url.pathname === "/grammar" && req.method === "POST") {
        const body = (await req.json()) as { level?: unknown; known?: unknown };
        const level = body.level;
        if (typeof level !== "number" || !Number.isInteger(level) || level < 1 || level > 500) {
          return json({ error: "level must be a whole number from 1 to 500" }, 400);
        }
        const known = Array.isArray(body.known)
          ? body.known.filter((x): x is string => typeof x === "string").slice(0, 5_000)
          : [];
        return json(await getGrammarPack(env, level, known));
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

// ---------- Grammar ----------

async function getGrammarPack(env: Env, level: number, known: string[]): Promise<GrammarPack> {
  const cached = await env.WORDPLAY.get<GrammarPack>(`grammar:${level}`, "json");
  if (cached) return cached;

  const index = (await env.WORDPLAY.get<string[]>("grammar-index", "json")) ?? [];
  const seen = [...new Set([...index, ...known])];
  const items = await generateGrammar(env, level, seen);

  const pack: GrammarPack = { level, items };
  await env.WORDPLAY.put(`grammar:${level}`, JSON.stringify(pack));
  await env.WORDPLAY.put("grammar-index", JSON.stringify([...new Set([...index, ...items.map(correctSentence)])]));
  return pack;
}

function grammarFocus(level: number): string {
  if (level <= 5) {
    return "advanced points that trip up careful writers: agreement with tricky subjects (collective nouns in American English, 'the number of', inverted sentences), pronoun case in compound phrases and after 'than', reflexive pronouns used wrongly, verb forms (sneaked/snuck avoided; past participles like 'had gone', 'had swum'), comma rules around introductory and nonessential phrases, apostrophes in joint and separate possession, hyphenating compound adjectives before a noun, and commonly confused words (complement/compliment, discreet/discrete, stationary/stationery, elicit/illicit, appraise/apprise)";
  }
  if (level <= 8) {
    return "polished writing: reported speech and sequence of tenses, mixed conditionals, subjunctive in formal requests, ambiguous pronoun reference, faulty comparisons ('like that of'), mixed constructions ('the reason is because'), correlative conjunctions in parallel, restrictive and nonrestrictive clauses, colons, semicolons and dashes, and confused pairs used by educated writers (disinterested/uninterested, flout/flaunt, eminent/imminent, censor/censure)";
  }
  return "expert-level editing: subtle dangling and squinting modifiers, faulty parallelism in long sentences, agreement across long interrupting phrases, logical comparisons, precise word choice between near-synonyms with different meanings, and punctuation of complex sentences";
}

async function generateGrammar(env: Env, level: number, seen: string[]): Promise<GrammarEntry[]> {
  const client = new Anthropic({ apiKey: env.ANTHROPIC_API_KEY });
  const prompt = `You're writing level ${level} of a grammar course in a phone game. The player has finished three built-in levels: core rules (articles, tenses, its/it's), common mix-ups (affect/effect, who/whom, comma splices, apostrophes) and writing polish (dangling modifiers, parallel structure, subjunctive, which/that, colons and semicolons).

Write ${GRAMMAR_SIZE + 8} multiple-choice questions focused on ${grammarFocus(level)}.

Each question is one of two kinds:
- "blank": "prompt" is one natural sentence containing exactly one "___" (three underscores). "answer" fills it correctly; "wrong" holds 1 to 3 plausible wrong fills.
- "pick": "prompt" is exactly "Which sentence is correct?". "answer" is the correct sentence; "wrong" holds 1 or 2 versions with one error each.

Rules:
- Only test rules that major style guides (Chicago, AP, Merriam-Webster usage notes) agree on. Never test contested points: singular "they", split infinitives, ending a sentence with a preposition, "data is", "different than", "hopefully", serial commas, or starting a sentence with "and" or "but".
- Exactly one option may be correct. No trick questions, and no answer that is correct in British but wrong in American English.
- "topic": a short title-case name for the rule, such as "Pronoun case" or "Hyphenated adjectives". Reuse a topic name for questions on the same rule.
- "why": one or two plain sentences (under 200 characters) explaining the rule, with a quick test the player can use next time when there is one.
- Keep sentences under 20 words, about everyday life and work.
- Don't test any of these sentences again, which the player already has:
${seen.slice(-400).join("\n")}`;

  const response = await client.beta.messages.create({
    model: "claude-opus-5-5",
    max_tokens: 16000,
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    output_config: { effort: "medium", format: { type: "json_schema", schema: GRAMMAR_SCHEMA } },
    messages: [{ role: "user", content: prompt }],
  });

  if (response.stop_reason === "refusal") throw new Error("the question generator declined this request");
  if (response.stop_reason === "max_tokens") throw new Error("the question generator ran out of room; try again");

  const text = response.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("");
  const parsed = JSON.parse(text) as { items?: Partial<GrammarEntry>[] };

  const seenSentences = new Set(seen.map((x) => x.toLowerCase()));
  const out: GrammarEntry[] = [];
  for (const item of parsed.items ?? []) {
    const kind = item.kind === "blank" || item.kind === "pick" ? item.kind : null;
    const topic = typeof item.topic === "string" ? item.topic.trim() : "";
    const p = typeof item.prompt === "string" ? item.prompt.trim() : "";
    const answer = typeof item.answer === "string" ? item.answer.trim() : "";
    const why = typeof item.why === "string" ? item.why.trim() : "";
    const wrong = Array.isArray(item.wrong)
      ? [...new Set(item.wrong.filter((x): x is string => typeof x === "string").map((x) => x.trim()).filter(Boolean))]
          .filter((x) => x !== answer)
          .slice(0, 3)
      : [];
    if (!kind || !topic || !p || !answer || !why || wrong.length === 0) continue;
    if (kind === "blank" && p.split("___").length !== 2) continue;
    const entry: GrammarEntry = { topic, kind, prompt: p, answer, wrong, why };
    const key = correctSentence(entry).toLowerCase();
    if (seenSentences.has(key)) continue;
    seenSentences.add(key);
    out.push(entry);
    if (out.length >= GRAMMAR_SIZE) break;
  }
  if (out.length < GRAMMAR_MIN) throw new Error(`only got ${out.length} usable questions; try again`);
  return out;
}

/** The finished, correct sentence a question teaches; used to avoid repeats. */
function correctSentence(e: GrammarEntry): string {
  return e.kind === "blank" ? e.prompt.replace("___", e.answer) : e.answer;
}
