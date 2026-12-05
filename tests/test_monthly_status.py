import json

import pytest

from scripts.monthly_status import report


@pytest.fixture
def run(tmp_path):
    for folder, key in [("artifacts/silver", "run_id"), ("exports/decision_lab", "record_version")]:
        path = tmp_path / folder
        path.mkdir(parents=True)
        (path / "latest.json").write_text(json.dumps({key: "pinned"}))
    return dict.fromkeys(
        ("REFRESH", "WAREHOUSE", "EVIDENCE", "DOCS", "BUILD", "PAGES"), "success"
    ) | {
        "GITHUB_SHA": "abc",
        "GITHUB_REPOSITORY": "owner/project",
        "GITHUB_RUN_ID": "1",
        "SILVER": "new",
        "COMPARISON": "ok",
    }


@pytest.mark.parametrize("status", ["ok", "source_problem", "upstream_changed", "regression"])
def test_separate_comparison_and_release(tmp_path, run, status):
    run["COMPARISON"] = status
    if status == "regression":
        run.update(BUILD="failure", PAGES="skipped")
    result = report(run, tmp_path)
    assert result["status"] == status
    assert result["checked_silver"] == "new"
    assert result["committed_lab"] == result["committed_silver"] == "pinned"


def test_no_fallback_to_committed_snapshot_on_refresh_failure(tmp_path, run):
    run.update(
        REFRESH="failure",
        WAREHOUSE="skipped",
        BUILD="failure",
        PAGES="skipped",
        SILVER="",
        COMPARISON="",
    )
    data = report(run, tmp_path)
    assert data["status"] == "incomplete"
    assert data["checked_silver"] is None
    assert data["comparison"] == "unavailable"


def test_failed_deploy_preserves_comparison(tmp_path, run):
    data = report(run | {"PAGES": "failure"}, tmp_path)
    assert data["status"] == "incomplete"
    assert data["comparison"] == "ok"
    assert report(run | {"SILVER": ""}, tmp_path)["status"] == "incomplete"
