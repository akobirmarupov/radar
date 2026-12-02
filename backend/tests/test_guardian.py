import pytest

from apps.guardian.models import GuardianLink, PairingCode, SafetyAlert
from apps.notifications.models import Notification

pytestmark = pytest.mark.django_db


def _code(parent, client_for, label="Ali"):
    r = client_for(parent).post("/api/v1/guardian/pairing-code/", {"child_label": label}, format="json")
    assert r.status_code == 201, r.content
    return r.json()["code"]


def test_pair_requires_explicit_consent(make_user, client_for):
    parent, child = make_user("Ota"), make_user("Ali")
    code = _code(parent, client_for)
    # Rozilik bermasa — ulanmaydi
    r = client_for(child).post("/api/v1/guardian/pair/", {"code": code, "consent": False}, format="json")
    assert r.status_code == 400 and r.json()["code"] == "consent_required"
    assert not GuardianLink.objects.exists()


def test_pair_flow_and_transparency(make_user, client_for):
    parent, child = make_user("Ota"), make_user("Ali")
    code = _code(parent, client_for)
    r = client_for(child).post("/api/v1/guardian/pair/", {"code": code, "consent": True}, format="json")
    assert r.status_code == 201, r.content
    link = GuardianLink.objects.get()
    assert link.guardian == parent and link.child == child and link.child_consented_at is not None

    # Bola kim nazorat qilayotganini ochiq ko'radi (shaffoflik)
    sup = client_for(child).get("/api/v1/guardian/supervision/").json()
    assert sup["supervised"] is True
    assert sup["guardians"][0]["guardian"]["name"] == "Ota"

    # Ota-onaga xabar bordi
    assert Notification.objects.filter(user=parent, type="guardian_linked").exists()

    # Ikki tomon ham bog'lanishni ko'radi
    assert len(client_for(parent).get("/api/v1/guardian/links/?role=guardian").json()) == 1
    assert len(client_for(child).get("/api/v1/guardian/links/?role=child").json()) == 1


def test_invalid_and_expired_code(make_user, client_for):
    parent, child = make_user(), make_user()
    assert (
        client_for(child).post("/api/v1/guardian/pair/", {"code": "ZZZZZZ", "consent": True}, format="json").status_code
        == 400
    )
    code = _code(parent, client_for)
    pc = PairingCode.objects.get(code=code)
    from django.utils import timezone

    pc.expires_at = timezone.now() - timezone.timedelta(minutes=1)
    pc.save()
    r = client_for(child).post("/api/v1/guardian/pair/", {"code": code, "consent": True}, format="json")
    assert r.status_code == 400 and r.json()["code"] == "invalid_code"


def test_child_can_revoke(make_user, client_for):
    parent, child = make_user(), make_user()
    code = _code(parent, client_for)
    link_id = (
        client_for(child).post("/api/v1/guardian/pair/", {"code": code, "consent": True}, format="json").json()["id"]
    )
    # Bola o'zi uzadi
    r = client_for(child).delete(f"/api/v1/guardian/links/{link_id}/")
    assert r.status_code == 204
    assert GuardianLink.objects.get().status == GuardianLink.REVOKED
    assert client_for(child).get("/api/v1/guardian/supervision/").json()["supervised"] is False


def _link(parent, child, client_for):
    code = _code(parent, client_for)
    return client_for(child).post("/api/v1/guardian/pair/", {"code": code, "consent": True}, format="json").json()["id"]


def test_alert_flow(make_user, client_for):
    parent, child, other = make_user("Ota"), make_user("Ali"), make_user("Begona")
    link_id = _link(parent, child, client_for)

    payload = {
        "link": link_id,
        "category": "adult_content",
        "source": "web",
        "risk": "high",
        "title": "18+ sayt bloklandi",
        "site": "example-adult.com",
    }
    # Faqat o'z telefonidan (bola) yubora oladi
    assert client_for(other).post("/api/v1/guardian/alerts/", payload, format="json").status_code == 404
    r = client_for(child).post("/api/v1/guardian/alerts/", payload, format="json")
    assert r.status_code == 201, r.content

    # Ota-ona ko'radi + push bordi
    alerts = client_for(parent).get("/api/v1/guardian/alerts/").json()
    assert len(alerts) == 1 and alerts[0]["category"] == "adult_content"
    assert Notification.objects.filter(user=parent, type="safety_alert").exists()

    # Begona ota-ona sifatida ko'rolmaydi
    assert client_for(other).get("/api/v1/guardian/alerts/").json() == []

    # «Ko'rib chiqildi» belgilash
    aid = alerts[0]["id"]
    assert client_for(parent).post(f"/api/v1/guardian/alerts/{aid}/handled/").json()["handled_at"] is not None
    assert client_for(parent).get("/api/v1/guardian/alerts/?unhandled=1").json() == []


def test_category_filter_suppresses_push(make_user, client_for):
    parent, child = make_user(), make_user()
    link_id = _link(parent, child, client_for)
    # Ota-ona faqat 18+ toifasini yoqadi
    client_for(parent).patch(
        f"/api/v1/guardian/links/{link_id}/", {"alert_categories": ["adult_content"]}, format="json"
    )
    # Qimor hodisasi — yoziladi, lekin push yo'q
    client_for(child).post(
        "/api/v1/guardian/alerts/",
        {"link": link_id, "category": "gambling", "source": "web", "risk": "low", "title": "qimor sayt"},
        format="json",
    )
    assert SafetyAlert.objects.filter(category="gambling").exists()
    assert not Notification.objects.filter(type="safety_alert").exists()


def test_child_cannot_make_pairing_code_for_itself(make_user, client_for):
    parent = make_user()
    code = _code(parent, client_for)
    # O'zini ulashga urinish
    r = client_for(parent).post("/api/v1/guardian/pair/", {"code": code, "consent": True}, format="json")
    assert r.status_code == 400 and r.json()["code"] == "self_pair"


def test_pairing_preview(make_user, client_for):
    parent, child = make_user("Ota Aka"), make_user()
    code = _code(parent, client_for, label="Vali")
    r = client_for(child).get(f"/api/v1/guardian/pairing-code/{code}/preview/")
    assert r.status_code == 200
    assert r.json()["guardian_name"] == "Ota Aka" and r.json()["child_label"] == "Vali"
    assert client_for(child).get("/api/v1/guardian/pairing-code/BADCODE/preview/").status_code == 404
