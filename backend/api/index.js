// Vercel runs the API as a function. One small pool per instance: Neon allows many short connections.
import { bootApp } from '../src/boot.js';

export default bootApp(process.env, { poolSize: 2 }).app;
