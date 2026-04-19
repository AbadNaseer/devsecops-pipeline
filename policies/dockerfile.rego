package main

# Conftest policy over Dockerfiles. Each `deny` is a hard failure.
#
# Run locally:
#   conftest test --policy policies/ app/Dockerfile

# ---- Hard rules ---------------------------------------------------------------

# Last USER must not be root. Distroless `nonroot` is fine.
deny[msg] {
  input[i].Cmd == "user"
  val := lower(input[i].Value[0])
  val == "root"
  msg := "Dockerfile must not end with USER root"
}

# No FROM without a tag; no :latest.
deny[msg] {
  input[i].Cmd == "from"
  ref := input[i].Value[0]
  not contains(ref, ":")
  msg := sprintf("FROM %q must be pinned by tag (or digest)", [ref])
}

deny[msg] {
  input[i].Cmd == "from"
  ref := input[i].Value[0]
  endswith(ref, ":latest")
  msg := sprintf("FROM %q must not use :latest", [ref])
}

# Never `curl | bash` in builds — unaudited remote code execution.
deny[msg] {
  input[i].Cmd == "run"
  val := concat(" ", input[i].Value)
  regex.match(`curl[^|]*\|\s*(bash|sh)`, val)
  msg := sprintf("RUN line %d pipes curl into a shell — fetch + verify + execute instead", [i])
}

deny[msg] {
  input[i].Cmd == "run"
  val := concat(" ", input[i].Value)
  regex.match(`wget[^|]*\|\s*(bash|sh)`, val)
  msg := sprintf("RUN line %d pipes wget into a shell — fetch + verify + execute instead", [i])
}

# Secrets must not land in the image as ARG/ENV.
deny[msg] {
  input[i].Cmd == "env"
  key := lower(input[i].Value[0])
  forbidden := {"password", "secret", "token", "api_key", "access_key", "private_key"}
  some f
  forbidden[f]
  contains(key, f)
  msg := sprintf("ENV %q looks like a secret — use build-time mount or runtime secret manager", [input[i].Value[0]])
}

# ---- Warnings (enforced via hadolint separately) ------------------------------

warn[msg] {
  input[i].Cmd == "run"
  val := concat(" ", input[i].Value)
  contains(val, "apt-get install")
  not contains(val, "--no-install-recommends")
  msg := "apt-get install should use --no-install-recommends to minimize image surface"
}
