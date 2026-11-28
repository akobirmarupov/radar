import pytest
from django.utils import timezone

from apps.core.models import AuditLog
from apps.locations.models import LastLocation, LocationHistory

from .conftest import point

pytestmark = pytest.mark.django_db


def test_batch_updates_last_and_history(make_user, client_for):
    u = make_user()
    pts = [point(41.30, 69.24, seconds_ago=60), point(41.31, 69.25, seconds_ago=30), point(41.32, 69.26, seconds_ago=0)]
    r = client_for(u).post("/api/v1/location/batch/", {"points": pts}, format="json")
    assert r.status_code == 200, r.content
    assert r.json() == {"accepted": 3, "rejected": 0}
    last = LastLocation.objects.get(user=u)
    assert round(last.lat, 2) == 41.32
    assert LocationHistory.objects.filter(user=u).count() == 3


def test_history_throttled_when_not_moving(make_user, client_for):
    u = make_user()
    pts = [point(seconds_ago=10), point(seconds_ago=5), point(seconds_ago=0)]
    client_for(u).post("/api/v1/location/batch/", {"points": pts}, format="json")
    assert LocationHistory.objects.filter(user=u).count() == 1


def test_old_point_does_not_override_last(make_user, client_for):
    u = make_user()
    c = client_for(u)
    c.post("/api/v1/location/batch/", {"points": [point(41.5, 69.5, seconds_ago=0)]}, format="json")
    c.post("/api/v1/location/batch/", {"points": [point(41.0, 69.0, seconds_ago=600)]}, format="json")
    assert round(LastLocation.objects.get(user=u).lat, 1) == 41.5


def test_invalid_points_rejected(make_user, client_for):
    u = make_user()
    c = client_for(u)
    r = c.post("/api/v1/location/batch/", {"points": [point(lat=200)]}, format="json")
    assert r.status_code == 400
    future = (timezone.now() + timezone.timedelta(hours=2)).isoformat()
    r = c.post("/api/v1/location/batch/", {"points": [point(ts=future)]}, format="json")
    assert r.json() == {"accepted": 0, "rejected": 1}
    r = c.post("/api/v1/location/batch/", {"points": [point()] * 101}, format="json")
    assert r.status_code == 400


def test_low_accuracy_flagged_and_not_in_history(make_user, client_for):
    u = make_user()
    client_for(u).post("/api/v1/location/batch/", {"points": [point(accuracy=500)]}, format="json")
    assert LastLocation.objects.get(user=u).low_confidence is True
    assert LocationHistory.objects.filter(user=u).count() == 0


def test_live_and_history_permissions(make_user, client_for, befriend):
    owner, friend, stranger, oneway = make_user(), make_user(), make_user(), make_user()
    befriend(owner, friend)
    befriend(owner, oneway, share_ab=False, share_ba=True)  # owner oneway'ga ko'rsatmaydi
    client_for(owner).post("/api/v1/location/batch/", {"points": [point()]}, format="json")

    assert len(client_for(friend).get("/api/v1/location/live/").json()) == 1
    assert client_for(stranger).get("/api/v1/location/live/").json() == []
    assert client_for(oneway).get("/api/v1/location/live/").json() == []

    url = f"/api/v1/location/{owner.id}/history/"
    assert client_for(friend).get(url).status_code == 200
    assert client_for(stranger).get(url).status_code == 404
    assert client_for(oneway).get(url).status_code == 404
    assert AuditLog.objects.filter(actor=friend, target_user=owner, action="history.view").count() == 1


def test_paused_sharing_hides_location(make_user, client_for, befriend):
    owner, friend = make_user(), make_user()
    befriend(owner, friend)
    client_for(owner).post("/api/v1/location/batch/", {"points": [point()]}, format="json")
    paused = (timezone.now() + timezone.timedelta(hours=1)).isoformat()
    client_for(owner).patch("/api/v1/me/", {"settings": {"paused_until": paused}}, format="json")
    assert client_for(friend).get("/api/v1/location/live/").json() == []
    assert client_for(friend).get(f"/api/v1/location/{owner.id}/history/").status_code == 404
    friends = client_for(friend).get("/api/v1/friends/").json()
    assert friends[0]["location"] is None


def test_blur_mode(make_user, client_for, befriend):
    owner, friend = make_user(), make_user()
    befriend(owner, friend)
    owner.settings = {"blur": True}
    owner.save()
    client_for(owner).post("/api/v1/location/batch/", {"points": [point(41.299512, 69.240173)]}, format="json")
    loc = client_for(friend).get("/api/v1/location/live/").json()[0]
    assert loc["blurred"] is True
    assert loc["lat"] != 41.299512 and abs(loc["lat"] - 41.2995) < 0.01
    assert loc["accuracy"] is None
    hist = client_for(friend).get(f"/api/v1/location/{owner.id}/history/").json()
    assert hist["points"] == []


def test_low_battery_notification(make_user, client_for, befriend):
    owner, friend = make_user(), make_user()
    befriend(owner, friend)
    c = client_for(owner)
    c.post("/api/v1/location/batch/", {"points": [point(battery=20, seconds_ago=30)]}, format="json")
    c.post("/api/v1/location/batch/", {"points": [point(battery=14)]}, format="json")
    assert friend.notifications.filter(type="low_battery").count() == 1


def test_paused_user_points_not_stored(make_user, client_for):
    u = make_user()
    u.settings = {"paused_until": "forever"}
    u.save()
    r = client_for(u).post("/api/v1/location/batch/", {"points": [point()]}, format="json")
    assert r.json()["paused"] is True
    assert not LastLocation.objects.filter(user=u).exists()
    assert not LocationHistory.objects.filter(user=u).exists()
