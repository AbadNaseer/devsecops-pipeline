# devsecops-pipeline

A complete, opinionated DevSecOps pipeline for a containerized service — shift-left scanning on every PR, signed releases with SBOM + SLSA provenance, weekly deep scans, and policy-as-code. Drop it on a repo and ship.

Built around a tiny Node/TypeScript demo service so every gate has a real target to fire on.

```
     ┌──────────── pre-commit ─────────────┐
     │  gitleaks · hadolint · actionlint   │
     └──────────────────┬──────────────────┘
                        │
                        ▼
     ┌───────────────── PR gates (ci.yml) ─────────────────┐
     │  app: lint · test · build                            │
     │  SAST: Semgrep          → Code Scanning             │
     │  SCA:  Trivy fs         → Code Scanning             │
     │  secrets: Gitleaks      → PR comment                │
     │  IaC: Checkov           → Code Scanning             │
     │  container: hadolint + Trivy image → Code Scanning  │
     │  policy: Conftest (OPA)                              │
     └───────────────────────┬─────────────────────────────┘
                             │  all gates required
                             ▼
                         ┌─────────┐
                         │  merge  │
                         └────┬────┘
                              │
                              ▼
     ┌──────────── release.yml (tag v*) ────────────┐
     │  build + push multi-arch image (GHCR)        │
     │  SBOM (Syft SPDX + CycloneDX)                │
     │  cosign sign — keyless OIDC                  │
     │  cosign attest SBOM                          │
     │  SLSA build provenance attestation           │
     │  GitHub Release with SBOM attached           │
     └──────────────────────────────────────────────┘

  Weekly:  CodeQL · OpenSSF Scorecard · Trivy rescan of latest image
  Always:  Dependabot PRs for npm, docker, gh-actions
```

## Why this exists

Most teams describe their "DevSecOps pipeline" as *a security scanner in CI*. That's the start, not the finish. A real pipeline:

1. **Fails fast, locally.** Developers hit the same gates on their laptop (`pre-commit`, `make all`) before pushing.
2. **Covers every angle.** Source, deps, secrets, IaC, container, and policy — each with its own tool and SARIF trail.
3. **Publishes provenance.** Downstream consumers can verify who built which image and what went into it.
4. **Keeps watching.** Weekly CodeQL + image rescans — new CVEs keep showing up after you ship.

This repo is that, end-to-end, in under a thousand lines of YAML.

## Scan gates

| Gate | Tool | Runs | Fails on |
|---|---|---|---|
| Unit tests | vitest | PR + main | test failure, <80% coverage |
| Lint | ESLint | PR | any error |
| SAST | Semgrep (`p/ci p/security-audit p/owasp-top-ten`) | PR + main | severity ≥ ERROR |
| SCA | Trivy `fs` | PR + main | HIGH / CRITICAL fixable |
| Secrets | Gitleaks | PR + main | any finding |
| IaC | Checkov (`dockerfile,github_actions,terraform,k8s`) | PR + main | any non-skipped rule |
| Dockerfile lint | hadolint | PR + main | warning threshold |
| Container | Trivy image | PR + main | HIGH / CRITICAL fixable |
| Policy | OPA/Conftest (`policies/`) | PR + main | any `deny` |
| CodeQL | CodeQL | weekly | security-extended query pack |
| Supply-chain posture | OpenSSF Scorecard | weekly | any regression |

All SARIF output routes to the GitHub **Security → Code scanning** tab.

## Supply chain

Release images ship with **signatures + provenance + SBOMs** wired in one run. See [`docs/supply-chain.md`](docs/supply-chain.md) for verification commands — `cosign verify`, `gh attestation verify`, SBOM inspection.

Why keyless OIDC? No long-lived cosign keys to rotate or leak. The GitHub Actions OIDC token is the proof-of-identity; Fulcio issues an ephemeral cert bound to the workflow run.

## Quick start

```bash
# 1. Bootstrap
git clone https://github.com/AbadNaseer/devsecops-pipeline.git
cd devsecops-pipeline
make install                # app deps + pre-commit hooks

# 2. Run every gate locally (same as CI)
make all

# 3. Run the demo app
make docker
docker run --rm -p 3000:3000 ghcr.io/abadnaseer/devsecops-pipeline:local
curl localhost:3000/healthz
```

## Adapting to your repo

1. Replace `app/` with your service (or point workflows at a different path via the reusable-workflow inputs).
2. Update `SECURITY.md` contact address.
3. Set up branch protection on `main` requiring the `required gates` check from `ci.yml`.
4. Grant the repo `packages: write` (for GHCR) — already wired in `release.yml`.
5. For signed releases: no setup required, cosign keyless OIDC works out of the box.

## Repo layout

```
devsecops-pipeline/
├── app/                           # demo Node/TS API — real scan target
│   ├── src/                       # Express app + Zod config + Pino logger
│   ├── test/
│   └── Dockerfile                 # distroless, nonroot, multi-stage
├── .github/
│   ├── workflows/
│   │   ├── ci.yml                 # PR pipeline (calls reusable-*)
│   │   ├── release.yml            # tag → sign + SBOM + provenance
│   │   ├── security-deep-scan.yml # weekly CodeQL + Scorecard
│   │   └── reusable-*.yml         # one concern per reusable workflow
│   ├── dependabot.yml
│   └── CODEOWNERS
├── policies/                      # OPA/Rego (Conftest)
│   ├── dockerfile.rego
│   └── github_actions.rego
├── docs/
│   ├── pipeline.md                # each gate, what it catches, how to fix
│   ├── supply-chain.md            # verify signatures + SBOM + provenance
│   └── threat-model.md            # what we protect against, what we don't
├── .gitleaks.toml
├── .hadolint.yaml
├── .pre-commit-config.yaml
├── Makefile                       # local parity with CI
└── SECURITY.md
```

## Further reading

- [docs/pipeline.md](docs/pipeline.md) — gate-by-gate walkthrough
- [docs/supply-chain.md](docs/supply-chain.md) — verify signatures, SBOMs, provenance
- [docs/threat-model.md](docs/threat-model.md) — what this pipeline protects against

## License

MIT — see [LICENSE](LICENSE).

## Author

Built by **[Abad Naseer](https://github.com/AbadNaseer)** — DevOps & Cloud Engineer, founder of [FalcoFlow](https://falcoflow.com).
