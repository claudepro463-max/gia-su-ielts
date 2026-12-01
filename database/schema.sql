-- Cơ sở dữ liệu SQLite trong máy Android (file gia_su_ielts.db, do lib/data/db.dart tạo tự động lần đầu mở app).
CREATE TABLE kv (k TEXT PRIMARY KEY, v TEXT NOT NULL);                       -- cài đặt: band, theme, backend_url, app_token, device_id, tab, vị trí đề, bộ bài tập đang làm (ex_state), bài thi thử dở (mock_current)
CREATE TABLE chat_messages (id INTEGER PRIMARY KEY AUTOINCREMENT, role TEXT NOT NULL, content TEXT NOT NULL,
  err INTEGER NOT NULL DEFAULT 0, local INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL);   -- lịch sử trò chuyện
CREATE TABLE speaking_answers (k TEXT PRIMARY KEY, part INTEGER NOT NULL, question TEXT NOT NULL,
  answer TEXT NOT NULL, updated_at INTEGER NOT NULL);                                              -- câu trả lời Speaking
CREATE TABLE writing_drafts (k TEXT PRIMARY KEY, task INTEGER NOT NULL, mode TEXT NOT NULL, prompt TEXT NOT NULL,
  body TEXT NOT NULL, updated_at INTEGER NOT NULL);                                                -- bản nháp Writing
CREATE TABLE mock_tests (id INTEGER PRIMARY KEY AUTOINCREMENT, created_at INTEGER NOT NULL, data TEXT NOT NULL); -- bài thi thử đã nộp
CREATE TABLE exercise_log (id INTEGER PRIMARY KEY AUTOINCREMENT, ex_id INTEGER NOT NULL, category TEXT NOT NULL,
  correct INTEGER NOT NULL, created_at INTEGER NOT NULL);                                          -- tiến độ bài tập
CREATE TABLE known_words (word TEXT PRIMARY KEY);                                                  -- từ đã thuộc
CREATE TABLE notebook (id INTEGER PRIMARY KEY AUTOINCREMENT, word TEXT NOT NULL, meaning TEXT NOT NULL,
  example TEXT NOT NULL, created_at INTEGER NOT NULL);                                             -- sổ tay từ vựng
