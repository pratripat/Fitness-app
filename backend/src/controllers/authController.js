import bcrypt from 'bcryptjs';
import { User } from '../models/User.js';
import { signToken } from '../middleware/auth.js';

export async function signup(req, res, next) {
  try {
    const { email, password, name } = req.body || {};
    if (!email || !password) {
      return res.status(400).json({ error: 'email and password are required' });
    }
    if (String(password).length < 8) {
      return res.status(400).json({ error: 'password must be at least 8 characters' });
    }
    const existing = await User.findOne({ email: String(email).toLowerCase() });
    if (existing) return res.status(409).json({ error: 'Email already registered' });

    const passwordHash = await bcrypt.hash(String(password), 10);
    const user = await User.create({ email: String(email).toLowerCase(), passwordHash, name: name || '' });
    return res.status(201).json({ token: signToken(user._id), user: user.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function login(req, res, next) {
  try {
    const { email, password } = req.body || {};
    if (!email || !password) return res.status(400).json({ error: 'email and password are required' });

    const user = await User.findOne({ email: String(email).toLowerCase() });
    if (!user) return res.status(401).json({ error: 'Invalid credentials' });

    const ok = await bcrypt.compare(String(password), user.passwordHash);
    if (!ok) return res.status(401).json({ error: 'Invalid credentials' });

    return res.json({ token: signToken(user._id), user: user.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function me(req, res) {
  return res.json({ user: req.user.toPublic() });
}

export async function updateProfile(req, res, next) {
  try {
    const { name, profile, unitPreferences, macroGoals } = req.body || {};
    if (name !== undefined) req.user.name = name;
    if (profile !== undefined) req.user.profile = { ...req.user.profile, ...profile };
    if (unitPreferences !== undefined) {
      req.user.unitPreferences = { ...req.user.unitPreferences.toObject(), ...unitPreferences };
    }
    if (macroGoals !== undefined) {
      const g = req.user.macroGoals;
      if (macroGoals.daily) g.daily = { ...g.daily.toObject(), ...macroGoals.daily };
      if (macroGoals.weekly) g.weekly = { ...g.weekly.toObject(), ...macroGoals.weekly };
    }
    await req.user.save();
    return res.json({ user: req.user.toPublic() });
  } catch (err) {
    next(err);
  }
}
