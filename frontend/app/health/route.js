// GET /health -> {"status":"ok"}. Used by Docker HEALTHCHECK.
export const dynamic = 'force-dynamic';

export function GET() {
  return Response.json({ status: 'ok', service: 'frontend' });
}
