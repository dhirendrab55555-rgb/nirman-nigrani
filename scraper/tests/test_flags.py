"""Unit tests for every F5 flag rule. All records here are synthetic TEST FIXTURES, not real works."""
from datetime import date

import pytest

from scraper.flags import ALL_CODES, DISCLAIMER_EN, DISCLAIMER_HI, FlagConfig, compute_flags

TODAY = date(2026, 11, 26)


def w(**kw):
    base = {"id": kw.pop("id", "w1"), "title": "Construction of test building", "status": "Awarded"}
    base.update(kw)
    return base


def codes(flags):
    return sorted(f.code for f in flags)


def only(flags, code):
    return [f for f in flags if f.code == code]


# ---------------------------------------------------------------- disclaimer / shape

def test_every_flag_has_bilingual_reason_with_disclaimer():
    works = [
        w(id="a", stipulated_end_date="2026-01-01", status="In progress", num_bids=1,
          title="Remaining work of road at risk and cost", awarded_value=100, revised_value=150, contractor_id="c1"),
    ]
    flags = compute_flags(works, {"c1": {"debarred": True}}, today=TODAY)
    assert flags
    for f in flags:
        assert f.reason_en.endswith(DISCLAIMER_EN)
        assert f.reason_hi.endswith(DISCLAIMER_HI)
        assert f.severity in {"low", "medium", "high"}
        assert f.code in ALL_CODES
        assert f.to_dict()["id"].startswith("f_")


def test_reasons_never_contain_firm_name():
    works = [w(id="a", contractor_id="c1", contractor_name="M/s Test Builders", num_bids=1)]
    flags = compute_flags(works, {"c1": {"debarred": True, "display_name": "Test Builders"}}, today=TODAY)
    for f in flags:
        assert "Test Builders" not in f.reason_en and "Test Builders" not in f.reason_hi


# ---------------------------------------------------------------- DELAYED

def test_delayed_fires_when_past_end_and_not_completed():
    f = only(compute_flags([w(stipulated_end_date="2026-10-01", status="In progress")], today=TODAY), "DELAYED")
    assert len(f) == 1 and f[0].severity == "medium"
    assert "56 days" in f[0].reason_en


def test_delayed_high_after_threshold():
    f = only(compute_flags([w(stipulated_end_date="2025-01-01", status="In progress")], today=TODAY), "DELAYED")
    assert f[0].severity == "high"


@pytest.mark.parametrize("status,end", [("Completed", "2026-01-01"), ("Cancelled", "2026-01-01"),
                                        ("In progress", "2026-11-26"), ("In progress", "2027-01-01"),
                                        ("In progress", None)])
def test_delayed_not_fired(status, end):
    assert not only(compute_flags([w(stipulated_end_date=end, status=status)], today=TODAY), "DELAYED")


# ---------------------------------------------------------------- RETENDER_RISK_COST

@pytest.mark.parametrize("title", ["Balance work at RISK AND COST of contractor", "Remaining work of CC road",
                                   "Construction ... risk & cost"])
def test_retender_fires(title):
    assert only(compute_flags([w(title=title)], today=TODAY), "RETENDER_RISK_COST")


def test_retender_not_fired_on_normal_title():
    assert not only(compute_flags([w(title="Construction of one class room")], today=TODAY), "RETENDER_RISK_COST")


# ---------------------------------------------------------------- REPEAT_CONTRACTOR

def _wins(n, cid="c1", div="EE PWD DN X", start=(2026, 1, 1), step_days=30):
    from datetime import timedelta
    d0 = date(*start)
    return [w(id=f"r{i}", contractor_id=cid, division_name=div, award_date=(d0 + timedelta(days=i * step_days)).isoformat())
            for i in range(n)]


def test_repeat_contractor_default_n5_requires_more_than_5():
    assert not only(compute_flags(_wins(5), today=TODAY), "REPEAT_CONTRACTOR")
    f = only(compute_flags(_wins(6), today=TODAY), "REPEAT_CONTRACTOR")
    assert len(f) == 6 and all(x.contractor_id == "c1" for x in f)


def test_repeat_contractor_n_is_configurable():
    cfg = FlagConfig(repeat_n=2)
    assert len(only(compute_flags(_wins(3), today=TODAY, cfg=cfg), "REPEAT_CONTRACTOR")) == 3
    assert not only(compute_flags(_wins(2), today=TODAY, cfg=cfg), "REPEAT_CONTRACTOR")


def test_repeat_contractor_respects_12_month_window():
    # 6 wins spread over 6*90 = 540 days: never more than 5 inside 365 days
    assert not only(compute_flags(_wins(6, step_days=90), today=TODAY), "REPEAT_CONTRACTOR")


def test_repeat_contractor_separate_divisions_not_combined():
    works = _wins(3, div="A") + [dict(x, id=x["id"] + "b") for x in _wins(3, div="B")]
    assert not only(compute_flags(works, today=TODAY), "REPEAT_CONTRACTOR")


# ---------------------------------------------------------------- SINGLE_BID

@pytest.mark.parametrize("n,fires", [(1, True), ("1", True), (2, False), (0, False), (None, False)])
def test_single_bid(n, fires):
    assert bool(only(compute_flags([w(num_bids=n)], today=TODAY), "SINGLE_BID")) is fires


