"""The free Pro week on the account document: ``pro_week`` and the ``subscription_promo`` it grants.

One transaction reads the account and writes both fields, so two taps, or two phones, start one week.
"""

from __future__ import annotations

from datetime import datetime
from typing import Any, Optional

from google.cloud.firestore_v1 import transactional

from config import pro_week as config
from config.shopify_prepaid_grant import has_live_paid_plan
from config.subscription_promo import PROMO_FIELD
from database import go_paid_release, play_subscriptions
from database._client import get_firestore_client, run_transactional
from database.fsr_read_cache import user_snapshot, writing

STARTED = 'started'
ALREADY_HAD = 'already_had'
INELIGIBLE = 'ineligible'
MISSING = 'missing'

FIELDS = [
    config.USER_FIELD,
    'subscription',
    'stripe_customer_id',
    PROMO_FIELD,
    'flag_experiments',
    *play_subscriptions.HISTORY_FIELDS,
]


def _client(firestore_client: Any) -> Any:
    return firestore_client if firestore_client is not None else get_firestore_client()


def read_user(uid: str, *, firestore_client: Any = None) -> Optional[dict[str, Any]]:
    """The account fields the week's rules read; None when the account is gone."""
    snapshot = _client(firestore_client).collection('users').document(uid).get(field_paths=FIELDS)
    return (snapshot.to_dict() or {}) if snapshot.exists else None


def had_week(uid: str, *, firestore_client: Any = None) -> bool:
    """Through the request's shared account read, so the subscription route pays for no second one."""
    snapshot = user_snapshot(uid, _client(firestore_client), [config.USER_FIELD])
    return config.had_week(snapshot.to_dict() or {}) if snapshot.exists else False


def eligible(user: dict[str, Any], now: datetime) -> bool:
    """On Free, never billed by Stripe or Google Play, no plan from a code or an order, and no week before."""
    return not (
        config.had_week(user)
        or user.get('stripe_customer_id')
        or play_subscriptions.has_play_history(user)
        or user.get(PROMO_FIELD)
        or has_live_paid_plan(user.get('subscription'), None, now)
    )


def start(uid: str, *, now: datetime, seconds_in_hour: int, firestore_client: Any = None) -> str:
    """Give the week once. ``seconds_in_hour`` is what this clock hour had already recorded: usage is
    stored by the hour, and those minutes are not the week's."""
    client = _client(firestore_client)
    ref = client.collection('users').document(uid)

    @transactional
    def _start(transaction: Any) -> str:
        snapshot = ref.get(transaction=transaction, field_paths=FIELDS)
        if not snapshot.exists:
            return MISSING
        user = snapshot.to_dict() or {}
        if config.had_week(user):
            return ALREADY_HAD
        if not eligible(user, now):
            return INELIGIBLE
        ends_at = now + config.LENGTH
        transaction.update(
            ref,
            {
                config.USER_FIELD: {'started_at': now, 'ends_at': ends_at, 'seconds_in_first_hour': seconds_in_hour},
                PROMO_FIELD: {
                    'plan': config.PLAN,
                    'status': 'active',
                    'granted_at': now,
                    'expires_at': ends_at,
                    'source': config.SOURCE,
                },
            },
        )
        # Recordings waiting for a plan are released, as for any other new cover.
        go_paid_release.owe(transaction, client, uid)
        return STARTED

    with writing('subscription_cache', uid):
        return run_transactional(client, _start)
