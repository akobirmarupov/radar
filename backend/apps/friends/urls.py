from django.urls import path
from rest_framework.routers import SimpleRouter

from .views import CircleViewSet, FriendshipViewSet, InviteCodeView, InviteView

router = SimpleRouter()
router.register("friends", FriendshipViewSet, basename="friend")
router.register("circles", CircleViewSet, basename="circle")

urlpatterns = [
    path("friends/invite/", InviteView.as_view(), name="friend-invite"),
    path("friends/invite-code/", InviteCodeView.as_view(), name="friend-invite-code"),
    *router.urls,
]
