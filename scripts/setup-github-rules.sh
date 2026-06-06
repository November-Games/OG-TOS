#!/usr/bin/env bash
set -euo pipefail

REPO="${1:-November-Games/OG-TOS}"

if ! command -v gh >/dev/null 2>&1; then
  echo "GitHub CLI is required: https://cli.github.com/"
  exit 1
fi

echo "Configuring labels for ${REPO}"

upsert_label() {
  local name="$1"
  local color="$2"
  local description="$3"

  if gh label view "$name" --repo "$REPO" >/dev/null 2>&1; then
    gh label edit "$name" --repo "$REPO" --color "$color" --description "$description"
  else
    gh label create "$name" --repo "$REPO" --color "$color" --description "$description"
  fi
}

upsert_label "tos" "0E8A16" "Terms of Service changes"
upsert_label "code-of-conduct" "5319E7" "Code of Conduct changes"
upsert_label "readme" "1D76DB" "README and process documentation changes"
upsert_label "repo-maintenance" "C5DEF5" "Repository configuration and automation changes"
upsert_label "needs-review" "FBCA04" "Awaiting maintainer review"
upsert_label "legal-review" "D93F0B" "Requires legal review"
upsert_label "safety-review" "B60205" "Requires safety or moderation review"
upsert_label "approved-for-draft" "0E8A16" "Approved to merge into draft"
upsert_label "approved-for-main" "006B75" "Approved to merge into main"
upsert_label "rejected" "B60205" "Not accepted"
upsert_label "deferred" "D4C5F9" "Deferred for later review"

repo_id="$(gh repo view "$REPO" --json id --jq .id)"

ruleset_id_for_branch() {
  local branch="$1"
  gh api "repos/${REPO}/rulesets" --jq ".[] | select(.name == \"Protect ${branch}\") | .id" | head -n 1
}

upsert_ruleset() {
  local branch="$1"
  local approvals="$2"
  local ruleset_id
  local method="POST"
  local endpoint="repos/${REPO}/rulesets"

  ruleset_id="$(ruleset_id_for_branch "$branch")"
  if [[ -n "$ruleset_id" ]]; then
    method="PUT"
    endpoint="repos/${REPO}/rulesets/${ruleset_id}"
  fi

  echo "Configuring ${branch} ruleset"

  gh api --method "$method" "$endpoint" \
    --input - <<JSON
{
  "name": "Protect ${branch}",
  "target": "branch",
  "enforcement": "active",
  "conditions": {
    "ref_name": {
      "include": [
        "refs/heads/${branch}"
      ],
      "exclude": []
    }
  },
  "rules": [
    {
      "type": "deletion"
    },
    {
      "type": "non_fast_forward"
    },
    {
      "type": "pull_request",
      "parameters": {
        "required_approving_review_count": ${approvals},
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": true
      }
    },
    {
      "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": true,
        "required_status_checks": [
          {
            "context": "PR Title"
          },
          {
            "context": "Required Labels"
          }
        ]
      }
    }
  ],
  "bypass_actors": []
}
JSON
}

upsert_ruleset "main" 1
upsert_ruleset "draft" 1

cat <<'NOTE'

Done.

Notes:
- This script uses repository rulesets through gh api.
- The empty bypass_actors list means no one is exempt from the ruleset.
- GitHub permissions, repository roles, and organization settings determine who is a maintainer.
- If this repository later uses teams for maintainer bypasses or merge ownership, add those team actor IDs explicitly in bypass_actors.
- Required status check names must match the workflow job/check names: PR Title and Required Labels.
NOTE
