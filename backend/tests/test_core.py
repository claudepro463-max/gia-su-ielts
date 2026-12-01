"""Kiểm thử các phần không cần mạng: prompt, đọc SSE, gộp tin nhắn, giới hạn lượt."""
import json
from app.prompts import build_system_prompt, clamp_band
from app.sse import anthropic_text, gemini_text, openai_text, iter_sse_data, normalize_messages
from app.ratelimit import RateLimiter


def test_band_clamp():
    assert clamp_band(2) == 3.0 and clamp_band(7) == 6.0 and clamp_band(4.4) == 4.5 and clamp_band(None) == 4.0 and clamp_band("x") == 4.0


def test_prompt_has_rules():
    p = build_system_prompt(5.5)
    assert "Band 5.5" in p and "4 BƯỚC" in p and "/goiy" in p and "PEEL" in p


def test_parsers():
    a = 'data: ' + json.dumps({"type": "content_block_delta", "delta": {"type": "text_delta", "text": "Xin"}})
    assert anthropic_text(list(iter_sse_data([a]))[0]) == "Xin"
    assert anthropic_text(json.dumps({"type": "message_start"})) == ""
    o = json.dumps({"choices": [{"delta": {"content": "chào"}}]})
    assert openai_text(o) == "chào" and openai_text("[DONE]") == ""
    g = json.dumps({"candidates": [{"content": {"parts": [{"text": "bạn"}, {"text": "x", "thought": True}]}}]})
    assert gemini_text(g) == "bạn"


def test_normalize():
    msgs = [{"role": "assistant", "content": "hi"}, {"role": "user", "content": "a"}, {"role": "user", "content": "b"},
            {"role": "assistant", "content": "c"}, {"role": "user", "content": "d"}, {"role": "system", "content": "x"}]
    out = normalize_messages(msgs)
    assert out[0] == {"role": "user", "content": "a\n\nb"} and out[-1]["content"] == "d" and len(out) == 3
    long = [{"role": "user", "content": "x" * 30000}, {"role": "assistant", "content": "ok"}, {"role": "user", "content": "y"}]
    assert normalize_messages(long, max_chars=1000) == [{"role": "user", "content": "y"}]


def test_ratelimit():
    r = RateLimiter(per_minute=2, per_day=3)
    assert r.check("a", 0)[0] and r.check("a", 1)[0]
    ok, wait = r.check("a", 2)
    assert not ok and wait > 0
    assert r.check("a", 70)[0]
    assert not r.check("a", 200)[0]  # hết lượt ngày
    assert r.check("b", 200)[0]
