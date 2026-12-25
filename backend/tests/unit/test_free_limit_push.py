"""The free-limit push: silent until the test has a rule, sent once a month, to the new-sheet arms only."""

import os
import sys
from datetime import datetime, timezone
from types import SimpleNamespace

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', '..'))

from models.users import PlanType  # noqa: E402
from routers.listen import runtime as listen_runtime  # noqa: E402
from routers.listen.contracts import ListenSessionState  # noqa: E402
from utils import free_limit_push as push  # noqa: E402
from utils.flag_experiments import Assignment  # noqa: E402
from utils.notification_dispatch import NotificationKind  # noqa: E402

NOON = datetime(2026, 12, 21, 12, tzinfo=timezone.utc)


@pytest.fixture
def world(monkeypatch):
    """An account at the limit at noon, in the two_ways arm, that can start a trial."""
    state = SimpleNamespace(
        rules={push.EXPERIMENT_KEY: SimpleNamespace(active=True)},
        zone='UTC',
        allowance=SimpleNamespace(reason='plan_allowance_exhausted', limit_seconds=18000),
        reader=SimpleNamespace(plan_is_free=True, trial_eligible=True),
        served=[Assignment(push.EXPERIMENT_KEY, 'two_ways')],
        claims=set(),
        asked=[],
        sent=[],
    )

    def claim(uid, month):
        fresh = (uid, month) not in state.claims
        state.claims.add((uid, month))
        return fresh

    def assignments(uid, keys, *, platform, build, now):
        state.asked.append((uid, tuple(keys), platform, build))
        return state.served

    def dispatch(intent):
        state.sent.append(intent)
        return SimpleNamespace(status=SimpleNamespace(value='dispatched'))

    monkeypatch.setattr(push.omi_flags, 'snapshot', lambda: SimpleNamespace(rules=state.rules))
    monkeypatch.setattr(push.notification_db, 'get_user_time_zone', lambda uid: state.zone)
    monkeypatch.setattr(push, 'resolve_transcription_allowance', lambda uid: state.allowance)
    monkeypatch.setattr(push, 'reader_for', lambda uid: state.reader)
    monkeypatch.setattr(push.flag_experiments, 'assignments', assignments)
    monkeypatch.setattr(push, 'claim_free_limit_notification', claim)
    monkeypatch.setattr(push, 'dispatch_notification', dispatch)
    return state


def notify(now=NOON):
    return push.notify_free_limit('u1', platform='ios', build='2000', now=now)


@pytest.mark.parametrize('arm', ['two_ways', 'pro_only'])
def test_new_sheet_arms_get_a_push_that_opens_the_sheet(world, arm):
    world.served = [Assignment(push.EXPERIMENT_KEY, arm)]
    assert notify() is True
    [intent] = world.sent
    assert intent.title == 'Your 5 free hours are used'
    assert intent.body == 'Keep going with 7 days of Omi Pro free.'
    assert intent.kind == NotificationKind.FREE_LIMIT
    assert intent.data == {'type': 'free_limit', 'navigate_to': '/free-limit'}
    assert world.asked == [('u1', (push.EXPERIMENT_KEY,), 'ios', '2000')]


def test_no_trial_is_promised_to_an_account_that_cannot_start_one(world):
    world.reader.trial_eligible = False
    notify()
    assert world.sent[0].body == 'Keep going with Omi Pro.'


def test_control_and_accounts_outside_the_test_get_nothing(world):
    world.served = [Assignment(push.EXPERIMENT_KEY, 'control')]
    assert notify() is True
    world.served = []
    assert notify() is True
    assert not world.sent and not world.claims


def test_an_arm_payload_can_turn_its_push_off(world):
    world.served = [Assignment(push.EXPERIMENT_KEY, 'two_ways', '{"push":false}')]
    assert notify() is True
    assert not world.sent


def test_once_per_month(world):
    notify()
    notify()
    assert len(world.sent) == 1
    notify(datetime(2027, 1, 21, 12, tzinfo=timezone.utc))
    assert len(world.sent) == 2


@pytest.mark.parametrize('zone, hour', [('UTC', 23), ('UTC', 7), (None, 12)])
def test_waits_out_the_night_without_enrolling(world, zone, hour):
    world.zone = zone
    assert notify(NOON.replace(hour=hour)) is False
    assert not world.sent and not world.asked


def test_an_account_still_funded_or_paying_is_not_at_the_limit(world):
    world.allowance.reason = 'support_credit'
    assert notify() is False
    world.allowance.reason = 'plan_allowance_exhausted'
    world.reader.plan_is_free = False
    assert notify() is True
    assert not world.sent and not world.asked


@pytest.mark.parametrize('rules', [{}, {push.EXPERIMENT_KEY: SimpleNamespace(active=False)}])
def test_no_active_rule_reads_nothing(world, rules, monkeypatch):
    world.rules = rules
    monkeypatch.setattr(push.notification_db, 'get_user_time_zone', lambda uid: pytest.fail('read while off'))
    assert push.enabled() is False
    assert notify() is True


@pytest.mark.parametrize(
    'seconds, title', [(18000, 'Your 5 free hours are used'), (3600, 'Your free minutes are used')]
)
def test_title_follows_the_plan_limit(seconds, title):
    assert push.title(seconds) == title


def session(answers, plan=PlanType.basic):
    runtime = object.__new__(listen_runtime.ListenSessionRuntime)
    headers = {'x-app-platform': 'iOS', 'x-app-build': '2000'}
    runtime.request = SimpleNamespace(uid='u1', websocket=SimpleNamespace(headers=headers))
    runtime.state = ListenSessionState()
    calls = []

    async def call(function, *args, **kwargs):
        calls.append((function, args, kwargs))
        answer = answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return answer

    runtime.persistence = SimpleNamespace(call=call)
    return runtime, SimpleNamespace(plan=plan), calls


@pytest.mark.anyio
async def test_a_recording_asks_at_zero_and_stops_once_settled(world, monkeypatch):
    clock = [1_000_000.0]
    monkeypatch.setattr(listen_runtime.time, 'time', lambda: clock[0])
    runtime, plan, calls = session([False, RuntimeError('down'), True])
    await runtime._notify_free_limit(plan, 60)
    await runtime._notify_free_limit(plan, None)
    assert calls == []
    for _ in range(3):
        await runtime._notify_free_limit(plan, 0)
        await runtime._notify_free_limit(plan, 0)
        clock[0] += push.RETRY_SECONDS
    assert calls == [(push.notify_free_limit, ('u1',), {'platform': 'ios', 'build': '2000'})] * 3
    await runtime._notify_free_limit(plan, 0)
    assert len(calls) == 3


@pytest.mark.anyio
async def test_a_recording_does_not_ask_while_off_or_for_other_plans(world):
    runtime, plan, calls = session([])
    await runtime._notify_free_limit(SimpleNamespace(plan=PlanType.unlimited), 0)
    await runtime._notify_free_limit(None, 0)
    runtime.use_custom_stt = True
    await runtime._notify_free_limit(plan, 0)
    runtime.use_custom_stt = False
    world.rules = {}
    await runtime._notify_free_limit(plan, 0)
    assert calls == []
