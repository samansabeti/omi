"""The push sent when a Free account's cloud minutes run out while it records.

Part of the ``free-limit-sheet`` test (product/experiments/free-limit-sheet.md). The listen runtime
asks here once live transcription has nothing left; the tap opens the new limit sheet. Control keeps
today's behaviour, which is no push.

Off until the experiment has an active rule: without one this returns before any read. An arm's
payload can turn its push off with ``{"push": false}``.
"""

import json
import logging
from datetime import datetime, timezone
from typing import Optional

import database.notifications as notification_db
from database.redis_db import claim_free_limit_notification
from utils import flag_experiments, omi_flags
from utils.new_owner_offer import reader_for
from utils.notification_dispatch import NotificationIntent, NotificationKind, dispatch_notification
from utils.payment_recovery_push import in_quiet_hours, local_hour
from utils.subscription import resolve_transcription_allowance

logger = logging.getLogger(__name__)

EXPERIMENT_KEY = 'free-limit-sheet'
NEW_SHEET_ARMS = frozenset({'two_ways', 'pro_only'})
SOURCE = 'free_limit_push'
DATA = {'type': 'free_limit', 'navigate_to': '/free-limit'}
BODY_WITH_TRIAL = 'Keep going with 7 days of Omi Pro free.'
BODY = 'Keep going with Omi Pro.'
# A session that reaches the limit at night asks again after this long.
RETRY_SECONDS = 15 * 60


def enabled() -> bool:
    """Whether the test has an active rule. Reads the in-memory flag snapshot only."""
    rule = omi_flags.snapshot().rules.get(EXPERIMENT_KEY)
    return rule is not None and rule.active


def title(limit_seconds: Optional[int]) -> str:
    hours = (limit_seconds or 0) // 3600
    return f'Your {hours} free hours are used' if hours > 1 else 'Your free minutes are used'


def _push_on(payload: Optional[str]) -> bool:
    if not payload:
        return True
    value = json.loads(payload)
    return not (isinstance(value, dict) and value.get('push') is False)


def notify_free_limit(
    uid: str, *, platform: Optional[str], build: Optional[str], now: Optional[datetime] = None
) -> bool:
    """Send the push if this account should get it. True when the session need not ask again."""
    if not enabled():
        return True
    now = now or datetime.now(timezone.utc)
    if in_quiet_hours(local_hour(notification_db.get_user_time_zone(uid), now)):
        return False
    # Support credit, a pairing window or a paid plan still fund cloud transcription: not at the limit.
    allowance = resolve_transcription_allowance(uid)
    if allowance.reason != 'plan_allowance_exhausted':
        return False
    reader = reader_for(uid)
    if not reader.plan_is_free:
        return True
    served = flag_experiments.assignments(uid, [EXPERIMENT_KEY], platform=platform, build=build, now=now)
    if not served or served[0].arm not in NEW_SHEET_ARMS or not _push_on(served[0].payload):
        return True
    if not claim_free_limit_notification(uid, now.strftime('%Y-%m')):
        return True
    outcome = dispatch_notification(
        NotificationIntent(
            user_id=uid,
            title=title(allowance.limit_seconds),
            body=BODY_WITH_TRIAL if reader.trial_eligible else BODY,
            source=SOURCE,
            kind=NotificationKind.FREE_LIMIT,
            data=dict(DATA),
        )
    )
    logger.info('free limit push uid=%s arm=%s status=%s', uid, served[0].arm, outcome.status.value)
    return True
