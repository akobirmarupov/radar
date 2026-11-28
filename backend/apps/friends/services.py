from django.db import IntegrityError, transaction
from django.utils import timezone

from apps.accounts.models import User
from apps.core.exceptions import AppError
from apps.notifications.services import notify

from .models import Friendship, Invite


def _notify_invite(f: Friendship):
    notify(
        f.to_user,
        "friend_invite",
        "Yangi do'stlik taklifi",
        f"{f.from_user.full_name or f.from_user.phone} sizni do'st sifatida qo'shmoqchi",
        {"friendship_id": str(f.id), "user_id": str(f.from_user_id)},
    )


def invite_by_phone(me: User, phone: str) -> dict:
    if phone == me.phone:
        raise AppError("self_invite", "O'zingizni qo'sha olmaysiz")
    target = User.objects.filter(phone=phone, is_active=True).first()
    if target is None:
        invite = Invite.objects.create(inviter=me, phone=phone)
        return {"status": "invited", "invite_code": invite.code, "link": f"radar://invite/{invite.code}"}

    existing = Friendship.between(me, target)
    if existing:
        if existing.status == Friendship.BLOCKED:
            # kim bloklaganini oshkor qilmaymiz
            raise AppError("cannot_invite", "Taklif yuborib bo'lmaydi")
        if existing.status == Friendship.ACCEPTED:
            return {"status": "already_friends", "friendship_id": str(existing.id)}
        if existing.status == Friendship.PENDING and existing.to_user_id == me.id:
            # qarshi tomondan ham taklif bor -> qabul qilamiz
            accept(me, existing)
            return {"status": "accepted", "friendship_id": str(existing.id)}
        # declined yoki o'zimizning pending -> qayta yuborish
        existing.delete()

    f = Friendship.objects.create(from_user=me, to_user=target)
    _notify_invite(f)
    return {"status": "pending", "friendship_id": str(f.id)}


@transaction.atomic
def invite_by_code(me: User, code: str) -> dict:
    invite = Invite.objects.select_for_update().filter(code=code.strip().upper()).first()
    if invite is None or not invite.is_valid:
        raise AppError("invalid_invite", "Taklif kodi noto'g'ri yoki muddati o'tgan")
    if invite.inviter_id == me.id:
        raise AppError("self_invite", "O'zingizni qo'sha olmaysiz")

    existing = Friendship.between(me, invite.inviter)
    if existing and existing.status == Friendship.BLOCKED:
        raise AppError("cannot_invite", "Taklif yuborib bo'lmaydi")
    if existing:
        existing.status = Friendship.ACCEPTED
        existing.save(update_fields=["status", "updated_at"])
        f = existing
    else:
        try:
            # Taklif egasi kodni yaratib rozilik bergan, men kodni kiritib rozilik beraman
            f = Friendship.objects.create(from_user=invite.inviter, to_user=me, status=Friendship.ACCEPTED)
        except IntegrityError:
            raise AppError("cannot_invite", "Taklif yuborib bo'lmaydi")
    # Umumiy kod qayta ishlatilishi mumkin, telefon uchun yaratilgani esa bir martalik
    if invite.phone:
        invite.used_by = me
        invite.used_at = timezone.now()
        invite.save(update_fields=["used_by", "used_at"])
    notify(
        invite.inviter,
        "friend_accepted",
        "Taklif qabul qilindi",
        f"{me.full_name or me.phone} taklifingizni qabul qildi",
        {"friendship_id": str(f.id), "user_id": str(me.id)},
    )
    return {"status": "accepted", "friendship_id": str(f.id)}


def accept(me: User, f: Friendship, share: bool = True):
    if f.to_user_id != me.id or f.status != Friendship.PENDING:
        raise AppError("not_pending", "Bu taklifni qabul qilib bo'lmaydi")
    f.status = Friendship.ACCEPTED
    f.set_share(me, share)
    f.save()
    notify(
        f.from_user,
        "friend_accepted",
        "Taklif qabul qilindi",
        f"{me.full_name or me.phone} taklifingizni qabul qildi",
        {"friendship_id": str(f.id), "user_id": str(me.id)},
    )


def get_or_create_my_code(me: User) -> Invite:
    invite = Invite.objects.filter(inviter=me, phone="", expires_at__gt=timezone.now()).first()
    return invite or Invite.objects.create(inviter=me)
