from apps.core.geo import haversine_m
from apps.friends.access import can_view
from apps.notifications.services import notify

from .models import Place, PlaceAlert, PlaceEvent

EXIT_HYSTERESIS_M = 30


def check_geofences(user, lat, lng, ts):
    """Foydalanuvchi joylashuvi bo'yicha kirish/chiqish hodisalarini aniqlash."""
    places = Place.objects.filter(owner=user) | Place.objects.filter(alerts__user=user)
    for place in places.distinct().select_related("owner"):
        if place.owner_id != user.id and not can_view(place.owner, user):
            continue  # rozilik yo'q — hech narsa qilmaymiz
        dist = haversine_m(lat, lng, place.center.y, place.center.x)
        last = PlaceEvent.objects.filter(place=place, user=user).first()
        inside_before = last is not None and last.type == PlaceEvent.ENTER

        if not inside_before and dist <= place.radius_m:
            _emit(place, user, PlaceEvent.ENTER, ts)
        elif inside_before and dist > place.radius_m + EXIT_HYSTERESIS_M:
            _emit(place, user, PlaceEvent.EXIT, ts)


def _emit(place, user, type_, ts):
    PlaceEvent.objects.create(place=place, user=user, type=type_, occurred_at=ts)
    if place.owner_id == user.id:
        return
    alert = PlaceAlert.objects.filter(place=place, user=user).first()
    if (
        alert is None
        or (type_ == PlaceEvent.ENTER and not alert.on_enter)
        or (type_ == PlaceEvent.EXIT and not alert.on_exit)
    ):
        return
    name = user.full_name or user.phone
    text = f"{name} «{place.name}»ga yetib keldi" if type_ == PlaceEvent.ENTER else f"{name} «{place.name}»dan chiqdi"
    notify(place.owner, "geofence", place.name, text, {"place_id": place.id, "user_id": str(user.id), "event": type_})
