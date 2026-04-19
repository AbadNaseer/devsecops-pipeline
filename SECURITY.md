# Security policy

## Reporting a vulnerability

If you find a security issue in this repository or in an image built from it,
please report it privately:

- **Email:** abad.naseerfast@gmail.com
- Alternatively, open a **GitHub Security Advisory**:
  https://github.com/AbadNaseer/devsecops-pipeline/security/advisories/new

Please include:

1. A description of the issue and the impact you observed.
2. Steps to reproduce (exact commands / HTTP requests are ideal).
3. The commit SHA or image digest you tested against.
4. Any logs, screenshots, or proof-of-concept that help triage.

**Do not open a public GitHub issue** for suspected vulnerabilities. Public
disclosure before a fix is shipped puts other users at risk.

## What to expect

| Stage | Target | Notes |
|---|---|---|
| Acknowledgement | within 72 hours | I'll confirm receipt and assign a tracking ID. |
| Triage | within 7 days | I'll tell you whether we can reproduce and the rough severity. |
| Fix | depends on severity | Critical → days. High → 1–2 weeks. Medium/Low → next regular release. |
| Disclosure | coordinated | A CVE is requested for Medium+ issues; you'll be credited unless you ask otherwise. |

## Supported versions

The `main` branch and the most recent published release are supported.
Older releases are not patched — pin to a recent semver tag.

## What this repository does to reduce risk

- Every PR runs SAST (Semgrep), SCA (Trivy fs), secret scan (Gitleaks),
  Dockerfile lint (hadolint), container scan (Trivy image), and IaC scan
  (Checkov). See [`docs/pipeline.md`](docs/pipeline.md).
- Release images are signed with [cosign keyless OIDC] and carry a
  [SLSA build provenance] attestation plus SPDX + CycloneDX SBOMs.
- Branch protection requires all security gates to pass before merge.
- Actions are pinned; `pull_request_target` is forbidden in policy.
- Dependency updates are automated via Dependabot and reviewed weekly.

Verification commands for published images are documented in
[`docs/supply-chain.md`](docs/supply-chain.md).

[cosign keyless OIDC]: https://docs.sigstore.dev/cosign/signing/overview/
[SLSA build provenance]: https://slsa.dev/spec/v1.0/provenance
