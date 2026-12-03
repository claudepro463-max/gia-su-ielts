"""Kết nối tới nhà cung cấp AI. API key chỉ nằm ở biến môi trường của backend."""
import asyncio
import os
from typing import AsyncIterator

import httpx

from .sse import anthropic_text, gemini_text, iter_sse_data, openai_text, UpstreamEventError


class ProviderError(Exception):
    """Lỗi có mã để backend trả về cho app."""

    def __init__(self, code: str, message: str, status: int = 502, retry: bool = False, body: str = ""):
        super().__init__(message)
        self.code = code
        self.message = message
        self.status = status
        self.retry = retry
        self.body = body


DEFAULT_MODELS = {
    "anthropic": "claude-haiku-5-5",
    "openai": "gpt-4o-mini",
    "gemini": "gemini-3.5-flash",
    "mock": "mock",
}


def provider_name() -> str:
    return (os.getenv("AI_PROVIDER") or "mock").strip().lower()


def model_name() -> str:
    return os.getenv("AI_MODEL") or DEFAULT_MODELS.get(provider_name(), "")


def provider_ready() -> bool:
    p = provider_name()
    if p == "mock":
        return True
    key = {"anthropic": "ANTHROPIC_API_KEY", "openai": "OPENAI_API_KEY", "gemini": "GEMINI_API_KEY"}.get(p)
    return bool(key and os.getenv(key))


def _max_tokens() -> int:
    try:
        return int(os.getenv("MAX_OUTPUT_TOKENS", "1800"))
    except ValueError:
        return 1800


def _raise_for_status(status: int, body: str) -> None:
    if status in (401, 403):
        raise ProviderError("upstream_auth", "API key của nhà cung cấp AI không hợp lệ hoặc hết quyền.", 502)
    if status == 429:
        raise ProviderError("upstream_rate_limited", "Nhà cung cấp AI đang giới hạn lượt dùng (hết lượt miễn phí tạm thời). Thử lại sau ít phút.", 503, retry=True, body=body)
    if status == 404:
        raise ProviderError("upstream_model_not_found", "Nhà cung cấp AI không tìm thấy model. Đặt biến AI_MODEL trên máy chủ thành một model đang hoạt động (ví dụ gemini-3.5-flash).", 502, retry=True, body=body)
    if status == 400:
        raise ProviderError("upstream_bad_request", "Nhà cung cấp AI từ chối yêu cầu: " + body[:300], 502, body=body)
    if status >= 500:
        raise ProviderError("upstream_overloaded", f"Nhà cung cấp AI đang quá tải (HTTP {status}). Thử lại sau ít giây.", 503, retry=True, body=body)
    raise ProviderError("upstream_error", f"Nhà cung cấp AI lỗi (HTTP {status}).", 502, body=body)


async def _stream_sse(client: httpx.AsyncClient, method: str, url: str, headers: dict, payload: dict, extract) -> AsyncIterator[str]:
    async with client.stream(method, url, headers=headers, json=payload) as resp:
        if resp.status_code >= 400:
            body = (await resp.aread()).decode("utf-8", "replace")
            _raise_for_status(resp.status_code, body)
        async for line in resp.aiter_lines():
            for data in iter_sse_data([line]):
                try:
                    text = extract(data)
                except UpstreamEventError as e:
                    raise ProviderError("upstream_error", str(e), 502)
                if text:
                    yield text


def _gemini_models() -> list[str]:
    """Model chính rồi model dự phòng (nhẹ hơn, ít bị quá tải)."""
    main = model_name()
    fb = [m.strip() for m in (os.getenv("AI_FALLBACK_MODELS") or "gemini-3.5-flash-lite,gemini-3.6-flash").split(",") if m.strip()]
    return [main] + [m for m in fb if m != main]


