"""Backend Gia sư IELTS: nhận tin nhắn từ app Android, gọi AI, trả lời dạng luồng chữ."""
import os
import secrets

from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.responses import JSONResponse, StreamingResponse
from pydantic import BaseModel, Field

from .prompts import build_system_prompt, clamp_band
from .providers import ProviderError, model_name, provider_name, provider_ready, stream_reply
from .ratelimit import RateLimiter
from .sse import normalize_messages

APP_VERSION = "1.0.0"


def _int_env(name: str, default: int) -> int:
    try:
        return int(os.getenv(name, str(default)))
    except ValueError:
        return default


limiter = RateLimiter(_int_env("RATE_LIMIT_PER_MIN", 12), _int_env("RATE_LIMIT_PER_DAY", 300))
MAX_INPUT_CHARS = _int_env("MAX_INPUT_CHARS", 12000)

app = FastAPI(title="Gia su IELTS API", version=APP_VERSION)


class ChatMessage(BaseModel):
    role: str = Field(pattern="^(user|assistant)$")
    content: str = Field(max_length=40000)


class ChatRequest(BaseModel):
    messages: list[ChatMessage] = Field(min_length=1, max_length=60)
    band: float | None = 4.0


def _error(status: int, code: str, message: str, headers: dict | None = None):
    return JSONResponse({"error": {"code": code, "message": message}}, status_code=status, headers=headers)


@app.exception_handler(HTTPException)
async def _http_exc(_, exc: HTTPException):
    detail = exc.detail if isinstance(exc.detail, dict) else {"code": "error", "message": str(exc.detail)}
    return _error(exc.status_code, detail.get("code", "error"), detail.get("message", ""), getattr(exc, "headers", None))


def _check_token(token: str | None) -> None:
    expected = os.getenv("APP_TOKEN")
    if expected and not (token and secrets.compare_digest(token, expected)):
        raise HTTPException(401, {"code": "unauthorized", "message": "Mã ứng dụng (App token) không đúng."})


@app.get("/health")
async def health():
    return {
        "ok": True,
        "version": APP_VERSION,
        "provider": provider_name(),
        "model": model_name(),
        "ready": provider_ready(),
        "token_required": bool(os.getenv("APP_TOKEN")),
    }


@app.post("/v1/chat")
async def chat(
    req: ChatRequest,
    request: Request,
    x_app_token: str | None = Header(default=None),
    x_device_id: str | None = Header(default=None),
):
    _check_token(x_app_token)
    key = (x_device_id or "")[:64] or (request.client.host if request.client else "unknown")
    ok, wait = limiter.check(key)
    if not ok:
        raise HTTPException(429, {"code": "rate_limited", "message": f"Bạn đã dùng hết lượt hỏi AI tạm thời. Thử lại sau khoảng {wait} giây."}, headers={"Retry-After": str(wait)})
    if req.messages[-1].role != "user":
        raise HTTPException(400, {"code": "bad_request", "message": "Tin nhắn cuối phải là của học viên."})
    if len(req.messages[-1].content) > MAX_INPUT_CHARS:
        raise HTTPException(400, {"code": "too_long", "message": f"Tin nhắn quá dài (tối đa {MAX_INPUT_CHARS} ký tự)."})
    messages = normalize_messages([m.model_dump() for m in req.messages])
    if not messages:
        raise HTTPException(400, {"code": "bad_request", "message": "Không có nội dung để gửi."})
    system = build_system_prompt(clamp_band(req.band))

    gen = stream_reply(system, messages)
    try:
        first = await gen.__anext__()
    except StopAsyncIteration:
        first = ""
    except ProviderError as e:
        raise HTTPException(e.status, {"code": e.code, "message": e.message})

    async def body():
        if first:
            yield first.encode("utf-8")
        try:
            async for chunk in gen:
                yield chunk.encode("utf-8")
        except ProviderError as e:
            # Đã gửi một phần câu trả lời: báo lỗi ngay trong luồng chữ.
            yield f"\n\n[Lỗi: {e.message}]".encode("utf-8")

    return StreamingResponse(body(), media_type="text/plain; charset=utf-8", headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})
