import mongoose from 'mongoose';

const dailyLogSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    date: { type: Date, required: true },
    macroEntries: [{ type: mongoose.Schema.Types.ObjectId, ref: 'MacroEntry' }],
    workoutSession: { type: mongoose.Schema.Types.ObjectId, ref: 'WorkoutSession', default: null },
    formSessions: [{ type: mongoose.Schema.Types.ObjectId, ref: 'FormSession' }],
  },
  { timestamps: true }
);

dailyLogSchema.index({ userId: 1, date: 1 }, { unique: true });

dailyLogSchema.methods.toPublic = function toPublic() {
  return {
    id: this._id.toString(),
    date: this.date,
    macroEntries: this.macroEntries,
    workoutSession: this.workoutSession,
    formSessions: this.formSessions,
  };
};

export const DailyLog = mongoose.model('DailyLog', dailyLogSchema);
