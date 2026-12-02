"""Oila xavfsizligi — ochiq (shaffof) ota-ona nazorati.

Tamoyillar (stalkerware EMAS):
  * Faqat ikki tomonlama ROZILIK bilan: ota-ona kod yaratadi, bola o'z telefonida
    kodni kiritib, kim nazorat qilishini ko'rib, ochiq «Roziman» bosadi.
  * Bola telefonida doimo KO'RINADIGAN bildirishnoma turadi («Bu qurilma ota-ona
    nazoratida») — yashirin rejim yo'q.
  * 18+/xavfli kontent bolaning TELEFONIDA aniqlanadi (ilovaning o'z xavfsiz
    brauzeri va veb-filtri orqali). Boshqa ilovalardagi shaxsiy yozishmalar
    o'qilmaydi. Serverga faqat ogohlantirish (turi, sayt, xavf darajasi) boradi.
  * Bola istalgan vaqtda kim nazorat qilayotganini ko'radi va ulanishni uza oladi.
"""

import secrets
import uuid
from datetime import timedelta

from django.conf import settings
from django.db import models
from django.db.models import Q
from django.utils import timezone


def _pair_code() -> str:
    # O'qilishi oson 6 xonali kod (0/O, 1/I chalkashmasligi uchun shu alifbo)
    alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    return "".join(secrets.choice(alphabet) for _ in range(6))


def _pair_expiry():
    return timezone.now() + timedelta(minutes=15)


class PairingCode(models.Model):
    """Ota-ona yaratadigan vaqtincha kod; bola telefonida kiritiladi."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    code = models.CharField(max_length=8, unique=True, default=_pair_code, db_index=True)
    guardian = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="guardian_codes")
    child_label = models.CharField(max_length=80, blank=True, help_text="Ota-ona qo'ygan nom, masalan 'Ali'")
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField(default=_pair_expiry)
    used_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]

    def is_valid(self) -> bool:
        return self.used_at is None and self.expires_at > timezone.now()


class GuardianLink(models.Model):
    """Ota-ona (guardian) ↔ bola (child) bog'lanishi. Ikki tomonlama rozilik."""

    ACTIVE, REVOKED = "active", "revoked"
    STATUSES = [(ACTIVE, "Faol"), (REVOKED, "Uzilgan")]

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    guardian = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="wards")
    child = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="guardians")
    child_label = models.CharField(max_length=80, blank=True)
    status = models.CharField(max_length=16, choices=STATUSES, default=ACTIVE, db_index=True)

    # Shaffoflik: bola qachon ochiq rozilik bildirgani va nazorat yoqilgani
    child_consented_at = models.DateTimeField(null=True, blank=True)
    guardian_attested_minor = models.BooleanField(
        default=False, help_text="Ota-ona bu bola o'zining voyaga yetmagan farzandi ekanini tasdiqladi"
    )

    # Qaysi toifalarda ogohlantirish berilsin (bo'sh = hammasi)
    alert_categories = models.JSONField(default=list, blank=True)

    created_at = models.DateTimeField(auto_now_add=True)
    revoked_at = models.DateTimeField(null=True, blank=True)
    revoked_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+"
    )

    class Meta:
        ordering = ["-created_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["guardian", "child"], condition=Q(status="active"), name="uniq_active_guardian_link"
            ),
            models.CheckConstraint(condition=~Q(guardian=models.F("child")), name="no_self_guardian"),
        ]

    def __str__(self):
        return f"{self.guardian} → {self.child} ({self.status})"

    def other(self, user):
        return self.child if self.guardian_id == user.id else self.guardian

    def role_of(self, user) -> str:
        return "guardian" if self.guardian_id == user.id else "child"

    def revoke(self, by_user):
        self.status = self.REVOKED
        self.revoked_at = timezone.now()
        self.revoked_by = by_user
        self.save(update_fields=["status", "revoked_at", "revoked_by"])


class SafetyAlert(models.Model):
    """Bola telefonida aniqlangan xavfli hodisa haqida ogohlantirish (ota-onaga)."""

    ADULT, VIOLENCE, SELF_HARM, BULLYING, GAMBLING, DRUGS, STRANGER, OTHER = (
        "adult_content",
        "violence",
        "self_harm",
        "bullying",
        "gambling",
        "drugs",
        "stranger_danger",
        "other",
    )
    CATEGORIES = [
        (ADULT, "18+ kontent"),
        (VIOLENCE, "Zo'ravonlik"),
        (SELF_HARM, "O'z-o'ziga zarar"),
        (BULLYING, "Bulling / haqorat"),
        (GAMBLING, "Qimor"),
        (DRUGS, "Giyohvand moddalar"),
        (STRANGER, "Notanish odam xavfi"),
        (OTHER, "Boshqa"),
    ]
    SOURCES = [
        ("web", "Xavfsiz brauzer / veb-filtr"),
        ("app_content", "Ilova ichidagi kontent"),
        ("media", "Rasm / media tekshiruvi"),
        ("screen_time", "Ekran vaqti chegarasi"),
    ]
    LOW, MEDIUM, HIGH = "low", "medium", "high"
    RISKS = [(LOW, "Past"), (MEDIUM, "O'rta"), (HIGH, "Yuqori")]

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    link = models.ForeignKey(GuardianLink, on_delete=models.CASCADE, related_name="alerts")
    category = models.CharField(max_length=24, choices=CATEGORIES, db_index=True)
    source = models.CharField(max_length=16, choices=SOURCES, default="web")
    risk = models.CharField(max_length=8, choices=RISKS, default=MEDIUM)
    title = models.CharField(max_length=200)
    # Qisqa, xavfsiz tavsif (masalan, bloklangan sayt domeni). To'liq shaxsiy yozishma EMAS.
    site = models.CharField(max_length=255, blank=True)
    snippet = models.CharField(max_length=160, blank=True)
    occurred_at = models.DateTimeField(default=timezone.now)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    handled_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-occurred_at", "-created_at"]
        indexes = [models.Index(fields=["link", "-occurred_at"])]

    def __str__(self):
        return f"{self.get_category_display()} ({self.risk})"
