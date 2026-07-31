export function notFound(req, res) {
  res.status(404).json({ error: `Not found: ${req.method} ${req.path}` });
}

export function errorHandler(err, req, res, _next) {
  if (err.type === 'entity.parse.failed') {
    return res.status(400).json({ error: 'Invalid JSON body' });
  }
  if (err.name === 'ValidationError') {
    return res.status(422).json({ error: err.message });
  }
  if (err.code === 11000) {
    return res.status(409).json({ error: 'Duplicate key conflict' });
  }
  console.error(`[error] ${req.method} ${req.path}:`, err);
  return res.status(err.status || 500).json({
    error: err.message || 'Internal server error',
    status: err.status || 500,
  });
}
