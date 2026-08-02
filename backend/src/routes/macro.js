import { Router } from 'express';
import multer from 'multer';
import path from 'node:path';
import fs from 'node:fs';
import { requireAuth } from '../middleware/auth.js';
import * as macroController from '../controllers/macroController.js';

export const PHOTO_DIR = process.env.PHOTO_DIR || path.resolve('uploads');
fs.mkdirSync(PHOTO_DIR, { recursive: true });

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, PHOTO_DIR),
  filename: (_req, file, cb) => {
    const ext = file.mimetype === 'image/png' ? 'png' : 'jpg';
    cb(null, `${Date.now()}-${Math.round(Math.random() * 1e9)}.${ext}`);
  },
});

const upload = multer({
  storage,
  limits: { fileSize: 8 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (file.mimetype.startsWith('image/')) cb(null, true);
    else cb(new Error('Only image uploads are allowed'));
  },
});

const router = Router();

router.use(requireAuth);

router.post('/', upload.single('photo'), macroController.createMacro);
router.post('/from-text', macroController.estimateFromText);
router.post('/manual', macroController.createManualMacro);
router.get('/', macroController.listMacros);
router.get('/:id', macroController.getMacro);
router.patch('/:id', macroController.updateMacro);
router.delete('/:id', macroController.deleteMacro);

export default router;
