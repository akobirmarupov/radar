"""Yagona xato formati: {"code": "...", "detail": "..."} (TZ 6.1)."""

from rest_framework import exceptions as drf_exc
from rest_framework.views import exception_handler as drf_handler


class AppError(drf_exc.APIException):
    status_code = 400
    default_code = "error"
    default_detail = "Xatolik"

    def __init__(self, code=None, detail=None, status_code=None):
        if status_code:
            self.status_code = status_code
        super().__init__(detail or self.default_detail, code or self.default_code)


def exception_handler(exc, context):
    response = drf_handler(exc, context)
    if response is None:
        return None

    if isinstance(exc, drf_exc.ValidationError):
        response.data = {"code": "validation_error", "detail": "Ma'lumotlar noto'g'ri", "fields": response.data}
        return response

    detail = getattr(exc, "detail", None)
    code = "error"
    if hasattr(exc, "get_codes"):
        codes = exc.get_codes()
        if isinstance(codes, str):
            code = codes
    if isinstance(detail, dict):
        detail = detail.get("detail", detail)
    response.data = {"code": code, "detail": str(detail) if detail is not None else ""}
    return response
