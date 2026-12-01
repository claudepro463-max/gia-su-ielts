"""Đọc luồng Server-Sent Events của các nhà cung cấp AI (không phụ thuộc thư viện ngoài, dễ kiểm thử)."""
import json
from typing import Iterable


def iter_sse_data(lines: Iterable[str]):
    """Trả về từng chuỗi `data:` của một luồng SSE."""
    for raw in lines:
        line = raw.rstrip("\r")
        if line.startswith("data:"):
            yield line[5:].lstrip()


def anthropic_text(data: str) -> str:
    """Lấy chữ từ một sự kiện stream của Anthropic Messages API."""
    try:
        ev = json.loads(data)
    except ValueError:
        return ""
    if ev.get("type") == "content_block_delta":
        delta = ev.get("delta") or {}
        if delta.get("type") in (None, "text_delta"):
            return delta.get("text", "") or ""
    if ev.get("type") == "error":
        raise UpstreamEventError((ev.get("error") or {}).get("message", "upstream error"))
    return ""


def openai_text(data: str) -> str:
    """Lấy chữ từ một sự kiện stream kiểu OpenAI Chat Completions."""
    if data.strip() == "[DONE]":
        return ""
    try:
        ev = json.loads(data)
    except ValueError:
        return ""
    if "error" in ev:
        raise UpstreamEventError(str((ev.get("error") or {}).get("message", "upstream error")))
    out = []
    for ch in ev.get("choices") or []:
        delta = ch.get("delta") or {}
        if isinstance(delta.get("content"), str):
            out.append(delta["content"])
    return "".join(out)


def gemini_text(data: str) -> str:
    """Lấy chữ từ một sự kiện stream của Gemini streamGenerateContent?alt=sse."""
    try:
        ev = json.loads(data)
    except ValueError:
        return ""
    if "error" in ev:
        raise UpstreamEventError(str((ev.get("error") or {}).get("message", "upstream error")))
    out = []
    for cand in ev.get("candidates") or []:
        for part in ((cand.get("content") or {}).get("parts") or []):
            if isinstance(part.get("text"), str) and not part.get("thought"):
                out.append(part["text"])
    return "".join(out)


class UpstreamEventError(Exception):
    pass


def normalize_messages(messages: list[dict], max_messages: int = 20, max_chars: int = 24000) -> list[dict]:
    """Gộp các tin liên tiếp cùng vai, giữ lịch sử gần nhất và bắt đầu bằng tin của user."""
    clean: list[dict] = []
    for m in messages:
        role = m.get("role")
        content = str(m.get("content") or "").strip()
        if role not in ("user", "assistant") or not content:
            continue
        if clean and clean[-1]["role"] == role:
            clean[-1]["content"] += "\n\n" + content
        else:
            clean.append({"role": role, "content": content})
    clean = clean[-max_messages:]
    while clean and clean[0]["role"] != "user":
        clean.pop(0)
    total = 0
    kept: list[dict] = []
    for m in reversed(clean):
        total += len(m["content"])
        if total > max_chars and kept:
            break
        kept.append(m)
    kept.reverse()
    while kept and kept[0]["role"] != "user":
        kept.pop(0)
    return kept
