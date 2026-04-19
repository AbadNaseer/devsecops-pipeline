# Threat model

What this pipeline defends against, where the boundaries are, and what a team adopting it still has to own themselves.

This is a **pipeline** threat model — it assumes the underlying application has its own security posture. A broken password-reset flow will pass every gate in this repo.

## Assets

| Asset | Value | Who has access |
|---|---|---|
| Source code | High | Every committer + anyone with the `contents: read` permission |
| Secrets (none committed) | Critical | GitHub Actions runtime only, scoped per-workflow |
| Built images | High | Anyone with `packages: read` on GHCR (default: public) |
| Cosign signing identity | Critical | GitHub's Fulcio instance via OIDC — no human holds the key |
| Production deploy role | Critical | Out of scope for this repo — owned by deploy target |

## Trust boundaries

```
┌────────────────┐    ┌──────────────────┐    ┌────────────────┐
│  Developer     │───▶│  GitHub repo     │───▶│  GHCR registry │
│  laptop        │ PR │  (+ Actions)     │ push │                │
└────────────────┘    └────────┬─────────┘    └───────┬────────┘
                               │                      │
                               │ verify signature     │
                               ▼                      │
                      ┌──────────────────┐            │
                      │  deploy system   │◀───────────┘
                      │  (ECS / K8s)     │
                      └──────────────────┘
```

Each arrow is an integrity checkpoint:

- **Laptop → Repo.** `pre-commit` catches secrets/syntax locally. PR scans are the real gate.
- **Repo → Registry.** `release.yml` runs inside GitHub-managed runners; signs and attests on push. No long-lived registry credentials in the repo.
- **Registry → Deploy.** Downstream verifies signature + provenance before pulling. Enforced via the snippet in [`supply-chain.md`](supply-chain.md).

## Adversaries and mitigations

### Malicious dependency

A new version of an npm package (or its transitive dep) ships a crypto miner.

- Trivy `fs` scans lockfiles for known-vulnerable versions (**PR-time**).
- Trivy `image` catches it again after the build (**PR-time**).
- Dependabot opens a PR for any CVE'd dep (**continuous**).
- OpenSSF Scorecard flags a repo depending on low-reputation packages (**weekly**).

**Residual risk:** zero-day in a new dep not yet in any vuln DB. Mitigation: SBOM attestation lets you retroactively search deployed images once the CVE is published.

### Credential leaked in commit

Developer pastes an AWS key into a test file.

- Gitleaks blocks the commit locally (`pre-commit`).
- Gitleaks re-scans the PR (**PR-time**).
- On `main`, a scheduled full-history Gitleaks scan catches anything that slipped through.

**Residual risk:** a secret in a private fork before it's ever pushed. No pipeline can see that — training + secret-manager-first culture has to catch it.

### Compromised PR

An attacker opens a PR that tries to exfiltrate secrets or modify CI.

- Forked-PR tokens are read-only by default; GitHub doesn't expose secrets to forked PRs unless you explicitly opt in via `pull_request_target` — which [`github_actions.rego`](../policies/github_actions.rego) bans without justification.
- CODEOWNERS require explicit approval for `.github/workflows/` changes.
- SAST on the PR surfaces suspicious code paths before merge.

**Residual risk:** a trusted maintainer going rogue. That's a people problem, not a pipeline problem.

### Base image with unpatched CVE

`node:20.15.1-bookworm-slim` ships without a fix for a Debian CVE that lands the week you build.

- Trivy `image` flags HIGH/CRITICAL at PR time — you don't merge with the vuln.
- Weekly `trivy-rescan` of the latest-published image catches CVEs disclosed after release.
- Dependabot opens a PR when a newer base tag is available.

**Residual risk:** no upstream fix yet. Mitigation: `.trivyignore` with owner + date + review interval.

### Registry-side tampering

Attacker with GHCR write access replaces the image under an existing tag.

- Cosign signature no longer verifies (bound to the original digest).
- GitHub attestation no longer matches.
- Deploy gate (verification snippet in [`supply-chain.md`](supply-chain.md)) refuses to pull.

**Residual risk:** attacker also gets OIDC signing capability for this repo. Mitigation: protect the repo's Actions secrets + restrict environment deployments with required reviewers.

## What is explicitly out of scope

- **Runtime security.** This pipeline signs the thing you deploy; it does not protect the running container. Use AppArmor/SELinux, seccomp profiles, a service mesh, and runtime threat detection (Falco/GuardDuty).
- **Authn/authz correctness of the app itself.** Your login, session, and RBAC logic must be tested separately. The demo app in `app/` is illustrative, not battle-tested.
- **Infrastructure runtime state.** If you run this on a cluster with weak RBAC, no pipeline can help. Pair with [AWS Terraform Reference](https://github.com/AbadNaseer/aws-terraform-reference) or equivalent for the cluster side.
- **Human process.** Disclosure policy, incident response, on-call rotation — those live in `SECURITY.md` + team playbooks, not YAML.

## Review cadence

- **Quarterly:** review `.trivyignore` and `.gitleaks.toml` allowlists. Delete anything without a current justification.
- **Quarterly:** re-run the threat model; add rows for new adversaries or new assets.
- **Per release:** re-read `SECURITY.md` disclosure SLA — is the team still meeting it?
