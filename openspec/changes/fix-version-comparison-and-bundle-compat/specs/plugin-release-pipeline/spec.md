# Spec Delta

## MODIFIED Requirements

### Requirement: Workflow triggers

The pipeline SHALL run automatically when a push changes `plugins.txt`, `scripts/download-plugins.ps1`, or `.github/workflows/release.yml`, and SHALL be runnable manually via workflow dispatch; pushes that change none of these SHALL NOT trigger a build.

#### Scenario: Plugin list change triggers a build

- **WHEN** a commit that modifies `plugins.txt` is pushed to the default branch
- **THEN** the pipeline runs

#### Scenario: Resolver script change triggers a rebuild

- **WHEN** a commit that modifies only `scripts/download-plugins.ps1` is pushed to the default branch
- **THEN** the pipeline runs and rebuilds the bundle with the updated resolver

#### Scenario: Unrelated change does not build

- **WHEN** a commit changes only `README.md`
- **THEN** the pipeline does not run

### Requirement: Smoke test gates publishing

Before publishing, the pipeline SHALL boot `jenkins/jenkins:<core>-alpine-jdk21` (amd64) with the bundle as the Jenkins plugins directory and SHALL NOT publish if the boot is unhealthy. Health SHALL be checked structurally: the loaded plugin set reported by the Jenkins plugin-manager REST API SHALL match `plugins-manifest.json` by name and version, and the startup log SHALL be free of plugin failure signatures. Either check failing SHALL block publishing.

#### Scenario: Broken bundle is not published

- **WHEN** the booted Jenkins logs a missing-plugin or dependency error with the bundle
- **THEN** the pipeline fails and no release is published

#### Scenario: Version-refused plugin blocks publishing

- **WHEN** a bundled plugin fails to load because a dependency version is below its declared minimum
- **THEN** the loaded-set check reports the missing plugin, the pipeline fails, and no release is published

#### Scenario: Log failure signature blocks publishing

- **WHEN** the booted Jenkins is reachable but its startup log contains a plugin-load failure signature
- **THEN** the pipeline fails and no release is published

#### Scenario: Healthy bundle passes the gate

- **WHEN** Jenkins reaches readiness with every manifest plugin loaded at the manifest version and no failure signatures in the startup log
- **THEN** the pipeline proceeds to publish
