# Design

## Context

`scripts/download-plugins.ps1` resolves `plugins.txt` against the update-center dataset with a FIFO queue: a dependency's declared version is taken as-is when core-compatible, and a later, higher minimum upgrades an existing selection ("upgrade wins"). Two defects break the ordering this relies on:

- `ConvertTo-VersionTuple` parses each dot-separated segment with `^(\d+)`, so a hyphenated suffix inside a segment is dropped: `4.5.14-150.v...` and `4.5.14-269.v...` both become `(4,5,14)`.
- `Compare-Version` loops `for ($i = 0; $i -lt 3; $i++)`, so components beyond the third are ignored: `(2,30,1,80)` vs `(2,30,1,82)` compare equal.

Consequences reproduced by simulating the resolver against the cached 2026-12-24 dataset (exactly the released 80-plugin set): stale `apache-httpcomponents-client-4-api` 4.5.14-150 (required ≥ 4.5.14-269 by git-client, kubernetes-credentials) and stale `bouncycastle-api` 2.30.1.80-261 (required ≥ 2.30.1.82-277 by credentials), plus four optional-minimum violations (kubernetes→workflow-cps/pipeline-model-extensions, ansicolor→workflow-api, git→matrix-project). All six stale pins are satisfiable under core 2.506; exact dataset versions are in proposal.md.

The CI smoke test grepped for message fragments Jenkins does not emit, so none of this blocked the release. All findings and the failing scenario are in proposal.md; behavior contracts are in the spec deltas.

## Goals / Non-Goals

**Goals:**

- Version ordering that is correct for every version shape present in the update-center dataset (dotted, hyphenated, `vXXX` tails).
- Optional-dependency minimums enforced when the optional plugin is already in the resolved set.
- Fail-fast audit of the resolved set before any download, on every run (CI and local).
- Smoke test that structurally proves the bundle loaded (API diff against the manifest), not just that Jenkins answered HTTP.
- Triggers that rebuild the bundle when the resolver or workflow changes.

**Non-Goals:**

- Adding optional dependencies that are absent from the set (existing policy unchanged; e.g. docker-commons, token-macro stay out).
- Detecting runtime incompatibilities not expressed in dataset metadata as build-time failures — the structural smoke gate is the net for those.
- Redesigning the declared-as-is dependency policy (D3 in the previous change): declared versions still pin when no higher minimum arrives.
- Retiring or mutating the already-published broken release; consumers move forward to the next release.

## Decisions

**D1 — Version parsing and comparison.** Parse a version by splitting on both `.` and `-`, taking each part's leading digit run, and stopping at the first non-numeric part; compare all components pairwise with zero-padding of the shorter side. Rationale: this covers the dataset's three shapes (dotted `1.30`, hyphenated `4.5.14-269.v...`, Jenkins date `4002.v80ca...`) with a comparator simple enough to self-test exhaustively. Alternatives rejected: a Maven-style qualifier-aware comparator (over-engineered for this dataset); keeping 3-component comparison and special-casing hyphens (re-introduces the same class of bug at a different boundary).

**D2 — Optional minimums via a deferred pass to fixpoint.** At enqueue time the resolver cannot know whether an optional dependency will end up in the set, and edges may arrive before the plugin is selected by a required path. So: optional edges are recorded as per-plugin floors (`optionalMin[name] = max(minimums seen)`) and the plugin is not added to the set by an optional edge alone. Whenever the plugin is selected or upgraded by any path, its recorded floor is applied exactly like a required minimum (declared version as-is if compatible, else newest core-compatible ≥ floor). After the main queue drains, any unapplied floors for plugins now present in the set are re-enqueued; because upgrades are monotonic and bounded by the newest core-compatible version, repeating to fixpoint terminates. Cascades (workflow-cps 4002→4303 pulls newer workflow-api minimums) flow through the existing upgrade machinery.

Alternatives rejected: treating all optional deps as required (changes bundle scope: would add docker-commons, google-oauth-plugin, token-macro, trilead-api, ...); audit-only without auto-upgrade (would force a manual `name:version` pin in plugins.txt every time the update center moves).

