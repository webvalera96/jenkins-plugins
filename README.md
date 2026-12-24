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

## What's in the bundle

Release `core-2.506-20261224-1646`: **80 plugins** for `jenkins/jenkins:2.506-alpine-jdk21` (amd64) — 19 requested, 61 resolved transitive dependencies, every artifact SHA-256-verified and boot-tested against the image.

Requested plugins:

- `ansicolor`
- `authentication-tokens`
- `bootstrap5-api`
- `branch-api`
- `cloudbees-folder`
- `credentials`
- `credentials-binding`
- `dark-theme`
- `dashboard-view`
- `git`
- `hashicorp-vault-plugin`
- `kubernetes`
- `ldap`
- `mailer`
- `oic-auth`
- `role-strategy`
- `timestamper`
- `workflow-aggregator`
- `ws-cleanup`

The authoritative list — exact versions, source URLs, and SHA-256 digests — is `plugins-manifest.json` inside each release asset. This section describes release `core-2.506-20261224-1646`; it is updated manually when a new bundle is published.

<details>
<summary>All 80 plugins (name / version / how it got in)</summary>

| plugin | version | source |
|---|---|---|
| ansicolor | `562.v03df559b_e475` | requested |
| antisamy-markup-formatter | `173.v680e3a_b_69ff3` | dependency |
| apache-httpcomponents-client-4-api | `4.5.14-150.v7a_b_9d17134a_5` | dependency |
| asm-api | `9.9-185.va_6c6b_3348b_c3` | dependency |
| authentication-tokens | `1.144.v5ff4a_5ec5c33` | requested |
| bootstrap5-api | `5.3.8-876.vb_c62a_27d9a_77` | requested |
| bouncycastle-api | `2.30.1.80-261.v00c0e2618ec3` | dependency |
| branch-api | `2.1303.v9f3b_95dc329d` | requested |
| caffeine-api | `3.2.3-194.v31a_b_f7a_b_5a_81` | dependency |
| checks-api | `370.vb_61a_c57328f3` | dependency |
| cloudbees-folder | `6.1053.vd62fb_b_f7367b_` | requested |
| commons-lang3-api | `3.20.0-109.ve43756e2d2b_4` | dependency |
| commons-text-api | `1.15.0-210.v7480a_da_70b_9e` | dependency |
| credentials | `1487.va_d001ede2c31` | requested |
| credentials-binding | `728.v902a_273b_8947` | requested |
| dark-theme | `524.vd675b_22b_30cb_` | requested |
| dashboard-view | `2.558.v96b_901978e47` | requested |
| display-url-api | `2.217.va_6b_de84cc74b_` | dependency |
| durable-task | `587.v84b_877235b_45` | dependency |
| echarts-api | `5.6.0-4` | dependency |
| font-awesome-api | `6.7.2-1` | dependency |
| git | `5.11.1` | requested |
| git-client | `6.5.0` | dependency |
| gson-api | `2.13.2-173.va_a_092315913c` | dependency |
| hashicorp-vault-plugin | `384.vda_86ec66c537` | requested |
| instance-identity | `203.v15e81a_1b_7a_38` | dependency |
| ionicons-api | `94.vcc3065403257` | dependency |
| jackson2-api | `2.19.0-404.vb_b_0fd2fea_e10` | dependency |
| jakarta-activation-api | `2.1.3-1` | dependency |
| jakarta-mail-api | `2.1.3-2` | dependency |
| javax-activation-api | `1.2.0-7` | dependency |
| jaxb | `2.3.9-1` | dependency |
| joda-time-api | `2.12.7-29.v5a_b_e3a_82269a_` | dependency |
| jquery3-api | `3.7.1-3` | dependency |
| json-api | `20250107-125.v28b_a_ffa_eb_f01` | dependency |
| json-path-api | `2.9.0-148.v22a_7ffe323ce` | dependency |
| junit | `1335.v6b_a_a_e18534e1` | dependency |
| kubernetes | `4437.v3a_18554d3f32` | requested |
| kubernetes-client-api | `7.3.1-256.v788a_0b_787114` | dependency |
| kubernetes-credentials | `203.v85b_9836a_f44b_` | dependency |
| ldap | `825.v2fca_37dd5b_cb_` | requested |
| mailer | `534.v1b_36f5864073` | requested |
| matrix-project | `849.v0cd64ed7e531` | dependency |
| metrics | `4.2.32-476.v5042e1c1edd7` | dependency |
| mina-sshd-api-common | `2.16.0-167.va_269f38cc024` | dependency |
| mina-sshd-api-core | `2.16.0-167.va_269f38cc024` | dependency |
| oic-auth | `4.609.v9de140f63d01` | requested |
| okhttp-api | `4.11.0-189.v976fa_d3379d6` | dependency |
| pipeline-build-step | `540.vb_e8849e1a_b_d8` | dependency |
| pipeline-groovy-lib | `744.v5b_556ee7c253` | dependency |
| pipeline-input-step | `495.ve9c153f6067b_` | dependency |
| pipeline-milestone-step | `119.vdfdc43fc3b_9a_` | dependency |
| pipeline-model-api | `2.2218.v56d0cda_37c72` | dependency |
| pipeline-model-definition | `2.2218.v56d0cda_37c72` | dependency |
| pipeline-model-extensions | `2.2218.v56d0cda_37c72` | dependency |
| pipeline-stage-step | `312.v8cd10304c27a_` | dependency |
| pipeline-stage-tags-metadata | `2.2218.v56d0cda_37c72` | dependency |
| plain-credentials | `199.v9f8e1f741799` | dependency |
| plugin-util-api | `6.1.0` | dependency |
| resource-disposer | `0.25` | dependency |
| role-strategy | `867.vd09254229f9b_` | requested |
| scm-api | `724.v7d839074eb_5c` | dependency |
| script-security | `1385.v7d2d9ec4d909` | dependency |
| snakeyaml-api | `2.3-123.v13484c65210a_` | dependency |
| ssh-credentials | `361.vb_f6760818e8c` | dependency |
| structs | `362.va_b_695ef4fdf9` | dependency |
| theme-manager | `262.vc57ee4a_eda_5d` | dependency |
| timestamper | `1.30` | requested |
| variant | `70.va_d9f17f859e0` | dependency |
| workflow-aggregator | `608.v67378e9d3db_1` | requested |
| workflow-api | `1373.v7b_813f10efa_b_` | dependency |
| workflow-basic-steps | `1058.vcb_fc1e3a_21a_9` | dependency |
| workflow-cps | `4002.v80ca_d0f47d7f` | dependency |
| workflow-durable-task-step | `1434.v1b_595c29ddd7` | dependency |
| workflow-job | `1472.ve4d5eca_143c4` | dependency |
| workflow-multibranch | `795.ve0cb_1f45ca_9a_` | dependency |
| workflow-scm-step | `466.va_d69e602552b_` | dependency |
| workflow-step-api | `710.v3e456cc85233` | dependency |
| workflow-support | `963.va_600813d04a_a_` | dependency |
| ws-cleanup | `0.49` | requested |

</details>

## Notes

- Plugins are hosted by `updates.jenkins.io` (Jenkins infrastructure
  mirrors) — GitHub only hosts plugin *source code*; this repo hosts *our
  bundles* of them.
- `.jpi` files are architecture-independent (pure Java); "amd64" in the
  asset name refers to the target docker image.
- The bundle set is pinned per core. After a Jenkins upgrade, build a new
  bundle for the new core (workflow dispatch with a different
  `jenkinsVersion`).
