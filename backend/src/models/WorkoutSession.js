import mongoose from 'mongoose';

const setSchema = new mongoose.Schema(
  {
    weight: { type: Number, default: 0 },
    reps: { type: Number, default: 0 },
    restSeconds: { type: Number, default: 60 },
    rpe: { type: Number, default: null, min: 1, max: 10 },
  },
  { _id: false }
);

const exerciseSchema = new mongoose.Schema(
  {
    name: { type: String, required: true },
    category: { type: String, default: '' },
    sets: { type: [setSchema], default: [] },
    notes: { type: String, default: '' },
  },
  { _id: false }
);

const workoutSessionSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    date: { type: Date, required: true, index: true },
    notes: { type: String, default: '' },
    exercises: { type: [exerciseSchema], default: [] },
    linkedFormSession: { type: mongoose.Schema.Types.ObjectId, ref: 'FormSession', default: null },
  },
  { timestamps: true }
);

workoutSessionSchema.methods.toPublic = function toPublic() {
  return {
    id: this._id.toString(),
    date: this.date,
    notes: this.notes,
    exercises: this.exercises,
    linkedFormSession: this.linkedFormSession,
  };
};

export const WorkoutSession = mongoose.model('WorkoutSession', workoutSessionSchema);
