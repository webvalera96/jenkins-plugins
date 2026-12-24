# Installing the plugin bundle on the air-gapped Jenkins

Target image: `jenkins/jenkins:2.506-alpine-jdk21` (amd64).

1. Download the bundle asset (`jenkins-2.506-alpine-jdk21-amd64-plugins.zip`)
   from the [Releases page](../../releases) on any internet-connected machine
   and carry it into the air-gapped environment.
2. Unzip it. The `plugins/` folder contains every `*.jpi` (plus
   `plugins-manifest.json`, which is provenance documentation only — no need
   to copy it).
3. Copy the plugins into Jenkins' home plugins directory:

   ```bash
   cp plugins/*.jpi /var/jenkins_home/plugins/
   ```

   For a docker deployment, `jenkins_home` is wherever you mount the volume
   (often `/var/jenkins_home` inside the container maps to a host path — copy
   into the host path).
4. Start/restart Jenkins and check the startup log: it must show **no**
   `MissingDependencyException` or "Skipping plugin ... dependencies missing"
   messages. Every plugin the bundle contains is loaded at startup.

Do not mix bundles built for different Jenkins cores: the set is pinned to the
core named in the release tag (`core-<version>-<date>`). After upgrading
Jenkins, use a bundle built for the new core.
