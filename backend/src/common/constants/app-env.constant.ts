export const APP_ENV = {
  DEVELOPMENT: 'development',
  TEST: 'test',
  PRODUCTION: 'production'
} as const;

export type AppEnvironment = (typeof APP_ENV)[keyof typeof APP_ENV];
