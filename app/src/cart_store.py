"""Cart storage.

Carts are keyed by a per-client cart id so users never see each other's carts.
Production uses Redis (set REDIS_URL) so carts are shared across gunicorn workers
and pods. Without REDIS_URL an in-process store is used — fine for local dev and
tests, but carts are lost on restart and not shared between replicas.
"""
import json
import logging
import os
import threading
from typing import Dict, List

CART_TTL_SECONDS = int(os.environ.get("CART_TTL_SECONDS", "86400"))
MAX_CART_ITEMS = 100


class CartFullError(Exception):
    pass


class InMemoryCartStore:
    def __init__(self):
        self._carts: Dict[str, List[dict]] = {}
        self._lock = threading.Lock()

    def get(self, cart_id: str) -> List[dict]:
        with self._lock:
            return list(self._carts.get(cart_id, []))

    def add(self, cart_id: str, item: dict) -> None:
        with self._lock:
            items = self._carts.setdefault(cart_id, [])
            if len(items) >= MAX_CART_ITEMS:
                raise CartFullError()
            items.append(item)

    def clear_all(self) -> None:
        with self._lock:
            self._carts.clear()

    def ping(self) -> bool:
        return True


class RedisCartStore:
    def __init__(self, url: str):
        import redis  # imported lazily so local dev doesn't need a Redis server

        self._redis = redis.Redis.from_url(url, socket_timeout=2, socket_connect_timeout=2)

    @staticmethod
    def _key(cart_id: str) -> str:
        return f"cart:{cart_id}"

    def get(self, cart_id: str) -> List[dict]:
        return [json.loads(raw) for raw in self._redis.lrange(self._key(cart_id), 0, -1)]

    def add(self, cart_id: str, item: dict) -> None:
        key = self._key(cart_id)
        if self._redis.llen(key) >= MAX_CART_ITEMS:
            raise CartFullError()
        pipe = self._redis.pipeline()
        pipe.rpush(key, json.dumps(item))
        pipe.expire(key, CART_TTL_SECONDS)
        pipe.execute()

    def ping(self) -> bool:
        try:
            return bool(self._redis.ping())
        except Exception:  # nosec B110
            return False


def build_cart_store():
    url = os.environ.get("REDIS_URL")
    if url:
        return RedisCartStore(url)
    logging.getLogger(__name__).warning(
        "REDIS_URL not set: using in-process cart store (not shared across workers/pods)"
    )
    return InMemoryCartStore()
