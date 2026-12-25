"""The free Pro week: who may start it, that it is given once, what it counts, and what it changes elsewhere."""

import json
from datetime import datetime, timedelta, timezone
from unittest.mock import MagicMock

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

import routers.pro_week as router_module
import routers.users as users_router
from config import pro_week as config
from config.subscription_promo import effective_promo_subscription_payload
from database import pro_week as store
from tests.unit.fixtures.strict_firestore_transaction import StrictFirestore
from utils import flag_experiments, new_owner_offer, omi_flags, pro_week
from utils.other.endpoints import get_current_user_uid

NOW = datetime(2026, 12, 28, 15, 20, tzinfo=timezone.utc)
UID = 'owner'
ON_TEST = {'flag_experiments': {'pro-week': {'arm': 'test'}}}


def rule(**doc):
    return omi_flags.FlagRule.from_doc(
        'pro-week',
        {'active': True, 'rollout_percentage': 100, 'surfaces': ['backend'], 'payload': '{"experiment": {}}', **doc},
    )


@pytest.fixture
def world(monkeypatch):
    """One account in a transaction-checking Firestore, the rule, and hourly usage by UTC hour."""

    class World:
        def __init__(self):
            self.db = StrictFirestore()
            self.rules = {'pro-week': rule()}
            self.hours = {}
            self.claimed = []

        def account(self, **fields):
            self.db.rows[('users', UID)] = fields

        @property
        def user(self):
            return self.db.rows[('users', UID)]

    w = World()
    monkeypatch.setattr(store, 'get_firestore_client', lambda: w.db)
    monkeypatch.setattr(store, 'run_transactional', lambda client, fn: fn(client.transaction()))
    monkeypatch.setattr(store, 'transactional', lambda fn: fn)
    monkeypatch.setattr(omi_flags, 'snapshot', lambda: MagicMock(rules=w.rules))
    monkeypatch.setattr(pro_week, 'after_claim', w.claimed.append)
    monkeypatch.setattr(
        pro_week.user_usage_db,
        'get_today_usage_stats',
        lambda uid, start, end: {'transcription_seconds': sum(s for h, s in w.hours.items() if start <= h < end)},
    )
    return w


def test_the_week_gives_pro_for_seven_days_and_then_free(world):
    world.account(**ON_TEST)
    assert pro_week.status(UID, NOW).state == 'available'

    week = pro_week.start(UID, now=NOW)

    assert (week.state, week.started_at, week.ends_at) == ('active', NOW, NOW + timedelta(days=7))
    assert world.claimed == [UID]
    promo = world.user['subscription_promo']
    plan_at = lambda at: effective_promo_subscription_payload({'plan': 'basic'}, promo, now=at)['plan']
    assert plan_at(NOW + timedelta(days=6, hours=23)) == 'unlimited_v2'
    assert plan_at(NOW + timedelta(days=7)) == 'basic'
    assert pro_week.status(UID, NOW + timedelta(days=7)).state == 'ended'


def test_it_is_given_once(world):
    world.account(**ON_TEST)
    first = pro_week.start(UID, now=NOW)
    assert pro_week.start(UID, now=NOW + timedelta(days=2)).ends_at == first.ends_at
    after = pro_week.start(UID, now=NOW + timedelta(days=30))
    assert (after.state, after.ends_at) == ('ended', first.ends_at)
    assert world.claimed == [UID]


def test_two_phones_at_once_start_one_week(world):
    world.account(**ON_TEST)
    assert store.start(UID, now=NOW, seconds_in_hour=0) == store.STARTED
    assert store.start(UID, now=NOW + timedelta(seconds=1), seconds_in_hour=0) == store.ALREADY_HAD
    assert world.user['pro_week']['started_at'] == NOW


@pytest.mark.parametrize(
    'fields',
    [
        {},  # never assigned
        {'flag_experiments': {'pro-week': {'arm': 'control'}}},
        {**ON_TEST, 'stripe_customer_id': 'cus_1'},
        {**ON_TEST, 'play_purchase_bound': True},
        {**ON_TEST, 'subscription_promo': {'plan': 'unlimited_v2', 'source': 'shopify_prepaid_grant'}},
        {**ON_TEST, 'subscription': {'plan': 'unlimited_v2', 'status': 'active', 'current_period_end': 4102444800}},
    ],
)
def test_nobody_else_can_start_one(world, fields):
    world.account(**fields)
    assert pro_week.status(UID, NOW).state == 'unavailable'
    assert pro_week.start(UID, now=NOW).state == 'unavailable'
    assert 'pro_week' not in world.user and world.claimed == []


