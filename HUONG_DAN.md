# Gia sư IELTS – ứng dụng Android

Bản Android (Flutter) chuyển đổi từ `luyen-ielts.html`: 5 module **Gia sư AI · Speaking · Writing · Bài tập · Từ vựng**, lưu dữ liệu offline bằng SQLite, AI chạy qua backend FastAPI riêng của bạn.

> **Tình trạng kiểm thử – đọc trước:** mã nguồn được viết trong một môi trường **không có Flutter/Android SDK**, nên **chưa được biên dịch, chưa build ra APK và chưa chạy thử trên điện thoại/giả lập**. Những phần đã kiểm tra thật được liệt kê ở mục 9. Lần build đầu (mục 3) có thể báo lỗi biên dịch; khi đó gửi nguyên văn lỗi để sửa.

---

## 1. Cấu trúc thư mục

```
ielts_app/
├─ lib/                      Mã nguồn Flutter (Dart)
│  ├─ main.dart              Khởi động: mở SQLite, nạp dữ liệu, chạy app
│  ├─ theme.dart             Giao diện "vở luyện IELTS" (sáng/tối)
│  ├─ logic.dart             Thuật toán chuyển từ JavaScript (chấm đáp án, đếm từ, nhãn đề…)
│  ├─ data/content.dart      Mô hình dữ liệu học tập
│  ├─ data/db.dart           SQLite (thay localStorage)
│  ├─ services/api.dart      Gọi backend AI (luồng chữ, dừng, xử lý lỗi mạng)
│  ├─ services/speech.dart   Nhận diện giọng nói + đọc tiếng Anh
│  ├─ state/providers.dart   Riverpod: cài đặt, trạng thái AI, hội thoại
│  ├─ widgets/               Thành phần dùng chung, biểu đồ Task 1
│  └─ screens/               Màn hình: home, chat, speaking, writing, exercises, vocab, settings
├─ assets/data/content.json  TOÀN BỘ dữ liệu học tập lấy từ file HTML
├─ assets/icon/              Icon ứng dụng
├─ android/app/src/main/AndroidManifest.xml   Quyền INTERNET, RECORD_AUDIO
├─ test/widget_test.dart     Kiểm thử logic + dữ liệu
├─ backend/                  Máy chủ FastAPI (giữ API key)
├─ database/schema.sql       Cấu trúc cơ sở dữ liệu trong máy
├─ tools/extract_data.js     Công cụ trích dữ liệu từ HTML → content.json
├─ render.yaml               Cấu hình đưa backend lên Render.com
└─ .github/workflows/build-android.yml   Build APK/AAB tự động trên GitHub
```

Chỉ có Android. Không có thư mục iOS, không cần Xcode.

---

## 2. Dựng backend AI (làm một lần)

App **không chứa API key**. App gọi backend của bạn; backend giữ key và gọi AI.

### 2.1 Lấy API key (chọn một)
| Nhà cung cấp | Nơi lấy key | Ghi chú |
|---|---|---|
| **Google Gemini** (khuyên dùng cho sinh viên) | https://aistudio.google.com → Get API key | Có gói miễn phí (giới hạn lượt/ngày) |
| Anthropic (Claude) | https://console.anthropic.com | Trả phí theo lượt dùng |
| OpenAI hoặc dịch vụ tương thích | https://platform.openai.com | Trả phí theo lượt dùng |

Không có key vẫn thử được: đặt `AI_PROVIDER=mock`, backend trả lời mẫu để kiểm tra app từ đầu đến cuối.

### 2.2 Đưa backend lên Render (miễn phí)
1. Đưa thư mục `ielts_app` lên một repo GitHub (xem mục 3A).
2. Vào https://render.com → **New → Blueprint** → chọn repo. Render đọc `render.yaml` và tạo dịch vụ `gia-su-ielts-api`.
3. Điền `GEMINI_API_KEY`. `APP_TOKEN` được tạo ngẫu nhiên: mở tab **Environment** để xem và chép lại.
4. Khi xong, mở `https://<tên-dịch-vụ>.onrender.com/health`. Nếu thấy `"ready": true` là đạt.

Gói miễn phí của Render "ngủ" sau khoảng 15 phút không dùng, nên lần gọi đầu có thể mất khoảng 1 phút; app đã chờ tới 80 giây.

