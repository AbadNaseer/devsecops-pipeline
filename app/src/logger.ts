import pino from 'pino';
import { loadConfig } from './config.js';

const { LOG_LEVEL } = loadConfig();

export const logger = pino({
  level: LOG_LEVEL,
  redact: {
    paths: ['password', 'token', 'authorization', '*.password', '*.token'],
    remove: true,
  },
});
