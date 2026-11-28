from datetime import timedelta

from celery import shared_task
from django.conf import settings
from django.utils import timezone


@shared_task
def purge_old_history():
    from .models import LocationHistory

    cutoff = timezone.now() - timedelta(days=settings.LOCATION_HISTORY_DAYS)
    deleted, _ = LocationHistory.objects.filter(recorded_at__lt=cutoff).delete()
    return deleted
