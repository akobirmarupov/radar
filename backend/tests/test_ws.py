import pytest
from channels.db import database_sync_to_async
from channels.testing import WebsocketCommunicator
from rest_framework_simplejwt.tokens import RefreshToken

from config.asgi import application

pytestmark = [pytest.mark.django_db(transaction=True), pytest.mark.asyncio]


def _token(user):
    return str(RefreshToken.for_user(user).access_token)


async def _connect(user=None, token=None):
    tok = token if token is not None else _token(user)
    comm = WebsocketCommunicator(application, f"/ws/location/?token={tok}")
    connected, _ = await comm.connect()
    assert connected
    return comm


async def _drain(comm, until_type, limit=10):
    for _ in range(limit):
        msg = await comm.receive_json_from(timeout=3)
        if msg.get("type") == until_type:
            return msg
    raise AssertionError(f"{until_type} kelmadi")


@pytest.fixture
def users(make_user, befriend):
    def _make():
        owner, friend, stranger = make_user("Owner"), make_user("Friend"), make_user("Stranger")
        befriend(owner, friend)
        return owner, friend, stranger

    return database_sync_to_async(_make)


async def test_invalid_token_closes_4401():
    comm = WebsocketCommunicator(application, "/ws/location/?token=bad")
    connected, _ = await comm.connect()
    out = await comm.receive_output(timeout=3)
    assert out["type"] == "websocket.close" and out["code"] == 4401
    await comm.disconnect()


async def test_location_reaches_friend_not_stranger(users):
    from .conftest import point

    owner, friend, stranger = await users()
    c_friend = await _connect(friend)
    await _drain(c_friend, "snapshot")
    c_stranger = await _connect(stranger)
    await _drain(c_stranger, "snapshot")

    c_owner = await _connect(owner)
    await _drain(c_owner, "snapshot")
    # friend owner online bo'lganini ko'radi
    pres = await _drain(c_friend, "presence")
    assert pres["user_id"] == str(owner.id) and pres["online"] is True

    await c_owner.send_json_to({"type": "location", **point()})
    ack = await _drain(c_owner, "ack")
    assert ack["type"] == "ack"

    upd = await _drain(c_friend, "location.update")
    assert upd["user_id"] == str(owner.id)
    assert abs(upd["lat"] - 41.2995) < 1e-4
    assert await c_stranger.receive_nothing(timeout=0.5)

    await c_owner.disconnect()
    pres = await _drain(c_friend, "presence")
    assert pres["online"] is False
    await c_friend.disconnect()
    await c_stranger.disconnect()


async def test_ping_pong_and_rate_limit(users):
    owner, _, _ = await users()
    c = await _connect(owner)
    await _drain(c, "snapshot")
    await c.send_json_to({"type": "ping"})
    assert (await _drain(c, "pong"))["type"] == "pong"
    for _ in range(3):
        await c.send_json_to({"type": "ping"})
    msgs = [await c.receive_json_from(timeout=3) for _ in range(3)]
    assert any(m.get("code") == "rate_limited" for m in msgs)
    await c.disconnect()


async def test_snapshot_contains_friend_location(users, client_for):
    from .conftest import point

    owner, friend, _ = await users()

    def _post():
        client_for(owner).post("/api/v1/location/batch/", {"points": [point()]}, format="json")

    await database_sync_to_async(_post)()
    c = await _connect(friend)
    snap = await _drain(c, "snapshot")
    assert [f["user_id"] for f in snap["friends"]] == [str(owner.id)]
    await c.disconnect()
