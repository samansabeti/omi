"""Pro week: one free week of Omi Pro, no card, for a free owner who never had a trial.

A reverse trial behind the server-assigned experiment ``pro-week`` (``product/experiments/pro-week.md``).
The week is a ``users/{uid}.subscription_promo`` (``config.subscription_promo``) that ends by itself;
``users/{uid}.pro_week`` remembers that the account had it, so it is given once.

Pure module: stdlib only.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any, Mapping, Optional

EXPERIMENT_KEY = 'pro-week'
TEST_ARM = 'test'

USER_FIELD = 'pro_week'
SOURCE = 'pro_week'
PLAN = 'unlimited_v2'
LENGTH = timedelta(days=7)

STATE_UNAVAILABLE = 'unavailable'
STATE_AVAILABLE = 'available'
STATE_ACTIVE = 'active'
STATE_ENDED = 'ended'
# The account pays for a plan now: nothing about the week is left to say.
STATE_KEPT = 'kept'


def _aware(value: Any) -> Optional[datetime]:
    return value.astimezone(timezone.utc) if isinstance(value, datetime) and value.tzinfo else None


def window(record: Any) -> Optional[tuple[datetime, datetime]]:
    """When the account's week started and ends; None when it never had one."""
    if not isinstance(record, Mapping):
        return None
    started, ends = _aware(record.get('started_at')), _aware(record.get('ends_at'))
    return (started, ends) if started is not None and ends is not None else None


def had_week(user: Mapping[str, Any]) -> bool:
    """Any stored record counts, also one that cannot be read: a second week is never given."""
    return bool(user.get(USER_FIELD))
