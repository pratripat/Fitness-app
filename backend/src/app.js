import express from 'express';
import cors from 'cors';
import morgan from 'morgan';
import path from 'node:path';
import authRoutes from './routes/auth.js';
import macroRoutes from './routes/macro.js';
import foodRoutes from './routes/foods.js';
import workoutRoutes from './routes/workout.js';
import formRoutes from './routes/form.js';
import overviewRoutes from './routes/overview.js';
import { notFound, errorHandler } from './middleware/errorHandler.js';

export function createApp() {
  const app = express();

  app.use(cors());
  app.use(express.json({ limit: '2mb' }));
  app.use(morgan(process.env.NODE_ENV === 'test' ? 'tiny' : 'dev'));

  app.get('/api/health', (_req, res) => res.json({ ok: true, service: 'fittrack-ai-backend', time: new Date().toISOString() }));

  app.use('/uploads', express.static(path.resolve('uploads')));
  app.use('/api/auth', authRoutes);
  app.use('/api/macros', macroRoutes);
  app.use('/api/foods', foodRoutes);
  app.use('/api/workouts', workoutRoutes);
  app.use('/api/form', formRoutes);
  app.use('/api/overview', overviewRoutes);

  app.use(notFound);
  app.use(errorHandler);

  return app;
}
