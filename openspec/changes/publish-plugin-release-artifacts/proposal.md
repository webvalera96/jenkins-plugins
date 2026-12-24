# Proposal

## Why

The air-gapped consumer of Jenkins 2.506 (alpine, jdk21, amd64) currently depends on running a resolver on every consuming machine, which needs broad internet access (updates.jenkins.io mirrors) and re-resolves a moving dataset each time. Publishing a pre-resolved, integrity-checked plugin bundle as a GitHub release artifact turns consumption into a single unauthenticated download from github.com and makes every bundle reproducible from a commit.

## What Changes

- Scaffold the empty `webvalera96/jenkins-plugins` repo as the single home:
  - `plugins.txt` — starter list (same 10 fresh-install plugins), edited to change what gets published.
  - `scripts/download-plugins.ps1` — the resolver/downloader (core-pinned resolution, sha256 verification, manifest), runs on Windows PowerShell 5.1+ **and** pwsh on Linux (GitHub runners).
  - `README.md` — maintainer workflow (edit list → push → release appears) and consumer workflow (download one asset → install).
- Add a GitHub Actions workflow (`build-on-plugins-txt-changes` + manual dispatch) that:
  - resolves and downloads all plugins pinned to core 2.506,
  - packs the bundle (`*.jpi` + `plugins-manifest.json` + INSTALL notes) into `jenkins-2.506-alpine-jdk21-amd64-plugins.zip`,
  - smoke-tests the bundle by booting `jenkins/jenkins:2.506-alpine-jdk21` (amd64 runner, docker) and failing on missing/broken plugins,
  - publishes release tag `core-2.506-<date>` with the zip as the release asset.
- Plugins `.jpi` files are architecture-independent; `amd64` names the target image, not the artifacts.

## Capabilities

### New Capabilities

- `plugin-downloader`: resolve, download, and integrity-check a Jenkins plugin set (curated list + transitive dependencies) pinned to a target core version, runnable both on built-in Windows PowerShell and on pwsh (Linux/CI).
- `plugin-release-pipeline`: the CI pipeline that builds, boot-verifies, and publishes the pinned plugin bundle as a GitHub release asset whenever the plugin list changes.

### Modified Capabilities

(none — new repo, no existing specs)

## Impact

- New files: `.github/workflows/release.yml`, `scripts/download-plugins.ps1`, `plugins.txt`, `README.md`, bundle INSTALL template; generated outputs (bundle zip, cache) stay out of git.
- External dependencies: GitHub-hosted ubuntu amd64 runner (docker + preinstalled PowerShell), updates.jenkins.io from the runner, GitHub Releases API via the built-in `GITHUB_TOKEN`.
- Consumption: the air-gapped side only ever downloads the release asset; the corporate PC needs nothing but a browser.
- The retired sibling repo `jenkins-airgap-plugin-download` (git.webvalera96.ru) stays as-is, unmaintained.
