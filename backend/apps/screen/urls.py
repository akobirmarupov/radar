from django.urls import path

from .views import ConsentView, FrameUploadView, FrameView, ScreenStatusView

urlpatterns = [
    path("screen/frame/", FrameUploadView.as_view(), name="screen-frame-upload"),
    path("screen/consent/", ConsentView.as_view(), name="screen-consent"),
    path("screen/<uuid:user_id>/frame/", FrameView.as_view(), name="screen-frame"),
    path("screen/<uuid:user_id>/status/", ScreenStatusView.as_view(), name="screen-status"),
]
