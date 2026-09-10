# Bản chia việc — Tổng quan và quy ước

**Ngày:** 2026-09-02
**Loại tài liệu:** Kế hoạch chia việc (work breakdown)
**Đặc tả nguồn:** [2026-09-01-quan-ly-chi-tieu-nhom-design.md](../specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md)
**Quy mô:** 5 người · 15 tuần

> Tài liệu này **chỉ chia việc thành gói**, không gán tên người. Việc gán người do nhóm tự quyết, dựa trên các ràng buộc gán ở Mục 5.

---

## 1. Cách đọc bộ tài liệu này

Công việc được chia thành **5 đợt**, mỗi đợt một file riêng. Mỗi đợt kết thúc bằng một **cổng nghiệm thu** — không qua cổng thì không mở đợt sau.

| Đợt | File | Thời lượng | Khối lượng | Kết quả có được sau đợt |
|---|---|---|---|---|
| **Đợt 0** — Nền móng | [dot-0-nen-mong.md](2026-09-02-dot-0-nen-mong.md) | Tuần 1–1.5 | ~22 ngày công | Lược đồ CSDL chốt, nhân tính tiền có test, hợp đồng API để mobile chạy trước |
| **Đợt 1** — Xương sống công nợ | [dot-1-xuong-song-cong-no.md](2026-09-02-dot-1-xuong-song-cong-no.md) | Tuần 2–5 | ~68 ngày công | Ứng dụng đã **dùng được thật**: đăng nhập, tạo nhóm, ghi chi, xem số dư, trả tiền thủ công |
| **Đợt 2** — Xã hội và tổ chức | [dot-2-xa-hoi-to-chuc.md](2026-09-02-dot-2-xa-hoi-to-chuc.md) | Tuần 6–8 | ~46 ngày công | Kết bạn, QR, deep link, nhãn nhóm, tìm kiếm, thống kê, và **chốt kiến trúc ngoại tuyến** |
| **Đợt 3** — Điểm nhấn kỹ thuật | [dot-3-diem-nhan-ky-thuat.md](2026-09-02-dot-3-diem-nhan-ky-thuat.md) | Tuần 9–12 | ~52 ngày công | Webhook thanh toán có 3 lớp phòng vệ, worker hàng đợi, chi tiêu định kỳ, **hoạt động ngoại tuyến** |
| **Đợt 4** — Hoàn thiện | [dot-4-hoan-thien.md](2026-09-02-dot-4-hoan-thien.md) | Tuần 13–15 | ~28 ngày công | Chốt sổ, xuất CSV/PDF, đo hiệu năng, 7 kịch bản demo, báo cáo |

**Tổng:** ~216 ngày công chia thành **51 gói việc**. Với 5 người × 15 tuần × 3 ngày công thực mỗi tuần = 225 ngày công khả dụng. Biên an toàn chỉ khoảng 5% — nên các gói **cắt được** ở Mục 6 cần được cắt sớm chứ không phải cắt vào tuần 14.

### Quy ước mã gói

`G<đợt>-<số thứ tự>` — ví dụ `G1-4` là gói thứ tư của Đợt 1. Mã gói **không đổi** suốt dự án; dùng nó trong tên nhánh Git, tiêu đề pull request và tiêu đề issue.

### Mỗi thẻ gói việc gồm

- **Làn** — Backend / Mobile / Kiểm thử / Tài liệu. Dùng để cân tải khi gán người.
- **Phụ thuộc** — các gói phải xong trước. Không xong thì không bắt đầu được.
- **Chặn** — các gói đang chờ gói này. Số càng lớn thì gói càng khẩn.
- **Phạm vi file (sở hữu độc quyền)** — vùng thư mục mà **chỉ người làm gói này được sửa**. Đây là cơ chế chính chống xung đột merge.
- **Giao diện công khai** — chữ ký hàm, endpoint hoặc kiểu dữ liệu mà gói khác sẽ gọi. Người làm gói phụ thuộc chỉ cần đọc phần này, không cần đọc mã của gói kia.
- **Quy tắc phải thực thi** — mã QT-xx trong Mục 10 của đặc tả.
- **Không thuộc gói này** — ranh giới âm, chống phình phạm vi.
- **Kiểm thử bắt buộc** — số ca tối thiểu và loại kiểm thử.
- **Xong khi** — checklist nghiệm thu. Đủ hết mới được đóng gói.

---

## 2. Sơ đồ phụ thuộc giữa các đợt

