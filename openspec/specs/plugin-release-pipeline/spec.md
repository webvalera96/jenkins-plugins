# plugin-release-pipeline Specification

## Purpose

Build, boot-verify, and publish the core-pinned Jenkins plugin bundle as a GitHub release asset whenever the plugin list changes, so air-gapped consumers download one artifact instead of running a resolver.

## Requirements

### Requirement: Workflow triggers

The pipeline SHALL run automatically when a push changes `plugins.txt`, and SHALL be runnable manually via workflow dispatch; pushes that change no resolved-input file SHALL NOT trigger a build.

#### Scenario: Plugin list change triggers a build

- **WHEN** a commit that modifies `plugins.txt` is pushed to the default branch
- **THEN** the pipeline runs

#### Scenario: Unrelated change does not build

- **WHEN** a commit changes only `README.md`
- **THEN** the pipeline does not run

### Requirement: Bundle contents and naming

A successful build SHALL produce a zip bundle named `jenkins-<core>-alpine-jdk21-amd64-plugins.zip` containing every resolved `<name>.jpi`, `plugins-manifest.json`, and installation instructions for the air-gapped host.

#### Scenario: Bundle matches the resolved set

- **WHEN** the build completes
- **THEN** the zip contains exactly the `.jpi` files of the resolved plugin set plus the manifest and install instructions

### Requirement: Smoke test gates publishing

Before publishing, the pipeline SHALL boot `jenkins/jenkins:<core>-alpine-jdk21` (amd64) with the bundle mounted as the Jenkins plugins directory and SHALL NOT publish if Jenkins fails to start with the full set.

#### Scenario: Broken bundle is not published

- **WHEN** the booted Jenkins logs a missing-plugin or dependency error with the bundle
- **THEN** the pipeline fails and no release is published

#### Scenario: Healthy bundle passes the gate

- **WHEN** the booted Jenkins reaches full startup with the bundle and no plugin errors
- **THEN** the pipeline proceeds to publish

### Requirement: Release publication

After a green smoke test, the pipeline SHALL publish a GitHub release tagged `core-<core>-<YYYYMMDD>[-<HHMM>]` (the time suffix added only when the date tag already exists) whose sole asset is the bundle zip, with release notes naming the source commit and the plugin count.

#### Scenario: Release carries the bundle

- **WHEN** the smoke test passes
- **THEN** a release exists whose asset is the bundle zip and whose notes name the commit it was built from

#### Scenario: Second build on the same day

- **WHEN** the pipeline publishes again on a date whose tag already exists
- **THEN** the new release uses a distinct tag and both releases remain available

### Requirement: Unauthenticated consumption

On the public repository, the bundle asset SHALL be downloadable without any authentication or token.

#### Scenario: Air-gap consumer downloads directly

- **WHEN** a machine fetches the release asset URL from the public repo
- **THEN** the download succeeds without credentials
