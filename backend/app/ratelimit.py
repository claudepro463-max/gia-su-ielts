"""Giới hạn lượt gọi AI theo thiết bị (bộ nhớ trong; đủ cho một máy chủ nhỏ)."""
import time
from collections import defaultdict, deque


class RateLimiter:
    def __init__(self, per_minute: int, per_day: int):
        self.per_minute = per_minute
        self.per_day = per_day
        self._hits: dict[str, deque] = defaultdict(deque)

    def check(self, key: str, now: float | None = None) -> tuple[bool, int]:
        """Trả về (được phép?, số giây nên chờ)."""
        now = time.time() if now is None else now
        q = self._hits[key]
        while q and now - q[0] > 86400:
            q.popleft()
        if self.per_day and len(q) >= self.per_day:
            return False, int(86400 - (now - q[0])) + 1
        recent = [t for t in q if now - t <= 60]
        if self.per_minute and len(recent) >= self.per_minute:
            return False, int(60 - (now - recent[0])) + 1
        q.append(now)
        if len(self._hits) > 50000:  # tránh phình bộ nhớ
            for k in list(self._hits)[:10000]:
                if not self._hits[k] or now - self._hits[k][-1] > 86400:
                    del self._hits[k]
        return True, 0
