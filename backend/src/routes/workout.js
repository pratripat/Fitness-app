import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import * as workoutController from '../controllers/workoutController.js';

const router = Router();

router.use(requireAuth);

router.post('/', workoutController.createWorkout);
router.get('/', workoutController.listWorkouts);
router.get('/:id', workoutController.getWorkout);
router.patch('/:id', workoutController.updateWorkout);
router.delete('/:id', workoutController.deleteWorkout);

export default router;
