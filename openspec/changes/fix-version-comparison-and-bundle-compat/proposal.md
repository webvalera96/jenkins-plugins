# Proposal

## Why

Release `core-2.506-20261224-1646` shipped a bundle Jenkins refuses to load: the resolver's version comparison treats `4.5.14-150` and `4.5.14-269` as equal (hyphenated suffix dropped by the tuple parser) and `2.30.1.80-261` and `2.30.1.82-277` as equal (only the first three numeric components are compared). Required dependency minimums were therefore "satisfied" by stale artifacts, Jenkins refused to load `credentials`, `git-client`, and `kubernetes-credentials`, and a dependency cascade disabled `authentication-tokens`, `pipeline-input-step`, and the rest of the pipeline/SCM graph. Separately, optional-dependency version minimums (kubernetes→workflow-cps, ansicolor→workflow-api, git→matrix-project, kubernetes→pipeline-model-extensions) are violated whenever the optional plugin is already in the bundle, which Jenkins flags as compatibility problems. The smoke test's log grep matched none of Jenkins' actual failure messages, so a broken bundle passed CI and was published.

## What Changes

- Fix `ConvertTo-VersionTuple` in `scripts/download-plugins.ps1` to treat `-` as a version separator (`4.5.14-150.v...` → components `4,5,14,150`), so hyphenated Jenkins API-plugin versions compare correctly.
- Fix `Compare-Version` to compare all parsed components instead of only the first three, padding the shorter side with zeros.
- Enforce optional-dependency version minimums when the optional plugin is already in the resolved set (same upgrade path as required dependencies); optional plugins absent from the set remain excluded (existing policy unchanged).
- Add a post-resolution audit to the downloader: after `Resolve-PluginSet`, verify every selected plugin against the dataset — each required dependency present and at/above its minimum, each optional dependency that is present at/above its minimum — and fail the run naming every violation, before any download begins.
- Extend the downloader self-test (`-SelfTest`) with regression cases for both comparison defects and an end-to-end stale-pin scenario on a synthetic dataset.
- Harden the release workflow smoke test: replace the blind log grep with a structural check that reads the running Jenkins' loaded plugin set (`/pluginManager/api/json`) and diffs it against `plugins-manifest.json`; keep a broadened log grep (SecurityException, NoSuchMethodError, NoClassDefFoundError, Skipping plugin, requires plugin, failed to load) as a backstop.
- Add `scripts/download-plugins.ps1` and `.github/workflows/release.yml` to the workflow's push trigger paths and run the downloader self-test as a build step, so resolver fixes rebuild the bundle automatically.
- Result: the corrected bundle upgrades 10 plugins, all upward, with the same 80-plugin set — `apache-httpcomponents-client-4-api` 4.5.14-150 → 4.5.14-269, `bouncycastle-api` 2.30.1.80-261 → 2.30.1.82-277, `workflow-cps` 4002 → 4150, `workflow-api` 1373 → 1384, `matrix-project` 849 → 870, `pipeline-model-api`/`pipeline-model-extensions` 2.2218 → 2.2255, plus `bootstrap5-api`, `joda-time-api`, and `workflow-job` picking up previously mis-compared minimums (all verified core-2.506-compatible in the 2026-12-24 dataset; the audit over the resolved set reports zero violations).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `plugin-downloader`: version comparison rules (hyphen separators, all components), optional-dependency minimum enforcement when the optional plugin is selected, and the new post-resolution audit gate.
- `plugin-release-pipeline`: smoke test must structurally verify the loaded plugin set against the manifest (not just grep logs), and workflow triggers must include the resolver script and workflow file.

## Impact

- `scripts/download-plugins.ps1` — version helpers (`ConvertTo-VersionTuple`, `Compare-Version`), `Resolve-PluginSet` (optional-dependency edges), new audit function, self-test cases.
- `.github/workflows/release.yml` — trigger paths, new self-test step, smoke-test verification step.
- No change to `plugins.txt` format or to bundle consumers; the same 80-plugin set ships with corrected versions.
- Existing published release `core-2.506-20261224-1646` remains broken; consumers must move to the next release produced by this fix.
