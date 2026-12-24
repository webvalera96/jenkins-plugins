# Design

## Context

Fresh, empty repo `webvalera96/jenkins-plugins` (public). Target image `jenkins/jenkins:2.506-alpine-jdk21` (weekly core 2.506, April 2025, amd64). Consumers: the maintainer editing `plugins.txt` anywhere, and air-gapped machines that can only download from github.com. Proven groundwork from the retired sibling repo: the update-center dataset `https://updates.jenkins.io/current/plugin-versions.json` (~25 MB, daily) carries per-version `requiredCore`, `dependencies[]` (with `optional` flags), `url`, and Base64 `sha256`; today's "latest" plugin versions require core ≫ 2.506, so resolution must pin numerically. GitHub-hosted ubuntu runners ship PowerShell (`pwsh`) and Docker preinstalled.

## Goals / Non-Goals

**Goals:**

- One-command consumption for the air gap: download one release asset, copy, restart
- Every published bundle traceable to a `plugins.txt` commit and boot-verified against the real image
- Same resolver script serves CI (pwsh/Linux) and any Windows PC (5.1+) for local, offline-adjacent use

**Non-Goals:**

- Publishing "all plugins" of the update center; only the curated set is built
- Supporting multiple Jenkins cores in one pipeline (re-run with a different `-JenkinsVersion` later if ever needed)
- Signing the bundle or proxied release downloads (public repo, plain HTTPS)
- Automating the air-gap install itself (manual copy per INSTALL.md)

## Decisions

**D1 — Single repo.** `plugins.txt`, resolver, workflow, and releases all live in `jenkins-plugins`. One history, no cross-repo token; the retired `jenkins-airgap-plugin-download` repo stays untouched. Alternative (builder/distribution split) rejected: extra moving parts for no benefit at this scale.

**D2 — One PowerShell script for both worlds.** GitHub ubuntu runners have `pwsh` preinstalled, and Windows ships `powershell.exe` 5.1 — a PS 5.1-compatible script (TLS 1.2 setup, `-UseBasicParsing`, no PS7-only syntax, hashtable/`Queue`-based resolution) runs unchanged in CI and on any Windows machine. Alternative (bash/python in CI, separate Windows tool) rejected: two resolvers to keep in sync. CI notes: the runner's TLS/proxy situation is simpler; the script's TLS 1.2 line is a no-op there.

**D3 — Resolution algorithm (proven, carried over).** Parse `requiredCore`/versions into `(major, minor, patch)` tuples (missing segment 0, dotted-numeric prefix fallback; never string-compare). Unpinned plugin → newest version with `requiredCore ≤ target`. Pinned → exact, hard error if incompatible. Dependency → declared version when core-compatible, else newest compatible ≥ declared. Optional deps skipped; dedupe by short name keeping the highest resolved version, re-resolving deps when an upgrade wins. Dataset cached under `cache/`, `-RefreshUCData` forces re-download.

**D4 — Workflow shape.** One workflow file, two triggers: `push` with `paths: ['plugins.txt']` and `workflow_dispatch` (with a `jenkinsVersion` input, default 2.506). Jobs: (1) `build` — checkout, run the resolver (`-OutputDirectory dist/plugins`), write INSTALL.md into the bundle dir, zip to the asset name; upload as a workflow artifact; (2) `smoke-test` — needs build; docker run `jenkins/jenkins:<core>-alpine-jdk21` with the bundle mounted at `/var/jenkins_home/plugins`, wait for readiness, fail on plugin errors; (3) `release` — needs smoke-test; create tag + release with the built-in `GITHUB_TOKEN` (`permissions: contents: write`), asset + notes (commit sha, plugin count). Tag: `core-<core>-YYYYMMDD`, suffixed `-HHMM` when the date tag exists.

**D5 — Smoke test method.** Run the real image: `docker run -d -v <bundle>:/var/jenkins_home/plugins -e JAVA_OPTS=-Djenkins.install.runSetupAdmin=false jenkins/jenkins:2.506-alpine-jdk21`, poll `http://localhost:8080/login` (or the log marker "Jenkins is fully up and running") with a timeout, then scan `docker logs` for `MissingDependencyException`/`NoSuchMethodError`-style plugin failures; fail the job on either. A red smoke test blocks `release`. This automates the acceptance check that was manual last time.

**D6 — Bundle contents.** The zip holds `plugins/*.jpi`, `plugins-manifest.json`, and `INSTALL.md` (asset → `/var/jenkins_home/plugins`, restart, verify log). The manifest is provenance, not consumed by Jenkins.

## Risks / Trade-offs

- [Runner egress to updates.jenkins.io blocked/degraded] → retries exist in the script; mirror selection is updates.jenkins.io's redirect logic; a failed build fails visibly and can be re-run via dispatch.
- [Docker Hub pull rate limits on shared runners] → single image pull per run; anonymous limits are adequate for a low-frequency pipeline.
- [Image tag drifts (base layers updated)] → acceptable: we gate on booting the same tag consumers use; pinning a digest would freeze a different reality than the consumer's.
- [Dataset regenerated daily → same list can resolve slightly newer plugin versions on a later build] → intended: each release notes its build commit; tag pins the bundle forever.
- [PS 5.1 quirks (JSON parse slowness)] → CI uses pwsh (fast); Windows local users get the documented one-minute parse.

## Migration Plan

Greenfield repo. First push establishes `main`; the first successful workflow run produces the first release. The retired sibling repo needs no migration.

## Open Questions

None blocking.
