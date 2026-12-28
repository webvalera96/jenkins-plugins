# Tasks

## 1. Version ordering in the downloader

- [x] 1.1 Fix `ConvertTo-VersionTuple` in `scripts/download-plugins.ps1` to split on `.` and `-` (leading digit run per part) and `Compare-Version` to compare all components with zero-padding; verify `pwsh -NoProfile -File scripts/download-plugins.ps1 -SelfTest` passes with existing cases still green
- [x] 1.2 Add self-test regression cases: `4.5.14-150.v7a_b_9d17134a_5` < `4.5.14-269.vfa_2321039a_83`, `2.30.1.80-261.v00c0e2618ec3` < `2.30.1.82-277.v70ca_0b_877184`, `1.30` < `1.30.1`; verify `-SelfTest` passes

## 2. Optional minimums and post-resolution audit

- [x] 2.1 Implement the deferred optional-minimum pass in `Resolve-PluginSet` (record floors, apply when the plugin is present, re-enqueue to fixpoint); add self-test scenarios for optional-present→upgrade, optional-absent→skip, and cascade through required deps; verify `-SelfTest` passes
- [x] 2.2 Add the post-resolution audit (every required dep present ≥ minimum, every present-optional dep ≥ minimum, fail listing each pair before downloads) and self-test scenarios for audit fail/pass on the synthetic dataset; verify `-SelfTest` passes
- [x] 2.3 Run the downloader against the real cached dataset into `dist/plugins` and verify the manifest: 80 plugins with `apache-httpcomponents-client-4-api` 4.5.14-269, `bouncycastle-api` 2.30.1.82-277, `workflow-cps` 4150.v..., `workflow-api` 1384.v..., `matrix-project` 870.v..., `pipeline-model-api`/-`extensions` 2.2255.v..., audit clean (0 violations across all 80 × their declared minimums)

## 3. Release workflow hardening

- [x] 3.1 In `.github/workflows/release.yml` add `scripts/download-plugins.ps1` and `.github/workflows/release.yml` to `push.paths` and a `-SelfTest` step before resolution; verify the YAML parses (`python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/release.yml'))"`)
- [x] 3.2 Add the structural smoke check: after readiness, query `/pluginManager/api/json?tree=plugins[shortName,version]` and diff against `plugins-manifest.json` (every manifest plugin at the same version), and broaden the log grep (`MissingDependencyException`, `requires plugin`, `Skipping plugin`, `failed to load`, `SecurityException`, `NoClassDefFoundError`, `NoSuchMethodError`); verify the YAML parses
- [x] 3.3 Update the trigger note in the `plugins.txt` header comment and the maintainer section of `README.md` to mention the widened triggers; verify the text matches the workflow

## 4. Release the corrected bundle

- [x] 4.1 Commit and push to `main`; verify the pipeline runs on the widened trigger, self-test passes, smoke test passes (API diff green), and a new release is published with the corrected 80-plugin manifest (run #10: build/smoke-test/release all green; release `core-2.506-20261228` published with the boot-verified bundle; asset downloadable without authentication)
- [x] 4.2 Update README's "What's in the bundle" section to the new release tag and corrected versions; verify the table matches the new `plugins-manifest.json` (table verified 80/80 against the manifest extracted from the published release asset)
