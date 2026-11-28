from django.urls import path

from .views import BatchView, HistoryView, LiveView

urlpatterns = [
    path("location/batch/", BatchView.as_view(), name="location-batch"),
    path("location/live/", LiveView.as_view(), name="location-live"),
    path("location/<uuid:user_id>/history/", HistoryView.as_view(), name="location-history"),
]
