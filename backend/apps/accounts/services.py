from django.db import transaction
from django.utils import timezone
from rest_framework_simplejwt.token_blacklist.models import BlacklistedToken, OutstandingToken

from apps.core.models import client_ip

from .models import Device, User


def upsert_device(user: User, data: dict, request=None) -> Device | None:
    if not data:
        return None
    device_id = data.get("device_id") or ""
    fcm = data.get("fcm_token") or ""
    device = None
    if device_id:
        device = Device.objects.filter(user=user, device_id=device_id).first()
    if device is None and fcm:
        device = Device.objects.filter(fcm_token=fcm).first()
        if device and device.user_id != user.id:
            # token boshqa foydalanuvchiga o'tdi (qurilmada akkaunt almashtirildi)
            device.revoked_at = timezone.now()
            device.fcm_token = ""
            device.save(update_fields=["revoked_at", "fcm_token"])
            device = None
    if device is None:
        device = Device(user=user)
    for field in ("device_id", "platform", "model", "app_version", "fcm_token"):
        if field in data:
            setattr(device, field, data[field] or "")
    device.revoked_at = None
    if request is not None:
        device.last_ip = client_ip(request)
    device.save()
    return device


def logout_all(user: User):
    for token in OutstandingToken.objects.filter(user=user):
        BlacklistedToken.objects.get_or_create(token=token)
    Device.objects.filter(user=user, revoked_at__isnull=True).update(revoked_at=timezone.now(), fcm_token="")


@transaction.atomic
def delete_account(user: User):
    """Hisobni o'chirish: joylashuv ma'lumotlari darhol, qolgani 30 kun ichida (Celery) o'chiriladi."""
    from apps.friends.models import CircleMember, Friendship, Invite
    from apps.locations.models import LastLocation, LocationHistory
    from apps.places.models import Place, PlaceEvent
    from apps.screen.models import ScreenConsent
    from apps.sos.models import SOSEvent

    LastLocation.objects.filter(user=user).delete()
    LocationHistory.objects.filter(user=user).delete()
    PlaceEvent.objects.filter(user=user).delete()
    SOSEvent.objects.filter(user=user).delete()
    ScreenConsent.objects.filter(owner=user).delete()
    ScreenConsent.objects.filter(viewer=user).delete()
    Place.objects.filter(owner=user).delete()
    Friendship.objects.filter(from_user=user).delete()
    Friendship.objects.filter(to_user=user).delete()
    CircleMember.objects.filter(user=user).delete()
    Invite.objects.filter(inviter=user).delete()
    logout_all(user)

    user.phone = f"deleted-{user.id.hex}"
    user.full_name = ""
    if user.avatar:
        user.avatar.delete(save=False)
    user.avatar = None
    user.settings = {}
    user.is_active = False
    user.deleted_at = timezone.now()
    user.save()
