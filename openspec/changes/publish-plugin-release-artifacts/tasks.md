# Tasks

## 1. Repo scaffold

- [x] 1.1 Create `.gitignore` (`cache/`, `dist/`, generated bundles). Verify: `git status` stays clean after a local build.
- [x] 1.2 Create starter `plugins.txt` (10 commented fresh-install plugins: `workflow-aggregator`, `git`, `credentials-binding`, `timestamper`, `ws-cleanup`, `ansicolor`, `role-strategy`, `ldap`, `mailer`, `dashboard-view`). Verify: script parses it and resolves the full set with zero errors.
- [x] 1.3 Create `scripts/download-plugins.ps1` implementing the spec: list parsing, numeric core-pinned resolution, declared-dep rule, sha256 verification, manifest, dataset caching, `-SelfTest`; runs under pwsh 7 (Linux/macOS) and Windows PowerShell 5.1. Verify: `-SelfTest` passes on this machine; a real run resolves the starter list.
- [x] 1.4 Create `README.md`: maintainer flow (edit list → push → release), consumer flow (download asset → install), parameters, plugins.txt format, updates.jenkins.io-not-GitHub note, local Windows usage appendix. Verify: documented commands run as written.

## 2. CI workflow

- [x] 2.1 Create `.github/workflows/release.yml` with `push` (paths: `plugins.txt`) + `workflow_dispatch` (`jenkinsVersion` input, default 2.506). Verify: workflow YAML lint / actionlint or careful review; triggers visible in the Actions tab after push.
- [ ] 2.2 Implement the `build` job: checkout, pwsh run of the resolver (`-JenkinsVersion` from input, `-OutputDirectory dist/plugins`), INSTALL.md into the bundle dir, zip to `jenkins-<core>-alpine-jdk21-amd64-plugins.zip`, upload artifact. Verify: job greens on a pushed commit touching `plugins.txt`; artifact contains the full set + manifest + INSTALL.md.
- [ ] 2.3 Implement the `smoke-test` job: download the workflow artifact, `docker run -d` the `jenkins/jenkins:<core>-alpine-jdk21` image with the bundle mounted at `/var/jenkins_home/plugins`, poll for readiness, scan logs for plugin/dependency failures, fail on either. Verify: job greens on the healthy bundle; deliberately broken bundle (test branch) makes it fail without publishing.
- [ ] 2.4 Implement the `release` job (needs smoke-test, `permissions: contents: write`): tag `core-<core>-YYYYMMDD` (+`-HHMM` on collision), create the release with the bundle asset and notes naming the commit sha and plugin count. Verify: run produces a release whose asset downloads unauthenticated and whose notes name the commit.

## 3. Integration

- [ ] 3.1 End-to-end: push `main` with all files; dispatch the workflow manually; wait for build → smoke-test → release; download the asset from a clean location and verify its contents against `plugins-manifest.json`. Verify: full pipeline greens; asset unauthenticated-downloadable; zip contents match the manifest.
- [ ] 3.2 Windows-side check (user): open the release page on the corporate PC, download the asset, and confirm the zip opens there. Verify: asset usable from the consumer machine.
