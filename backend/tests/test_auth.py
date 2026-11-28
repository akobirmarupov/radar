import pytest
from django.test import override_settings

from apps.accounts import otp
from apps.accounts.models import Device, OTPCode, User
from apps.core.exceptions import AppError

pytestmark = pytest.mark.django_db


def test_normalize_phone():
    assert otp.normalize_phone("90 123 45 67") == "+998901234567"
    assert otp.normalize_phone("+998 (90) 123-45-67") == "+998901234567"
    assert otp.normalize_phone("998901234567") == "+998901234567"
    with pytest.raises(AppError):
        otp.normalize_phone("abc")


def test_otp_flow_creates_user_and_tokens(client):
    r = client.post("/api/v1/auth/otp/request/", {"phone": "+998901112233"}, content_type="application/json")
    assert r.status_code == 200, r.content
    code = otp.request_otp("+998901112233")._plain_code  # yangi kod (eskisi bekor bo'ladi)

    r = client.post(
        "/api/v1/auth/otp/verify/",
        {
            "phone": "+998901112233",
            "code": code,
            "device": {"device_id": "d1", "platform": "android", "fcm_token": "t1"},
        },
        content_type="application/json",
    )
    assert r.status_code == 200, r.content
    data = r.json()
    assert data["access"] and data["refresh"]
    assert data["is_new"] is True
    user = User.objects.get(phone="+998901112233")
    assert Device.objects.filter(user=user, device_id="d1", fcm_token="t1").exists()

    # token bilan profil
    r = client.get("/api/v1/me/", HTTP_AUTHORIZATION=f"Bearer {data['access']}")
    assert r.status_code == 200
    assert r.json()["phone"] == "+998901112233"


def test_otp_wrong_code_blocks_after_5_attempts(client):
    otp.request_otp("+998901112244")
    for _ in range(5):
        r = client.post(
            "/api/v1/auth/otp/verify/", {"phone": "+998901112244", "code": "000000"}, content_type="application/json"
        )
        assert r.status_code in (400, 429)
    assert OTPCode.objects.get(phone="+998901112244").used is True
    r = client.post(
        "/api/v1/auth/otp/verify/", {"phone": "+998901112244", "code": "000000"}, content_type="application/json"
    )
    assert r.json()["code"] in ("otp_expired", "otp_blocked")


def test_otp_rate_limit_per_phone(client):
    for _ in range(5):
        assert (
            client.post(
                "/api/v1/auth/otp/request/", {"phone": "+998901112255"}, content_type="application/json"
            ).status_code
            == 200
        )
    r = client.post("/api/v1/auth/otp/request/", {"phone": "+998901112255"}, content_type="application/json")
    assert r.status_code == 429
    assert r.json()["code"] == "otp_rate_limited"


@override_settings(OTP_TEST_CODE="111111")
def test_otp_test_code(client):
    r = client.post(
        "/api/v1/auth/otp/verify/", {"phone": "+998901112266", "code": "111111"}, content_type="application/json"
    )
    assert r.status_code == 200


def test_refresh_rotation_and_logout(client):
    code = otp.request_otp("+998901112277")._plain_code
    tokens = client.post(
        "/api/v1/auth/otp/verify/", {"phone": "+998901112277", "code": code}, content_type="application/json"
    ).json()
    r = client.post("/api/v1/auth/token/refresh/", {"refresh": tokens["refresh"]}, content_type="application/json")
    assert r.status_code == 200
    new = r.json()
    assert new["refresh"] != tokens["refresh"]
    # eski refresh endi ishlamaydi
    r = client.post("/api/v1/auth/token/refresh/", {"refresh": tokens["refresh"]}, content_type="application/json")
    assert r.status_code == 401

    r = client.post(
        "/api/v1/auth/logout/",
        {"refresh": new["refresh"]},
        content_type="application/json",
        HTTP_AUTHORIZATION=f"Bearer {new['access']}",
    )
    assert r.status_code == 204
    r = client.post("/api/v1/auth/token/refresh/", {"refresh": new["refresh"]}, content_type="application/json")
    assert r.status_code == 401


def test_update_profile_and_settings(make_user, client_for):
    u = make_user()
    c = client_for(u)
    r = c.patch("/api/v1/me/", {"full_name": "Ali", "settings": {"blur": True}}, format="json")
    assert r.status_code == 200, r.content
    assert r.json()["full_name"] == "Ali"
    assert r.json()["settings"]["blur"] is True
    r = c.patch("/api/v1/me/", {"settings": {"hack": 1}}, format="json")
    assert r.status_code == 400


def test_pause_sharing(make_user, client_for):
    u = make_user()
    c = client_for(u)
    c.patch("/api/v1/me/", {"settings": {"paused_until": "forever"}}, format="json")
    u.refresh_from_db()
    assert u.is_sharing_active() is False
    c.patch("/api/v1/me/", {"settings": {"paused_until": None}}, format="json")
    u.refresh_from_db()
    assert u.is_sharing_active() is True


def test_delete_account_removes_location_data(make_user, client_for, befriend):
    from tests.conftest import point

    u, f = make_user(), make_user()
    befriend(u, f)
    c = client_for(u)
    assert c.post("/api/v1/location/batch/", {"points": [point()]}, format="json").status_code == 200
    r = c.delete("/api/v1/me/")
    assert r.status_code == 204
    u.refresh_from_db()
    assert u.is_active is False
    assert u.deleted_at is not None
    from apps.friends.models import Friendship
    from apps.locations.models import LastLocation, LocationHistory

    assert not LastLocation.objects.filter(user=u).exists()
    assert not LocationHistory.objects.filter(user=u).exists()
    assert not Friendship.objects.filter(from_user=u).exists()


def test_unified_error_format(client):
    r = client.get("/api/v1/me/")
    assert r.status_code == 401
    assert set(r.json()) == {"code", "detail"}


@override_settings(QUICK_AUTH=True)
def test_quick_auth_no_sms(client):
    r = client.post(
        "/api/v1/auth/quick/",
        {"phone": "+998901119999", "full_name": "Test Aka", "device": {"device_id": "d9"}},
        content_type="application/json",
    )
    assert r.status_code == 200, r.content
    assert r.json()["access"] and r.json()["user"]["full_name"] == "Test Aka"
    r2 = client.post("/api/v1/auth/quick/", {"phone": "+998901119999"}, content_type="application/json")
    assert r2.json()["user"]["full_name"] == "Test Aka"


def test_quick_auth_disabled_by_default(client):
    r = client.post("/api/v1/auth/quick/", {"phone": "+998901118888"}, content_type="application/json")
    assert r.status_code == 403
