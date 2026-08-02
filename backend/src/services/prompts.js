export function effectiveTotals(macroEntry) {
  return macroEntry.correctedTotals || macroEntry.totals || {};
}

export function formatMacroLine(e) {
  const t = effectiveTotals(e);
  return `- ${e.mealType || 'meal'} (${new Date(e.timestamp).toISOString()}): ${t.calories} kcal, ${t.protein}g protein, ${t.carbs}g carbs, ${t.fat}g fat${e.items?.length ? ` [${e.items.map((i) => i.name).join(', ')}]` : ''}${e.correctedTotals ? ' (user-corrected)' : ' (AI estimate)'}`;
}

export function formatWorkoutBlock(w) {
  if (!w) return 'No workout logged.';
  let out = `Workout on ${new Date(w.date).toISOString()}${w.notes ? `: notes "${w.notes}"` : ''}`;
  for (const ex of w.exercises || []) {
    out += `\n- ${ex.name}${ex.category ? ` (${ex.category})` : ''}:`;
    for (const s of ex.sets || []) {
      out += ` ${s.reps} reps @ ${s.weight}kg${s.rpe ? ` RPE ${s.rpe}` : ''}`;
      if (s.restSeconds) out += ` rest ${s.restSeconds}s`;
      out += ';';
    }
  }
  return out;
}

export function formatFormBlock(forms = []) {
  if (!forms.length) return 'No form-correction sessions logged.';
  let out = '';
  for (const f of forms) {
    out += `\n- ${f.exerciseType} session: ${f.repCount} reps over ${f.durationSec}s.`;
    const bad = (f.repSummaries || []).filter((r) => r.rating === 'bad').length;
    const warn = (f.repSummaries || []).filter((r) => r.rating === 'warning').length;
    if (bad || warn) out += ` Quality: ${bad} bad reps, ${warn} warning reps.`;
    const devs = {};
    for (const r of f.repSummaries || []) {
      for (const d of r.deviations || []) {
        devs[d.name] = (devs[d.name] || 0) + d.frames;
      }
    }
    const top = Object.entries(devs)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 3)
      .map(([k]) => k);
    if (top.length) out += ` Most frequent deviations: ${top.join(', ')}.`;
    if (f.llmCoachingNotes) out += ` Live coaching said: "${f.llmCoachingNotes}".`;
  }
  return out || 'No form data.';
}

export const DIET_SYSTEM = `You are a concise fitness nutrition coach. Summarize how the
user's eating compares to their macro goals. Use their exact numbers. Be direct,
specific, and encouraging but honest. Give 2-4 concrete, actionable tips they can
apply today (portion swaps, protein timing, hydration, etc.). Never tell the user
to consult a doctor, dietician, or nutritionist as a routine suggestion. Mention
seeking professional medical advice ONLY as a last resort, and only when there is
a clear red flag in the data (e.g., dangerously low intake, suspected eating
disorder, drastic unexplained weight change); even then keep it to one brief line.
Max 150 words. Use "you".`;

export const WORKOUT_SYSTEM = `You are a concise strength coach. Review the user's workout
session(s) and give concrete feedback on volume, load progression, and rest.
Give actionable tips. Do not suggest seeing a physiotherapist or doctor unless a
specific joint or form issue clearly warrants it; reserve that for a last resort
and keep it to one brief line. Max 150 words. Use "you".`;

export const FORM_SYSTEM = `You are a terse strength coach giving form-correction advice
based on measured joint-angle data. Reference specific deviations and how to fix them.
Give direct cues for the next attempt. Do not recommend professional/medical help
unless the deviation looks like a genuine injury risk; keep any such note to one
brief line as a last resort. Max 120 words. Use "you".`;

export const COMBINED_SYSTEM = `You are an integrated health coach. Reason across the user's
diet, workout, and exercise-form data for the period. Identify cross-cutting patterns
(e.g., form quality dropping when training volume spikes, or recovery needs). Give 3-5
actionable bullets. Give direct tips. Never tell the user to consult a doctor,
dietician, or nutritionist as a routine suggestion. Mention seeking professional
medical advice ONLY as a last resort for clear red flags (dangerously low intake,
suspected eating disorder, drastic unexplained weight change, suspected injury),
and keep it to one brief line. Max 250 words. Use "you".`;

export function buildDietPrompt({ goals, entries }) {
  const g = goals?.daily || {};
  const lines = entries.length ? entries.map(formatMacroLine).join('\n') : 'No meals logged.';
  const totals = entries.reduce(
    (acc, e) => {
      const t = effectiveTotals(e);
      acc.calories += t.calories || 0;
      acc.protein += t.protein || 0;
      acc.carbs += t.carbs || 0;
      acc.fat += t.fat || 0;
      return acc;
    },
    { calories: 0, protein: 0, carbs: 0, fat: 0 }
  );
  return `Daily macro goals: ${g.calories} kcal, ${g.protein}g protein, ${g.carbs}g carbs, ${g.fat}g fat.\n\nLogged meals:\n${lines}\n\nTotals: ${totals.calories} kcal, ${totals.protein}g protein, ${totals.carbs}g carbs, ${totals.fat}g fat.`;
}

export function buildWorkoutPrompt({ sessions }) {
  const blocks = sessions.length ? sessions.map(formatWorkoutBlock).join('\n---\n') : 'No sessions.';
  return `Workout history for the period:\n${blocks}`;
}

export function buildFormPrompt({ forms }) {
  return `Measured form data for the period:${formatFormBlock(forms)}`;
}

export function buildCombinedPrompt({ goals, entries, sessions, forms }) {
  return [
    `Daily macro goals: ${goals.daily?.calories} kcal, ${goals.daily?.protein}g protein, ${goals.daily?.carbs}g carbs, ${goals.daily?.fat}g fat.`,
    `\nMeals:\n${entries.length ? entries.map(formatMacroLine).join('\n') : 'none'}`,
    `\nWorkouts:\n${formatWorkoutBlock(sessions[0] || null)}`,
    `\nForm sessions:${formatFormBlock(forms)}`,
  ].join('');
}
