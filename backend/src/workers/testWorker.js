export async function processTestJob(job) {
  return { ok: true, echo: job.data?.message || 'hello', at: new Date().toISOString() };
}