### 2.3 Biến môi trường của backend (`backend/.env.example`)
| Biến | Ý nghĩa |
|---|---|
| `AI_PROVIDER` | `gemini` / `anthropic` / `openai` / `mock` |
| `AI_MODEL` | Đổi model (để trống = mặc định: `gemini-2.5-flash`, `claude-haiku-5-5`, `gpt-4o-mini`). Nếu nhà cung cấp ngừng một model, đổi tên model ở đây, không cần sửa app. |
| `GEMINI_API_KEY` / `ANTHROPIC_API_KEY` / `OPENAI_API_KEY` | Key tương ứng |
| `OPENAI_BASE_URL` | Dùng dịch vụ tương thích OpenAI (OpenRouter, Groq…) |
| `APP_TOKEN` | Mã app phải gửi kèm. Chặn người lạ dùng ké backend; không phải bảo mật tuyệt đối vì mã nằm trong app. |
| `RATE_LIMIT_PER_MIN`, `RATE_LIMIT_PER_DAY` | Giới hạn lượt hỏi mỗi máy (mặc định 12/phút, 300/ngày) |
| `MAX_OUTPUT_TOKENS` | Độ dài tối đa mỗi câu trả lời |

### 2.4 Chạy backend trên máy tính (thử nghiệm)
```bash
cd backend
pip install -r requirements-dev.txt
set AI_PROVIDER=mock          # Windows (macOS/Linux: export AI_PROVIDER=mock)
uvicorn app.main:app --host 0.0.0.0 --port 8000
python -m pytest -q           # chạy kiểm thử
```
Điện thoại cùng mạng Wi-Fi nhập địa chỉ `http://<IP-máy-tính>:8000` trong Cài đặt của app.

**API:** `GET /health`; `POST /v1/chat` với `{"messages":[{"role":"user","content":"..."}],"band":4.5}`, header `X-App-Token`, `X-Device-Id`. Kết quả trả về dạng luồng chữ. Lỗi trả JSON `{"error":{"code","message"}}` (401 sai token, 429 hết lượt, 503 chưa có key…).

---

## 3. Build file APK

### 3A. Dùng GitHub Actions (không cần cài gì trên máy)
1. Tạo tài khoản và repo mới trên https://github.com (để Private cũng được).
2. Tải toàn bộ thư mục `ielts_app` lên repo: **Add file → Upload files**, hoặc dùng `git push`.
3. Trong repo: **Settings → Secrets and variables → Actions**:
   - tab **Variables** → thêm `BACKEND_URL` = địa chỉ Render (ví dụ `https://gia-su-ielts-api.onrender.com`);
   - tab **Secrets** → thêm `APP_TOKEN` = mã ở bước 2.2.
   Bỏ qua bước này cũng được, khi đó nhập địa chỉ và mã trong Cài đặt của app.
4. Tab **Actions** → **Build Android** → **Run workflow**. Đợi khoảng 10–15 phút.
5. Mở lần chạy vừa xong → mục **Artifacts** → tải **gia-su-ielts-apk** (file zip chứa `app-release.apk`).

Nếu một bước báo đỏ, mở bước đó, chép phần lỗi và gửi lại để sửa.

