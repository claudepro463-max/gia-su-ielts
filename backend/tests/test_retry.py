"""Kiểm thử tự thử lại / model dự phòng / bỏ thinkingConfig (giả lập Gemini, chạy trong CI)."""
import asyncio
import json
import os

import pytest

httpx = pytest.importorskip("httpx")
from app import providers  # noqa: E402

SSE = 'data: ' + json.dumps({"candidates": [{"content": {"parts": [{"text": "Xin chào"}]}}]}) + '\n\n'


def run(handler, monkeypatch):
    monkeypatch.setenv("AI_PROVIDER", "gemini")
    monkeypatch.setenv("GEMINI_API_KEY", "k")
    monkeypatch.delenv("AI_MODEL", raising=False)
    real = httpx.AsyncClient
    monkeypatch.setattr(providers.httpx, "AsyncClient", lambda **kw: real(transport=httpx.MockTransport(handler)))
    real_sleep = asyncio.sleep
    monkeypatch.setattr(providers.asyncio, "sleep", lambda s: real_sleep(0))

    async def go():
        out = []
        async for t in providers.stream_reply("sys", [{"role": "user", "content": "hi"}]):
            out.append(t)
        return "".join(out)
    return asyncio.run(go())


def test_overloaded_then_fallback(monkeypatch):
    calls = []

    def h(req):
        calls.append(req.url.path)
        if len(calls) == 1:
            return httpx.Response(503, text="overloaded")
        return httpx.Response(200, text=SSE)
    assert run(h, monkeypatch) == "Xin chào"
    assert "gemini-3.5-flash:" in calls[0] and "lite" in calls[1]


def test_drop_thinking_on_400(monkeypatch):
    bodies = []

    def h(req):
        b = json.loads(req.content)
        bodies.append(b)
        if "thinkingConfig" in b["generationConfig"]:
            return httpx.Response(400, text='{"error":{"message":"Invalid JSON payload: unknown field thinking_level"}}')
        return httpx.Response(200, text=SSE)
    assert run(h, monkeypatch) == "Xin chào"
    assert len(bodies) == 2


def test_auth_error_not_retried(monkeypatch):
    calls = []

    def h(req):
        calls.append(1)
        return httpx.Response(401, text="bad key")
    with pytest.raises(providers.ProviderError) as e:
        run(h, monkeypatch)
    assert e.value.code == "upstream_auth" and len(calls) == 1
