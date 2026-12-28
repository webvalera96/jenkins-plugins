# Spec Delta

## MODIFIED Requirements

### Requirement: Transitive dependencies are included

The downloader SHALL recursively resolve the non-optional dependencies of every selected plugin version from the update-center dataset and download all resolved plugins. Optional dependencies SHALL be skipped, except when already present in the resolved set: their declared minimum version SHALL then be honored like a required minimum. When multiple paths require the same plugin at different versions, the highest required version SHALL be used.

#### Scenario: Dependency chain is downloaded

- **WHEN** a requested plugin declares a non-optional dependency that itself declares another non-optional dependency
- **THEN** both dependencies are resolved and downloaded alongside the requested plugin

#### Scenario: Optional dependency is skipped

- **WHEN** a selected plugin version declares a dependency marked optional
- **THEN** that optional plugin is not downloaded and no error is raised

#### Scenario: Conflicting dependency versions resolve to highest

- **WHEN** two selected plugins require the same dependency at different versions
- **THEN** one copy of the dependency at the highest required version is downloaded

#### Scenario: Optional minimum upgrades an existing selection

- **WHEN** a selected plugin declares an optional dependency whose plugin is already in the resolved set at a version below the declared minimum, and a core-compatible version at or above the minimum exists
- **THEN** the already-present plugin is upgraded to satisfy that minimum, using the same declared-version-as-is semantics as a required minimum (the floor's own version when core-compatible, otherwise the newest core-compatible version at or above it)

#### Scenario: Optional plugin absent stays absent

- **WHEN** a selected plugin declares an optional dependency whose plugin is not otherwise in the resolved set
- **THEN** that optional plugin is not downloaded and no error is raised

## ADDED Requirements

### Requirement: Version ordering

The downloader SHALL order plugin and core versions by parsing each version into numeric components — splitting on both `.` and `-` and taking each part's leading digit run — and comparing all components pairwise numerically, padding the shorter sequence with zeros. Versions differing in any component SHALL NOT compare as equal.

#### Scenario: Hyphenated build numbers order correctly

- **WHEN** comparing `4.5.14-150.v7a_b_9d17134a_5` and `4.5.14-269.vfa_2321039a_83`
- **THEN** `4.5.14-269.vfa_2321039a_83` is recognized as the greater version, not equal

#### Scenario: Fourth component is significant

- **WHEN** comparing `2.30.1.80-261.v00c0e2618ec3` and `2.30.1.82-277.v70ca_0b_877184`
- **THEN** `2.30.1.82-277.v70ca_0b_877184` is recognized as the greater version, not equal

#### Scenario: Shorter version is zero-padded

- **WHEN** comparing `1.30` and `1.30.1`
- **THEN** `1.30.1` is recognized as the greater version

### Requirement: Post-resolution dependency audit

After resolving the plugin set and before downloading any artifact, the downloader SHALL audit the selected set against the update-center dataset: every required dependency SHALL be present in the set at or above its declared minimum, and every optional dependency present in the set SHALL be at or above its declared minimum, using the same version ordering as resolution. On any violation the run SHALL exit non-zero naming each violating pair, and SHALL NOT download artifacts or write a manifest.

#### Scenario: Stale required dependency fails the run

- **WHEN** a selected plugin's required dependency is below the declared minimum in the selected set
- **THEN** the run exits non-zero naming the plugin, the dependency, the required minimum, and the selected version, with no artifacts downloaded

#### Scenario: Stale optional dependency present in the set fails the run

- **WHEN** an optional dependency is present in the selected set below its declared minimum
- **THEN** the run exits non-zero naming the plugin, the optional dependency, the required minimum, and the selected version

#### Scenario: Clean set proceeds to download

- **WHEN** every required minimum and every present-optional minimum is satisfied in the selected set
- **THEN** the audit passes and the download phase proceeds
