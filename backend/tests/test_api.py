"""Kiểm thử endpoint với AI_PROVIDER=mock (chạy trong CI, cần fastapi + httpx)."""
import os
import pytest

pytest.importorskip("fastapi")
pytest.importorskip("httpx")
os.environ["AI_PROVIDER"] = "mock"
os.environ["APP_TOKEN"] = "secret"
from fastapi.testclient import TestClient  # noqa: E402
from app.main import app  # noqa: E402

client = TestClient(app)


def test_health():
    r = client.get("/health")
    assert r.status_code == 200 and r.json()["ready"] is True and r.json()["token_required"] is True


def test_token_required():
    r = client.post("/v1/chat", json={"messages": [{"role": "user", "content": "hi"}]})
    assert r.status_code == 401 and r.json()["error"]["code"] == "unauthorized"


def test_chat_stream():
    r = client.post("/v1/chat", json={"messages": [{"role": "user", "content": "hello there"}], "band": 5},
                    headers={"X-App-Token": "secret", "X-Device-Id": "t1"})
    assert r.status_code == 200 and "mock" in r.text


def test_bad_last_role():
    r = client.post("/v1/chat", json={"messages": [{"role": "assistant", "content": "x"}]},
                    headers={"X-App-Token": "secret", "X-Device-Id": "t2"})
    assert r.status_code == 400
