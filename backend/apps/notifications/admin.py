from django.contrib import admin

from .models import Notification


@admin.register(Notification)
class NotificationAdmin(admin.ModelAdmin):
    list_display = ("created_at", "user", "type", "title", "read_at")
    list_filter = ("type",)
    search_fields = ("user__phone", "title")
    raw_id_fields = ("user",)
