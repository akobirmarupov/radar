from django.contrib import admin

from .models import ScreenConsent


@admin.register(ScreenConsent)
class ScreenConsentAdmin(admin.ModelAdmin):
    list_display = ("owner", "viewer", "created_at")
    raw_id_fields = ("owner", "viewer")
    search_fields = ("owner__phone", "viewer__phone")
