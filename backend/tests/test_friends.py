import pytest

from apps.friends.models import Friendship, Invite

pytestmark = pytest.mark.django_db


def test_invite_by_phone_accept_flow(make_user, client_for):
    a, b = make_user("Ali"), make_user("Vali")
    ca, cb = client_for(a), client_for(b)

    r = ca.post("/api/v1/friends/invite/", {"phone": b.phone}, format="json")
    assert r.status_code == 201, r.content
    assert r.json()["status"] == "pending"
    fid = r.json()["friendship_id"]

    # pending holatda joylashuv ko'rinmaydi
    lst = cb.get("/api/v1/friends/").json()
    assert lst[0]["direction"] == "incoming" and lst[0]["location"] is None

    # A taklifni o'zi qabul qila olmaydi
    assert ca.post(f"/api/v1/friends/{fid}/accept/").status_code == 400

    r = cb.post(f"/api/v1/friends/{fid}/accept/", {"share": True}, format="json")
    assert r.status_code == 200, r.content
    assert Friendship.objects.get(id=fid).status == Friendship.ACCEPTED
    assert b.notifications.count() == 1 and a.notifications.filter(type="friend_accepted").exists()


def test_invite_unknown_phone_creates_invite_code(make_user, client_for):
    a = make_user()
    r = client_for(a).post("/api/v1/friends/invite/", {"phone": "+998977777777"}, format="json")
    assert r.json()["status"] == "invited"
    assert Invite.objects.filter(inviter=a, phone="+998977777777").exists()


def test_invite_by_code(make_user, client_for):
    a, b = make_user(), make_user()
    code = client_for(a).get("/api/v1/friends/invite-code/").json()["code"]
    r = client_for(b).post("/api/v1/friends/invite/", {"code": code}, format="json")
    assert r.status_code == 201 and r.json()["status"] == "accepted"
    assert Friendship.between(a, b).status == Friendship.ACCEPTED
    # o'z kodingiz
    r = client_for(a).post("/api/v1/friends/invite/", {"code": code}, format="json")
    assert r.status_code == 400


def test_decline_and_block(make_user, client_for):
    a, b = make_user(), make_user()
    fid = client_for(a).post("/api/v1/friends/invite/", {"phone": b.phone}, format="json").json()["friendship_id"]
    assert client_for(b).post(f"/api/v1/friends/{fid}/decline/").status_code == 204
    # qayta taklif
    fid = client_for(a).post("/api/v1/friends/invite/", {"phone": b.phone}, format="json").json()["friendship_id"]
    assert client_for(b).post(f"/api/v1/friends/{fid}/block/").status_code == 200
    # bloklangandan keyin A qayta taklif yubora olmaydi va bloklashni ko'rmaydi
    r = client_for(a).post("/api/v1/friends/invite/", {"phone": b.phone}, format="json")
    assert r.status_code == 400 and r.json()["code"] == "cannot_invite"
    assert client_for(a).get("/api/v1/friends/").json() == []


def test_stranger_cannot_touch_friendship(make_user, client_for, befriend):
    a, b, c = make_user(), make_user(), make_user()
    f = befriend(a, b)
    cc = client_for(c)
    assert cc.post(f"/api/v1/friends/{f.id}/block/").status_code == 404
    assert cc.delete(f"/api/v1/friends/{f.id}/").status_code == 404
    assert cc.patch(f"/api/v1/friends/{f.id}/sharing/", {"share": False}, format="json").status_code == 404


def test_sharing_toggle_is_per_direction(make_user, client_for, befriend):
    a, b = make_user(), make_user()
    f = befriend(a, b)
    r = client_for(b).patch(f"/api/v1/friends/{f.id}/sharing/", {"share": False}, format="json")
    assert r.status_code == 200
    f.refresh_from_db()
    assert f.share_from_to is True and f.share_to_from is False


def test_circle_only_friends(make_user, client_for, befriend):
    a, b, c = make_user(), make_user(), make_user()
    befriend(a, b)
    ca = client_for(a)
    r = ca.post("/api/v1/circles/", {"name": "Oila", "member_ids": [str(b.id)]}, format="json")
    assert r.status_code == 201, r.content
    assert len(r.json()["members"]) == 2
    r = ca.post("/api/v1/circles/", {"name": "Begona", "member_ids": [str(c.id)]}, format="json")
    assert r.status_code == 400
    # b circle'ni ko'radi, lekin o'zgartira olmaydi
    cid = ca.get("/api/v1/circles/").json()[0]["id"]
    cb = client_for(b)
    assert cb.get("/api/v1/circles/").status_code == 200
    assert cb.patch(f"/api/v1/circles/{cid}/", {"name": "X"}, format="json").status_code == 403


def test_circle_sharing_bulk(make_user, client_for, befriend):
    a, b = make_user(), make_user()
    f = befriend(a, b)
    ca = client_for(a)
    cid = ca.post("/api/v1/circles/", {"name": "Oila", "member_ids": [str(b.id)]}, format="json").json()["id"]
    assert ca.patch(f"/api/v1/circles/{cid}/sharing/", {"share": False}, format="json").status_code == 200
    f.refresh_from_db()
    assert f.share_from_to is False
