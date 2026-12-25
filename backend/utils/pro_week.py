"""The free Pro week as one account sees it, and starting it (``config.pro_week`` has the terms).

Only an account the ``pro-week`` experiment put on its test arm can start one. A week that started
runs to its end whatever happens to the rule afterwards: the reader was told the date.
"""

from __future__ import annotations

import logging
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any, Optional

import database.pro_week as pro_week_db
import database.user_usage as user_usage_db
from config import pro_week as config
from config.shopify_prepaid_grant import has_live_paid_plan
from utils import flag_experiments
from utils.shopify_prepaid_grants import after_claim

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class ProWeek:
    state: str
    started_at: Optional[datetime] = None
    ends_at: Optional[datetime] = None
    transcription_seconds: Optional[int] = None


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _hour(at: datetime) -> datetime:
    return at.replace(minute=0, second=0, microsecond=0)


def _seconds(uid: str, start: datetime, end: datetime) -> int:
    return int(user_usage_db.get_today_usage_stats(uid, start, end)['transcription_seconds'])


def _week_seconds(uid: str, record: dict[str, Any], started: datetime, ends: datetime, now: datetime) -> int:
    """Cloud transcription recorded in the week so far."""
    before = record.get('seconds_in_first_hour')
    return max(0, _seconds(uid, _hour(started), min(ends, now)) - (before if isinstance(before, int) else 0))


def _status(uid: str, user: Optional[dict[str, Any]], now: datetime) -> ProWeek:
    if user is None:
        return ProWeek(config.STATE_UNAVAILABLE)
    record = user.get(config.USER_FIELD)
    week = config.window(record)
    if week is None:
        offered = pro_week_db.eligible(user, now) and (
            flag_experiments.served_arm(uid, config.EXPERIMENT_KEY, user) == config.TEST_ARM
        )
        return ProWeek(config.STATE_AVAILABLE if offered else config.STATE_UNAVAILABLE)
    started, ends = week
    if has_live_paid_plan(user.get('subscription'), None, now):
        return ProWeek(config.STATE_KEPT, started, ends)
    return ProWeek(
        config.STATE_ACTIVE if now < ends else config.STATE_ENDED,
        started,
        ends,
        _week_seconds(uid, record, started, ends, now),
    )


def status(uid: str, now: Optional[datetime] = None) -> ProWeek:
    return _status(uid, pro_week_db.read_user(uid), now or _now())


def start(uid: str, *, source: Optional[str] = None, now: Optional[datetime] = None) -> ProWeek:
    """Start the week for a reader who asked for it. Asking twice returns the week that runs; a reader
    who may not have one gets ``unavailable`` and nothing is written."""
    now = now or _now()
    user = pro_week_db.read_user(uid)
    before = _status(uid, user, now)
    if before.state != config.STATE_AVAILABLE:
        return before
    outcome = pro_week_db.start(uid, now=now, seconds_in_hour=_seconds(uid, _hour(now), now))
    if outcome == pro_week_db.STARTED:
        logger.info('pro week started uid=%s source=%s', uid, source)
        after_claim(uid)
    return status(uid, now)
