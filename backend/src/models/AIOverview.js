import mongoose from 'mongoose';

const aiOverviewSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    type: { type: String, enum: ['daily', 'weekly'], required: true },
    scope: {
      type: String,
      enum: ['macro', 'workout', 'form', 'combined'],
      required: true,
    },
    date: { type: Date, required: true, index: true },
    generatedText: { type: String, required: true },
    generatedAt: { type: Date, default: Date.now },
    model: { type: String, default: '' },
  },
  { timestamps: true }
);

aiOverviewSchema.index({ userId: 1, type: 1, scope: 1, date: 1 }, { unique: true });

aiOverviewSchema.methods.toPublic = function toPublic() {
  return {
    id: this._id.toString(),
    type: this.type,
    scope: this.scope,
    date: this.date,
    generatedText: this.generatedText,
    generatedAt: this.generatedAt,
    model: this.model,
  };
};

export const AIOverview = mongoose.model('AIOverview', aiOverviewSchema);
