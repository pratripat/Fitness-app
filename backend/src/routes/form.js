import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import * as formController from '../controllers/formController.js';

const router = Router();

router.use(requireAuth);

router.post('/', formController.createFormSession);
router.get('/', formController.listFormSessions);
router.get('/:id', formController.getFormSession);
router.post('/:id/coaching', formController.coachingLine);

export default router;
