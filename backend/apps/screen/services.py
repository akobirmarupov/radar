import time

from django.core.cache import cache

FRAME_TTL = 60  # soniya
MAX_FRAME_BYTES = 800_000  # ~0.8 MB (bitta kadr)


def _key(user_id):
    return f"screen:frame:{user_id}"


def _meta_key(user_id):
    return f"screen:meta:{user_id}"


def save_frame(user_id, data: bytes):
    cache.set(_key(user_id), data, FRAME_TTL)
    cache.set(_meta_key(user_id), {"ts": time.time(), "size": len(data)}, FRAME_TTL)


def get_frame(user_id):
    return cache.get(_key(user_id))


def frame_meta(user_id):
    return cache.get(_meta_key(user_id))
