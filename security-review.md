# Báo cáo đánh giá an toàn bảo mật

**Phạm vi:** G4-5.2, G4-5.3, G4-5.4 và G4-5.5  
**Ngày rà soát:** 2026-11-02  
**Đối tượng:** Backend NestJS/TypeORM và các API routes trong `backend/src`  
**Tài liệu route:** [`route-authorization-matrix.md`](./route-authorization-matrix.md)

## 1. Tóm tắt

Rà soát mã nguồn xác định các đường có nguy cơ rò rỉ dữ liệu chéo tài khoản qua replay idempotency, payment intent và thao tác xóa ảnh; các thiếu sót vòng đời refresh token; khả năng sửa metadata của khoản chi `LOCKED`; và khả năng mất sự kiện nhật ký khi ghi sau commit. Các điểm nêu trong báo cáo đã được xử lý trong mã và có kiểm thử hồi quy tương ứng.

Ma trận route liệt kê 87 endpoint đang hoạt động, vai trò/cơ chế kiểm tra quyền và lý do cho ngoại lệ. Route settlement đang bị comment không được tính là endpoint hoạt động.

## 2. Phạm vi kiểm tra

- Xác thực JWT, thời hạn access/refresh token, rotation, logout và trạng thái tài khoản bị khóa.
- Phân quyền theo tài khoản/nhóm, kiểm tra sở hữu resource và ngăn IDOR giữa các tài khoản.
- Tính bất biến tài chính của expense `LOCKED`.
- Tính append-only và tính nhất quán giao dịch của nhật ký.
- Đối chiếu ma trận route, controller, service, entity, migration và kiểm thử có liên quan.

Không thực hiện tấn công trên môi trường production hoặc dùng dữ liệu tài khoản thật. Kết quả là rà soát mã nguồn và kiểm thử hồi quy chạy trong repository.

## 3. Phát hiện và biện pháp xử lý

|   # | Severity | Phạm vi / thành phần                   | Phát hiện                                                                                                                                            | Xử lý                                                                                                                                                                                                                            |
| --: | -------- | -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
|   1 | MEDIUM   | Chi phí / `Idempotency-Key`            | Replay trước đây chỉ kiểm tra người dùng và khóa; có thể trả expense thuộc group khác hoặc group mà caller đã mất membership.                        | Bổ sung `group_id` cho idempotency record, migration backfill từ expense; replay yêu cầu đúng user + group và membership hiện tại. Thêm test replay khác group và sau khi rời group.                                             |
|   2 | MEDIUM   | `POST /settlements/:id/payment-intent` | Nhánh lấy intent còn hiệu lực có thể trả QR payload trước khi kiểm tra membership, trạng thái settlement và payer.                                   | Đưa các kiểm tra lên trước mọi nhánh đọc/trả intent. Thêm unit test người không phải payer với intent có sẵn.                                                                                                                    |
|   3 | MEDIUM   | `DELETE /upload/image/:publicId`       | Biết public ID có thể cho phép tài khoản khác xóa ảnh.                                                                                               | Upload vào thư mục gắn với user ID xác thực; service chỉ xóa ảnh thuộc đúng thư mục user. Thêm unit test chéo user và thư mục có prefix gần giống.                                                                               |
|   4 | MEDIUM   | Refresh token rotation                 | Hai refresh đồng thời có thể cùng đọc token chưa thu hồi và cùng cấp token mới.                                                                      | Khóa hàng user trước khi đọc/khóa refresh-token row trong transaction; thao tác lock/logout cũng lấy cùng khóa user trước khi thu hồi. Request thứ hai phải thấy token đã bị thu hồi. Unit test xác nhận khóa hàng được sử dụng. |
|   5 | MEDIUM   | Khóa tài khoản                         | Trạng thái `LOCKED` chặn đăng nhập/refresh nhưng trước đây không thu hồi refresh token đã cấp; token có thể dùng lại sau khi tài khoản được mở khóa. | Bổ sung API admin `PATCH /admin/users/:id/status`; đổi trạng thái và thu hồi mọi refresh token đang hoạt động trong cùng transaction. Thêm test xác nhận lock cập nhật trạng thái và thu hồi token.                              |
|   6 | MEDIUM   | Expense `LOCKED`                       | Trước đây chỉ cấm sửa trường ảnh hưởng số dư/ngày; title, mô tả, danh mục và ảnh hóa đơn vẫn sửa được.                                               | Từ chối mọi PATCH trên expense `LOCKED`; cập nhật mô tả API. Thêm test tích hợp theo từng trường và xác nhận dữ liệu/ledger không đổi.                                                                                           |
|   7 | MEDIUM   | Nhật ký tài chính                      | Một số mutation commit trước khi ghi ledger; lỗi ghi log có thể làm mất audit event mà không rollback nghiệp vụ.                                     | Expense, settlement, group membership/ownership và event tạo group ghi ledger được `await` trong transaction nghiệp vụ; lỗi ghi nhật ký làm rollback. Mở rộng snapshot expense gồm `description` và `receiptUrl`.                |
|   8 | MEDIUM   | Bất biến ledger                        | Chỉ thiếu endpoint sửa/xóa không ngăn cập nhật/xóa trực tiếp ở tầng database.                                                                        | Thêm migration tạo trigger từ chối `UPDATE`, `DELETE` và `TRUNCATE` trên `ledger_entries`; thêm kiểm thử tích hợp cho ba thao tác.                                                                                               |

