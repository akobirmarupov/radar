from django.db.models import Q
from drf_spectacular.utils import extend_schema
from rest_framework import mixins, status, viewsets
from rest_framework.decorators import action
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User
from apps.accounts.otp import normalize_phone
from apps.core.exceptions import AppError
from apps.locations.broadcast import broadcast_sharing_changed

from . import services
from .access import are_friends
from .models import Circle, CircleMember, Friendship, Report
from .serializers import (
    AcceptSerializer,
    CircleSerializer,
    CircleSharingSerializer,
    FriendshipSerializer,
    InviteCodeSerializer,
    InviteSerializer,
    ReportSerializer,
    SharingSerializer,
)


class FriendshipViewSet(mixins.ListModelMixin, mixins.DestroyModelMixin, viewsets.GenericViewSet):
    serializer_class = FriendshipSerializer
    pagination_class = None

    def get_queryset(self):
        me = self.request.user
        qs = (
            Friendship.objects.filter(Q(from_user=me) | Q(to_user=me))
            .exclude(status=Friendship.DECLINED)
            .exclude(Q(status=Friendship.BLOCKED) & ~Q(blocked_by=me))
            .select_related("from_user", "to_user")
        )
        status_param = self.request.query_params.get("status")
        if status_param:
            qs = qs.filter(status=status_param)
        return qs

    def perform_destroy(self, instance):
        other = instance.other(self.request.user)
        instance.delete()
        broadcast_sharing_changed(self.request.user, extra_user_ids=[other.id])

    @extend_schema(request=AcceptSerializer)
    @action(detail=True, methods=["post"])
    def accept(self, request, pk=None):
        f = self.get_object()
        s = AcceptSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        services.accept(request.user, f, s.validated_data["share"])
        broadcast_sharing_changed(request.user, extra_user_ids=[f.from_user_id])
        return Response(self.get_serializer(f).data)

    @action(detail=True, methods=["post"])
    def decline(self, request, pk=None):
        f = self.get_object()
        if f.to_user_id != request.user.id or f.status != Friendship.PENDING:
            raise AppError("not_pending", "Bu taklifni rad etib bo'lmaydi")
        f.status = Friendship.DECLINED
        f.save(update_fields=["status", "updated_at"])
        return Response(status=status.HTTP_204_NO_CONTENT)

    @action(detail=True, methods=["post"])
    def block(self, request, pk=None):
        f = self.get_object()
        f.status = Friendship.BLOCKED
        f.blocked_by = request.user
        f.share_from_to = f.share_to_from = False
        f.save()
        broadcast_sharing_changed(request.user, extra_user_ids=[f.other(request.user).id])
        return Response(self.get_serializer(f).data)

    @action(detail=True, methods=["post"])
    def unblock(self, request, pk=None):
        f = self.get_object()
        if f.status != Friendship.BLOCKED or f.blocked_by_id != request.user.id:
            raise AppError("not_blocked", "Bloklanmagan")
        f.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)

    @extend_schema(request=SharingSerializer)
    @action(detail=True, methods=["patch"])
    def sharing(self, request, pk=None):
        f = self.get_object()
        if f.status != Friendship.ACCEPTED:
            raise AppError("not_friends", "Avval taklif qabul qilinishi kerak")
        s = SharingSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        f.set_share(request.user, s.validated_data["share"])
        f.save()
        broadcast_sharing_changed(request.user, extra_user_ids=[f.other(request.user).id])
        return Response(self.get_serializer(f).data)

    @extend_schema(request=ReportSerializer)
    @action(detail=True, methods=["post"])
    def report(self, request, pk=None):
        f = self.get_object()
        s = ReportSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        Report.objects.create(reporter=request.user, reported_user=f.other(request.user), **s.validated_data)
        return Response(status=status.HTTP_201_CREATED)


class InviteView(APIView):
    @extend_schema(request=InviteSerializer)
    def post(self, request):
        s = InviteSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        if s.validated_data.get("code"):
            result = services.invite_by_code(request.user, s.validated_data["code"])
            broadcast_sharing_changed(request.user)
        else:
            result = services.invite_by_phone(request.user, normalize_phone(s.validated_data["phone"]))
        return Response(result, status=status.HTTP_201_CREATED)


class InviteCodeView(APIView):
    def get(self, request):
        return Response(InviteCodeSerializer(services.get_or_create_my_code(request.user)).data)


class CircleViewSet(viewsets.ModelViewSet):
    serializer_class = CircleSerializer
    pagination_class = None

    def get_queryset(self):
        return Circle.objects.filter(members__user=self.request.user).prefetch_related("members__user").distinct()

    def _check_owner(self, circle):
        if circle.owner_id != self.request.user.id:
            raise AppError("forbidden", "Faqat circle egasi o'zgartira oladi", 403)

    def _set_members(self, circle, member_ids):
        me = self.request.user
        users = User.objects.filter(id__in=member_ids, is_active=True).exclude(id=me.id)
        valid = [u for u in users if are_friends(me, u)]
        if len(valid) != len(set(member_ids) - {me.id}):
            raise AppError("not_friends", "Circle'ga faqat do'stlarni qo'shish mumkin")
        CircleMember.objects.filter(circle=circle, role=CircleMember.MEMBER).exclude(user__in=valid).delete()
        for u in valid:
            CircleMember.objects.get_or_create(circle=circle, user=u)

    def perform_create(self, serializer):
        member_ids = serializer.validated_data.pop("member_ids", [])
        circle = serializer.save(owner=self.request.user)
        CircleMember.objects.create(circle=circle, user=self.request.user, role=CircleMember.OWNER)
        self._set_members(circle, member_ids)

    def perform_update(self, serializer):
        self._check_owner(serializer.instance)
        member_ids = serializer.validated_data.pop("member_ids", None)
        circle = serializer.save()
        if member_ids is not None:
            self._set_members(circle, member_ids)

    def perform_destroy(self, instance):
        self._check_owner(instance)
        instance.delete()

    @action(detail=True, methods=["post"])
    def leave(self, request, pk=None):
        circle = self.get_object()
        if circle.owner_id == request.user.id:
            raise AppError("owner_cannot_leave", "Egasi circle'ni o'chirishi kerak")
        CircleMember.objects.filter(circle=circle, user=request.user).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)

    @extend_schema(request=CircleSharingSerializer)
    @action(detail=True, methods=["patch"])
    def sharing(self, request, pk=None):
        """Circle'dagi barcha do'stlarga ulashishni birdaniga yoqish/o'chirish."""
        circle = self.get_object()
        s = CircleSharingSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        me = request.user
        other_ids = []
        for m in circle.members.exclude(user=me).select_related("user"):
            f = Friendship.between(me, m.user)
            if f and f.status == Friendship.ACCEPTED:
                f.set_share(me, s.validated_data["share"])
                f.save()
                other_ids.append(m.user_id)
        broadcast_sharing_changed(me, extra_user_ids=other_ids)
        return Response(self.get_serializer(circle).data)
