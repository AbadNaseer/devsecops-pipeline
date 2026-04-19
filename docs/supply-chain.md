# Supply chain — verify a release

Every release produces four artifacts tied to the image digest:

1. The image itself (pushed to GHCR, multi-arch).
2. A **cosign keyless signature** — proves it was built by this workflow.
3. An **SBOM attestation** (SPDX) — lists every component in the image.
4. A **SLSA build provenance attestation** — records how it was built.

Consumers can verify any or all of these before deploying.

## Prerequisites

```bash
# Install tools
brew install cosign syft           # or equivalent for your OS
gh auth login                      # optional, for gh attestation
```

## Verify the signature (keyless OIDC)

Because we sign with the workflow's OIDC identity, verification requires naming
the expected identity and issuer:

```bash
IMAGE=ghcr.io/abadnaseer/devsecops-pipeline:v0.1.0
REPO=AbadNaseer/devsecops-pipeline

cosign verify \
  --certificate-identity-regexp "https://github.com/${REPO}/.github/workflows/release.yml@refs/tags/v.*" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
  "$IMAGE"
```

Success output includes `Verified OK` and the Fulcio-issued certificate chain.
Any mismatch (different repo, different workflow, unsigned image) fails the
command with a non-zero exit code — perfect for a deploy gate.

## Verify the SBOM attestation

```bash
cosign verify-attestation \
  --type spdxjson \
  --certificate-identity-regexp "https://github.com/${REPO}/.github/workflows/release.yml@refs/tags/v.*" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
  "$IMAGE" \
| jq -r '.payload' | base64 -d | jq '.predicate' > sbom.spdx.json

# Inspect the SBOM
jq '.packages[].name' sbom.spdx.json | sort -u | head
```

For a CycloneDX-formatted SBOM, the same artifact is also attached to the
corresponding GitHub Release (`sbom.cdx.json`).

## Verify SLSA build provenance

The `release.yml` pipeline uses GitHub's native attestation API, so you can
verify with either `cosign` or `gh attestation`:

```bash
gh attestation verify \
  --repo "$REPO" \
  oci://$IMAGE
```

The output confirms: the repo, the workflow file, the ref, the commit SHA, and
the runner OS. If someone forks the repo and tries to publish an identically
tagged image under the same registry path, this check fails.

## One-liner: enforce in a deploy workflow

```yaml
- name: verify image before deploy
  run: |
    cosign verify \
      --certificate-identity-regexp "https://github.com/${{ github.repository }}/.github/workflows/release.yml@refs/tags/v.*" \
      --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
      ${{ env.IMAGE }}

    gh attestation verify --repo ${{ github.repository }} oci://${{ env.IMAGE }}
  env:
    GH_TOKEN: ${{ github.token }}
```

Put this before any `kubectl apply` / `ecs update-service` step, and an
unsigned or unprovenanced image will never reach production — even if an
attacker gets write access to the registry.

## What this protects against

- **Registry compromise.** Attacker pushes a malicious image under an existing
  tag. Without a matching signature and provenance, the deploy gate rejects it.
- **Build system compromise.** Provenance records the exact workflow, runner,
  and commit. A build that didn't come from `main` at a signed tag is visible.
- **Dependency substitution.** SBOM lists every component; diffing SBOMs across
  releases surfaces unexpected new dependencies.

## What it does NOT protect against

- A compromised source commit that reaches `main` before release. That's a
  pre-release problem — catch it with code review, branch protection, and the
  PR-time scans.
- A malicious maintainer with push rights signing a bad image on purpose. The
  signature is as trustworthy as the maintainer.
- Runtime exploitation. Nothing in the supply chain prevents a live container
  from being attacked — that's a runtime-security problem (AppArmor, seccomp,
  service mesh, etc.).
