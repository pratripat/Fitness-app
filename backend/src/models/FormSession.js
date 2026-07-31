import mongoose from 'mongoose';

export const SUPPORTED_EXERCISES = [
  'squat',
  'deadlift',
  'bench_press',
  'overhead_press',
  'barbell_row',
  'bicep_curl',
];

const deviationSchema = new mongoose.Schema(
  {
    name: { type: String, required: true },
    maxDeviationDeg: { type: Number, default: 0 },
    frames: { type: Number, default: 0 },
  },
  { _id: false }
);

const repSummarySchema = new mongoose.Schema(
  {
    repIndex: { type: Number, required: true },
    minHipAngle: { type: Number, default: null },
    maxKneeAngle: { type: Number, default: null },
    maxHipFlexion: { type: Number, default: null },
    maxKneeFlexion: { type: Number, default: null },
    minKneeAngle: { type: Number, default: null },
    maxElbowAngle: { type: Number, default: null },
    minTorsoLean: { type: Number, default: null },
    maxBackAngle: { type: Number, default: null },
    deviations: { type: [deviationSchema], default: [] },
    rating: { type: String, enum: ['good', 'warning', 'bad', ''], default: '' },
  },
  { _id: false }
);

const formSessionSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    exerciseType: { type: String, enum: SUPPORTED_EXERCISES, required: true },
    date: { type: Date, default: Date.now, index: true },
    durationSec: { type: Number, default: 0 },
    repCount: { type: Number, default: 0 },
    repSummaries: { type: [repSummarySchema], default: [] },
    llmCoachingNotes: { type: String, default: '' },
  },
  { timestamps: true }
);

formSessionSchema.methods.toPublic = function toPublic() {
  return {
    id: this._id.toString(),
    exerciseType: this.exerciseType,
    date: this.date,
    durationSec: this.durationSec,
    repCount: this.repCount,
    repSummaries: this.repSummaries,
    llmCoachingNotes: this.llmCoachingNotes,
  };
};

export const FormSession = mongoose.model('FormSession', formSessionSchema);
