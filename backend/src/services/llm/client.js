const DEFAULT_GROQ = {
  baseUrl: 'https://api.groq.com/openai/v1',
  model: 'llama-3.3-70b-versatile',
};

const DEFAULT_OLLAMA = {
  baseUrl: 'http://127.0.0.1:11434/v1',
  model: 'llama3.1:latest',
  apiKey: 'ollama',
};

function summarize(ctx) {
  const openai = ctx?.llm?.openaiCompatible || ctx?.openaiCompatible;
  const provider = (ctx?.llm?.provider || process.env.LLM_PROVIDER || 'groq').toLowerCase();
  const explicitBase = openai?.baseUrl || process.env.LLM_BASE_URL;
  if (explicitBase === 'mock' || provider === 'mock') {
    return { enabled: true, baseUrl: 'mock', apiKey: 'mock', model: ctx?.llm?.model || openai?.model || process.env.LLM_MODEL || 'mock:llm' };
  }
  const fallback = provider === 'ollama' ? DEFAULT_OLLAMA : DEFAULT_GROQ;
  const baseUrl = explicitBase || fallback.baseUrl;
  const apiKey =
    openai?.apiKey ||
    process.env.LLM_API_KEY ||
    (provider === 'ollama' ? DEFAULT_OLLAMA.apiKey : process.env.GROQ_API_KEY || '');
  const model = ctx?.llm?.model || openai?.model || process.env.LLM_MODEL || fallback.model;
  return {
    enabled: ctx?.llm?.enabled ?? Boolean(openai ? openai.baseUrl || openai.apiKey : baseUrl || apiKey),
    baseUrl,
    apiKey,
    model,
  };
}

/**
 * Completion client. Defaults to Groq (hosted, fast, free tier) for all text
 * generation. Any OpenAI-compatible endpoint can be used instead by setting
 * LLM_BASE_URL/LLM_API_KEY/LLM_MODEL; local Ollama remains available as an
 * explicit opt-in via LLM_PROVIDER=ollama (proven unusable for synchronous
 * flows on low-end hardware — see docs/REPORT_v2.txt).
 *
 * baseUrl of "mock" returns a canned response (used in tests and demos).
 */
export function createLlmClient(ctx = {}) {
  const c = summarize(ctx);
  if (c.baseUrl === 'mock') {
    return new MockLlmClient(c);
  }
  return {
    model: c.model,
    async complete({ system, messages = [], temperature = 0.4, maxTokens = 1024 }) {
      const body = {
        model: c.model,
        temperature,
        max_tokens: maxTokens,
        messages: [
          ...(system ? [{ role: 'system', content: system }] : []),
          ...messages,
        ],
        stream: false,
      };
      const res = await fetch(`${c.baseUrl.replace(/\/$/, '')}/chat/completions`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${c.apiKey}`,
        },
        body: JSON.stringify(body),
      });
      if (!res.ok) {
        const text = await res.text().catch(() => '');
        throw new Error(`LLM HTTP ${res.status}: ${text.slice(0, 300)}`);
      }
      const data = await res.json();
      return {
        text: data.choices?.[0]?.message?.content ?? '',
        model: data.model || c.model,
        raw: data,
      };
    },
  };
}

class MockLlmClient {
  constructor(config) {
    this.model = config.model;
  }

  async complete({ system = '' } = {}) {
    if (system.includes('nutrition calculator')) {
      return {
        text: JSON.stringify({
          items: [
            {
              name: 'chicken breast, cooked',
              grams: 200,
              per100g: { calories: 165, protein: 31, carbs: 0, fat: 3.6 },
              macros: { calories: 330, protein: 62, carbs: 0, fat: 7 },
              calculation: '200g x 165 kcal/100g = 330 kcal',
            },
            {
              name: 'olive oil',
              grams: 14,
              per100g: { calories: 884, protein: 0, carbs: 0, fat: 100 },
              macros: { calories: 124, protein: 0, carbs: 0, fat: 14 },
              calculation: '14g x 884 kcal/100g = 124 kcal',
            },
            {
              name: 'white rice, cooked',
              grams: 180,
              per100g: { calories: 130, protein: 2.7, carbs: 28, fat: 0.3 },
              macros: { calories: 234, protein: 5, carbs: 50, fat: 1 },
              calculation: '180g x 130 kcal/100g = 234 kcal',
            },
          ],
          totals: { calories: 688, protein: 67, carbs: 50, fat: 22 },
          unknownItems: [],
        }),
        model: 'mock:llm',
        raw: { mock: true },
      };
    }
    return {
      text: 'Mock overview: good session. Keep protein intake high on rest days and your squat depth consistent.',
      model: 'mock:llm',
      raw: { mock: true },
    };
  }
}

/** Parse a JSON payload from an LLM that may wrap it in markdown fences/text. */
export function parseJsonLlm(text) {
  const trimmed = String(text).trim();
  const fenced = trimmed.match(/```(?:json)?\s*([\s\S]*?)```/i);
  let candidate = (fenced ? fenced[1] : trimmed).trim();
  const start = candidate.indexOf('{');
  if (start === -1) throw new Error('No JSON object in LLM output');
  candidate = candidate.slice(start);

  // Prefer the FIRST complete top-level JSON object, so trailing prose after
  // the object (some hosted models append explanations) doesn't break parsing.
  let depth = 0;
  let inString = false;
  let escaped = false;
  for (let i = 0; i < candidate.length; i++) {
    const ch = candidate[i];
    if (inString) {
      if (escaped) escaped = false;
      else if (ch === '\\') escaped = true;
      else if (ch === '"') inString = false;
      continue;
    }
    if (ch === '"') inString = true;
    else if (ch === '{') depth++;
    else if (ch === '}') {
      depth--;
      if (depth === 0) {
        try {
          return JSON.parse(candidate.slice(0, i + 1));
        } catch {
          break;
        }
      }
    }
  }

  const end = candidate.lastIndexOf('}');
  if (end === -1) throw new Error('No JSON object in LLM output');
  return JSON.parse(candidate.slice(0, end + 1));
}