```mermaid
flowchart LR
    subgraph D0["Đợt 0 — Nền móng"]
        G01["G0-1 Lược đồ CSDL"]
        G02["G0-2 Nhân tính tiền"]
        G03["G0-3 Hợp đồng API + mock"]
        G04["G0-4 Khung chung BE"]
        G05["G0-5 Khung chung MB"]
        G06["G0-6 CI, seed, quy ước"]
    end

    subgraph D1["Đợt 1 — Xương sống công nợ"]
        BE1["Backend: auth · nhóm · khoản chi<br/>số dư · thanh toán thủ công · nhật ký"]
        MB1["Mobile: đăng nhập · nhóm<br/>màn hình chia tiền · số dư"]
        QA1["Kiểm thử lõi tài chính<br/>(người khác viết)"]
    end

    subgraph D2["Đợt 2 — Xã hội và tổ chức"]
        BE2["Backend: kết bạn · nhãn<br/>lọc · thống kê · chuyển quyền"]
        MB2["Mobile: QR · deep link<br/>lọc · biểu đồ"]
    end

    subgraph D3["Đợt 3 — Điểm nhấn kỹ thuật"]
        BE3["Nhánh backend:<br/>mock gateway · webhook<br/>queue · worker · định kỳ"]
        MB3["Nhánh mobile:<br/>ngoại tuyến · đồng bộ<br/>QR thanh toán · push"]
    end

    subgraph D4["Đợt 4 — Hoàn thiện"]
        F["Chốt sổ · xuất CSV/PDF<br/>hiệu năng · demo · báo cáo"]
    end

    G01 --> BE1
    G02 --> BE1
    G02 --> MB1
    G04 --> BE1
    G03 --> MB1
    G05 --> MB1
    G06 --> BE1
    BE1 --> QA1
    BE1 --> BE2
    MB1 --> MB2
    BE2 --> BE3
    MB2 --> MB3
    BE3 --> F
    MB3 --> F
```

Điểm cần chú ý trong sơ đồ: **G0-3 (hợp đồng API) là gói gỡ chặn cho mobile**. Nếu không có nó, làn mobile phải ngồi chờ backend suốt Đợt 1 và cả nhóm mất khoảng 15 ngày công. Xem lý do ở Mục 4.

---

## 3. Bản đồ sở hữu file

Đây là bảng tra cứu chống xung đột. Trước khi sửa một file, tìm nó ở đây để biết gói nào đang sở hữu.

### Backend

| Vùng file | Gói sở hữu | Ghi chú |
|---|---|---|
| `backend/src/database/migrations/**` | **G0-1 độc quyền suốt dự án** | Không ai khác được tạo migration. Cần đổi lược đồ thì mở issue gửi người giữ G0-1 |
| `backend/src/common/money/**` | G0-2 | Sau khi đóng gói thì đóng băng; sửa phải có review của 2 người |
| `backend/src/common/**` (còn lại) | G0-4 | Guard, interceptor, filter, transaction helper |
| `contracts/openapi.yaml` | G0-3 | Sửa hợp đồng phải thông báo cả làn mobile |
| `backend/src/modules/auth/**` | G1-1 | |
| `backend/src/modules/users/**` | G1-2 | |
| `backend/src/modules/groups/**` | G1-3 | Chuyển quyền chủ nhóm bổ sung ở G2-6 |
| `backend/src/modules/expenses/**` | G1-4 | Bình luận/phản đối bổ sung ở G1-5; lọc bổ sung ở G2-4 |
| `backend/src/modules/balances/**` | G1-6 | |
| `backend/src/modules/settlements/**` | G1-7 | Webhook bổ sung ở G3-2 |
| `backend/src/modules/ledger/**` | G1-8 | |
| `backend/src/modules/friendships/**` | G2-1 | |
| `backend/src/modules/labels/**` | G2-3 | |
| `backend/src/modules/statistics/**` | G2-5 | |
| `backend/src/modules/admin/**` | G2-7 | |
| `mock-gateway/**` | G3-1 | Dự án NestJS riêng, cổng riêng |
| `backend/src/modules/payments/**` | G3-2 | |
| `backend/src/modules/notifications/**` | G3-3 và G3-4 | Chia đôi: G3-3 giữ `worker/`, G3-4 giữ `preferences/` |
| `backend/src/modules/recurring/**` | G3-5 | |
| `backend/src/modules/closures/**` | G4-1 | |
| `backend/src/modules/exports/**` | G4-2 | |
| `backend/test/**` | Gói kiểm thử tương ứng | Test đơn vị nằm cạnh mã nguồn; test tích hợp nằm ở đây |

