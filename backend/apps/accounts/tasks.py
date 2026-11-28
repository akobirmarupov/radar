from datetime import timedelta

from celery import shared_task
from django.conf import settings
from django.utils import timezone


@shared_task
def purge_deleted_accounts():
    from .models import User

    cutoff = timezone.now() - timedelta(days=settings.ACCOUNT_PURGE_DAYS)
    deleted, _ = User.objects.filter(deleted_at__lt=cutoff).delete()
    return deleted


@shared_task
def purge_expired_otp():
    from .models import OTPCode

    deleted, _ = OTPCode.objects.filter(expires_at__lt=timezone.now() - timedelta(days=1)).delete()
    return deleted