def _attempts(p: str, system: str, messages: list[dict]):
    """Danh sách các cách gọi sẽ thử lần lượt: (url, headers, payload, extract)."""
    if p == "anthropic":
        req = ("https://api.anthropic.com/v1/messages",
               {"x-api-key": os.environ["ANTHROPIC_API_KEY"], "anthropic-version": "2023-06-01", "content-type": "application/json"},
               {"model": model_name(), "max_tokens": _max_tokens(), "system": system, "messages": messages, "stream": True},
               anthropic_text)
        return [req, req]
    if p == "openai":
        base = (os.getenv("OPENAI_BASE_URL") or "https://api.openai.com/v1").rstrip("/")
        req = (base + "/chat/completions",
               {"Authorization": "Bearer " + os.environ["OPENAI_API_KEY"], "content-type": "application/json"},
               {"model": model_name(), "max_tokens": _max_tokens(), "stream": True,
                "messages": [{"role": "system", "content": system}] + messages},
               openai_text)
        return [req, req]
    if p == "gemini":
        contents = [{"role": "model" if m["role"] == "assistant" else "user", "parts": [{"text": m["content"]}]} for m in messages]
        headers = {"x-goog-api-key": os.environ["GEMINI_API_KEY"], "content-type": "application/json"}
        out = []
        for m in _gemini_models():
            gen_cfg = {"maxOutputTokens": max(_max_tokens(), 4096), "temperature": 0.7}
            level = (os.getenv("GEMINI_THINKING_LEVEL") or "low").strip()
            if level and level != "off":
                gen_cfg["thinkingConfig"] = {"thinkingLevel": level}
            out.append((f"https://generativelanguage.googleapis.com/v1beta/models/{m}:streamGenerateContent?alt=sse", headers,
                        {"systemInstruction": {"parts": [{"text": system}]}, "contents": contents, "generationConfig": gen_cfg},
                        gemini_text))
        return out
    raise ProviderError("not_configured", f"AI_PROVIDER '{p}' không được hỗ trợ.", 503)


async def stream_reply(system: str, messages: list[dict]) -> AsyncIterator[str]:
    """Trả về chữ của câu trả lời theo từng mảnh. Tự thử lại / đổi model dự phòng khi nhà cung cấp quá tải."""
    p = provider_name()
    if p == "mock":
        async for chunk in _mock(messages):
            yield chunk
        return
    if not provider_ready():
        raise ProviderError("not_configured", "Backend chưa có API key cho nhà cung cấp AI.", 503)
    timeout = httpx.Timeout(connect=15.0, read=90.0, write=30.0, pool=15.0)
    attempts = _attempts(p, system, messages)
    last_err: ProviderError | None = None
    async with httpx.AsyncClient(timeout=timeout) as client:
        for i, (url, headers, payload, extract) in enumerate(attempts):
            started = False
            try:
                try:
                    async for text in _stream_sse(client, "POST", url, headers, payload, extract):
                        started = True
                        yield text
                except ProviderError as e:
                    # Model không nhận tham số thinkingConfig: gọi lại ngay không kèm tham số đó.
                    if not started and e.code == "upstream_bad_request" and "thinking" in e.body.lower() and "thinkingConfig" in payload.get("generationConfig", {}):
                        payload["generationConfig"].pop("thinkingConfig")
                        async for text in _stream_sse(client, "POST", url, headers, payload, extract):
                            started = True
                            yield text
                    else:
                        raise
                return
            except httpx.TimeoutException:
                last_err = ProviderError("upstream_timeout", "Nhà cung cấp AI phản hồi quá chậm. Thử lại nhé.", 504, retry=True)
            except httpx.HTTPError as e:
                last_err = ProviderError("upstream_unreachable", f"Không kết nối được nhà cung cấp AI ({type(e).__name__}).", 502, retry=True)
            except ProviderError as e:
                last_err = e
            if started or not last_err.retry or i == len(attempts) - 1:
                raise last_err
            await asyncio.sleep(1.0 + i)
    if last_err:
        raise last_err


async def _mock(messages: list[dict]) -> AsyncIterator[str]:
    """Chế độ thử nghiệm không cần API key: trả lời mẫu để kiểm tra app từ đầu đến cuối."""
    last = messages[-1]["content"] if messages else ""
    reply = (
        "### Chế độ thử nghiệm (mock)\n"
        "Backend đang chạy với **AI_PROVIDER=mock**, nên đây là câu trả lời mẫu, chưa phải AI thật.\n\n"
        f"- Tin nhắn của bạn có {len(last.split())} từ.\n"
        "- Đặt AI_PROVIDER và API key trên máy chủ để dùng gia sư AI thật.\n"
    )
    for i in range(0, len(reply), 12):
        await asyncio.sleep(0.02)
        yield reply[i:i + 12]
