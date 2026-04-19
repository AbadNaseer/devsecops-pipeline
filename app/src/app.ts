import express, { type Express, type Request, type Response } from 'express';
import pinoHttp from 'pino-http';
import { z } from 'zod';
import { logger } from './logger.js';

const itemSchema = z.object({
  id: z.string().regex(/^[a-z0-9-]{1,64}$/),
  name: z.string().min(1).max(200),
});
type Item = z.infer<typeof itemSchema>;

export function buildApp(): Express {
  const app = express();

  app.disable('x-powered-by');
  app.use(express.json({ limit: '32kb' }));
  app.use(pinoHttp({ logger, redact: ['req.headers.authorization', 'req.headers.cookie'] }));

  const items = new Map<string, Item>();

  app.get('/healthz', (_req: Request, res: Response) => {
    res.status(200).json({ status: 'ok' });
  });

  app.get('/readyz', (_req: Request, res: Response) => {
    res.status(200).json({ status: 'ready' });
  });

  app.get('/items', (_req: Request, res: Response) => {
    res.status(200).json({ items: Array.from(items.values()) });
  });

  app.get('/items/:id', (req: Request, res: Response) => {
    const id = itemSchema.shape.id.safeParse(req.params.id);
    if (!id.success) {
      return res.status(400).json({ error: 'invalid id' });
    }
    const item = items.get(id.data);
    if (!item) {
      return res.status(404).json({ error: 'not found' });
    }
    return res.status(200).json(item);
  });

  app.post('/items', (req: Request, res: Response) => {
    const parsed = itemSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.flatten() });
    }
    if (items.has(parsed.data.id)) {
      return res.status(409).json({ error: 'already exists' });
    }
    items.set(parsed.data.id, parsed.data);
    return res.status(201).json(parsed.data);
  });

  app.use((_req: Request, res: Response) => {
    res.status(404).json({ error: 'not found' });
  });

  return app;
}
