from django.contrib.gis import admin

from .models import SOSEvent


@admin.register(SOSEvent)
class SOSEventAdmin(admin.GISModelAdmin):
    list_display = ("created_at", "user", "message", "resolved_at")
    raw_id_fields = ("user",)
