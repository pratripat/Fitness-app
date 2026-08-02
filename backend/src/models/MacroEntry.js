import mongoose from 'mongoose';

const itemSchema = new mongoose.Schema(
  {
    name: { type: String, required: true },
    calories: { type: Number, default: 0 },
    protein: { type: Number, default: 0 },
    carbs: { type: Number, default: 0 },
    fat: { type: Number, default: 0 },
  },
  { _id: false }
);

const totalsSchema = new mongoose.Schema(
  {
    calories: { type: Number, default: 0 },
    protein: { type: Number, default: 0 },
    carbs: { type: Number, default: 0 },
    fat: { type: Number, default: 0 },
  },
  { _id: false }
);

export const CONFIDENCE_LEVELS = ['confident', 'uncertain_portion', 'uncertain_dish'];

const confidenceSchema = new mongoose.Schema(
  {
    level: {
      type: String,
      enum: CONFIDENCE_LEVELS,
      default: 'confident',
    },
    reason: { type: String, default: '' },
  },
  { _id: false }
);

const macroEntrySchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    timestamp: { type: Date, default: Date.now },
    mealType: {
      type: String,
      enum: ['breakfast', 'lunch', 'dinner', 'snack'],
      default: 'snack',
    },
    photoRef: { type: String, default: null },
    items: { type: [itemSchema], default: [] },
    totals: { type: totalsSchema, default: () => ({}) },
    correctedTotals: { type: totalsSchema, default: null },
    confidence: { type: confidenceSchema, default: () => ({ level: 'confident', reason: '' }) },
    rawLLMResponse: { type: mongoose.Schema.Types.Mixed, default: null },
    rawLLMModel: { type: String, default: '' },
  },
  { timestamps: true }
);

macroEntrySchema.methods.toPublic = function toPublic() {
  const totals = this.correctedTotals || this.totals;
  return {
    id: this._id.toString(),
    timestamp: this.timestamp,
    mealType: this.mealType,
    photoRef: this.photoRef,
    items: this.items,
    totals: this.totals,
    correctedTotals: this.correctedTotals,
    confidence: this.confidence,
    effectiveTotals: totals,
  };
};

export const MacroEntry = mongoose.model('MacroEntry', macroEntrySchema);
