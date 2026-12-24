# jenkins-plugins

Pre-resolved, integrity-checked Jenkins plugin bundles published as GitHub
release artifacts — built for `jenkins/jenkins:2.506-alpine-jdk21` (amd64),
consumable in air-gapped environments with a single download.

## For consumers (air-gapped side)

1. Open [Releases](../../releases), download the newest
   `jenkins-<core>-alpine-jdk21-amd64-plugins.zip` (no login needed — the repo is public).
2. Carry the zip into the air-gapped environment and follow
   [INSTALL.md](INSTALL.md): unzip, `cp plugins/*.jpi /var/jenkins_home/plugins/`, restart Jenkins.
3. The bundle is boot-verified in CI against the exact image before release:
   it contains every transitive dependency — no update center needed, ever.

`plugins-manifest.json` inside the bundle records every plugin's exact version,
source URL, and SHA-256 for provenance.

## For maintainers

Edit [`plugins.txt`](plugins.txt) (one plugin short name per line, `#`
comments, `name:version` to pin) and push to `main`. The
[release workflow](.github/workflows/release.yml) then automatically:

1. **build** — resolves each listed plugin plus all non-optional transitive
   dependencies to versions compatible with the target core (default 2.506)
   using `updates.jenkins.io/current/plugin-versions.json`, downloads every
   `.hpi`, verifies its SHA-256 against the dataset, and packs the zip;
2. **smoke-test** — boots `jenkins/jenkins:2.506-alpine-jdk21` on the amd64
   runner with the bundle mounted as `/var/jenkins_home/plugins` and fails on
   any missing/broken plugin;
3. **release** — publishes tag `core-2.506-<YYYYMMDD>` (suffixed `-HHMM` on a
   same-day re-run) with the zip as the asset, notes naming the source commit
   and plugin count.

A red smoke test blocks the release. It can also be run manually via
**Actions → Build and publish plugin bundle → Run workflow** (optional
`jenkinsVersion` input, default `2.506`).

### Local use on a Windows corporate PC (no GitHub needed)

```bat
powershell -ExecutionPolicy Bypass -File scripts\download-plugins.ps1
```

The same script the CI uses runs on built-in Windows PowerShell 5.1+ — no
Java, no Docker, no modules. Parameters: `-PluginsFile`, `-OutputDirectory`,
`-JenkinsVersion`, `-RefreshUCData` (re-fetch the update-center dataset),
`-Proxy`, `-SelfTest` (offline assertions). First run parses a ~25 MB dataset
(about a minute on 5.1; PowerShell 7 is faster).

## Notes

- Plugins are hosted by `updates.jenkins.io` (Jenkins infrastructure
  mirrors) — GitHub only hosts plugin *source code*; this repo hosts *our
  bundles* of them.
- `.jpi` files are architecture-independent (pure Java); "amd64" in the
  asset name refers to the target docker image.
- The bundle set is pinned per core. After a Jenkins upgrade, build a new
  bundle for the new core (workflow dispatch with a different
  `jenkinsVersion`).
