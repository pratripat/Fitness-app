import fs from 'node:fs/promises';
import path from 'node:path';
import { MacroEntry } from '../models/MacroEntry.js';
import { createVisionClient, normalizeConfidence } from '../services/vision/index.js';
import { attachMacro } from '../services/dailyLogService.js';

export const PHOTO_DIR = process.env.PHOTO_DIR || path.resolve('uploads');

export async function processPhotoJob(job) {
  const { entryId } = job.data;
  const entry = await MacroEntry.findById(entryId);
  if (!entry) throw new Error(`MacroEntry ${entryId} not found`);
  if (!entry.photoRef) throw new Error('MacroEntry has no photo');

  const filePath = path.join(PHOTO_DIR, path.basename(entry.photoRef));
  const data = await fs.readFile(filePath);
  const imageBase64 = data.toString('base64');
  const mimeType = entry.photoRef.endsWith('.png') ? 'image/png' : 'image/jpeg';

  const vision = createVisionClient();
  const { json, model } = await vision.estimateMeal({ imageBase64, mimeType });

  entry.items = json.items || [];
  entry.totals = json.totals || {};
  entry.confidence = normalizeConfidence(json);
  entry.rawLLMResponse = json;
  entry.rawLLMModel = model;
  await entry.save();

  await attachMacro(entry.userId, entry.timestamp || new Date(), entry._id);

  return { entryId: entry._id.toString(), items: entry.items, totals: entry.totals, model };
}
