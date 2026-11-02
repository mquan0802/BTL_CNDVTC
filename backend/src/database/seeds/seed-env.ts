// Phải là import ĐẦU TIÊN của seed: `config/env.ts` đọc process.env ngay lúc được import, và dotenv
// không ghi đè biến đã có. Tắt log SQL để phần tóm tắt cuối không bị hàng trăm dòng `query:` cuốn mất.
process.env.DB_LOGGING = 'false';
