"""SMS provayderlari: console (dev) va Eskiz.uz."""

import logging

import requests
from django.conf import settings
from django.core.cache import cache

logger = logging.getLogger(__name__)


class ConsoleSMS:
    def send(self, phone: str, text: str) -> bool:
        logger.warning("SMS -> %s: %s", phone, text)
        return True


class EskizSMS:
    BASE = "https://notify.eskiz.uz/api"
    TOKEN_KEY = "eskiz:token"

    def _token(self, refresh=False):
        token = None if refresh else cache.get(self.TOKEN_KEY)
        if token:
            return token
        r = requests.post(
            f"{self.BASE}/auth/login",
            data={"email": settings.ESKIZ_EMAIL, "password": settings.ESKIZ_PASSWORD},
            timeout=10,
        )
        r.raise_for_status()
        token = r.json()["data"]["token"]
        cache.set(self.TOKEN_KEY, token, 60 * 60 * 24 * 25)
        return token

    def send(self, phone: str, text: str) -> bool:
        payload = {"mobile_phone": phone.lstrip("+"), "message": text, "from": settings.ESKIZ_FROM}
        for attempt in range(2):
            try:
                r = requests.post(
                    f"{self.BASE}/message/sms/send",
                    data=payload,
                    headers={"Authorization": f"Bearer {self._token(refresh=attempt > 0)}"},
                    timeout=10,
                )
                if r.status_code == 401:
                    continue
                r.raise_for_status()
                return True
            except requests.RequestException:
                logger.exception("Eskiz SMS xatosi")
                return False
        return False


def get_sms_backend():
    if settings.SMS_BACKEND == "eskiz":
        return EskizSMS()
    return ConsoleSMS()


def send_sms(phone: str, text: str) -> bool:
    return get_sms_backend().send(phone, text)
