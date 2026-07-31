import { AIOverview } from '../models/AIOverview.js';
import { User } from '../models/User.js';
import {
  getDailyLogPopulated,
  getWeekLogsPopulated,
  startOfDay,
  startOfWeek,
} from './dailyLogService.js';
import { createLlmClient, parseJsonLlm } from './llm/client.js';
import {
  DIET_SYSTEM,
  WORKOUT_SYSTEM,
  FORM_SYSTEM,
  COMBINED_SYSTEM,
  buildDietPrompt,
  buildWorkoutPrompt,
  buildFormPrompt,
  buildCombinedPrompt,
} from './prompts.js';

const SCOPE_CONFIG = {
  macro: { system: DIET_SYSTEM, prompt: buildDietPrompt },
  workout: { system: WORKOUT_SYSTEM, prompt: buildWorkoutPrompt },
  form: { system: FORM_SYSTEM, prompt: buildFormPrompt },
  combined: { system: COMBINED_SYSTEM, prompt: buildCombinedPrompt },
};

/**
 * Generate an AI overview for a user/period/scope. Cached per (user, type,
 * scope, date) — regenerate by passing { force: true }.
 */
export async function generateOverview(userId, { type = 'daily', scope = 'combined', force = false, ctx = {} } = {}) {
  const user = await User.findById(userId);
  if (!user) throw new Error('User not found');

  const anchor = type === 'weekly' ? startOfWeek(new Date()) : startOfDay(new Date());

  if (!force) {
    const existing = await AIOverview.findOne({ userId, type, scope, date: anchor });
    if (existing) return existing;
  }

  const cfg = SCOPE_CONFIG[scope];
  if (!cfg) throw new Error(`Unknown overview scope: ${scope}`);

  let entries = [];
  let sessions = [];
  let forms = [];
  if (type === 'daily') {
    const log = await getDailyLogPopulated(userId, anchor);
    entries = log?.macroEntries || [];
    sessions = log?.workoutSession ? [log.workoutSession] : [];
    forms = log?.formSessions || [];
  } else {
    const logs = await getWeekLogsPopulated(userId, anchor);
    entries = logs.flatMap((l) => l.macroEntries || []);
    sessions = logs.map((l) => l.workoutSession).filter(Boolean);
    forms = logs.flatMap((l) => l.formSessions || []);
  }

  const llm = createLlmClient(ctx);
  const prompt =
    scope === 'combined'
      ? buildCombinedPrompt({ goals: user.macroGoals, entries, sessions, forms })
      : scope === 'macro'
        ? cfg.prompt({ goals: user.macroGoals, entries })
        : scope === 'workout'
          ? cfg.prompt({ sessions })
          : cfg.prompt({ forms });

  const result = await llm.complete({ system: cfg.system, messages: [{ role: 'user', content: prompt }] });

  const overview = await AIOverview.findOneAndUpdate(
    { userId, type, scope, date: anchor },
    {
      userId,
      type,
      scope,
      date: anchor,
      generatedText: result.text,
      generatedAt: new Date(),
      model: result.model,
    },
    { new: true, upsert: true }
  );
  return overview;
}

export { parseJsonLlm };
