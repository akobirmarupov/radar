from rest_framework import serializers

from apps.accounts.serializers import PublicUserSerializer
from apps.locations.serializers import location_for_viewer

from .access import can_view
from .models import Circle, CircleMember, Friendship, Invite


class FriendshipSerializer(serializers.ModelSerializer):
    friend = serializers.SerializerMethodField()
    direction = serializers.SerializerMethodField()
    i_share = serializers.SerializerMethodField()
    they_share = serializers.SerializerMethodField()
    location = serializers.SerializerMethodField()

    class Meta:
        model = Friendship
        fields = ["id", "status", "direction", "friend", "i_share", "they_share", "location", "created_at"]

    @property
    def _me(self):
        return self.context["request"].user

    def get_friend(self, obj):
        return PublicUserSerializer(obj.other(self._me), context=self.context).data

    def get_direction(self, obj):
        return "outgoing" if obj.from_user_id == self._me.id else "incoming"

    def get_i_share(self, obj):
        return obj.shares(self._me)

    def get_they_share(self, obj):
        return obj.shares(obj.other(self._me))

    def get_location(self, obj):
        other = obj.other(self._me)
        if obj.status != Friendship.ACCEPTED or not can_view(self._me, other):
            return None
        return location_for_viewer(other)


class InviteSerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=32, required=False)
    code = serializers.CharField(max_length=16, required=False)

    def validate(self, attrs):
        if not attrs.get("phone") and not attrs.get("code"):
            raise serializers.ValidationError("phone yoki code kerak")
        return attrs


class InviteCodeSerializer(serializers.ModelSerializer):
    link = serializers.SerializerMethodField()

    class Meta:
        model = Invite
        fields = ["code", "expires_at", "link"]

    def get_link(self, obj):
        return f"radar://invite/{obj.code}"


class SharingSerializer(serializers.Serializer):
    share = serializers.BooleanField()


class AcceptSerializer(serializers.Serializer):
    share = serializers.BooleanField(default=True)


class ReportSerializer(serializers.Serializer):
    reason = serializers.CharField(max_length=1000)


class CircleMemberSerializer(serializers.ModelSerializer):
    user = PublicUserSerializer(read_only=True)

    class Meta:
        model = CircleMember
        fields = ["user", "role", "joined_at"]


class CircleSerializer(serializers.ModelSerializer):
    members = CircleMemberSerializer(many=True, read_only=True)
    member_ids = serializers.ListField(child=serializers.UUIDField(), write_only=True, required=False)
    is_owner = serializers.SerializerMethodField()

    class Meta:
        model = Circle
        fields = ["id", "name", "is_owner", "members", "member_ids", "created_at"]
        read_only_fields = ["id", "created_at"]

    def get_is_owner(self, obj):
        return obj.owner_id == self.context["request"].user.id


class CircleSharingSerializer(serializers.Serializer):
    share = serializers.BooleanField()
