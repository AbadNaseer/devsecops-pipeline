package main

# Conftest policy over GitHub Actions workflow YAML.
#
# Run locally:
#   conftest test --policy policies/ .github/workflows/ci.yml

# ---- Hardening: actions must be pinned by SHA -------------------------------
#
# The ONE exception is actions we publish ourselves in this repo — they're
# referenced as `./.github/workflows/reusable-*.yml` and live in the same
# commit as the caller, so SHA pinning is implicit.

deny[msg] {
  job := input.jobs[name]
  step := job.steps[i]
  uses := step.uses
  not startswith(uses, "./")          # local workflow — OK
  not regex.match(`@[a-f0-9]{40}$`, uses)
  # Allow major-version tags on first-party GitHub actions for now — tighten
  # once org-wide SHA pinning is rolled out.
  not startswith(uses, "actions/")
  not startswith(uses, "github/")
  msg := sprintf("job %q step %d: action %q must be pinned by 40-char SHA, not a tag", [name, i, uses])
}

# ---- pull_request_target is dangerous and must be justified -----------------

warn[msg] {
  input.on.pull_request_target
  msg := "uses pull_request_target — this grants write-scope tokens to forked-PR code. Ensure there is a comment block explaining why it is necessary."
}

# ---- permissions must be explicitly scoped ---------------------------------

deny[msg] {
  not input.permissions
  msg := "top-level `permissions:` block is required — default GITHUB_TOKEN is too broad"
}

deny[msg] {
  input.permissions == "write-all"
  msg := "permissions: write-all is forbidden — scope each permission explicitly"
}

# ---- Concurrency guard recommended for push-to-main workflows ---------------

warn[msg] {
  input.on.push.branches[_] == "main"
  not input.concurrency
  msg := "workflow runs on push to main without a concurrency group — consider adding one to prevent overlapping releases"
}
