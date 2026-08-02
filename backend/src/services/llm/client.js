const OLLAMA_DEFAULT = 'llama3.1:latest';

function summarize(ctx) {
  const openai = ctx?.llm?.openaiCompatible || ctx?.openaiCompatible;
  const baseUrl = openai?.baseUrl || process.env.LLM_BASE_URL || 'http://127.0.0.1:11434/v1';
  return {
    enabled: ctx?.llm?.enabled ?? (openai ? openai.baseUrl || openai.apiKey : baseUrl || process.env.LLM_API_KEY),
    baseUrl,
    apiKey: openai?.apiKey || process.env.LLM_API_KEY || 'ollama',
    model: ctx?.llm?.model || openai?.model || process.env.LLM_MODEL || OLLAMA_DEFAULT,
  };
}

/**
 * Completion client. The Ollama server exposes an OpenAI-compatible /v1 API,
 * so a single client serves both the default Ollama setup and any other
 * OpenAI-compatible endpoint (LM Studio, Groq chat, vLLM, ...). Provider
 * "agnosticism" is therefore achieved by swapping baseUrl/apiKey/model via
 * config instead of swapping code paths.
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
  const candidate = fenced ? fenced[1] : trimmed;
  const start = candidate.indexOf('{');
  const end = candidate.lastIndexOf('}');
  if (start === -1 || end === -1) throw new Error('No JSON object in LLM output');
  return JSON.parse(candidate.slice(start, end + 1));
}
