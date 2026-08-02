import { parseJsonLlm } from '../llm/client.js';

/**
 * Vision provider factory.
 *
 * Choice documented in /docs/decisions.md: Gemini is the default for vision
 * because the 18-photo real eval showed it clearly more accurate than Groq's
 * qwen vision model (mean calorie error 73% vs 96%, ~13x faster) — see
 * docs/REPORT_v3.txt. Note the 2.x flash models are unavailable to new free
 * accounts (404) and gemini-3.5-flash is capped at 20 req/day on free tier;
 * gemini-3.1-flash-lite is the recommended default. Groq is supported as an
 * alternative (OpenAI-compatible chat endpoint) via VISION_PROVIDER=groq.
 */
export const CONFIDENCE_LEVELS = ['confident', 'uncertain_portion', 'uncertain_dish'];

/** Normalize a model-reported confidence object; defaults to "confident". */
export function normalizeConfidence(json) {
  const c = json?.confidence;
  if (c && typeof c === 'object' && CONFIDENCE_LEVELS.includes(c.level)) {
    return { level: c.level, reason: String(c.reason ?? '') };
  }
  return { level: 'confident', reason: '' };
}

export function createVisionClient(ctx = {}) {
  const provider = (ctx?.vision?.provider || process.env.VISION_PROVIDER || 'gemini').toLowerCase();
  if (provider === 'gemini') {
    return new GeminiVisionClient(ctx);
  }
  if (provider === 'groq') {
    return new GroqVisionClient(ctx);
  }
  if (provider === 'mock') {
    return new MockVisionClient();
  }
  throw new Error(`Unknown vision provider: ${provider}`);
}

class MockVisionClient {
  constructor() {
    this.name = 'mock:vision';
  }

  async estimateMeal() {
    return {
      json: {
        items: [
          { name: 'grilled chicken breast', calories: 250, protein: 35, carbs: 0, fat: 8 },
          { name: 'brown rice', calories: 220, protein: 5, carbs: 45, fat: 2 },
          { name: 'broccoli', calories: 30, protein: 2, carbs: 6, fat: 0 },
        ],
        totals: { calories: 500, protein: 42, carbs: 51, fat: 10 },
        confidence: { level: 'confident', reason: '' },
      },
      model: this.name,
      raw: { mock: true },
    };
  }
}

class GeminiVisionClient {
  constructor(ctx) {
    this.apiKey = ctx?.vision?.apiKey || process.env.GEMINI_API_KEY;
    this.model = ctx?.vision?.model || process.env.GEMINI_VISION_MODEL || 'gemini-3.1-flash-lite';
    this.name = `gemini:${this.model}`;
  }

  async estimateMeal({ imageBase64, mimeType = 'image/jpeg' }) {
    if (!this.apiKey) throw new Error('GEMINI_API_KEY not configured');
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${this.model}:generateContent`;
    const body = {
      contents: [
        {
          role: 'user',
          parts: [
            {
              inline_data: { mime_type: mimeType, data: imageBase64 },
            },
            { text: MEAL_PROMPT },
          ],
        },
      ],
      generationConfig: { temperature: 0.2, responseMimeType: 'application/json' },
    };
    const res = await fetch(`${url}?key=${encodeURIComponent(this.apiKey)}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    if (!res.ok) {
      const text = await res.text().catch(() => '');
      throw new Error(`Gemini HTTP ${res.status}: ${text.slice(0, 300)}`);
    }
    const data = await res.json();
    const text = data?.candidates?.[0]?.content?.parts?.map((p) => p.text || '').join('') || '';
    return { json: parseJsonLlm(text), model: this.name, raw: data };
  }
}

class GroqVisionClient {
  constructor(ctx) {
    this.apiKey = ctx?.vision?.apiKey || process.env.GROQ_API_KEY;
    this.model = ctx?.vision?.model || process.env.GROQ_VISION_MODEL || 'qwen/qwen3.6-27b';
    this.name = `groq:${this.model}`;
  }

  async estimateMeal({ imageBase64, mimeType = 'image/jpeg' }) {
    if (!this.apiKey) throw new Error('GROQ_API_KEY not configured');
    const body = {
      model: this.model,
      temperature: 0.2,
      max_tokens: 2048,
      ...(this.model.includes('qwen') ? { reasoning_effort: 'none' } : {}),
      messages: [
        {
          role: 'user',
          content: [
            { type: 'text', text: MEAL_PROMPT },
            {
              type: 'image_url',
              image_url: { url: `data:${mimeType};base64,${imageBase64}` },
            },
          ],
        },
      ],
    };
    const res = await fetch('https://api.groq.com/openai/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${this.apiKey}`,
      },
      body: JSON.stringify(body),
    });
    if (!res.ok) {
      const text = await res.text().catch(() => '');
      throw new Error(`Groq HTTP ${res.status}: ${text.slice(0, 300)}`);
    }
    const data = await res.json();
    return {
      json: parseJsonLlm(data?.choices?.[0]?.message?.content || ''),
      model: data?.model || this.model,
      raw: data,
    };
  }
}

export const MEAL_PROMPT = `You are a nutritionist analyzing a photo of a meal.
Estimate the food items and macros as accurately as possible.

PORTION SIZE (most important — the camera cannot measure absolute scale):
- Use any visible reference object for scale if present: a hand, a fork/spoon,
  a coin, a standard can or bottle. Estimate portion sizes against it.
- If no reference object is visible, estimate the plate/bowl size relative to
  typical dinnerware: a dinner plate is about 25-27 cm, a cereal bowl about
  250-350 ml.
- Do NOT assume a large, generous portion by default. A photo showing a whole
  dish does not mean the whole dish is one serving — decide whether it looks
  like a single portion or a shared/family-style serving and size accordingly.
- Common failure modes to avoid:
  * A whole pizza or shared platter counted as one serving (it usually is not).
  * Deep bowls make portions look bigger than they are; be conservative for
    curry/bowl dishes, which are routinely overestimated by 30-100%.
  * Clearly single-serving items (a slice of toast, a bowl of cereal, a plated
    salad) are usually estimated well — keep those at a normal single-portion
    size rather than inflating them.

Respond ONLY with JSON in exactly this shape:

{
  "items": [
    {"name": "e.g. grilled chicken breast", "calories": 250, "protein": 35, "carbs": 0, "fat": 8}
  ],
  "totals": {"calories": 650, "protein": 55, "carbs": 40, "fat": 20},
  "confidence": {
    "level": "confident" | "uncertain_portion" | "uncertain_dish",
    "reason": "short phrase explaining the ambiguity, or empty string"
  }
}

confidence.level meanings:
- "confident": both the dish and the portion are clear (obvious single-serving
  plate with reference/scale cue).
- "uncertain_portion": portion size is hard to judge — deep bowl, shared dish,
  family-style serving, or no reference object and ambiguous scale. Choose this
  whenever you are not sure about the amount; over-flagging is fine.
- "uncertain_dish": you cannot tell what the dish actually is.

Rules:
- items is an array; give your best guess at each food item with its portion.
- totals MUST equal the sum of items.
- If the photo is not food, respond with items: [] and totals all 0 and
  confidence.level "uncertain_dish".
- Use whole numbers only. Do not include any text outside the JSON.`;
