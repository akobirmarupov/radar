"""Oila nazorati — biznes-mantiq: juftlash (pairing) va ogohlantirishlar."""

from django.db import transaction
from django.utils import timezone

from apps.core.exceptions import AppError
from apps.core.models import AuditLog
from apps.notifications.services import notify

from .models import GuardianLink, PairingCode, SafetyAlert


def create_pairing_code(guardian, child_label: str = "") -> PairingCode:
    # Eski ishlatilmagan kodlarni tozalab, bitta faol kod qoldiramiz
    PairingCode.objects.filter(guardian=guardian, used_at__isnull=True).update(expires_at=timezone.now())
    return PairingCode.objects.create(guardian=guardian, child_label=child_label[:80])


@transaction.atomic
def redeem_pairing_code(child, code: str, consent: bool) -> GuardianLink:
    """Bola o'z telefonida kodni kiritadi va ochiq rozilik bildiradi."""
    if not consent:
        raise AppError("consent_required", "Nazoratga rozilik berilishi shart")
    code = (code or "").strip().upper()
    pc = PairingCode.objects.select_for_update().filter(code=code).first()
    if not pc or not pc.is_valid():
        raise AppError("invalid_code", "Kod noto'g'ri yoki muddati o'tgan")
    if pc.guardian_id == child.id:
        raise AppError("self_pair", "O'zingizni nazorat qila olmaysiz")

    existing = GuardianLink.objects.filter(guardian=pc.guardian, child=child, status=GuardianLink.ACTIVE).first()
    if existing:
        pc.used_at = timezone.now()
        pc.save(update_fields=["used_at"])
        return existing

    link = GuardianLink.objects.create(
        guardian=pc.guardian,
        child=child,
        child_label=pc.child_label,
        status=GuardianLink.ACTIVE,
        child_consented_at=timezone.now(),
    )
    pc.used_at = timezone.now()
    pc.save(update_fields=["used_at"])

    AuditLog.objects.create(actor=child, action="guardian.linked", target_user=pc.guardian, data={"link": str(link.id)})
    notify(
        pc.guardian,
        "guardian_linked",
        "Nazorat ulandi",
        f"{child.full_name or child.phone} telefoni nazoratga ulandi.",
        {"link_id": str(link.id)},
        high_priority=True,
    )
    return link


def revoke_link(link: GuardianLink, by_user):
    other = link.other(by_user)
    link.revoke(by_user)
    AuditLog.objects.create(actor=by_user, action="guardian.revoked", target_user=other, data={"link": str(link.id)})
    notify(
        other,
        "guardian_revoked",
        "Nazorat uzildi",
        f"{by_user.full_name or by_user.phone} nazorat bog'lanishini uzdi.",
        {"link_id": str(link.id)},
    )


def record_alert(link: GuardianLink, **fields) -> SafetyAlert:
    """Bola telefonida aniqlangan hodisa → ota-onaga ogohlantirish."""
    categories = link.alert_categories or []
    if categories and fields.get("category") not in categories:
        # Ota-ona bu toifani o'chirib qo'ygan — yozib qo'yamiz, lekin push yubormaymiz
        return SafetyAlert.objects.create(link=link, **fields)

    alert = SafetyAlert.objects.create(link=link, **fields)
    child = link.child
    label = link.child_label or child.full_name or child.phone
    high = alert.risk == SafetyAlert.HIGH
    notify(
        link.guardian,
        "safety_alert",
        f"⚠️ {label}: {alert.get_category_display()}",
        alert.title,
        {
            "alert_id": str(alert.id),
            "link_id": str(link.id),
            "category": alert.category,
            "risk": alert.risk,
        },
        high_priority=high,
    )
    return alert