@pytest.mark.parametrize('rules', [{}, {'pro-week': rule(active=False)}, {'pro-week': rule(deny_uids=[UID])}])
def test_switching_the_test_off_stops_new_weeks_but_not_a_running_one(world, rules):
    world.account(**ON_TEST)
    world.rules = rules
    assert pro_week.start(UID, now=NOW).state == 'unavailable'
    world.rules = {'pro-week': rule()}
    pro_week.start(UID, now=NOW)
    world.rules = rules
    assert pro_week.status(UID, NOW + timedelta(days=1)).state == 'active'


def test_a_missing_account_gets_nothing(world):
    assert pro_week.start('gone', now=NOW).state == 'unavailable'
    assert store.start('gone', now=NOW, seconds_in_hour=0) == store.MISSING


def test_the_minutes_are_the_weeks_own(world):
    world.account(**ON_TEST)
    hour = NOW.replace(minute=0)
    world.hours = {hour - timedelta(hours=1): 900, hour: 600}  # both recorded before the start
    pro_week.start(UID, now=NOW)
    world.hours[hour] += 300
    world.hours[hour + timedelta(days=1)] = 3600
    world.hours[hour + timedelta(days=7, hours=1)] = 5000  # after the end
    assert pro_week.status(UID, NOW + timedelta(minutes=30)).transcription_seconds == 300
    assert pro_week.status(UID, NOW + timedelta(days=9)).transcription_seconds == 3900


def test_a_buyer_kept_it(world):
    world.account(**ON_TEST)
    pro_week.start(UID, now=NOW)
    paid = {'plan': 'unlimited_v2', 'status': 'active', 'current_period_end': 4102444800}
    world.account(**{**world.user, 'subscription': paid, 'stripe_customer_id': 'cus_1'})
    assert pro_week.status(UID, NOW + timedelta(days=3)).state == 'kept'


def test_a_checkout_the_reader_left_changes_nothing(world):
    world.account(**ON_TEST)
    pro_week.start(UID, now=NOW)
    world.account(**{**world.user, 'stripe_customer_id': 'cus_1'})
    assert pro_week.status(UID, NOW + timedelta(days=3)).state == 'active'


def test_no_card_trial_after_the_week(world, monkeypatch):
    monkeypatch.setattr(users_router.users_db, 'get_stripe_customer_id', lambda uid: None)
    monkeypatch.setattr(users_router.play_subscriptions_db, 'is_play_customer', lambda uid: False)
    monkeypatch.setattr(new_owner_offer.users_db, 'get_user_valid_subscription', lambda uid: None)
    monkeypatch.setattr(new_owner_offer.play_subscriptions_db, 'get_user_fields', lambda uid: {})
    world.account(**ON_TEST)
    assert users_router._never_subscribed(UID) and new_owner_offer.reader_for(UID).trial_eligible
    pro_week.start(UID, now=NOW)
    assert not users_router._never_subscribed(UID) and not new_owner_offer.reader_for(UID).trial_eligible


@pytest.mark.parametrize(
    'user,admitted',
    [
        ({}, True),
        ({'stripe_customer_id': 'cus_1'}, False),
        ({'play_billing_customer': True}, False),
        ({'subscription_promo': {'plan': 'unlimited_v2'}}, False),
    ],
)
def test_the_audience_can_ask_for_accounts_that_never_subscribed(user, admitted):
    audience = flag_experiments.config_from({'audience': {'never_subscribed': True}}).audience
    assert flag_experiments.admits(audience, flag_experiments.Facts(UID, user, NOW), NOW) is admitted
    with pytest.raises(flag_experiments.InvalidExperimentConfig):
        flag_experiments.config_from({'audience': {'never_subscribed': 'yes'}})


def test_a_forced_qa_account_may_start_one(world):
    world.account()
    world.rules = {'pro-week': rule(payload=json.dumps({'experiment': {'overrides': {UID: 'test'}}}))}
    assert pro_week.start(UID, now=NOW).state == 'active'


def test_routes(world, monkeypatch):
    monkeypatch.setattr(pro_week, '_now', lambda: NOW)
    app = FastAPI()
    app.include_router(router_module.router)
    app.dependency_overrides[get_current_user_uid] = lambda: UID
    client = TestClient(app)
    world.account(**ON_TEST)
    assert client.get('/v1/users/me/pro-week').json() == {'state': 'available'}
    started = client.post('/v1/users/me/pro-week/start', json={'source': 'app_open'}).json()
    ends = int((NOW + config.LENGTH).timestamp())
    assert started == {
        'state': 'active',
        'started_at': int(NOW.timestamp()),
        'ends_at': ends,
        'transcription_seconds': 0,
    }
    assert client.get('/v1/users/me/pro-week').json() == started
    assert client.post('/v1/users/me/pro-week/start', json={'source': 'elsewhere'}).status_code == 422
