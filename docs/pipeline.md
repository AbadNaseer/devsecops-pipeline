# Pipeline gates

Every scan that runs, what it catches, and what to do when it fails.

## Layering, not stacking

Different tools see different things. A single SAST scanner will miss secrets baked into commits. A single SCA tool won't catch a Dockerfile that runs as root. The pipeline layers six independent tools so a miss in one is caught by another.

| Layer | Catches | Tool |
|---|---|---|
| Source | Injection, crypto misuse, auth flaws | Semgrep (SAST) |
| Deps | Known CVEs in npm / OS libs | Trivy `fs` (SCA) |
| History | Keys committed, past or present | Gitleaks |
| Infra-as-code | Dockerfile + workflow misconfig | Checkov, hadolint |
| Image | Vulnerable base layers, runtime flaws | Trivy `image` |
| Policy | Org-wide must-haves | OPA/Conftest |

## Gate-by-gate

### 1. App build + test (`ci.yml → app`)

Plain `npm ci && lint && build && test`. Coverage thresholds enforced in [`app/vitest.config.ts`](../app/vitest.config.ts).

**When it fails:** usually a real test regression. Read the failure first — don't bump the threshold.

### 2. SAST — Semgrep (`reusable-sast.yml`)

Default rule packs: `p/ci`, `p/security-audit`, `p/owasp-top-ten`, plus language packs for JS/TS. Runs in the Semgrep container for deterministic behavior.

**When it fails:** a finding at ERROR severity. Decide: fix, refactor, or (rarely) add a `nosemgrep` comment with a justification.

```ts
// nosemgrep: javascript.express.security.audit.express-cookie-session-no-secure.express-cookie-session-no-secure
// Justification: cookie is localhost-only in dev; prod uses proxy TLS termination.
```

### 3. SCA — Trivy filesystem (`reusable-sca.yml`)

Scans lockfiles and on-disk modules. Configured for `HIGH,CRITICAL` with `ignore-unfixed: true` — no point failing a build on something you can't upgrade past yet.

**When it fails:** either `npm update <pkg>` to pick up a patched version, or add an entry to `.trivyignore` with a date + justification if the upgrade isn't available yet.

### 4. Secret scan — Gitleaks (`reusable-secret-scan.yml`)

Runs the default Gitleaks ruleset plus repo-specific allowlists in [`.gitleaks.toml`](../.gitleaks.toml). On `main` pushes, scans the full commit history (set `full_history: true` in the caller).

**When it fails:**
1. **Never just delete the offending line and re-push.** Git history keeps the secret.
2. Revoke the secret at the source (AWS, GitHub, Stripe, etc.).
3. Rewrite history (`git filter-repo`) if the commit hasn't left your laptop. If it has, treat the secret as burned.

### 5. IaC scan — Checkov (`reusable-iac-scan.yml`)

Covers Dockerfile + workflows by default; add `terraform,kubernetes` frameworks automatically for any matching files.

Specific rules skipped (documented in the workflow):
- `CKV_DOCKER_2` — healthcheck is handled by the orchestrator (ECS/K8s), not Docker.

**When it fails:** read the rule's Checkov docs — each one links to guidance. Most findings are one-line fixes.

### 6. Container — hadolint + Trivy image (`reusable-container-scan.yml`)

Two sub-jobs:
- **hadolint**: static Dockerfile lint, SARIF uploaded to Code Scanning.
- **Trivy image**: actually *builds* the image (buildx cached) and scans layers + packages.

**When it fails:** if the base image is the problem, rebase to a newer tag — Dependabot opens a PR for this weekly. If it's application deps inside the image, the SCA gate will have caught it first.

### 7. Policy — OPA/Conftest (`ci.yml → policy`)

Conftest runs the `policies/` directory against:
- `app/Dockerfile` — see [`policies/dockerfile.rego`](../policies/dockerfile.rego).
- `.github/workflows/*.yml` — see [`policies/github_actions.rego`](../policies/github_actions.rego).

Rules enforce org-wide invariants that no off-the-shelf scanner knows about:
- No `curl | bash` in RUN lines.
- No `USER root` as the final USER.
- Actions pinned by SHA (or published locally).
- No `permissions: write-all`.

**When it fails:** the policy message includes the exact violation. Either fix the code or edit the policy (with review) if the rule is wrong.

## The `required gates` summary job

`ci.yml` ends with a job named `required gates` that depends on every other job. Configure branch protection to require **this one job** — it inherits failures from everything upstream, and you don't have to re-tick boxes every time you add or rename a gate.

```text
Settings → Branches → main → Require status checks → "required gates"
```

## Tuning thresholds

All fail-on-severity values are inputs on the reusable workflows. To prototype a PR at lower strictness (without committing the change):

```yaml
sca:
  uses: ./.github/workflows/reusable-sca.yml
  with:
    severity: CRITICAL    # temporarily only fail on critical
```

Do this sparingly and tighten back before merge. The defaults exist for a reason.
