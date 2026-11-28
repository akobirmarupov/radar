import secrets
import uuid
from datetime import timedelta

from django.conf import settings
from django.db import models
from django.db.models import Q
from django.utils import timezone


class Friendship(models.Model):
    PENDING, ACCEPTED, DECLINED, BLOCKED = "pending", "accepted", "declined", "blocked"
    STATUSES = [
        (PENDING, "Kutilmoqda"),
        (ACCEPTED, "Qabul qilingan"),
        (DECLINED, "Rad etilgan"),
        (BLOCKED, "Bloklangan"),
    ]

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    from_user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="friendships_sent")
    to_user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="friendships_received")
    status = models.CharField(max_length=16, choices=STATUSES, default=PENDING, db_index=True)
    # from_user o'z joylashuvini to_user'ga ko'rsatadimi va aksincha
    share_from_to = models.BooleanField(default=True)
    share_to_from = models.BooleanField(default=True)
    blocked_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.CASCADE, related_name="+"
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at"]
        constraints = [
            models.UniqueConstraint(fields=["from_user", "to_user"], name="uniq_friendship_pair"),
            models.CheckConstraint(condition=~Q(from_user=models.F("to_user")), name="no_self_friendship"),
        ]

    def __str__(self):
        return f"{self.from_user} -> {self.to_user} ({self.status})"

    @classmethod
    def between(cls, a, b):
        return cls.objects.filter(Q(from_user=a, to_user=b) | Q(from_user=b, to_user=a)).first()

    def other(self, user):
        return self.to_user if self.from_user_id == user.id else self.from_user

    def shares(self, owner) -> bool:
        """owner o'z joylashuvini boshqa tomonga ko'rsatadimi."""
        return self.share_from_to if self.from_user_id == owner.id else self.share_to_from

    def set_share(self, owner, value: bool):
        if self.from_user_id == owner.id:
            self.share_from_to = value
        else:
            self.share_to_from = value


def _invite_code():
    return secrets.token_urlsafe(6).replace("-", "x").replace("_", "y")[:8].upper()


def _invite_expiry():
    return timezone.now() + timedelta(days=7)


class Invite(models.Model):
    code = models.CharField(max_length=16, unique=True, default=_invite_code)
    inviter = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="invites")
    phone = models.CharField(max_length=32, blank=True, db_index=True)
    expires_at = models.DateTimeField(default=_invite_expiry)
    used_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+"
    )
    used_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]

    @property
    def is_valid(self):
        return self.used_by_id is None and self.expires_at > timezone.now()


class Circle(models.Model):
    owner = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="circles")
    name = models.CharField(max_length=64)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["created_at"]

    def __str__(self):
        return self.name


class CircleMember(models.Model):
    OWNER, MEMBER = "owner", "member"

    circle = models.ForeignKey(Circle, on_delete=models.CASCADE, related_name="members")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="circle_memberships")
    role = models.CharField(max_length=16, choices=[(OWNER, "Egasi"), (MEMBER, "A'zo")], default=MEMBER)
    joined_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["circle", "user"], name="uniq_circle_member")]


class Report(models.Model):
    """Shikoyatlar (admin panel uchun)."""

    reporter = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="+")
    reported_user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="reports")
    reason = models.TextField(max_length=1000)
    resolved = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
