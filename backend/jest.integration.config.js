/** Cấu hình Jest riêng cho kiểm thử tích hợp (Postgres thật). Chạy: npm run test:db:up && npm run test:integration */
module.exports = {
  moduleFileExtensions: ['js', 'json', 'ts'],
  rootDir: 'src',
  testRegex: '.*\\.integration\\.spec\\.ts$',
  transform: { '^.+\\.(t|j)s$': 'ts-jest' },
  transformIgnorePatterns: ['node_modules/(?!(@nestjs/jwt|jsonwebtoken|@nestjs/passport)/)'],
  testEnvironment: 'node',
  moduleNameMapper: { '^src/(.*)$': '<rootDir>/$1' },
  globalSetup: '<rootDir>/../jest.integration.global-setup.js',
  testTimeout: 30000
};
