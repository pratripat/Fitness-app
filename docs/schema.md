# FitTrack AI — Data Schema

This document explains the design choices behind the FitTrack AI data model before
you read the Mongoose implementations. The model lives in
`/backend/src/models/` and is the single source of truth for the API.

## Design goals

1. **One unified daily log.** The product's killer feature is an AI overview that
   reasons *across* macros, workouts, and form data. Rather than leaving three
   independent collections, every feature writes into a per-day aggregate
   (`DailyLog`) so a daily/weekly overview can be fetched in one query.

2. **User-corrected values win.** LLM estimates are never treated as truth.
   `MacroEntry` stores both the raw estimate (`totals`) and the user's edits
   (`correctedTotals`). Overviews and goal comparisons read `correctedTotals`
   when present, falling back to `totals`.

3. **Provider-agnostic AI.** LLM/vision providers are swapped in config, not in
   the schema. `AIOverview` records which model produced the text so we can audit
   quality changes over time.

## Collections

### `users`

| field | type | notes |
|-------|------|-------|
| email | String (unique, lowercased) | login id |
| passwordHash | String | bcrypt |
| name | String | display name |
| profile | Object | age, heightCm, weightKg, sex |
| unitPreferences | Object | weightUnit (kg/lb), heightUnit (cm/in) |
| macroGoals | Object | daily/weekly targets: calories, protein, carbs, fat |

Auth is JWT (email/password). Goals are part of the user doc so they are trivial
to read in every request and editable via a small `PATCH`.

### `dailylogs`

The unified daily log — the aggregation point.

| field | type | notes |
|-------|------|-------|
| userId | ObjectId → users | |
| date | Date | calendar day (UTC), the key of the day |
| macroEntries | [ObjectId → macroentries] | that day's food logs |
| workoutSession | ObjectId → workoutsessions | at most one workout per day (simplification) |
| formSessions | [ObjectId → formsessions] | may be many form sessions per day |

Unique compound index `(userId, date)`. Created lazily via an `ensureDailyLog`
helper whenever a macro/workout/form write arrives, so the API never needs a
separate "create log" call.

### `macroentries`

| field | type | notes |
|-------|------|-------|
| userId | ObjectId | |
| timestamp | Date | when the meal happened |
| mealType | String | breakfast/lunch/dinner/snack |
| photoRef | String | server-side path to the stored photo |
| items | [Object] | name, calories, protein, carbs, fat per food item |
| totals | Object | calories, protein, carbs, fat — the **LLM estimate** |
| correctedTotals | Object | user-verified values (nullable) |
| rawLLMResponse | Mixed | verbatim provider response for debugging/eval |
| rawLLMModel | String | provider+model used |

`items` + `totals` keep the LLM's itemization (useful for the confirmation screen
and for the eval harness); `correctedTotals` is what the AI overview consumes.

### `workoutsessions`

| field | type | notes |
|-------|------|-------|
| userId | ObjectId | |
| date | Date | |
| notes | String | free text |
| exercises | [Object] | name, category, sets[{weight, reps, restSeconds, rpe}], notes |

Workout logging is manual CRUD. Exercises are embedded (not a separate
collection) because they have no life outside a session.

### `formsessions`

| field | type | notes |
|-------|------|-------|
| userId | ObjectId | |
| exerciseType | String | one of the 6 supported lifts |
| date | Date | |
| durationSec | Number | total elapsed |
| repCount | Number | reps detected by the rule engine |
| repSummaries | [Object] | per-rep angle stats + deviations + quality rating |
| llmCoachingNotes | String | periodic LLM coaching summary |
| timestamp | Date | |

The rule engine runs **on-device** and only summary stats (min/max angles,
deviation names, ratings) are uploaded — never raw video or per-frame landmarks.

### `aioverviews`

| field | type | notes |
|-------|------|------|
| userId | ObjectId | |
| type | String | daily / weekly |
| scope | String | macro / workout / form / combined |
| date | Date | the day (daily) or week-start (weekly) |
| generatedText | String | |
| generatedAt | Date | |
| model | String | provider+model that produced it |

## Relationships summary

```
User 1───N MacroEntry
User 1───N WorkoutSession        DailyLog 1───N MacroEntry
User 1───N FormSession           DailyLog 1───1 WorkoutSession
User 1───N AIOverview            DailyLog 1───N FormSession
DailyLog N───1 User
```

Every write into macro/workout/form routes through a `dailyLogService` that
upserts the day's `DailyLog` and re-attaches references.