### Mobile

| Vùng file | Gói sở hữu |
|---|---|
| `mobile/lib/core/**` | G0-5 |
| `mobile/lib/core/money/**` | G0-2 (bản Dart của nhân tính tiền) |
| `mobile/lib/features/auth/**` | G1-10 |
| `mobile/lib/features/groups/**` | G1-11 |
| `mobile/lib/features/expenses/**` | G1-12 |
| `mobile/lib/features/balances/**` | G1-13 |
| `mobile/lib/features/comments/**` và `mobile/lib/features/ledger/**` | G1-14 |
| `mobile/lib/features/friends/**` | G2-8 |
| `mobile/lib/features/labels/**` | G2-9 |
| `mobile/lib/features/search/**` | G2-10 |
| `mobile/lib/features/statistics/**` | G2-11 |
| `mobile/lib/core/offline/**` | G3-6, G3-7, G3-8 |
| `mobile/lib/features/payments/**` | G3-9 |
| `mobile/lib/core/push/**` | G3-10 |
| `mobile/lib/features/closure/**` và `mobile/lib/features/export/**` | G4-4 |

**File dùng chung, sửa phải báo trước trong nhóm chat:** `mobile/lib/core/router/app_router.dart`, `mobile/pubspec.yaml`, `backend/src/app.module.ts`, `backend/package.json`, `docker-compose.yml`.

---

## 4. Ba quyết định chia việc cần thống nhất trước

Ba điểm dưới đây không có sẵn trong đặc tả thiết kế nhưng ảnh hưởng trực tiếp tới cách chia việc. Cần chốt trong buổi họp đầu tiên.

### 4.1 Hợp đồng API viết trước, mobile chạy trên mock server

**Vấn đề.** Làn mobile phụ thuộc hoàn toàn vào làn backend. Nếu chờ endpoint thật, hai người mobile sẽ nhàn rỗi gần hết Đợt 1 rồi quá tải ở Đợt 3.

**Giải pháp.** G0-3 viết file OpenAPI mô tả toàn bộ endpoint của Đợt 1 và Đợt 2 **trước khi** viết mã backend, kèm ví dụ phản hồi thật. Chạy `prism mock contracts/openapi.yaml` là mobile có ngay một máy chủ giả trả đúng hình dạng dữ liệu. Backend sau đó có nghĩa vụ khớp đúng hợp đồng, và một kiểm thử hợp đồng trong CI canh việc đó.

**Đánh đổi.** Tốn thêm khoảng 3 ngày công ở Đợt 0 và buộc phải kỷ luật khi đổi hợp đồng. Đổi lại, hai làn chạy song song thật sự trong suốt 15 tuần.

### 4.2 Nhân tính tiền có hai bản, và một bộ dữ liệu vàng dùng chung

**Vấn đề.** Mục 9.1 của đặc tả yêu cầu ứng dụng **tính trước phần chia và hiển thị xem trước** trước khi gửi lên máy chủ. Nghĩa là thuật toán chia tiền tồn tại ở cả TypeScript lẫn Dart. Hai bản cài đặt độc lập của cùng một thuật toán tài chính là công thức để lệch nhau.

**Giải pháp.** G0-2 tạo ra ba thứ, không phải một: bản TypeScript, bản Dart, và **một file `contracts/money-fixtures.json`** chứa các bộ đầu vào và đầu ra chuẩn. Bộ kiểm thử của cả hai bên đều đọc file này. Lệch nhau là CI đỏ ngay.

**Ràng buộc gán người.** Hai bản cài đặt nên do **hai người khác nhau** viết, cùng đọc một đặc tả — đây chính là kiểm thử chéo tự nhiên. Người viết fixture là người thứ ba.

### 4.3 Quyết định kiến trúc ngoại tuyến là một gói riêng, có deliverable là tài liệu

Mục 7.14 của đặc tả để mở ba câu hỏi và yêu cầu trả lời câu thứ ba **trước khi viết dòng mã đầu tiên**. Vì vậy **G2-12** là một gói nghiên cứu độc lập, đầu ra là một tài liệu quyết định, và nó **chặn toàn bộ nhánh ngoại tuyến G3-6, G3-7, G3-8** của Đợt 3.

