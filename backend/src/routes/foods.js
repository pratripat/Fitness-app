import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import * as macroController from '../controllers/macroController.js';

const router = Router();

router.use(requireAuth);

router.get('/search', macroController.searchFoods);

export default router;
