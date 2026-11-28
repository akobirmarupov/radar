from datetime import timedelta

import pytest
from django.core.cache import cache
from django.utils import timezone
from rest_framework.test import APIClient
from rest_framework_simplejwt.tokens import RefreshToken

from apps.accounts.models import User
from apps.friends.models import Friendship


@pytest.fixture(autouse=True)
def _clear_cache():
    cache.clear()
    yield
    cache.clear()


@pytest.fixture
def make_user(db):
    counter = {"n": 0}

    def _make(name=None, **extra):
        counter["n"] += 1
        n = counter["n"]
        return User.objects.create_user(phone=f"+99890000{n:04d}", full_name=name or f"User {n}", **extra)

    return _make


@pytest.fixture
def client_for():
    def _client(user):
        c = APIClient()
        c.credentials(HTTP_AUTHORIZATION=f"Bearer {RefreshToken.for_user(user).access_token}")
        return c

    return _client


@pytest.fixture
def befriend():
    def _f(a, b, share_ab=True, share_ba=True):
        return Friendship.objects.create(
            from_user=a, to_user=b, status=Friendship.ACCEPTED, share_from_to=share_ab, share_to_from=share_ba
        )

    return _f


def point(lat=41.2995, lng=69.2401, seconds_ago=0, **extra):
    ts = timezone.now() - timedelta(seconds=seconds_ago)
    return {
        "lat": lat,
        "lng": lng,
        "accuracy": 8.5,
        "speed": 1.2,
        "heading": 90,
        "battery": 76,
        "charging": False,
        "activity": "walking",
        "ts": ts.isoformat(),
        **extra,
    }
