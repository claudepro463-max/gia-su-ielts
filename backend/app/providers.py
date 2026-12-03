"""Kết nối tới nhà cung cấp AI. API key chỉ nằm ở biến môi trường của backend."""
import asyncio
import os
from typing import AsyncIterator

import httpx

from .sse import anthropic_text, gemini_text, iter_sse_data, openai_text, UpstreamEventError


class ProviderError(Exception):
    """Lỗi có mã để backend trả về cho app."""

    def __init__(self, code: str, message: str, status: int = 502):
        super().__init__(message)
        self.code = code
        self.message = message
        self.status = status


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
        raise ProviderError("upstream_rate_limited", "Nhà cung cấp AI đang giới hạn lượt dùng. Thử lại sau ít phút.", 503)
    if status == 404:
        raise ProviderError("upstream_model_not_found", "Nhà cung cấp AI không tìm thấy model. Đặt biến AI_MODEL trên máy chủ thành một model đang hoạt động (ví dụ gemini-3.5-flash).", 502)
    if status == 400:
        raise ProviderError("upstream_bad_request", "Nhà cung cấp AI từ chối yêu cầu: " + body[:300], 502)
    raise ProviderError("upstream_error", f"Nhà cung cấp AI lỗi (HTTP {status}).", 502)


async def _stream_sse(client: httpx.AsyncClient, method: str, url: str, headers: dict, payload: dict, extract) -> AsyncIterator[str]:
    async with client.stream(method, url, headers=headers, json=payload) as resp:
        if resp.status_code >= 400:
            body = (await resp.aread()).decode("utf-8", "replace")
            _raise_for_status(resp.status_code, body)
        buffer: list[str] = []
        async for line in resp.aiter_lines():
            buffer.append(line)
            for data in iter_sse_data(buffer):
                try:
                    text = extract(data)
                except UpstreamEventError as e:
                    raise ProviderError("upstream_error", str(e), 502)
                if text:
                    yield text
            buffer.clear()


async def stream_reply(system: str, messages: list[dict]) -> AsyncIterator[str]:
    """Trả về chữ của câu trả lời theo từng mảnh."""
    p = provider_name()
    if p == "mock":
        async for chunk in _mock(messages):
            yield chunk
        return
    if not provider_ready():
        raise ProviderError("not_configured", "Backend chưa có API key cho nhà cung cấp AI.", 503)
    timeout = httpx.Timeout(connect=15.0, read=120.0, write=30.0, pool=15.0)
    async with httpx.AsyncClient(timeout=timeout) as client:
        try:
            if p == "anthropic":
                gen = _stream_sse(
                    client, "POST", "https://api.anthropic.com/v1/messages",
                    {"x-api-key": os.environ["ANTHROPIC_API_KEY"], "anthropic-version": "2023-06-01", "content-type": "application/json"},
                    {"model": model_name(), "max_tokens": _max_tokens(), "system": system, "messages": messages, "stream": True},
                    anthropic_text,
                )
            elif p == "openai":
                base = (os.getenv("OPENAI_BASE_URL") or "https://api.openai.com/v1").rstrip("/")
                gen = _stream_sse(
                    client, "POST", base + "/chat/completions",
                    {"Authorization": "Bearer " + os.environ["OPENAI_API_KEY"], "content-type": "application/json"},
                    {"model": model_name(), "max_tokens": _max_tokens(), "stream": True,
                     "messages": [{"role": "system", "content": system}] + messages},
                    openai_text,
                )
            elif p == "gemini":
                contents = [{"role": "model" if m["role"] == "assistant" else "user", "parts": [{"text": m["content"]}]} for m in messages]
                gen = _stream_sse(
                    client, "POST",
                    f"https://generativelanguage.googleapis.com/v1beta/models/{model_name()}:streamGenerateContent?alt=sse",
                    {"x-goog-api-key": os.environ["GEMINI_API_KEY"], "content-type": "application/json"},
                    {"systemInstruction": {"parts": [{"text": system}]}, "contents": contents,
                     "generationConfig": {"maxOutputTokens": _max_tokens()}},
                    gemini_text,
                )
            else:
                raise ProviderError("not_configured", f"AI_PROVIDER '{p}' không được hỗ trợ.", 503)
            async for text in gen:
                yield text
        except httpx.TimeoutException:
            raise ProviderError("upstream_timeout", "Nhà cung cấp AI phản hồi quá chậm. Thử lại nhé.", 504)
        except httpx.HTTPError as e:
            raise ProviderError("upstream_unreachable", f"Không kết nối được nhà cung cấp AI ({type(e).__name__}).", 502)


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
