"""Summarize monthly checks without treating the check as a new release."""

import json
import os
from datetime import UTC, datetime
from pathlib import Path


def report(env, root):
    stages = {
        key.lower(): env.get(key) or "unknown"
        for key in ("REFRESH", "WAREHOUSE", "EVIDENCE", "DOCS", "BUILD", "PAGES")
    }
    comparison = env.get("COMPARISON") or "unavailable"
    checked = env.get("SILVER") or None
    if comparison == "regression":
        state = "regression"
    elif any(value != "success" for value in stages.values()) or not checked:
        state = "incomplete"
    elif comparison in {"ok", "upstream_changed", "source_problem"}:
        state = comparison
    else:
        state = "incomplete"

    def pointer(path, key):
        try:
            return json.loads((root / path).read_text())[key]
        except (OSError, KeyError, ValueError, TypeError):
            return None

    baseline = pointer("artifacts/silver/latest.json", "run_id")
    lab = pointer("exports/decision_lab/latest.json", "record_version")
    if state == "ok" and not (baseline and lab):
        state = "incomplete"
    return {
        "status": state,
        "stages": stages,
        "comparison": comparison,
        "checked_silver": checked,
        "committed_silver": baseline,
        "committed_lab": lab,
        "commit": env["GITHUB_SHA"],
        "run": f"https://github.com/{env['GITHUB_REPOSITORY']}/actions/runs/{env['GITHUB_RUN_ID']}",
    }


def main():
    data = report(os.environ, Path.cwd())
    data["reported_at_utc"] = datetime.now(UTC).isoformat()
    Path("monthly-status.json").write_text(json.dumps(data, indent=2) + "\n")
    state = data["status"]
    action = {
        "ok": "Comparison passed. The committed Decision Lab remains pinned.",
        "upstream_changed": "Review changed inputs before releasing new evidence.",
        "source_problem": "Inspect the rejected delivery. A retained copy can keep the build green.",
        "regression": "Resolve the comparison failure before release.",
        "incomplete": "Inspect failed or missing stages before relying on this run.",
    }[state]
    if state != "ok":
        print(f"::warning title=Monthly refresh ({state})::{action}")
    with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a") as out:
        print(f"## Monthly refresh: {state}\n\n{action}\n", file=out)
        print(f"[Run]({data['run']}) · {data['reported_at_utc']}\n", file=out)
        for name, value in data["stages"].items():
            print(f"- {name}: {value}", file=out)
        for key in ("comparison", "checked_silver", "committed_silver", "committed_lab"):
            print(f"- {key.replace('_', ' ')}: `{data[key] or 'unavailable'}`", file=out)


if __name__ == "__main__":
    main()
