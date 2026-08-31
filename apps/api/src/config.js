import path from 'node:path'
import { fileURLToPath } from 'node:url'

export function loadConfig(env = process.env) {
  const production = env.NODE_ENV === 'production'
  const jwtSecret = env.JWT_SECRET || 'development-only-change-in-production'
  if (production && (jwtSecret.length < 32 || jwtSecret === 'development-only-change-in-production')) {
    throw new Error('Production requires a unique JWT_SECRET of at least 32 characters')
  }
  if (production && !env.DATA_DIR) throw new Error('Production requires an explicit persistent DATA_DIR')
  const allowedOrigins = (env.ALLOWED_ORIGINS || '').split(',').map(v => v.trim()).filter(Boolean)
  if (production && (!allowedOrigins.length || allowedOrigins.some(v => {
    try { const url = new URL(v); return !['http:', 'https:'].includes(url.protocol) || url.origin !== v } catch { return true }
  }))) throw new Error('Production requires exact ALLOWED_ORIGINS, without wildcard or trailing slash')
  return {
    production, jwtSecret, allowedOrigins,
    dataDir: path.resolve(env.DATA_DIR || path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../data')),
  }
}

export const config = loadConfig()