Gói này nằm ở Đợt 2 dù chủ đề của nó thuộc Đợt 3, chính vì lý do trên: để tới Đợt 3 mới bắt đầu nghiên cứu thì làn mobile mất một tuần ngay giữa đợt bận nhất.

---

## 5. Ràng buộc khi gán người

Nhóm tự gán người, nhưng bốn ràng buộc sau là bắt buộc, lấy từ Mục 12 và Mục 14 của đặc tả:

1. **Một người duy nhất giữ migration.** Người giữ G0-1 là người duy nhất được tạo và merge migration suốt 15 tuần. Đây là nguồn xung đột lớn nhất khi 5 người làm song song trên cùng cơ sở dữ liệu.

2. **`expenses` và `settlements` cùng một người.** Hai module này phụ thuộc lẫn nhau chặt chẽ (khóa khoản chi khi thanh toán hoàn tất). Tách cho hai người sẽ sinh ra một cuộc đàm phán liên tục. Cụ thể: G1-4, G1-5, G1-6, G1-7 nên về cùng một người.

3. **Người viết lõi tài chính không viết kiểm thử cho chính mình.** Gói G1-9 (kiểm thử lõi tài chính) và G3-11 (kiểm thử webhook) **phải** do người khác với người viết mã tương ứng đảm nhận.

4. **Hai điểm nhấn kỹ thuật không chung người.** Webhook (G3-1, G3-2) và hoạt động ngoại tuyến (G2-12, G3-6 đến G3-8) là hai hạng mục ghi điểm cao nhất của đồ án và diễn ra cùng lúc trong Đợt 3. Gán chung một người là tự tạo nút thắt.

**Gợi ý cân tải theo làn** (tổng ngày công, chưa gán tên):

| Làn | Đợt 0 | Đợt 1 | Đợt 2 | Đợt 3 | Đợt 4 | Tổng |
|---|---|---|---|---|---|---|
| Backend | 13 | 38 | 26 | 30 | 13 | **120** |
| Mobile | 6 | 22 | 15 | 20 | 5 | **68** |
| Kiểm thử | 2 | 8 | 2 | 2 | 6 | **20** |
| Tài liệu | 1 | 0 | 3 | 0 | 4 | **8** |
| **Tổng đợt** | **22** | **68** | **46** | **52** | **28** | **216** |

Tỷ lệ backend trên mobile là 120 so với 68. Với phân bổ 3 người backend và 2 người mobile thì mỗi người backend gánh khoảng 40 ngày công, mỗi người mobile khoảng 34, và 28 ngày công của làn kiểm thử cùng tài liệu chia đều cho cả năm — khá cân. Nếu nhóm muốn 2 backend và 3 mobile thì phải chuyển các gói giao diện thuần (G1-14, G2-9, G2-11) sang người backend hoặc chấp nhận lệch tải.

---

## 6. Danh mục gói cắt được

Khi trễ tiến độ, cắt theo đúng thứ tự sau. Thứ tự này được chọn sao cho cắt xong hệ thống vẫn chạy và vẫn demo được.

| Thứ tự cắt | Gói | Ngày công tiết kiệm | Hệ quả khi cắt |
|---|---|---|---|
| 1 | G2-7 — Trang quản trị | 5 | Mất một mục trong báo cáo, không ảnh hưởng người dùng cuối |
| 2 | G3-10 — Thông báo đẩy FCM | 2 | Đặc tả đã ghi rõ đây là hạng mục tùy chọn. Email vẫn hoạt động |
| 3 | G4-2 và phần xuất bảng kê của G4-4 — Xuất CSV/PDF | 8 | Đặc tả ghi rõ cắt được mà không ảnh hưởng phần còn lại |
| 4 | G4-1 và phần chốt sổ của G4-4 — Chốt sổ | 6 | Nhóm dài hạn vẫn dùng bình thường, chỉ mất khái niệm "kết thúc nhóm" |
| 5 | G3-5 — Chi tiêu định kỳ | 6 | Mất kịch bản demo số 2. Cân nhắc kỹ trước khi cắt |

Cắt hết năm mục trên tiết kiệm 27 ngày công, đưa tổng xuống còn 189 — đủ biên an toàn cho một nhóm chạy chậm hơn dự kiến.

**Tuyệt đối không cắt:** G0-2 (nhân tính tiền), G1-6 (số dư và netting), G1-9 (kiểm thử lõi tài chính), G3-1 và G3-2 (cổng giả và webhook), G2-12 cùng G3-6 đến G3-8 (ngoại tuyến), G4-6 (bảy kịch bản demo). Đây là toàn bộ giá trị kỹ thuật của đồ án và là thứ được chấm.