# ---------------------------------------------------------------- COST_ESCALATION

@pytest.mark.parametrize("orig,rev,fires", [(100, 121, True), (100, 120, False), (100, 90, False),
                                            (100, None, False), (None, 500, False), (0, 10, False)])
def test_cost_escalation(orig, rev, fires):
    f = only(compute_flags([w(awarded_value=orig, revised_value=rev)], today=TODAY), "COST_ESCALATION")
    assert bool(f) is fires


def test_cost_escalation_falls_back_to_estimated_and_indian_format():
    f = only(compute_flags([w(estimated_value=1000000, revised_value=1500000)], today=TODAY), "COST_ESCALATION")
    assert f and "10,00,000" in f[0].reason_en and "15,00,000" in f[0].reason_en and "50%" in f[0].reason_en
    assert f[0].severity == "high"


def test_cost_escalation_threshold_configurable():
    cfg = FlagConfig(escalation_pct=5)
    assert only(compute_flags([w(awarded_value=100, revised_value=110)], today=TODAY, cfg=cfg), "COST_ESCALATION")


# ---------------------------------------------------------------- DEBARRED_CONTRACTOR

def test_debarred():
    f = only(compute_flags([w(contractor_id="c1")], {"c1": {"debarred": True}}, today=TODAY), "DEBARRED_CONTRACTOR")
    assert len(f) == 1 and f[0].severity == "high" and f[0].contractor_id == "c1"


@pytest.mark.parametrize("contractors", [{"c1": {"debarred": False}}, {}, {"c2": {"debarred": True}}])
def test_not_debarred(contractors):
    assert not only(compute_flags([w(contractor_id="c1")], contractors, today=TODAY), "DEBARRED_CONTRACTOR")


# ---------------------------------------------------------------- SPLIT_WORK

def _split(values, titles=None, place="P1"):
    titles = titles or ["CC road in ward 5 Sangod"] * len(values)
    return [w(id=f"s{i}", place_id=place, estimated_value=v, title=t, nit_date="2026-05-01")
            for i, (v, t) in enumerate(zip(values, titles))]


CFG_SPLIT = FlagConfig(split_thresholds=[500000.0])


def test_split_work_fires_for_three_similar_just_below_threshold():
    f = only(compute_flags(_split([495000, 480000, 499999]), today=TODAY, cfg=CFG_SPLIT), "SPLIT_WORK")
    assert len(f) == 3 and "5,00,000" in f[0].reason_en


def test_split_work_inactive_without_configured_thresholds():
    assert not only(compute_flags(_split([495000, 480000, 499999]), today=TODAY), "SPLIT_WORK")


def test_split_work_needs_several():
    assert not only(compute_flags(_split([495000, 480000]), today=TODAY, cfg=CFG_SPLIT), "SPLIT_WORK")


def test_split_work_values_not_just_below():
    assert not only(compute_flags(_split([300000, 300000, 300000]), today=TODAY, cfg=CFG_SPLIT), "SPLIT_WORK")
    assert not only(compute_flags(_split([500000, 510000, 520000]), today=TODAY, cfg=CFG_SPLIT), "SPLIT_WORK")


def test_split_work_titles_must_be_similar():
    titles = ["CC road ward 5", "Boundary wall of hospital", "Painting of school building"]
    assert not only(compute_flags(_split([495000] * 3, titles), today=TODAY, cfg=CFG_SPLIT), "SPLIT_WORK")


def test_split_work_same_place_only():
    works = _split([495000, 490000], place="P1") + [dict(_split([495000], place="P2")[0], id="other")]
    assert not only(compute_flags(works, today=TODAY, cfg=CFG_SPLIT), "SPLIT_WORK")


# ---------------------------------------------------------------- NO_DATA

def test_no_data_fires_for_awarded_without_completion_info():
    f = only(compute_flags([w(status="Awarded", contractor_id="c1", stipulated_end_date="2026-06-01")], today=TODAY), "NO_DATA")
    assert len(f) == 1 and f[0].severity == "low"


@pytest.mark.parametrize("kw", [
    dict(status="Completed", stipulated_end_date="2026-06-01"),
    dict(status="Awarded", stipulated_end_date="2026-06-01", actual_end_date="2026-07-01"),
    dict(status="Awarded", stipulated_end_date="2027-06-01"),
    dict(status="Tendered", stipulated_end_date="2026-06-01"),
    dict(status="Awarded", stipulated_end_date=None),
])
def test_no_data_not_fired(kw):
    kw.setdefault("contractor_id", None if kw.get("status") == "Tendered" else "c1")
    assert not only(compute_flags([w(**kw)], today=TODAY), "NO_DATA")


# ---------------------------------------------------------------- engine

def test_recompute_is_idempotent_and_deduplicated():
    works = [w(num_bids=1, title="remaining work")]
    a = compute_flags(works, today=TODAY)
    b = compute_flags(works, today=TODAY)
    assert [f.id for f in a] == [f.id for f in b]
    assert codes(a) == ["RETENDER_RISK_COST", "SINGLE_BID"]


def test_clean_work_has_no_flags():
    assert compute_flags([w(status="Completed", stipulated_end_date="2026-01-01", num_bids=4)], today=TODAY) == []
