import mongoose from 'mongoose';

const profileSchema = new mongoose.Schema(
  {
    age: { type: Number, default: null },
    heightCm: { type: Number, default: null },
    weightKg: { type: Number, default: null },
    sex: { type: String, enum: ['male', 'female', 'other', ''], default: '' },
  },
  { _id: false }
);

const unitPrefsSchema = new mongoose.Schema(
  {
    weightUnit: { type: String, enum: ['kg', 'lb'], default: 'kg' },
    heightUnit: { type: String, enum: ['cm', 'in'], default: 'cm' },
  },
  { _id: false }
);

const macroTargetSchema = new mongoose.Schema(
  {
    calories: { type: Number, default: 0 },
    protein: { type: Number, default: 0 },
    carbs: { type: Number, default: 0 },
    fat: { type: Number, default: 0 },
  },
  { _id: false }
);

const userSchema = new mongoose.Schema(
  {
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    passwordHash: { type: String, required: true },
    name: { type: String, default: '' },
    profile: { type: profileSchema, default: () => ({}) },
    unitPreferences: { type: unitPrefsSchema, default: () => ({}) },
    macroGoals: {
      daily: { type: macroTargetSchema, default: () => ({}) },
      weekly: { type: macroTargetSchema, default: () => ({}) },
    },
  },
  { timestamps: true }
);

userSchema.methods.toPublic = function toPublic() {
  return {
    id: this._id.toString(),
    email: this.email,
    name: this.name,
    profile: this.profile,
    unitPreferences: this.unitPreferences,
    macroGoals: this.macroGoals,
  };
};

export const User = mongoose.model('User', userSchema);