---

## 7. Định nghĩa "xong" chung cho mọi gói

Một gói chỉ được đóng khi hội đủ:

1. Mã nguồn đã merge vào nhánh chính qua pull request, có ít nhất một người khác duyệt.
2. Kiểm thử bắt buộc của gói đã viết và **xanh trên CI**, không chỉ xanh trên máy người viết.
3. Không làm đỏ kiểm thử của gói khác.
4. Giao diện công khai của gói đã cập nhật vào `contracts/openapi.yaml` (với gói backend) và tài liệu Swagger tự sinh khớp thực tế.
5. Có dữ liệu seed để người khác chạy thử tính năng mà không phải nhập tay.
6. Với gói có ảnh hưởng tài chính: đã ghi `LEDGER_ENTRY` cho mọi thao tác ghi.

### Cổng nghiệm thu cuối mỗi đợt

Lấy từ Mục 13 của đặc tả, áp dụng cho toàn đợt chứ không cho từng gói:

- Kiểm thử Tầng 1 và Tầng 2 của đợt đó **đều xanh**.
- Ứng dụng chạy được trên **thiết bị thật**, không chỉ máy ảo.
- Có dữ liệu mẫu để demo ngay mà không phải nhập tay.

---

## 8. Quy ước làm việc

**Nhánh Git.** `<mã gói>-<mô tả ngắn>`, ví dụ `g1-4-expense-crud`. Một gói một nhánh, một pull request.

**Commit.** Theo Conventional Commits, kèm mã gói: `feat(g1-4): tinh phan chia theo phan tram`.

**Pull request.** Tiêu đề bắt đầu bằng mã gói. Phần mô tả liệt kê: các mã QT-xx đã thực thi, các ca kiểm thử đã thêm, và các thay đổi hợp đồng API nếu có.

**Cần đổi lược đồ CSDL.** Mở issue gắn nhãn `schema`, mô tả bảng và cột cần đổi kèm lý do. Người giữ G0-1 gộp các yêu cầu lại thành một migration mỗi tuần thay vì mỗi yêu cầu một migration.

**Cần đổi hợp đồng API sau khi đã chốt.** Báo trong nhóm chat trước khi sửa `contracts/openapi.yaml`, vì làn mobile có thể đang code dựa trên bản cũ.

**Họp đồng bộ.** Hai buổi mỗi tuần, mỗi buổi 20 phút: mỗi người nói gói đang làm, gói đang bị chặn, và có cần ai đó merge gì không.

---

## 9. Danh mục toàn bộ 51 gói việc

Bảng tra cứu nhanh để gán người. Cột **Chặn** cho biết gói đó đang cản bao nhiêu gói khác — số càng lớn thì càng nên giao cho người làm nhanh và bắt đầu sớm.

### Đợt 0 — Nền móng (22 ngày công)

| Mã | Tên gói | Làn | Ngày công | Chặn |
|---|---|---|---|---|
| G0-1 | Lược đồ CSDL và migration đầu tiên | BE | 4 | 7 gói |
| G0-2 | Nhân tính tiền (TS + Dart + fixture vàng) | BE+MB | 5 | 5 gói |
| G0-3 | Hợp đồng API và mock server | BE+MB | 3 | cả làn mobile |
| G0-4 | Khung chung backend | BE | 4 | cả làn backend |
| G0-5 | Khung chung mobile | MB | 4 | cả làn mobile |
| G0-6 | CI, dữ liệu seed và quy ước làm việc | QA | 2 | — |

### Đợt 1 — Xương sống công nợ (68 ngày công)

| Mã | Tên gói | Làn | Ngày công | Chặn |
|---|---|---|---|---|
| G1-1 | Xác thực và phiên đăng nhập | BE | 5 | 1 gói |
| G1-2 | Người dùng và hồ sơ | BE | 3 | 3 gói |
| G1-3 | Nhóm và thành viên | BE | 5 | 8 gói |
| G1-4 | **Khoản chi và bốn kiểu chia** | BE | 7 | 7 gói |
| G1-5 | Bình luận và phản đối khoản chi | BE | 4 | 2 gói |
| G1-6 | **Số dư và thuật toán tối ưu thanh toán** | BE | 5 | 4 gói |
| G1-7 | Thanh toán thủ công và khóa khoản chi | BE | 5 | 3 gói |
| G1-8 | Nhật ký nhóm | BE | 4 | 1 gói |
| G1-9 | **Bộ kiểm thử lõi tài chính** (người khác viết) | QA | 8 | cổng nghiệm thu |
| G1-10 | Đăng nhập và quản lý phiên | MB | 4 | 2 gói |
| G1-11 | Danh sách nhóm và chi tiết nhóm | MB | 5 | 3 gói |
| G1-12 | **Màn hình chia tiền** | MB | 7 | 2 gói |
| G1-13 | Số dư và gợi ý thanh toán | MB | 4 | 1 gói |
| G1-14 | Bình luận, phản đối và nhật ký (giao diện) | MB | 2 | — |

