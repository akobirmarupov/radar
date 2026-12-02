from django.conf import settings
from django.db import models


class Notification(models.Model):
    TYPES = [
        ("friend_invite", "Do'stlik taklifi"),
        ("friend_accepted", "Taklif qabul qilindi"),
        ("geofence", "Geofence"),
        ("low_battery", "Past batareya"),
        ("offline", "Uzoq vaqt oflayn"),
        ("sos", "SOS"),
        ("safe", "Xavfsiz yetib keldi"),
        ("safety_alert", "Xavfsizlik ogohlantirishi"),
        ("guardian_linked", "Nazorat ulandi"),
        ("guardian_revoked", "Nazorat uzildi"),
        ("system", "Tizim"),
    ]

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="notifications")
    type = models.CharField(max_length=32, choices=TYPES)
    title = models.CharField(max_length=200)
    body = models.TextField(blank=True)
    data = models.JSONField(default=dict, blank=True)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]
