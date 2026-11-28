import hashlib
import hmac
import re
import secrets
from datetime import timedelta

from django.conf import settings
from django.core.cache import cache
from django.utils import timezone

from apps.core.exceptions import AppError

from .models import OTPCode
from .sms import send_sms

PHONE_RE = re.compile(r"^\+\d{9,15}$")


def normalize_phone(raw: str) -> str:
    phone = re.sub(r"[\s\-()]", "", raw or "")
    if phone.startswith("00"):
        phone = "+" + phone[2:]
    if not phone.startswith("+"):
        if len(phone) == 9:  # 901234567 -> +998901234567
            phone = "+998" + phone
        else:
            phone = "+" + phone
    if not PHONE_RE.match(phone):
        raise AppError("invalid_phone", "Telefon raqami noto'g'ri")
    return phone


def _hash(phone: str, code: str) -> str:
    return hmac.new(settings.SECRET_KEY.encode(), f"{phone}:{code}".encode(), hashlib.sha256).hexdigest()


def _hit(key: str, limit: int, window: int) -> bool:
    """True qaytaradi agar limitdan oshmagan bo'lsa."""
    cache.add(key, 0, window)
    try:
        n = cache.incr(key)
    except ValueError:
        cache.set(key, 1, window)
        n = 1
    return n <= limit


def request_otp(phone: str, ip: str | None = None) -> OTPCode:
    if not _hit(f"otp:phone:{phone}", settings.OTP_PHONE_PER_HOUR, 3600):
        raise AppError("otp_rate_limited", "Juda ko'p so'rov. Keyinroq urinib ko'ring", 429)
    if ip and not _hit(f"otp:ip:{ip}", settings.OTP_IP_PER_HOUR, 3600):
        raise AppError("otp_rate_limited", "Juda ko'p so'rov. Keyinroq urinib ko'ring", 429)

    code = "".join(secrets.choice("0123456789") for _ in range(settings.OTP_LENGTH))
    OTPCode.objects.filter(phone=phone, used=False).update(used=True)
    otp = OTPCode.objects.create(
        phone=phone,
        code_hash=_hash(phone, code),
        expires_at=timezone.now() + timedelta(seconds=settings.OTP_TTL_SECONDS),
        ip=ip,
    )
    send_sms(phone, f"Radar ilovasi uchun tasdiqlash kodi: {code}. Kodni hech kimga bermang.")
    otp._plain_code = code  # faqat testlar uchun
    return otp


def verify_otp(phone: str, code: str) -> None:
    code = (code or "").strip()
    if settings.OTP_TEST_CODE and code == settings.OTP_TEST_CODE:
        return

    otp = OTPCode.objects.filter(phone=phone, used=False).first()
    if otp is None or otp.expires_at < timezone.now():
        raise AppError("otp_expired", "Kod muddati tugagan. Yangi kod so'rang")
    if otp.attempts >= settings.OTP_MAX_ATTEMPTS:
        raise AppError("otp_blocked", "Urinishlar soni tugadi. Yangi kod so'rang", 429)

    if not hmac.compare_digest(otp.code_hash, _hash(phone, code)):
        otp.attempts += 1
        if otp.attempts >= settings.OTP_MAX_ATTEMPTS:
            otp.used = True
        otp.save(update_fields=["attempts", "used"])
        raise AppError("otp_invalid", "Kod noto'g'ri")

    otp.used = True
    otp.save(update_fields=["used"])
