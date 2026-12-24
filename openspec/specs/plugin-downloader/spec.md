# plugin-downloader Specification

## Purpose

Resolve, download, and integrity-check a Jenkins plugin set (curated list plus transitive dependencies) pinned to a target Jenkins core version, runnable identically on built-in Windows PowerShell and on pwsh (Linux/CI runners).

## Requirements

### Requirement: Curated plugin list input

The downloader SHALL read its plugin request from a plain-text `plugins.txt` file in which each non-empty line is a plugin short name optionally followed by `:version`, where `#` starts a comment, and blank lines are ignored.

#### Scenario: Pinned and unpinned entries are both accepted

- **WHEN** `plugins.txt` contains `git`, `timestamper:2.1.0`, comment lines, and blank lines
- **THEN** the downloader parses two requested plugins: `git` (unpinned) and `timestamper` (pinned to 2.1.0)

#### Scenario: Unknown plugin name fails clearly

- **WHEN** `plugins.txt` contains a short name that does not exist in the update-center dataset
- **THEN** the downloader exits with a non-zero exit code and an error naming the unknown plugin

### Requirement: Core-compatible resolution for unpinned plugins

For each requested plugin without an explicit version, the downloader SHALL select the newest available version whose required core version is not greater than the target Jenkins core version (default 2.506), comparing core versions numerically.

#### Scenario: Older compatible version chosen over newest incompatible

- **WHEN** a plugin's newest version requires core 2.555 and an earlier version requires core 2.479, with target core 2.506
- **THEN** the earlier version is selected

#### Scenario: No compatible version exists

- **WHEN** every available version of a plugin requires a core newer than the target
- **THEN** the downloader exits non-zero and names the plugin and the target core version

### Requirement: Pinned version is exact

When a plugin is pinned with `:version`, the downloader SHALL download exactly that version and SHALL exit non-zero naming the plugin if that version requires a core newer than the target.

#### Scenario: Pinned version downloaded as-is

- **WHEN** `plugins.txt` pins a plugin to a version compatible with the target core
- **THEN** exactly that version is downloaded, not a newer one

#### Scenario: Pinned version is incompatible

- **WHEN** the pinned version requires a core newer than the target
- **THEN** the downloader exits non-zero naming the plugin, its pinned version, and the required core

### Requirement: Transitive dependencies are included

The downloader SHALL recursively resolve the non-optional dependencies of every selected plugin version from the update-center dataset, skip optional dependencies, and download all resolved plugins; when multiple paths require the same plugin at different versions, the highest required version SHALL be used.

#### Scenario: Dependency chain is downloaded

- **WHEN** a requested plugin declares a non-optional dependency that itself declares another non-optional dependency
- **THEN** both dependencies are resolved and downloaded alongside the requested plugin

#### Scenario: Optional dependency is skipped

- **WHEN** a selected plugin version declares a dependency marked optional
- **THEN** that optional plugin is not downloaded and no error is raised

#### Scenario: Conflicting dependency versions resolve to highest

- **WHEN** two selected plugins require the same dependency at different versions
- **THEN** one copy of the dependency at the highest required version is downloaded

### Requirement: Downloaded artifact integrity

Every downloaded plugin artifact SHALL be stored in the output directory as `<name>.jpi` only after its SHA-256 digest matches the digest published in the update-center dataset.

#### Scenario: Matching artifact accepted

- **WHEN** a downloaded artifact's SHA-256 matches the dataset digest
- **THEN** the artifact is kept in the output directory as `<name>.jpi`

#### Scenario: Corrupted download rejected

- **WHEN** a downloaded artifact's SHA-256 does not match the dataset digest
- **THEN** the artifact is not kept, the downloader reports the mismatch naming the plugin, and exits non-zero

### Requirement: Manifest of the downloaded set

After a successful run, the downloader SHALL write a JSON manifest into the output directory listing every downloaded plugin with its short name, resolved version, source URL, SHA-256 digest, and whether it was requested directly or pulled in as a dependency.

#### Scenario: Manifest matches downloaded folder

- **WHEN** a run completes successfully
- **THEN** the manifest lists exactly the plugin files present in the output directory

### Requirement: Update-center dataset caching

The downloader SHALL download the update-center plugin-versions dataset once per run, reuse a previously downloaded copy on subsequent runs, and re-download it only when explicitly requested.

#### Scenario: Re-run reuses cached dataset

- **WHEN** the script runs again without a refresh request
- **THEN** resolution uses the cached dataset and the dataset is not re-downloaded

#### Scenario: Refresh forces re-download

- **WHEN** the script runs with the refresh switch
- **THEN** a fresh copy of the dataset is downloaded before resolution

### Requirement: Cross-platform execution

The downloader SHALL complete under Windows PowerShell 5.1 (`powershell.exe`, Windows) and under PowerShell 7+ (`pwsh`, Linux/macOS, including GitHub-hosted ubuntu runners) with no third-party modules, no Java, and no Docker requirement for the resolve-and-download step itself.

#### Scenario: Same script runs on Windows PowerShell 5.1 and Linux pwsh

- **WHEN** the same `plugins.txt` is processed by the script under `powershell.exe` 5.1 and under `pwsh` on an ubuntu runner
- **THEN** both runs resolve the same plugin set against the same dataset and both exit 0