## 4. Kiểm tra tiêu chí nghiệm thu

### G4-5.2 — Cô lập dữ liệu tài khoản

- Các đường rò rỉ đã xác định tại replay expense, payment intent và xóa ảnh đã được khắc phục.
- Các test hồi quy mới chứng minh replay không đi qua group khác/không còn membership; người không phải payer không lấy được intent sẵn có; Cloudinary từ chối xóa ảnh thuộc tài khoản khác.
- Danh sách route và các ngoại lệ được ghi tại ma trận liên kết ở đầu báo cáo.

### G4-5.3 — Vòng đời token

- Access token cấu hình `15m`; refresh token cấu hình `7d`, thời hạn lưu DB tính đúng 7 × 24 giờ.
- Refresh kiểm tra chữ ký/hạn token qua refresh guard, kiểm tra trạng thái tài khoản, khóa theo thứ tự user rồi refresh token, thu hồi token cũ và cấp cặp mới trong transaction.
- Logout token hiện tại và logout mọi thiết bị thu hồi refresh token; thao tác được tuần tự hóa theo user row lock.
- Khóa tài khoản qua API admin cập nhật trạng thái và thu hồi các refresh token đang hoạt động trong cùng transaction.

### G4-5.4 — Bất biến tài chính

- Expense `LOCKED` không cho PATCH bất kỳ trường nào và không cho DELETE; thao tác ghi vẫn kiểm tra quyền sở hữu/membership.
- Settlement và expense event được ghi cùng transaction; lỗi ledger làm rollback nghiệp vụ.
- Database trigger từ chối sửa, xóa hoặc truncate ledger.
- Snapshot expense lưu các trường mô tả, danh mục, ảnh hóa đơn, bên trả, số tiền, trạng thái và phần chia để lưu lại dữ liệu trước/sau.

### G4-5.5 — Báo cáo

Báo cáo này ghi phạm vi, phương pháp, phát hiện, mức độ, hướng xử lý và trạng thái kiểm chứng. Mọi kiểm thử được thêm nhưng không chạy được do thiếu Postgres test được đánh dấu riêng, không coi là đã pass.

## 5. Kiểm chứng

Đã chạy thành công:

- Backend build: `npm run build`.
- Type-check: `npx tsc --noEmit --pretty false`.
- 8 targeted Jest suites: **102 tests passed** (auth, ledger, group, ownership, settlements service, payment intents và Cloudinary).
- ESLint trên các file backend đã sửa: pass.
- Prettier check trên code và báo cáo: pass.
- `git diff --check`: pass.

**Chưa xác nhận bằng Postgres integration test:** môi trường không có lệnh `docker-compose`; Postgres test trên `localhost:5433` không khả dụng. Vì vậy, các ca thực sự phụ thuộc vào PostgreSQL chưa được chạy ở đây: tranh chấp row-lock đồng thời, rollback ledger, trigger UPDATE/DELETE/TRUNCATE, backfill migration và PATCH từng trường trên expense `LOCKED`. Chạy `npm run test:db:up` rồi `npm run test:integration -- --runInBand` trên máy có Docker/Postgres trước khi triển khai.

## 6. Triển khai và rủi ro còn lại

1. Chạy migrations mới theo thứ tự trước khi deploy code:
   - `1757700029000-AddIdempotencyKeyGroupScope`
   - `1757700030000-EnforceLedgerAppendOnly`
2. Deploy đồng thời backend và migration; tránh chạy code mới trên schema cũ vì entity idempotency hiện cần cột `group_id`.
3. API khóa tài khoản yêu cầu access token của admin theo `AdminGuard`/`ADMIN_EMAILS`.
4. Trigger bảo vệ hàng ledger khỏi DML thông thường; quyền superuser hoặc chủ DB có thể vô hiệu hóa trigger. Production nên dùng DB role runtime không có quyền sửa schema/trigger.
5. Hoàn tất các kiểm thử tích hợp trên PostgreSQL trước khi đánh dấu nghiệm thu cuối cùng.
