from django.contrib.gis import admin

from .models import LastLocation, LocationHistory


@admin.register(LastLocation)
class LastLocationAdmin(admin.GISModelAdmin):
    list_display = ("user", "recorded_at", "battery", "activity", "low_confidence", "is_mock")
    list_filter = ("activity", "low_confidence", "is_mock")
    search_fields = ("user__phone",)
    raw_id_fields = ("user",)


@admin.register(LocationHistory)
class LocationHistoryAdmin(admin.GISModelAdmin):
    list_display = ("user", "recorded_at", "battery", "activity")
    search_fields = ("user__phone",)
    raw_id_fields = ("user",)
    date_hierarchy = "recorded_at"
