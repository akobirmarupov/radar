from celery import shared_task


@shared_task(ignore_result=True)
def push_to_user(user_id, title, body, data, high_priority=False):
    from apps.accounts.models import Device

    from .push import send_push

    tokens = list(
        Device.objects.filter(user_id=user_id, revoked_at__isnull=True)
        .exclude(fcm_token="")
        .values_list("fcm_token", flat=True)
    )
    return send_push(tokens, title, body, data, high_priority)