### Đợt 2 — Xã hội và tổ chức (46 ngày công)

| Mã | Tên gói | Làn | Ngày công | Chặn |
|---|---|---|---|---|
| G2-1 | Kết bạn | BE | 4 | 2 gói |
| G2-2 | Mời vào nhóm bằng QR và deep link (máy chủ) | BE | 2 | 1 gói |
| G2-3 | Nhãn nhóm | BE | 3 | 1 gói |
| G2-4 | Tìm kiếm và lọc khoản chi | BE | 5 | 2 gói |
| G2-5 | Thống kê | BE | 5 | 1 gói |
| G2-6 | Chuyển quyền chủ nhóm và rời nhóm | BE | 2 | — |
| G2-7 | Trang quản trị hệ thống — *cắt được* | BE | 5 | — |
| G2-8 | Kết bạn, mã QR và deep link (mobile) | MB | 5 | — |
| G2-9 | Nhãn nhóm (giao diện) | MB | 2 | — |
| G2-10 | Tìm kiếm và lọc (giao diện) | MB | 4 | 1 gói |
| G2-11 | Thống kê và biểu đồ | MB | 4 | — |
| G2-12 | **Chốt kiến trúc hoạt động ngoại tuyến** | DOC | 3 | 3 gói |
| G2-13 | Kiểm thử hồi quy và hợp đồng | QA | 2 | cổng nghiệm thu |

### Đợt 3 — Điểm nhấn kỹ thuật (52 ngày công)

| Mã | Tên gói | Làn | Ngày công | Chặn |
|---|---|---|---|---|
| G3-1 | **Mock Payment Gateway** | BE | 6 | 2 gói |
| G3-2 | **Nhận webhook và đối soát thanh toán** | BE | 6 | 2 gói |
| G3-3 | Hàng đợi và worker thông báo | BE | 7 | 3 gói |
| G3-4 | Cấu hình thông báo và nhắc nợ | BE | 5 | 1 gói |
| G3-5 | Chi tiêu định kỳ — *cắt được* | BE | 6 | — |
| G3-6 | **Kho dữ liệu cục bộ và đọc ngoại tuyến** | MB | 5 | 2 gói |
| G3-7 | **Hàng đợi thao tác và đồng bộ** | MB | 6 | 1 gói |
| G3-8 | Xử lý xung đột và chỉ báo đồng bộ | MB | 4 | — |
| G3-9 | Thanh toán bằng mã QR (giao diện) | MB | 3 | — |
| G3-10 | Thông báo đẩy trên thiết bị — *cắt được* | MB | 2 | — |
| G3-11 | **Kiểm thử tích hợp webhook** (người khác viết) | QA | 2 | cổng nghiệm thu |

### Đợt 4 — Hoàn thiện (28 ngày công)

| Mã | Tên gói | Làn | Ngày công | Chặn |
|---|---|---|---|---|
| G4-1 | Chốt sổ nhóm — *cắt được* | BE | 4 | 1 gói |
| G4-2 | Xuất bảng kê CSV và PDF — *cắt được* | BE | 5 | 1 gói |
| G4-3 | Hiệu năng, giám sát và ghi log | BE | 4 | 1 gói |
| G4-4 | Chốt sổ và xuất bảng kê (giao diện) | MB | 5 | — |
| G4-5 | Rà soát bảo mật | QA | 2 | cổng nghiệm thu |
| G4-6 | **Bảy kịch bản demo và dữ liệu trình diễn** | QA | 4 | buổi bảo vệ |
| G4-7 | Báo cáo và tài liệu | DOC | 4 | buổi bảo vệ |

Các gói **in đậm** là gói có giá trị kỹ thuật cao nhất hoặc chặn nhiều nhất — nên giao cho người vững và bắt đầu sớm trong đợt của nó.
