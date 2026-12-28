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
comments, `name:version` to pin) and push to `main`. A push touching
`plugins.txt`, the [downloader script](scripts/download-plugins.ps1), or the
[release workflow](.github/workflows/release.yml) itself triggers a build.
The release workflow then automatically:

1. **build** — runs the downloader self-test, then resolves each listed
   plugin plus all non-optional transitive dependencies to versions
   compatible with the target core (default 2.506) using
   `updates.jenkins.io/current/plugin-versions.json`, audits the resolved set
   against every declared dependency minimum (required and optional), and
   only then downloads every `.hpi`, verifies its SHA-256 against the
   dataset, and packs the zip;
2. **smoke-test** — boots `jenkins/jenkins:2.506-alpine-jdk21` on the amd64
   runner with the bundle mounted as `/var/jenkins_home/plugins` and verifies
   the loaded plugin set against `plugins-manifest.json` before allowing a
   release;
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

### All plugins (80)

| Plugin | Author(s) | Version | Plugin page |
|---|---|---|---|
| [AnsiColor](https://plugins.jenkins.io/ansicolor) (`ansicolor`) | Julien Oster, Basil Crow, Daniel Doubrovkine | `562.v03df559b_e475` | [plugins.jenkins.io/ansicolor](https://plugins.jenkins.io/ansicolor) |
| [OWASP Markup Formatter](https://plugins.jenkins.io/antisamy-markup-formatter) (`antisamy-markup-formatter`) | Steven Christou, Baptiste Mathus, Evaristo Gutierrez | `173.v680e3a_b_69ff3` | [plugins.jenkins.io/antisamy-markup-formatter](https://plugins.jenkins.io/antisamy-markup-formatter) |
| [Apache HttpComponents Client 4.x API](https://plugins.jenkins.io/apache-httpcomponents-client-4-api) (`apache-httpcomponents-client-4-api`) | Oleg Nenashev, Devin Nusbaum, Carroll Chiou | `4.5.14-150.v7a_b_9d17134a_5` | [plugins.jenkins.io/apache-httpcomponents-client-4-api](https://plugins.jenkins.io/apache-httpcomponents-client-4-api) |
| [ASM API](https://plugins.jenkins.io/asm-api) (`asm-api`) | Valentin Delaye | `9.9-185.va_6c6b_3348b_c3` | [plugins.jenkins.io/asm-api](https://plugins.jenkins.io/asm-api) |
| [Authentication Tokens API](https://plugins.jenkins.io/authentication-tokens) (`authentication-tokens`) | Adrien Lecharpentier, Baptiste Mathus, Evaristo Gutierrez | `1.144.v5ff4a_5ec5c33` | [plugins.jenkins.io/authentication-tokens](https://plugins.jenkins.io/authentication-tokens) |
| [Bootstrap 5 API](https://plugins.jenkins.io/bootstrap5-api) (`bootstrap5-api`) | Ulli Hafner | `5.3.8-876.vb_c62a_27d9a_77` | [plugins.jenkins.io/bootstrap5-api](https://plugins.jenkins.io/bootstrap5-api) |
| [bouncycastle API](https://plugins.jenkins.io/bouncycastle-api) (`bouncycastle-api`) | Alvaro Lobato, Devin Nusbaum, James Nord | `2.30.1.80-261.v00c0e2618ec3` | [plugins.jenkins.io/bouncycastle-api](https://plugins.jenkins.io/bouncycastle-api) |
| [Branch API](https://plugins.jenkins.io/branch-api) (`branch-api`) | Jesse Glick, Manuel Recena Soto, Andrew Bayer | `2.1303.v9f3b_95dc329d` | [plugins.jenkins.io/branch-api](https://plugins.jenkins.io/branch-api) |
| [Caffeine API](https://plugins.jenkins.io/caffeine-api) (`caffeine-api`) | James Nord, rsandell, Carroll Chiou | `3.2.3-194.v31a_b_f7a_b_5a_81` | [plugins.jenkins.io/caffeine-api](https://plugins.jenkins.io/caffeine-api) |
| [Checks API](https://plugins.jenkins.io/checks-api) (`checks-api`) | Kezhi Xiong, Tim Jacomb, Ulli Hafner | `370.vb_61a_c57328f3` | [plugins.jenkins.io/checks-api](https://plugins.jenkins.io/checks-api) |
| [Folders](https://plugins.jenkins.io/cloudbees-folder) (`cloudbees-folder`) | Jesse Glick, Kohsuke Kawaguchi, Oleg Nenashev | `6.1053.vd62fb_b_f7367b_` | [plugins.jenkins.io/cloudbees-folder](https://plugins.jenkins.io/cloudbees-folder) |
| [commons-lang3 v3.x Jenkins API](https://plugins.jenkins.io/commons-lang3-api) (`commons-lang3-api`) | John Patrick, Tim Jacomb, Mark Waite | `3.20.0-109.ve43756e2d2b_4` | [plugins.jenkins.io/commons-lang3-api](https://plugins.jenkins.io/commons-lang3-api) |
| [commons-text API](https://plugins.jenkins.io/commons-text-api) (`commons-text-api`) | Steve Hill | `1.15.0-210.v7480a_da_70b_9e` | [plugins.jenkins.io/commons-text-api](https://plugins.jenkins.io/commons-text-api) |
| [Credentials](https://plugins.jenkins.io/credentials) (`credentials`) | Jesse Glick, Kohsuke Kawaguchi, Oleg Nenashev | `1487.va_d001ede2c31` | [plugins.jenkins.io/credentials](https://plugins.jenkins.io/credentials) |
| [Credentials Binding](https://plugins.jenkins.io/credentials-binding) (`credentials-binding`) | Jesse Glick, Matt Sicker, rsandell | `728.v902a_273b_8947` | [plugins.jenkins.io/credentials-binding](https://plugins.jenkins.io/credentials-binding) |
| [Dark Theme](https://plugins.jenkins.io/dark-theme) (`dark-theme`) | Tim Jacomb, Oleg Nenashev, Alexander Brandes | `524.vd675b_22b_30cb_` | [plugins.jenkins.io/dark-theme](https://plugins.jenkins.io/dark-theme) |
| [Dashboard View](https://plugins.jenkins.io/dashboard-view) (`dashboard-view`) | Tobias Gruetzmacher | `2.558.v96b_901978e47` | [plugins.jenkins.io/dashboard-view](https://plugins.jenkins.io/dashboard-view) |
| [Display URL API](https://plugins.jenkins.io/display-url-api) (`display-url-api`) | James Dumay, Michael Neale, Vivek Pandey | `2.217.va_6b_de84cc74b_` | [plugins.jenkins.io/display-url-api](https://plugins.jenkins.io/display-url-api) |
| [Durable Task](https://plugins.jenkins.io/durable-task) (`durable-task`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `587.v84b_877235b_45` | [plugins.jenkins.io/durable-task](https://plugins.jenkins.io/durable-task) |
| [ECharts API](https://plugins.jenkins.io/echarts-api) (`echarts-api`) | Ulli Hafner | `5.6.0-4` | [plugins.jenkins.io/echarts-api](https://plugins.jenkins.io/echarts-api) |
| [Font Awesome API](https://plugins.jenkins.io/font-awesome-api) (`font-awesome-api`) | Ulli Hafner | `6.7.2-1` | [plugins.jenkins.io/font-awesome-api](https://plugins.jenkins.io/font-awesome-api) |
| [Git](https://plugins.jenkins.io/git) (`git`) | Mark Waite, Olivier Lamy, rsandell | `5.11.1` | [plugins.jenkins.io/git](https://plugins.jenkins.io/git) |
| [Git client](https://plugins.jenkins.io/git-client) (`git-client`) | Mark Waite, Olivier Lamy, rsandell | `6.5.0` | [plugins.jenkins.io/git-client](https://plugins.jenkins.io/git-client) |
| [Gson API](https://plugins.jenkins.io/gson-api) (`gson-api`) | Valentin Delaye | `2.13.2-173.va_a_092315913c` | [plugins.jenkins.io/gson-api](https://plugins.jenkins.io/gson-api) |
| [HashiCorp Vault](https://plugins.jenkins.io/hashicorp-vault-plugin) (`hashicorp-vault-plugin`) | Peter Tierno, Joseph Petersen, Dinesh B | `384.vda_86ec66c537` | [plugins.jenkins.io/hashicorp-vault-plugin](https://plugins.jenkins.io/hashicorp-vault-plugin) |
| [Instance Identity](https://plugins.jenkins.io/instance-identity) (`instance-identity`) | Basil Crow, Baptiste Mathus, Daniel Beck | `203.v15e81a_1b_7a_38` | [plugins.jenkins.io/instance-identity](https://plugins.jenkins.io/instance-identity) |
| [Ionicons API](https://plugins.jenkins.io/ionicons-api) (`ionicons-api`) | Baptiste Mathus, Ulli Hafner, Oleg Nenashev | `94.vcc3065403257` | [plugins.jenkins.io/ionicons-api](https://plugins.jenkins.io/ionicons-api) |
| [Jackson 2 API](https://plugins.jenkins.io/jackson2-api) (`jackson2-api`) | Oleg Nenashev, Devin Nusbaum, Matt Sicker | `2.19.0-404.vb_b_0fd2fea_e10` | [plugins.jenkins.io/jackson2-api](https://plugins.jenkins.io/jackson2-api) |
| [Jakarta Activation API](https://plugins.jenkins.io/jakarta-activation-api) (`jakarta-activation-api`) | Basil Crow, Mark Waite | `2.1.3-1` | [plugins.jenkins.io/jakarta-activation-api](https://plugins.jenkins.io/jakarta-activation-api) |
| [Jakarta Mail API](https://plugins.jenkins.io/jakarta-mail-api) (`jakarta-mail-api`) | Basil Crow, Mark Waite | `2.1.3-2` | [plugins.jenkins.io/jakarta-mail-api](https://plugins.jenkins.io/jakarta-mail-api) |
| [JavaBeans Activation Framework (JAF) API](https://plugins.jenkins.io/javax-activation-api) (`javax-activation-api`) | Basil Crow, Mark Waite | `1.2.0-7` | [plugins.jenkins.io/javax-activation-api](https://plugins.jenkins.io/javax-activation-api) |
| [JAXB](https://plugins.jenkins.io/jaxb) (`jaxb`) | Kohsuke Kawaguchi, Oleg Nenashev, Baptiste Mathus | `2.3.9-1` | [plugins.jenkins.io/jaxb](https://plugins.jenkins.io/jaxb) |
| [Joda Time API](https://plugins.jenkins.io/joda-time-api) (`joda-time-api`) | Valentin Delaye | `2.12.7-29.v5a_b_e3a_82269a_` | [plugins.jenkins.io/joda-time-api](https://plugins.jenkins.io/joda-time-api) |
| [JQuery3 API](https://plugins.jenkins.io/jquery3-api) (`jquery3-api`) | Ulli Hafner | `3.7.1-3` | [plugins.jenkins.io/jquery3-api](https://plugins.jenkins.io/jquery3-api) |
| [JSON API](https://plugins.jenkins.io/json-api) (`json-api`) | Valentin Delaye | `20250107-125.v28b_a_ffa_eb_f01` | [plugins.jenkins.io/json-api](https://plugins.jenkins.io/json-api) |
| [JSON Path API](https://plugins.jenkins.io/json-path-api) (`json-path-api`) | Valentin Delaye | `2.9.0-148.v22a_7ffe323ce` | [plugins.jenkins.io/json-path-api](https://plugins.jenkins.io/json-path-api) |
| [JUnit](https://plugins.jenkins.io/junit) (`junit`) | Andrew Bayer, Andres Rodriguez, Jesse Glick | `1335.v6b_a_a_e18534e1` | [plugins.jenkins.io/junit](https://plugins.jenkins.io/junit) |
| [Kubernetes](https://plugins.jenkins.io/kubernetes) (`kubernetes`) | Carlos Sanchez, Vincent Latombe, Jesse Glick | `4437.v3a_18554d3f32` | [plugins.jenkins.io/kubernetes](https://plugins.jenkins.io/kubernetes) |
| [Kubernetes Client API](https://plugins.jenkins.io/kubernetes-client-api) (`kubernetes-client-api`) | Carlos Sanchez, Vincent Latombe, Jesse Glick | `7.3.1-256.v788a_0b_787114` | [plugins.jenkins.io/kubernetes-client-api](https://plugins.jenkins.io/kubernetes-client-api) |
| [Kubernetes Credentials](https://plugins.jenkins.io/kubernetes-credentials) (`kubernetes-credentials`) | Max Laverse, Carlos Sanchez, Marc Salles Navarro | `203.v85b_9836a_f44b_` | [plugins.jenkins.io/kubernetes-credentials](https://plugins.jenkins.io/kubernetes-credentials) |
| [LDAP](https://plugins.jenkins.io/ldap) (`ldap`) | Andres Rodriguez, Kohsuke Kawaguchi, rsandell | `825.v2fca_37dd5b_cb_` | [plugins.jenkins.io/ldap](https://plugins.jenkins.io/ldap) |
| [Mailer](https://plugins.jenkins.io/mailer) (`mailer`) | Andres Rodriguez, Jesse Glick, Kohsuke Kawaguchi | `534.v1b_36f5864073` | [plugins.jenkins.io/mailer](https://plugins.jenkins.io/mailer) |
| [Matrix Project](https://plugins.jenkins.io/matrix-project) (`matrix-project`) | Antonio Muñiz, Oleg Nenashev, Baptiste Mathus | `849.v0cd64ed7e531` | [plugins.jenkins.io/matrix-project](https://plugins.jenkins.io/matrix-project) |
| [Metrics](https://plugins.jenkins.io/metrics) (`metrics`) | Kohsuke Kawaguchi, Stephen Badger, Adrien Lecharpentier | `4.2.32-476.v5042e1c1edd7` | [plugins.jenkins.io/metrics](https://plugins.jenkins.io/metrics) |
| [Mina SSHD API :: Common](https://plugins.jenkins.io/mina-sshd-api-common) (`mina-sshd-api-common`) | Jesse Glick, Allan BURDAJEWICZ, Adrien Lecharpentier | `2.16.0-167.va_269f38cc024` | [plugins.jenkins.io/mina-sshd-api-common](https://plugins.jenkins.io/mina-sshd-api-common) |
| [Mina SSHD API :: Core](https://plugins.jenkins.io/mina-sshd-api-core) (`mina-sshd-api-core`) | Jesse Glick, Allan BURDAJEWICZ, Adrien Lecharpentier | `2.16.0-167.va_269f38cc024` | [plugins.jenkins.io/mina-sshd-api-core](https://plugins.jenkins.io/mina-sshd-api-core) |
| [OpenId Connect Authentication](https://plugins.jenkins.io/oic-auth) (`oic-auth`) | Michael Bischoff, Rick, Michael Doubez | `4.609.v9de140f63d01` | [plugins.jenkins.io/oic-auth](https://plugins.jenkins.io/oic-auth) |
| [OkHttp](https://plugins.jenkins.io/okhttp-api) (`okhttp-api`) | Adrien Lecharpentier, Antonio Muñiz, Antoine Neveux | `4.11.0-189.v976fa_d3379d6` | [plugins.jenkins.io/okhttp-api](https://plugins.jenkins.io/okhttp-api) |
| [Pipeline: Build Step](https://plugins.jenkins.io/pipeline-build-step) (`pipeline-build-step`) | Jesse Glick, Andrew Bayer, Devin Nusbaum | `540.vb_e8849e1a_b_d8` | [plugins.jenkins.io/pipeline-build-step](https://plugins.jenkins.io/pipeline-build-step) |
| [Pipeline: Groovy Libraries](https://plugins.jenkins.io/pipeline-groovy-lib) (`pipeline-groovy-lib`) | Jesse Glick, Devin Nusbaum, rsandell | `744.v5b_556ee7c253` | [plugins.jenkins.io/pipeline-groovy-lib](https://plugins.jenkins.io/pipeline-groovy-lib) |
| [Pipeline: Input Step](https://plugins.jenkins.io/pipeline-input-step) (`pipeline-input-step`) | Jesse Glick, Andrew Bayer, Devin Nusbaum | `495.ve9c153f6067b_` | [plugins.jenkins.io/pipeline-input-step](https://plugins.jenkins.io/pipeline-input-step) |
| [Pipeline: Milestone Step](https://plugins.jenkins.io/pipeline-milestone-step) (`pipeline-milestone-step`) | Antonio Muñiz, Baptiste Mathus, Jesse Glick | `119.vdfdc43fc3b_9a_` | [plugins.jenkins.io/pipeline-milestone-step](https://plugins.jenkins.io/pipeline-milestone-step) |
| [Pipeline: Model API](https://plugins.jenkins.io/pipeline-model-api) (`pipeline-model-api`) | Andrew Bayer, Oleg Nenashev, rsandell | `2.2218.v56d0cda_37c72` | [plugins.jenkins.io/pipeline-model-api](https://plugins.jenkins.io/pipeline-model-api) |
| [Pipeline: Declarative](https://plugins.jenkins.io/pipeline-model-definition) (`pipeline-model-definition`) | Andrew Bayer, Oleg Nenashev, rsandell | `2.2218.v56d0cda_37c72` | [plugins.jenkins.io/pipeline-model-definition](https://plugins.jenkins.io/pipeline-model-definition) |
| [Pipeline: Declarative Extension Points API](https://plugins.jenkins.io/pipeline-model-extensions) (`pipeline-model-extensions`) | Andrew Bayer, Oleg Nenashev, rsandell | `2.2218.v56d0cda_37c72` | [plugins.jenkins.io/pipeline-model-extensions](https://plugins.jenkins.io/pipeline-model-extensions) |
| [Pipeline: Stage Step](https://plugins.jenkins.io/pipeline-stage-step) (`pipeline-stage-step`) | Jesse Glick, Andrew Bayer, Devin Nusbaum | `312.v8cd10304c27a_` | [plugins.jenkins.io/pipeline-stage-step](https://plugins.jenkins.io/pipeline-stage-step) |
| [Pipeline: Stage Tags Metadata](https://plugins.jenkins.io/pipeline-stage-tags-metadata) (`pipeline-stage-tags-metadata`) | Andrew Bayer, Oleg Nenashev, rsandell | `2.2218.v56d0cda_37c72` | [plugins.jenkins.io/pipeline-stage-tags-metadata](https://plugins.jenkins.io/pipeline-stage-tags-metadata) |
| [Plain Credentials](https://plugins.jenkins.io/plain-credentials) (`plain-credentials`) | Jesse Glick, Daniel Beck, Kevin Guerroudj | `199.v9f8e1f741799` | [plugins.jenkins.io/plain-credentials](https://plugins.jenkins.io/plain-credentials) |
| [Plugin Utilities API](https://plugins.jenkins.io/plugin-util-api) (`plugin-util-api`) | Ulli Hafner | `6.1.0` | [plugins.jenkins.io/plugin-util-api](https://plugins.jenkins.io/plugin-util-api) |
| [Resource Disposer](https://plugins.jenkins.io/resource-disposer) (`resource-disposer`) | Basil Crow, Mark Waite | `0.25` | [plugins.jenkins.io/resource-disposer](https://plugins.jenkins.io/resource-disposer) |
| [Role-based Authorization Strategy](https://plugins.jenkins.io/role-strategy) (`role-strategy`) | Markus Winter, Tim Jacomb | `867.vd09254229f9b_` | [plugins.jenkins.io/role-strategy](https://plugins.jenkins.io/role-strategy) |
| [SCM API](https://plugins.jenkins.io/scm-api) (`scm-api`) | Jesse Glick, Manuel Recena Soto, Andrew Bayer | `724.v7d839074eb_5c` | [plugins.jenkins.io/scm-api](https://plugins.jenkins.io/scm-api) |
| [Script Security](https://plugins.jenkins.io/script-security) (`script-security`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `1385.v7d2d9ec4d909` | [plugins.jenkins.io/script-security](https://plugins.jenkins.io/script-security) |
| [SnakeYAML API](https://plugins.jenkins.io/snakeyaml-api) (`snakeyaml-api`) | Emilio  Escobar, Tim Jacomb, Joseph Petersen | `2.3-123.v13484c65210a_` | [plugins.jenkins.io/snakeyaml-api](https://plugins.jenkins.io/snakeyaml-api) |
| [SSH Credentials](https://plugins.jenkins.io/ssh-credentials) (`ssh-credentials`) | Jesse Glick, Oleg Nenashev, Matt Sicker | `361.vb_f6760818e8c` | [plugins.jenkins.io/ssh-credentials](https://plugins.jenkins.io/ssh-credentials) |
| [Structs](https://plugins.jenkins.io/structs) (`structs`) | Jesse Glick, Kohsuke Kawaguchi, Oleg Nenashev | `362.va_b_695ef4fdf9` | [plugins.jenkins.io/structs](https://plugins.jenkins.io/structs) |
| [Theme Manager](https://plugins.jenkins.io/theme-manager) (`theme-manager`) | Tim Jacomb | `262.vc57ee4a_eda_5d` | [plugins.jenkins.io/theme-manager](https://plugins.jenkins.io/theme-manager) |
| [Timestamper](https://plugins.jenkins.io/timestamper) (`timestamper`) | Basil Crow, Mark Waite | `1.30` | [plugins.jenkins.io/timestamper](https://plugins.jenkins.io/timestamper) |
| [Variant](https://plugins.jenkins.io/variant) (`variant`) | Kohsuke Kawaguchi, Andres Rodriguez, Baptiste Mathus | `70.va_d9f17f859e0` | [plugins.jenkins.io/variant](https://plugins.jenkins.io/variant) |
| [Pipeline](https://plugins.jenkins.io/workflow-aggregator) (`workflow-aggregator`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `608.v67378e9d3db_1` | [plugins.jenkins.io/workflow-aggregator](https://plugins.jenkins.io/workflow-aggregator) |
| [Pipeline: API](https://plugins.jenkins.io/workflow-api) (`workflow-api`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `1373.v7b_813f10efa_b_` | [plugins.jenkins.io/workflow-api](https://plugins.jenkins.io/workflow-api) |
| [Pipeline: Basic Steps](https://plugins.jenkins.io/workflow-basic-steps) (`workflow-basic-steps`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `1058.vcb_fc1e3a_21a_9` | [plugins.jenkins.io/workflow-basic-steps](https://plugins.jenkins.io/workflow-basic-steps) |
| [Pipeline: Groovy](https://plugins.jenkins.io/workflow-cps) (`workflow-cps`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `4002.v80ca_d0f47d7f` | [plugins.jenkins.io/workflow-cps](https://plugins.jenkins.io/workflow-cps) |
| [Pipeline: Nodes and Processes](https://plugins.jenkins.io/workflow-durable-task-step) (`workflow-durable-task-step`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `1434.v1b_595c29ddd7` | [plugins.jenkins.io/workflow-durable-task-step](https://plugins.jenkins.io/workflow-durable-task-step) |
| [Pipeline: Job](https://plugins.jenkins.io/workflow-job) (`workflow-job`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `1472.ve4d5eca_143c4` | [plugins.jenkins.io/workflow-job](https://plugins.jenkins.io/workflow-job) |
| [Pipeline: Multibranch](https://plugins.jenkins.io/workflow-multibranch) (`workflow-multibranch`) | Jesse Glick, Manuel Recena Soto, Andrew Bayer | `795.ve0cb_1f45ca_9a_` | [plugins.jenkins.io/workflow-multibranch](https://plugins.jenkins.io/workflow-multibranch) |
| [Pipeline: SCM Step](https://plugins.jenkins.io/workflow-scm-step) (`workflow-scm-step`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `466.va_d69e602552b_` | [plugins.jenkins.io/workflow-scm-step](https://plugins.jenkins.io/workflow-scm-step) |
| [Pipeline: Step API](https://plugins.jenkins.io/workflow-step-api) (`workflow-step-api`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `710.v3e456cc85233` | [plugins.jenkins.io/workflow-step-api](https://plugins.jenkins.io/workflow-step-api) |
| [Pipeline: Supporting APIs](https://plugins.jenkins.io/workflow-support) (`workflow-support`) | Jesse Glick, Kohsuke Kawaguchi, Andrew Bayer | `963.va_600813d04a_a_` | [plugins.jenkins.io/workflow-support](https://plugins.jenkins.io/workflow-support) |
| [Workspace Cleanup](https://plugins.jenkins.io/ws-cleanup) (`ws-cleanup`) | Basil Crow, vjuranek, Pavel Janoušek | `0.49` | [plugins.jenkins.io/ws-cleanup](https://plugins.jenkins.io/ws-cleanup) |

## Notes

- Plugins are hosted by `updates.jenkins.io` (Jenkins infrastructure
  mirrors) — GitHub only hosts plugin *source code*; this repo hosts *our
  bundles* of them.
- `.jpi` files are architecture-independent (pure Java); "amd64" in the
  asset name refers to the target docker image.
- The bundle set is pinned per core. After a Jenkins upgrade, build a new
  bundle for the new core (workflow dispatch with a different
  `jenkinsVersion`).