**D3 — Audit lives in the downloader, before downloads.** After `Resolve-PluginSet`, verify against the dataset: every selected plugin's required deps present and ≥ minimum; every present-optional dep ≥ minimum; using the same fixed comparator. On violation, print one line per violating pair (plugin, dep, required minimum, selected version) and exit non-zero without downloading or writing the manifest. Rationale: local Windows users get the same gate; a separate CI-only step would duplicate the logic. An unsatisfiable optional minimum (newest core-compatible < minimum) is a build failure — the human resolves it by pinning the requesting plugin lower (`name:version` in plugins.txt), which is exactly the escape hatch the format already provides.

Self-test additions (`-SelfTest`, offline, synthetic dataset): the two regression pairs from the proposal, zero-padding (`1.30` < `1.30.1`), the stale-pin resolution scenario (declared-as-is pin then a higher minimum from another plugin must upgrade), optional-present→upgrade, optional-absent→skip, and audit failure/pass scenarios.

**D4 — Structural smoke gate.** After Jenkins readiness, query `GET /pluginManager/api/json?tree=plugins[shortName,version]` on the booted container and diff against `plugins-manifest.json`: every manifest plugin must be present at the same version; any absent or mismatched plugin fails the job. Anonymous access works on a fresh `JENKINS_HOME` with `-Djenkins.install.runSetupAdmin=false` (security unconfigured). The log scan stays as a backstop, broadened to signatures Jenkins actually emits or that indicate runtime breaks: `MissingDependencyException`, `requires plugin`, `Skipping plugin`, `failed to load`, `SecurityException`, `NoClassDefFoundError`, `NoSuchMethodError`. Rationale: the API diff is message-format-independent (catches every load refusal regardless of wording); the log backstop catches failures that leave the plugin "loaded" but broken. Alternatives rejected: scraping `/pluginManager/failure` HTML (brittle); log-only (the current incident passed a log grep).

**D5 — Triggers and self-test in CI.** Push paths become `plugins.txt`, `scripts/download-plugins.ps1`, `.github/workflows/release.yml`; the build job runs `pwsh -NoProfile -File scripts/download-plugins.ps1 -SelfTest` before resolution. Rationale: a resolver fix must rebuild the bundle (this very fix ships that way), and the self-test is the cheap offline regression net for the comparator.

## Risks / Trade-offs

- [Optional enforcement bumps more versions than the strict minimum (actual 2026-12-24 outcome: 10 plugins move, e.g. workflow-cps 4002→4150, workflow-api 1373→1384, matrix-project 849→870, pipeline-model-api/-extensions 2.2218→2.2255 — floors land on their declared version via D3 as-is semantics)] → Boot-verified smoke test on the real image plus the audit validate the final set; the manifest records exact versions for provenance.
- [Comparator change reorders hyphenated families globally (e.g. `4.5.14-268` vs `-269`)] → Self-test cases pin the ordering; the audit re-checks the full selected set against declared minimums before download.
- [Jenkins REST API field availability differs across core versions] → The check relies only on the stable `plugins[shortName,version]` projection, verified against the 2.506 image in CI; the broadened log scan is the second net.
- [Fixpoint loop could oscillate between mutually-conflicting upgrades] → Upgrades only increase versions and are capped by core compatibility; each plugin re-enqueues its deps at most once per version; audit is the final judge.
- [The broken published release remains downloadable] → Accepted: next release supersedes it; README's bundle section is updated to the new tag per existing convention.

## Migration Plan

Merge the fix on `main` → the widened push trigger starts the pipeline → build (self-test + fixed resolver) → hardened smoke test → new release tag → update README's "What's in the bundle" to the new release. Rollback: revert the commit; the previous release asset remains untouched on GitHub.

## Open Questions

None — all six corrective versions were verified core-2.506-compatible against the 2026-12-24 dataset, and the resolver simulation reproduces both the broken and the expected outcome deterministically.
