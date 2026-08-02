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
Estimate the food items and macros as accurately as possible. Reason about portion
sizes from the photo. Respond ONLY with JSON in exactly this shape:

{
  "items": [
    {"name": "e.g. grilled chicken breast", "calories": 250, "protein": 35, "carbs": 0, "fat": 8}
  ],
  "totals": {"calories": 650, "protein": 55, "carbs": 40, "fat": 20}
}

Rules:
- items is an array; give your best guess at each food item with its portion.
- totals MUST equal the sum of items.
- If the photo is not food, respond with items: [] and totals all 0.
- Use whole numbers only. Do not include any text outside the JSON.`;
