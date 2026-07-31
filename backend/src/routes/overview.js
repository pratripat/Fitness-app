import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import * as overviewController from '../controllers/overviewController.js';

const router = Router();

router.use(requireAuth);

router.get('/', overviewController.getOverview);
router.post('/', overviewController.enqueueOverview);

export default router;
