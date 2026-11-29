"""Guards the Issue-First Review Policy across the contribution docs and workflows.

The policy is spelled out in ``CONTRIBUTING.md``, ``.github/PULL_REQUEST_TEMPLATE.md``
and ``.github/ISSUE_TEMPLATE/config.yml`` and enforced by two workflows. A copy
edit to any one of them can silently drop the policy, so this test keeps them in
sync. It also makes sure no file turns starring into a review requirement.

Only the standard library and pytest are used on purpose: the CI pytest step
installs just the packages listed in ``.github/workflows/ci.yml``.
"""

from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[1]

CONTRIBUTING = REPO_ROOT / "CONTRIBUTING.md"
PR_TEMPLATE = REPO_ROOT / ".github" / "PULL_REQUEST_TEMPLATE.md"
ISSUE_CONFIG = REPO_ROOT / ".github" / "ISSUE_TEMPLATE" / "config.yml"
TRIAGE_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "pr-issue-triage.yml"
ASSIGN_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "issue-assign.yml"

SPONSORS_URL = "https://github.com/sponsors/viniciusscience"
POLICY_MARKER = "Issue-First Review Policy"
DOCS = (CONTRIBUTING, PR_TEMPLATE, ISSUE_CONFIG)


def _read(path):
    assert path.is_file(), f"{path.relative_to(REPO_ROOT)} is missing"
    return path.read_text(encoding="utf-8")


@pytest.mark.parametrize("path", DOCS, ids=lambda p: p.name)
def test_docs_carry_the_policy(path):
    assert POLICY_MARKER in _read(path), (
        f"{path.relative_to(REPO_ROOT)} no longer mentions the {POLICY_MARKER}"
    )


@pytest.mark.parametrize("path", (CONTRIBUTING, PR_TEMPLATE, ISSUE_CONFIG), ids=lambda p: p.name)
def test_docs_keep_sponsors_link(path):
    assert SPONSORS_URL in _read(path)


@pytest.mark.parametrize("path", DOCS, ids=lambda p: p.name)
def test_starring_is_never_a_review_requirement(path):
    text = _read(path).lower()
    assert "star-first" not in text
    assert "i have starred" not in text


def test_pr_template_asks_for_closing_reference():
    assert "Closes #" in _read(PR_TEMPLATE)


def test_workflows_exist_and_avoid_checking_out_pr_code():
    triage = _read(TRIAGE_WORKFLOW)
    assign = _read(ASSIGN_WORKFLOW)
    assert "pull_request_target" in triage
    # pull_request_target runs with write permissions: it must never check out PR code.
    assert "actions/checkout" not in triage
    assert "needs-issue-assignment" in triage
    assert "/assign" in assign
