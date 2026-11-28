import pytest

from apps.screen.models import ScreenConsent

pytestmark = pytest.mark.django_db

JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 50 + b"\xff\xd9"


def test_consent_requires_friendship(make_user, client_for):
    a, stranger = make_user(), make_user()
    r = client_for(a).post("/api/v1/screen/consent/", {"user_id": str(stranger.id), "enabled": True}, format="json")
    assert r.status_code == 400


def test_frame_upload_and_view_with_consent(make_user, client_for, befriend):
    owner, viewer, stranger = make_user(), make_user(), make_user()
    befriend(owner, viewer)
    # owner viewer'ga ruxsat beradi
    r = client_for(owner).post("/api/v1/screen/consent/", {"user_id": str(viewer.id), "enabled": True}, format="json")
    assert r.status_code == 200
    assert ScreenConsent.objects.filter(owner=owner, viewer=viewer).exists()

    # owner kadr yuboradi
    r = client_for(owner).post("/api/v1/screen/frame/", data=JPEG, content_type="image/jpeg")
    assert r.status_code == 204, r.content

    # viewer ko'ra oladi
    r = client_for(viewer).get(f"/api/v1/screen/{owner.id}/frame/")
    assert r.status_code == 200 and r["Content-Type"] == "image/jpeg"
    assert r.content == JPEG

    # begona ko'rolmaydi (404)
    assert client_for(stranger).get(f"/api/v1/screen/{owner.id}/frame/").status_code == 404

    # ruxsat o'chirilsa — ko'rolmaydi
    client_for(owner).post("/api/v1/screen/consent/", {"user_id": str(viewer.id), "enabled": False}, format="json")
    assert client_for(viewer).get(f"/api/v1/screen/{owner.id}/frame/").status_code == 404


def test_status_endpoint(make_user, client_for, befriend):
    owner, viewer = make_user(), make_user()
    befriend(owner, viewer)
    client_for(owner).post("/api/v1/screen/consent/", {"user_id": str(viewer.id), "enabled": True}, format="json")
    assert client_for(viewer).get(f"/api/v1/screen/{owner.id}/status/").json()["active"] is False
    client_for(owner).post("/api/v1/screen/frame/", data=JPEG, content_type="image/jpeg")
    assert client_for(viewer).get(f"/api/v1/screen/{owner.id}/status/").json()["active"] is True
