import { buildApp } from './app.js';
import { loadConfig } from './config.js';
import { logger } from './logger.js';

const { PORT } = loadConfig();

const app = buildApp();
const server = app.listen(PORT, () => {
  logger.info({ port: PORT }, 'server listening');
});

function shutdown(signal: NodeJS.Signals): void {
  logger.info({ signal }, 'shutting down');
  server.close((err) => {
    if (err) {
      logger.error({ err }, 'error during shutdown');
      process.exit(1);
    }
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref();
}

process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
