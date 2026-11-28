import pytest

from apps.places.models import PlaceEvent

from .conftest import point

pytestmark = pytest.mark.django_db

HOME = (41.3000, 69.2400)
FAR = (41.3500, 69.3000)


def test_geofence_enter_exit_notifies_owner(make_user, client_for, befriend):
    parent, kid = make_user("Ona"), make_user("Ali")
    befriend(parent, kid)
    r = client_for(parent).post(
        "/api/v1/places/",
        {
            "name": "Maktab",
            "lat": HOME[0],
            "lng": HOME[1],
            "radius_m": 200,
            "alerts": [{"user_id": str(kid.id), "on_enter": True, "on_exit": True}],
        },
        format="json",
    )
    assert r.status_code == 201, r.content
    ck = client_for(kid)
    ck.post("/api/v1/location/batch/", {"points": [point(*FAR, seconds_ago=60)]}, format="json")
    ck.post("/api/v1/location/batch/", {"points": [point(*HOME, seconds_ago=30)]}, format="json")
    ck.post("/api/v1/location/batch/", {"points": [point(*FAR)]}, format="json")
    types = list(PlaceEvent.objects.filter(user=kid).order_by("occurred_at").values_list("type", flat=True))
    assert types == ["enter", "exit"]
    notes = parent.notifications.filter(type="geofence")
    assert notes.count() == 2
    assert "Ali «Maktab»ga yetib keldi" in notes.last().body


def test_geofence_requires_consent(make_user, client_for, befriend):
    parent, kid = make_user(), make_user()
    befriend(parent, kid, share_ab=True, share_ba=False)  # kid ota-onaga ko'rsatmaydi
    client_for(parent).post(
        "/api/v1/places/",
        {"name": "Uy", "lat": HOME[0], "lng": HOME[1], "radius_m": 200, "alerts": [{"user_id": str(kid.id)}]},
        format="json",
    )
    client_for(kid).post("/api/v1/location/batch/", {"points": [point(*HOME)]}, format="json")
    assert not PlaceEvent.objects.filter(user=kid).exists()


def test_place_alerts_only_for_friends(make_user, client_for):
    a, stranger = make_user(), make_user()
    r = client_for(a).post(
        "/api/v1/places/",
        {"name": "Uy", "lat": HOME[0], "lng": HOME[1], "radius_m": 100, "alerts": [{"user_id": str(stranger.id)}]},
        format="json",
    )
    assert r.status_code == 400


def test_place_radius_validation(make_user, client_for):
    a = make_user()
    r = client_for(a).post("/api/v1/places/", {"name": "X", "lat": 41, "lng": 69, "radius_m": 10}, format="json")
    assert r.status_code == 400


def test_sos_reaches_friends_only(make_user, client_for, befriend):
    me, friend, stranger = make_user(), make_user(), make_user()
    befriend(me, friend)
    r = client_for(me).post("/api/v1/sos/", {"lat": 41.3, "lng": 69.2, "message": "Yordam!"}, format="json")
    assert r.status_code == 201, r.content
    assert friend.notifications.filter(type="sos").count() == 1
    assert stranger.notifications.count() == 0
    assert len(client_for(friend).get("/api/v1/sos/").json()) == 1
    sid = r.json()["id"]
    assert client_for(friend).post(f"/api/v1/sos/{sid}/resolve/").status_code == 404
    assert client_for(me).post(f"/api/v1/sos/{sid}/resolve/").json()["resolved_at"]
    assert client_for(friend).get("/api/v1/sos/").json() == []


def test_app_config_public(client):
    r = client.get("/api/v1/app/config/?platform=android")
    assert r.status_code == 200
    assert "min_version" in r.json()
