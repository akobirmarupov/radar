from datetime import timedelta

from django.conf import settings
from django.utils import timezone

from apps.core.geo import haversine_m, make_point

from .models import LastLocation, LocationHistory

MAX_FUTURE = timedelta(minutes=5)
MAX_PAST = timedelta(days=7)


class InvalidPoint(Exception):
    pass


def ingest_point(user, p: dict) -> dict:
    """Bitta nuqtani qayta ishlash (TZ 6.2 server mantiqi).

    Qaytaradi: {"latest": bool, "last": LastLocation|None, "prev_battery": int|None}
    """
    now = timezone.now()
    ts = p["ts"]
    if ts > now + MAX_FUTURE or ts < now - MAX_PAST:
        raise InvalidPoint("ts diapazondan tashqarida")

    lat, lng = p["lat"], p["lng"]
    accuracy = p.get("accuracy")
    low_conf = accuracy is not None and accuracy > settings.LOCATION_MAX_ACCURACY_M
    point = make_point(lat, lng)

    last = LastLocation.objects.filter(user=user).first()
    prev_battery = last.battery if last else None
    latest = last is None or ts >= last.recorded_at

    if latest and not (
        low_conf and last is not None and not last.low_confidence and ts - last.recorded_at < timedelta(minutes=2)
    ):
        fields = dict(
            geom=point,
            accuracy=accuracy,
            speed=p.get("speed"),
            heading=p.get("heading"),
            battery=p.get("battery"),
            is_charging=p.get("charging", False),
            activity=p.get("activity", "unknown"),
            low_confidence=low_conf,
            is_mock=p.get("mock", False),
            recorded_at=ts,
        )
        last, _ = LastLocation.objects.update_or_create(user=user, defaults=fields)
    else:
        latest = False

    if not low_conf:
        _maybe_write_history(user, point, p, ts)

    return {"latest": latest, "last": last, "prev_battery": prev_battery}


def _maybe_write_history(user, point, p, ts):
    prev = LocationHistory.objects.filter(user=user, recorded_at__lte=ts).order_by("-recorded_at").first()
    if prev is not None:
        dt = (ts - prev.recorded_at).total_seconds()
        dist = haversine_m(prev.geom.y, prev.geom.x, point.y, point.x)
        if dt < settings.LOCATION_HISTORY_MIN_SECONDS and dist < settings.LOCATION_HISTORY_MIN_METERS:
            return
    LocationHistory.objects.create(
        user=user,
        geom=point,
        accuracy=p.get("accuracy"),
        speed=p.get("speed"),
        battery=p.get("battery"),
        activity=p.get("activity", "unknown"),
        recorded_at=ts,
    )


def after_ingest(user, result: dict):
    """Geofence va batareya hodisalari (sinxron; og'ir bo'lsa Celery'ga ko'chiriladi)."""
    last = result.get("last")
    if not result.get("latest") or last is None:
        return
    from apps.notifications.services import notify_low_battery
    from apps.places.services import check_geofences

    check_geofences(user, last.geom.y, last.geom.x, last.recorded_at)
    notify_low_battery(user, result.get("prev_battery"), last.battery, last.is_charging)
