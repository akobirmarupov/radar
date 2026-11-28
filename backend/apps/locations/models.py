from django.conf import settings
from django.contrib.gis.db import models

ACTIVITIES = [
    ("still", "Turgan"),
    ("walking", "Yuruvchi"),
    ("running", "Yugurayotgan"),
    ("driving", "Avtomobilda"),
    ("unknown", "Noma'lum"),
]


class LastLocation(models.Model):
    user = models.OneToOneField(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, primary_key=True, related_name="last_location"
    )
    geom = models.PointField(geography=True, srid=4326)
    accuracy = models.FloatField(null=True, blank=True)
    speed = models.FloatField(null=True, blank=True)
    heading = models.FloatField(null=True, blank=True)
    battery = models.PositiveSmallIntegerField(null=True, blank=True)
    is_charging = models.BooleanField(default=False)
    activity = models.CharField(max_length=16, choices=ACTIVITIES, default="unknown")
    low_confidence = models.BooleanField(default=False)
    is_mock = models.BooleanField(default=False)
    recorded_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now=True)

    @property
    def lat(self):
        return self.geom.y

    @property
    def lng(self):
        return self.geom.x


class LocationHistory(models.Model):
    # Katta hajmda: oylik partitsiya yoki TimescaleDB (TZ 4.1) — migratsiya orqali keyin qo'shiladi
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="location_history")
    geom = models.PointField(geography=True, srid=4326)
    accuracy = models.FloatField(null=True, blank=True)
    speed = models.FloatField(null=True, blank=True)
    battery = models.PositiveSmallIntegerField(null=True, blank=True)
    activity = models.CharField(max_length=16, choices=ACTIVITIES, default="unknown")
    recorded_at = models.DateTimeField()

    class Meta:
        ordering = ["recorded_at"]
        indexes = [models.Index(fields=["user", "recorded_at"], name="loc_hist_user_time")]