### 3B. Build trên máy Windows của bạn
1. Cài **Flutter 3.29+** (https://docs.flutter.dev/get-started/install/windows/mobile) và **Android Studio** (kèm Android SDK). Chạy `flutter doctor` cho tới khi mục Android có dấu ✓.
2. Trong thư mục `ielts_app`:
```bash
flutter create --platforms=android --org vn.giasuielts --project-name gia_su_ielts .
flutter pub get
dart run flutter_launcher_icons
flutter test
flutter build apk --release --dart-define=BACKEND_URL=https://ten-may-chu.onrender.com --dart-define=APP_TOKEN=ma-cua-ban
```
3. File APK nằm ở `build/app/outputs/flutter-apk/app-release.apk`.
4. Chạy thử trên giả lập hoặc điện thoại cắm cáp (bật USB debugging): `flutter run`.

Lệnh `flutter create … .` chỉ tạo các file Android còn thiếu (gradle, MainActivity…), không ghi đè `lib/`, `AndroidManifest.xml` hay `test/`.

---

## 4. Cài APK lên điện thoại
1. Chép `app-release.apk` vào điện thoại (Zalo, Google Drive, cáp USB…).
2. Mở file. Android hỏi quyền **"Cài ứng dụng không rõ nguồn gốc"** → cho phép với ứng dụng bạn dùng để mở file.
3. Mở **Gia sư IELTS**. Nếu chưa build kèm `BACKEND_URL`: bấm biểu tượng ⚙ → nhập địa chỉ backend và App token → **Lưu & kiểm tra kết nối**.

APK này được ký bằng khóa debug: cài trực tiếp được, nhưng không đưa lên Google Play được (xem mục 7).

---

## 5. Hướng dẫn sử dụng

- **Header:** chấm màu cho biết trạng thái AI (xanh = sẵn sàng, đỏ = lỗi hoặc chưa cấu hình; chạm để xem chi tiết), ô chọn **Band**, nút **Cài đặt**.
- **Gia sư AI**
  - Gõ hoặc nói qua micro. Các lệnh `/vocab /s1 /s2 /s3 /w1 /w2 /goiy /band 4.5 /web` có sẵn thành nút bấm nhanh.
  - Nút **Dừng** cắt câu trả lời đang chạy.
  - Lịch sử được lưu; có thể chép câu trả lời.
- **Speaking**
  - Chọn Part và chủ đề; có cue card, nút **Nghe đề**, đồng hồ, micro. Câu trả lời tự lưu.
  - **Thi thử đầy đủ 3 phần:** máy đọc câu hỏi, đồng hồ tự chạy. Bấm Back hoặc **Tạm dừng** để làm tiếp sau. Bài đã nộp được lưu trong **Bài thi đã lưu**.
  - Gửi cả bài để AI chấm 3 tiêu chí FC, LR, GRA (điểm ước lượng của AI). Pronunciation không chấm được vì AI chỉ nhận chữ.
- **Writing**
  - Task 1 có biểu đồ vẽ sẵn (line, bar, pie, table, maps, plans, process, mixed); bấm ⤢ để phóng to và kéo.
  - Task 2 có 35 đề, đủ 6 dạng.
  - Chọn chế độ **Cả bài / Mở bài (+ overview) / Một đoạn thân bài**; có dàn bài theo dạng đề, đồng hồ, đếm từ. Bản nháp tự lưu.
- **Bài tập:** 11 dạng + trộn ngẫu nhiên; chọn cấp độ, **Bộ câu mới**; chấm và giải thích ngay. Dạng viết lại câu/dịch có nút **Hỏi gia sư AI**. Tiến độ được lưu.
- **Từ vựng**
  - Flashcards: chọn chủ đề và cấp độ; chạm để lật, vuốt để đổi thẻ; có nút Nghe, Đã thuộc, Lưu vào sổ.
  - Sổ tay: thêm, tìm, nghe, xóa (có Hoàn tác).
- **Cài đặt:** địa chỉ backend, App token, giao diện Sáng/Tối/Theo máy, Band, xóa lịch sử chat, đặt lại từ đã thuộc.

---

## 6. Cập nhật phiên bản

**App:**
1. Sửa code hoặc dữ liệu.
2. Tăng số phiên bản trong `pubspec.yaml`. Ví dụ `version: 1.0.0+1` → `1.0.1+2`; số sau dấu `+` luôn phải tăng.
3. Build lại (mục 3), rồi cài APK mới **đè lên** bản cũ. Dữ liệu học trong máy vẫn còn, miễn là APK được ký cùng một khóa.

**Dữ liệu học tập:**
1. Sửa `tools/luyen-ielts.html`.
2. Chạy `node tools/extract_data.js tools/luyen-ielts.html assets/data/content.json`.
3. Cập nhật các con số trong `test/widget_test.dart`, rồi build lại.

**Backend:** đẩy code mới lên GitHub; Render tự triển khai lại. Bản thân app không cần cập nhật khi chỉ đổi prompt, model hoặc nhà cung cấp AI.

---

## 7. Phát hành Google Play (AAB)

Workflow đã tạo sẵn `app-release.aab` (artifact **gia-su-ielts-aab**), nhưng file này đang ký bằng khóa debug, nên Google Play **từ chối**. Để phát hành:
1. Tạo khóa: `keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`.
2. Làm theo https://docs.flutter.dev/deployment/android#signing-the-app: tạo `android/key.properties` và sửa `android/app/build.gradle.kts` để dùng khóa này.
3. **Không** đưa `upload.jks` và `key.properties` lên GitHub (đã có trong `.gitignore`).

---

## 8. Quyền Android

| Quyền | Dùng để | Khi nào xin |
|---|---|---|
| `INTERNET` | Gọi backend AI | Tự cấp khi cài |
| `RECORD_AUDIO` | Nhận diện giọng nói | Lần đầu bấm nút micro. Nếu bị từ chối: app báo, vẫn gõ được. Nếu chọn "Không hỏi lại": app đề nghị mở Cài đặt Android. |

App không cần quyền bộ nhớ, vì SQLite nằm trong vùng riêng của app. App cũng **không** xin `POST_NOTIFICATIONS`, vì bản này chưa có tính năng nhắc học. App cho phép kết nối `http://` để thử backend trong mạng nội bộ; khi dùng thật nên dùng `https://`.

---

## 9. Đã kiểm thử / chưa kiểm thử

| Hạng mục | Trạng thái |
|---|---|
| Trích dữ liệu HTML → `content.json` (104 câu P1, 26 cue card, 78 câu P3, 10 đề Task 1, 35 đề Task 2, 71 từ, 105 bài tập) | ✅ Đã chạy, số lượng khớp bản HTML |
| Backend: prompt, đọc luồng SSE của Anthropic/OpenAI/Gemini, gộp hội thoại, giới hạn lượt (`tests/test_core.py`) | ✅ 5/5 kiểm thử đạt |
| Backend: endpoint `/health`, `/v1/chat` (`tests/test_api.py`) | ⏳ Chưa chạy được ở đây (thiếu FastAPI); sẽ chạy trong GitHub Actions |
| Gọi AI thật (Gemini/Anthropic/OpenAI) | ⏳ Chưa thử: cần API key của bạn |
| Câu lệnh SQL tạo bảng SQLite | ✅ Đã chạy bằng sqlite3 |
| Biên dịch Flutter, `flutter analyze`, `flutter test` | ⏳ Chưa chạy: môi trường không có Flutter |
| Build APK, cài APK, chạy trên điện thoại / giả lập | ⏳ Chưa làm |
| Micro, đọc to, quyền Android, nút Back, xoay màn hình, nhiều cỡ màn hình | ⏳ Cần thử trên máy thật sau khi build |

Danh sách kiểm tra khi có APK: mở cả 5 tab; gửi chat (dùng `mock` trước); bấm Dừng; tắt mạng → gửi chat (phải báo lỗi, không treo); làm mỗi dạng bài tập một câu; viết Writing → thoát app → mở lại (bản nháp còn); thi thử Speaking → Back giữa chừng → tiếp tục; bấm micro → từ chối quyền → bấm lại; đổi Sáng/Tối; xoay ngang màn hình.

---

## 10. So sánh chức năng: HTML gốc ↔ Android

| Chức năng (HTML) | Android | Ghi chú |
|---|---|---|
| Chat gia sư AI, hiển thị chữ dần | ✅ | Qua backend riêng thay cho `window.claude.use("sample")` |
| Quy tắc gia sư, chấm 4 bước, lộ trình 3.0→6.0 | ✅ | System prompt đặt ở backend |
| Lệnh `/vocab /s1 /s2 /s3 /w1 /w2 /goiy /band` | ✅ | Có thành nút bấm nhanh |
| Lệnh `/web` (tải file HTML offline) | ✅ Đổi cách | App Android vốn đã chạy offline; `/web` giải thích điều này |
| Nút Dừng phản hồi AI | ✅ | |
| Lưu lịch sử chat | ✅ | SQLite |
| Micro (dictation) | ✅ | `speech_to_text`, tiếng Anh (en-US) |
| Đọc to (speechSynthesis) | ✅ | `flutter_tts` (en-GB, nếu máy không có thì en-US) |
| Speaking Part 1/2/3, chọn chủ đề, cue card, đồng hồ, lưu câu trả lời | ✅ | |
| Thi thử Speaking 3 phần, gửi AI chấm | ✅ Mở rộng | Thêm: tạm dừng và làm tiếp, lưu các bài đã nộp |
| Writing Task 1 – 8 dạng biểu đồ | ✅ Mở rộng | Thêm: phóng to và kéo biểu đồ |
| Writing Task 2 – 6 dạng, 35 đề, dàn bài | ✅ | |
| 3 chế độ: cả bài / mở bài / thân bài; đếm từ; đồng hồ; bản nháp | ✅ | |
| 11 dạng bài tập + trộn ngẫu nhiên, chấm tự động, giải thích | ✅ | Giữ nguyên thuật toán: xáo đáp án, chuẩn hóa câu trả lời |
| Tự chấm "Mình viết đúng ý", hỏi AI | ✅ | |
| Lưu tiến độ bài tập | ✅ Mở rộng | Thêm thống kê tổng số câu đã làm và tỉ lệ đúng |
| Flashcards: chủ đề, cấp độ, lật, nghe, đã thuộc | ✅ Mở rộng | Thêm: vuốt để đổi thẻ, nút lưu vào sổ |
| Sổ tay: thêm, tìm, nghe, xóa | ✅ Mở rộng | Thêm: hoàn tác khi xóa |
| Chọn Band, chế độ sáng/tối | ✅ | Có thêm lựa chọn Sáng/Tối thủ công |
| Lưu dữ liệu khi tắt mạng/tắt app | ✅ | SQLite; ghi ngay khi app xuống nền |
| Font Be Vietnam Pro (tải từ Google Fonts) | ⚠️ Đổi | Dùng font Roboto hệ thống (đủ tiếng Việt, không cần mạng) |
| Đồng bộ dữ liệu giữa các máy | ❌ Chưa có | HTML cũng không có; cần thêm tài khoản người dùng ở backend |
| Thông báo nhắc học | ❌ Chưa có | HTML không có; có thể thêm sau |
