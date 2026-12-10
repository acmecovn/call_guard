# Chặn 028

Ứng dụng Flutter (Android) tự động **từ chối cuộc gọi đến bắt đầu bằng `028` và có đúng 11 chữ số** — dạng số thường bị dùng để giả làm số cố định TP.HCM.

<p align="center">
  <em>Android 7.0+ · không chạy nền · không đọc nội dung cuộc gọi</em>
</p>

## Tính năng

- **Chặn trước khi đổ chuông** bằng `CallScreeningService` chuẩn của Android (không phải app "nghe máy hộ").
- Quy tắc chỉnh sửa được: tiền tố (`028`), số chữ số (`11`), bật/tắt nhanh.
- **Danh sách ngoại lệ**: thêm số cố định 028 thật để không chặn nhầm.
- **Whitelist đầu số**: miễn chặn mọi số bắt đầu bằng đầu số của nhà mạng, ví dụ `02873` (FPT), `028228` (Viettel).
- **Nhật ký chặn**: lưu 100 cuộc gọi gần nhất (số, thời gian), xoá được.
- **Màn hình thử số**: nhập số để xem trước có bị chặn hay không.
- Chuẩn hoá số thông minh: `028 1234 5678`, `028.1234.5678`, `+84 28 1234 5678`, `0084 28 1234 5678`, `842812345678` đều được hiểu là `02812345678`.
- Giao diện Material 3, sáng/tối theo hệ thống.

## Cách hoạt động

```
Cuộc gọi đến
    │
    ▼
Android gọi SpamCallScreeningService (khi app giữ vai trò ROLE_CALL_SCREENING)
    │
    ▼
SpamRules.normalize()  →  bỏ khoảng trắng, đổi +84/0084/84 về 0...
    │
    ▼
Bắt đầu bằng 028?  +  đúng 11 chữ số?  +  không nằm trong ngoại lệ?
+  không thuộc đầu số whitelist (ví dụ 02873, 028228)?
    │
    ├── Có  → respondToCall(disallow + reject) → cuộc gọi bị từ chối, ghi nhật ký
    └── Không → cho phép đổ chuông bình thường
```

Toàn bộ xử lý nằm trong tiến trình hệ thống gọi service, **không cần foreground service**, không cần bật app thường trú. Cuộc gọi **đi** không bị ảnh hưởng — bạn vẫn gọi được số cố định 028 bình thường.

## Cấu trúc

| File | Vai trò |
| --- | --- |
| `lib/rule_engine.dart` | Chuẩn hoá số và quy tắc chặn (dùng cho UI + test) |
| `lib/call_guard_api.dart` | Cầu nối Flutter ↔ Android qua MethodChannel |
| `lib/home_page.dart` | Giao diện chính |
| `android/.../SpamCallScreeningService.kt` | Dịch vụ được Android gọi trước khi đổ chuông |
| `android/.../SpamRules.kt` | Bản Kotlin của logic chuẩn hoá/đánh giá số |
| `android/.../RuleStore.kt` | Lưu quy tắc + nhật ký bằng SharedPreferences |
| `android/.../MainActivity.kt` | Cấp quyền vai trò, đọc/ghi quy tắc, nhật ký |

## Chạy và build

Yêu cầu: Flutter 3.50+, Android SDK (để build local).

```bash
flutter pub get
flutter analyze
flutter test
flutter run                 # chạy trên máy thật
flutter build apk --release # tạo APK
```

APK nằm ở:

```
build/app/outputs/flutter-apk/app-release.apk
```

> Bản release trên CI hiện ký bằng khoá debug (theo template Flutter) để cài thử. Khi phát hành thật, hãy tạo keystore và cấu hình `signingConfigs` trong `android/app/build.gradle.kts`.

## Build APK bằng GitHub Actions

Repo đã có sẵn `.github/workflows/build-apk.yml`. Chỉ cần push lên GitHub:

1. Tạo repo (public hoặc private).
2. Push mã nguồn lên nhánh `main`.
3. Vào tab **Actions** → workflow **Build APK** → tải artifact `call-guard-apk`.
4. Cài `app-release.apk` trên điện thoại (bật "Cài từ nguồn không xác định").

Có sẵn 2 script push ở `$HOME/downloads` (giống kiểu `push_update.sh` của chibi-mood):

```bash
bash ~/downloads/push_call_guard_new.sh   # lần đầu: tạo repo public rồi push
bash ~/downloads/push_call_guard.sh       # các lần sau: chỉ push update
```

Cả hai nhập GitHub username, tên repo và PAT classic (quyền `repo`). Token chỉ dùng tạm cho lần push, sau đó script tự xoá khỏi cấu hình git.

## Cấp quyền lần đầu

1. Mở app → bấm **Cấp quyền ngay**.
2. Màn hình hệ thống hiện ra → chọn ứng dụng này → **Cho phép** (vai trò "Chặn cuộc gọi").
3. (Tuỳ chọn) bấm **Cấp quyền đọc số** nếu máy không hiển thị số cuộc gọi đến.
4. Thử nhập `028 1234 5678` → kết quả phải là **SẼ BỊ CHẶN**.
5. Gọi thử từ một số khác (không phải 028 11 số) để chắc cuộc gọi bình thường vẫn đổ chuông.

Nếu sau này quyền bị thu hồi, app sẽ hiện lại thẻ cảnh báo màu vàng.

## Kiểm thử

```bash
flutter analyze   # không có issue
flutter test      # 16 test: chuẩn hoá số, quy tắc, giao diện
```

Logic chuẩn hoá được kiểm thử ở cả hai phía: Dart (`test/rule_engine_test.dart`) và bản Kotlin tương ứng trong `SpamRules.kt`.

## Giới hạn cần biết

- **Chỉ Android.** iOS không cho app chặn cuộc gọi theo mẫu; CallKit chỉ chặn được danh sách số cụ thể.
- **Android 7–9** không có màn hình cấp vai trò `ROLE_CALL_SCREENING`. Service vẫn được khai báo và hoạt động tuỳ OEM; Android 10+ là chuẩn.
- **Cuộc gọi ẩn số** (`PRESENTATION_RESTRICTED/UNKNOWN`) không được hệ thống gửi cho dịch vụ sàng lọc nên không thể chặn.
- **Số cố định TP.HCM thật** cũng có dạng `028` + 8 số = 11 chữ số. Nếu không muốn chặn nhầm nhà mạng, thêm đầu số của họ vào **Đầu số whitelist** (ví dụ `02873` của FPT, `028228` của Viettel) hoặc thêm từng số vào **Số ngoại lệ**.
- Số đã lưu trong **danh bạ** mặc định không được gửi qua dịch vụ sàng lọc (trừ khi app có quyền `READ_CONTACTS`). Đây là hành vi của Android, giúp tránh chặn nhầm người quen.
- Một số máy Trung Quốc (Xiaomi, OPPO...) có thể cần bật "Tự khởi chạy" / bỏ tối ưu pin, dù vai trò chặn cuộc gọi thường không bị ảnh hưởng.
- `READ_CALL_LOG` là quyền nhạy cảm. Nếu phát hành trên Google Play, bạn phải khai báo use case và được duyệt; khi cài trực tiếp (sideload) thì không cần.

## Đổi tên ứng dụng / package

- Tên hiển thị: `android/app/src/main/AndroidManifest.xml` → `android:label`.
- Bundle ID: `android/app/build.gradle.kts` → `applicationId` và `namespace`, kèm đổi tên package trong các file Kotlin.
