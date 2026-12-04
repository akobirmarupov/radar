from django.urls import path

from .views import ChildMessagesView, IngestView

urlpatterns = [
    path("monitor/messages/", IngestView.as_view(), name="monitor-ingest"),
    path("monitor/<uuid:child_id>/messages/", ChildMessagesView.as_view(), name="monitor-child-messages"),
]
