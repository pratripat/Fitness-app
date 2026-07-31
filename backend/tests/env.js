// Sets test environment variables. Must be the FIRST import in every test
// file: ESM hoists imports before module bodies, so env vars that modules read
// at evaluation time (e.g. PHOTO_DIR) must be set before those modules import.
import fs from 'node:fs';

process.env.NODE_ENV = 'test';
process.env.JWT_SECRET = 'test-secret';
process.env.LLM_BASE_URL = 'mock';
process.env.VISION_PROVIDER = 'mock';
process.env.PHOTO_DIR = '/tmp/fittrack-test-uploads';
process.env.REDIS_URL = process.env.REDIS_URL || 'redis://127.0.0.1:6379';

fs.mkdirSync(process.env.PHOTO_DIR, { recursive: true });
