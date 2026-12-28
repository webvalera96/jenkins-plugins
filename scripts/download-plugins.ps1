<#
.SYNOPSIS
    Resolves and downloads Jenkins plugins (with transitive dependencies) pinned
    to a target Jenkins core version.

.DESCRIPTION
    Reads plugins.txt ("name" or "name:version" per line, '#' comments), resolves
    every plugin plus its non-optional transitive dependencies to versions
    compatible with the target Jenkins core (default 2.506) using the update-center
    dataset (https://updates.jenkins.io/current/plugin-versions.json, cached under
    cache/), downloads and SHA-256-verifies each artifact into the output
    directory, and writes plugins-manifest.json.

    Used by the release workflow (pwsh on ubuntu runners) and runnable locally on
    Windows PowerShell 5.1+ (no Java, no Docker, no modules) or any pwsh 7+.

.NOTES
    -SelfTest runs built-in assertions (version comparison and resolution logic
    against a synthetic dataset) and exits. Verification helper, no network needed.
#>
[CmdletBinding()]
param(
    [string]$PluginsFile = "plugins.txt",
    [string]$OutputDirectory = "plugins",
    [string]$JenkinsVersion = "2.506",
    [switch]$RefreshUCData,
    [string]$Proxy,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'  # Invoke-WebRequest is very slow on PS 5.1 with the progress bar on
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$DatasetUrl = "https://updates.jenkins.io/current/plugin-versions.json"
$DownloadUrlPattern = "https://updates.jenkins.io/download/plugins/{0}/{1}/{0}.hpi"
$RepoRoot = Split-Path -Parent $PSScriptRoot

function Resolve-RepoPath {
    param([string]$Value)
    if ([System.IO.Path]::IsPathRooted($Value)) { return $Value }
    return (Join-Path $RepoRoot $Value)
}

$PluginsPath = Resolve-RepoPath $PluginsFile
$OutputPath = Resolve-RepoPath $OutputDirectory
$CacheDir = Join-Path $RepoRoot "cache"
$DatasetPath = Join-Path $CacheDir "plugin-versions.json"

function Write-Info {
    param([string]$Message)
    Write-Host $Message
}

function Fail {
    param([string]$Message)
    # $script:FailAsThrow lets -SelfTest catch expected failures instead of exiting.
    if ($script:FailAsThrow) { throw $Message }
    Write-Host "ERROR: $Message" -ForegroundColor Red
    exit 1
}

# --- Version helpers -------------------------------------------------------
# Jenkins plugin versions are dotted/hyphenated numeric in practice ("2.506",
# "2.164.3", "5.7.1", "4.5.14-150.v7a_b_9d17134a_5"). Parse the leading
# numeric prefix into a component tuple, treating BOTH '.' and '-' as
# separators ("4.5.14-150.v..." -> (4,5,14,150)); never compare version
# strings directly, because "2.10" sorts below "2.9" as text.

function ConvertTo-VersionTuple {
    param([string]$Version)
    $parts = @()
    if ($Version) {
        foreach ($segment in ($Version -split '[.-]')) {
            if ($segment -match '^(\d+)') {
                $parts += [long]$Matches[1]
            }
            else {
                break
            }
        }
    }
    while ($parts.Count -lt 3) { $parts += [long]0 }
    return , $parts
}

function Compare-Version {
    # Returns -1 when A < B, 1 when A > B, 0 when equal (numeric tuples).
    # ALL components are significant, not just the first three: Jenkins API
    # plugins differ past the third component ("2.30.1.80-261" vs
    # "2.30.1.82-277", "4.5.14-150.v..." vs "4.5.14-269.v...") and treating
    # them as equal let stale versions satisfy higher minimums.
    param([string]$A, [string]$B)
    $ta = ConvertTo-VersionTuple $A
    $tb = ConvertTo-VersionTuple $B
    # $left/$right, NOT $a/$b: those names alias the [string] parameters
    # $A/$B case-insensitively and coerce the tuple elements to strings,
    # making "10" -lt "9" lexicographically true.
    $n = [Math]::Max($ta.Count, $tb.Count)
    for ($i = 0; $i -lt $n; $i++) {
        $left = if ($i -lt $ta.Count) { $ta[$i] } else { [long]0 }
        $right = if ($i -lt $tb.Count) { $tb[$i] } else { [long]0 }
        if ($left -lt $right) { return -1 }
        if ($left -gt $right) { return 1 }
    }
    return 0
}

function Test-CoreCompatible {
    # True when a version requiring $RequiredCore runs on target core $TargetCore.
    param([string]$RequiredCore, [string]$TargetCore)
    return ((Compare-Version $RequiredCore $TargetCore) -le 0)
}

# --- plugins.txt parsing ---------------------------------------------------

function Read-PluginList {
    # Returns an array of @{ Name = <shortName>; PinnedVersion = <string or $null> }.
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        Fail "Plugins file not found: $Path"
    }
    $result = @()
    $lineNo = 0
    foreach ($raw in (Get-Content -LiteralPath $Path)) {
        $lineNo++
        $line = $raw.Trim()
        if ((-not $line) -or $line.StartsWith('#')) { continue }
        if ($line -match '\s+#') { $line = (($line -split '\s+#')[0]).Trim() }
        if ($line -match '^([A-Za-z0-9_.-]+)(?::([^:]+))?$') {
            $name = $Matches[1].ToLowerInvariant()
            $pin = $null
            if ($Matches[2]) { $pin = $Matches[2].Trim() }
            $result += @{ Name = $name; PinnedVersion = $pin }
        }
        else {
            Fail "Invalid entry at $Path line ${lineNo}: '$line' (expected 'name' or 'name:version')"
        }
    }
    return $result
}

# --- Update-center dataset --------------------------------------------------

function Invoke-ControlledDownload {
    # Invoke-WebRequest with retries and optional proxy; returns nothing, fails hard.
    param([string]$Url, [string]$Destination, [int]$Attempts = 3)
    $params = @{
        Uri                = $Url
        OutFile            = $Destination
        UseBasicParsing    = $true
        MaximumRedirection = 10
    }
    if ($Proxy) { $params.Proxy = $Proxy }
    $lastError = $null
    for ($attempt = 1; $attempt -le $Attempts; $attempt++) {
        try {
            Invoke-WebRequest @params
            return
        }
        catch {
            $lastError = $_
            if ($attempt -lt $Attempts) { Start-Sleep -Seconds (2 * $attempt) }
        }
    }
    Fail "Download failed after $Attempts attempts: $Url`n$($lastError.Exception.Message)"
}

function Get-UpdateCenterDataset {
    param([switch]$Refresh)
    if (-not $Refresh -and (Test-Path -LiteralPath $DatasetPath)) {
        Write-Info "Using cached update-center dataset: $DatasetPath"
        return Get-Content -LiteralPath $DatasetPath -Raw | ConvertFrom-Json
    }
    Write-Info "Downloading update-center dataset: $DatasetUrl"
    if (-not (Test-Path -LiteralPath $CacheDir)) {
        New-Item -ItemType Directory -Path $CacheDir -Force | Out-Null
    }
    $tmp = "$DatasetPath.tmp"
    Invoke-ControlledDownload -Url $DatasetUrl -Destination $tmp
    Move-Item -Force -Path $tmp -Destination $DatasetPath
    return Get-Content -LiteralPath $DatasetPath -Raw | ConvertFrom-Json
}

function Get-DatasetPlugin {
    param($Dataset, [string]$Name)
    $prop = $Dataset.plugins.PSObject.Properties[$Name]
    if ($null -eq $prop) { return $null }
    return $prop.Value   # PSCustomObject mapping version -> plugin entry
}

function Select-NewestCompatibleVersion {
    # Newest dataset version of a plugin whose requiredCore fits $TargetCore
    # and whose version is >= $MinVersion (when given). Returns the version key.
    param($Versions, [string]$TargetCore, [string]$MinVersion)
    $best = $null
    foreach ($p in $Versions.PSObject.Properties) {
        $entry = $p.Value
        $requiredCore = [string]$entry.requiredCore
        if ([string]::IsNullOrWhiteSpace($requiredCore)) { $requiredCore = "1.0" }
        if (-not (Test-CoreCompatible -RequiredCore $requiredCore -TargetCore $TargetCore)) { continue }
        if ($MinVersion -and ((Compare-Version $p.Name $MinVersion) -lt 0)) { continue }
        if ((-not $best) -or ((Compare-Version $p.Name $best) -gt 0)) { $best = $p.Name }
    }
    return $best
}

function Get-EntryDependencies {
    param($Entry)
    $prop = $Entry.PSObject.Properties['dependencies']
    if ((-not $prop) -or ($null -eq $prop.Value)) { return @() }
    return @($prop.Value)
}

function Select-VersionForMinimum {
    # Version for a dependency minimum: the declared version as-is when that
    # exact version exists and is core-compatible, else the newest compatible
    # >= the minimum (design D3). Returns
    #   @{ Chosen = <version>; Entry = <dataset entry> }
    # or $null when nothing compatible satisfies the minimum.
    param($Versions, [string]$Minimum, [string]$TargetCore)
    $prop = $Versions.PSObject.Properties[$Minimum]
    if ($prop) {
        $candidate = $prop.Value
        $rc = [string]$candidate.requiredCore
        if ([string]::IsNullOrWhiteSpace($rc)) { $rc = "1.0" }
        if (Test-CoreCompatible -RequiredCore $rc -TargetCore $TargetCore) {
            return @{ Chosen = $Minimum; Entry = $candidate }
        }
    }
    $chosen = Select-NewestCompatibleVersion -Versions $Versions -TargetCore $TargetCore -MinVersion $Minimum
    if (-not $chosen) { return $null }
    return @{ Chosen = $chosen; Entry = $Versions.PSObject.Properties[$chosen].Value }
}

# --- Resolution ---------------------------------------------------------------

function Resolve-PluginSet {
    # Walks the requested plugins and their dependencies, choosing versions
    # compatible with $TargetCore. Dependency versions are taken as declared,
    # falling back to the newest compatible >= declared version only when the
    # declared one needs a newer core (design D3). Optional dependency
    # minimums are enforced only when the optional plugin is already (or ends
    # up) in the set: the recorded floor upgrades the selection like a
    # required minimum; a plugin absent from the set stays absent. Explicit
    # `name:version` pins keep their exact version. Returns
    #   @{ Selected = name->version; SelectedEntry = name->dataset entry; Reasons = name->requested|dependency }
    # Fails (Fail) on unknown plugins, impossible pins, or unresolvable constraints.
    param($Dataset, $Requested, [string]$TargetCore)

    $selected = @{}        # name -> chosen version
    $selectedEntry = @{}   # name -> dataset entry for the chosen version
    $reasons = @{}         # name -> 'requested' | 'dependency'
    $depsProcessed = @{}   # "name@version" -> $true
    $optionalMin = @{}     # name -> highest optional minimum seen
    $pinned = @{}          # name -> $true when selected via an explicit pin
    $queue = New-Object System.Collections.Queue
    foreach ($r in $Requested) {
        $queue.Enqueue(@{ Name = $r.Name; Pinned = $r.PinnedVersion; DepMin = $null; FromRequest = $true })
    }

    while ($queue.Count -gt 0) {
        $item = $queue.Dequeue()
        $name = $item.Name
        $versions = Get-DatasetPlugin -Dataset $Dataset -Name $name
        if ($null -eq $versions) {
            Fail "Unknown plugin '$name' - not found in the update-center dataset. Check the short name (https://plugins.jenkins.io)."
        }

        if ($item.Pinned) {
            $prop = $versions.PSObject.Properties[$item.Pinned]
            if ($null -eq $prop) {
                Fail "Plugin '$name' is pinned to version '$($item.Pinned)' which does not exist in the update-center dataset."
            }
            $entry = $prop.Value
            $requiredCore = [string]$entry.requiredCore
            if (-not (Test-CoreCompatible -RequiredCore $requiredCore -TargetCore $TargetCore)) {
                Fail "Plugin '$name' is pinned to version $($item.Pinned) which requires Jenkins core $requiredCore, newer than the target $TargetCore."
            }
            $chosen = $item.Pinned
            $pinned[$name] = $true
        }
        elseif ($item.DepMin) {
            # Dependency: use the declared version as-is when it is compatible;
            # otherwise fall back to the newest compatible >= declared.
            $floorSel = Select-VersionForMinimum -Versions $versions -Minimum $item.DepMin -TargetCore $TargetCore
            if ($null -eq $floorSel) {
                Fail "No version of plugin '$name' compatible with Jenkins core $TargetCore at version >= $($item.DepMin) was found in the update-center dataset."
            }
            $chosen = $floorSel.Chosen
            $entry = $floorSel.Entry
        }
        else {
            $chosen = Select-NewestCompatibleVersion -Versions $versions -TargetCore $TargetCore -MinVersion $null
            if (-not $chosen) {
                Fail "No version of plugin '$name' compatible with Jenkins core $TargetCore was found in the update-center dataset."
            }
            $entry = $versions.PSObject.Properties[$chosen].Value
        }

        # Apply a recorded optional floor (design D2): the plugin is in the set
        # via another path, so the optional minimum acts like a required one.
        # Pins are exempt - the audit reports the conflict instead.
        if ((-not $item.Pinned) -and $optionalMin.ContainsKey($name)) {
            $floor = $optionalMin[$name]
            if ((Compare-Version $chosen $floor) -lt 0) {
                $floorSel = Select-VersionForMinimum -Versions $versions -Minimum $floor -TargetCore $TargetCore
                if (($null -ne $floorSel) -and ((Compare-Version $floorSel.Chosen $chosen) -gt 0)) {
                    $chosen = $floorSel.Chosen
                    $entry = $floorSel.Entry
                }
                # An unsatisfiable floor is left to the audit to report.
            }
        }

        if ($item.FromRequest) { $reasons[$name] = 'requested' }
        elseif (-not $reasons.ContainsKey($name)) { $reasons[$name] = 'dependency' }

        if ($selected.ContainsKey($name) -and ((Compare-Version $chosen $selected[$name]) -gt 0)) {
            # An upgrade wins: re-resolve this plugin's dependencies at the new version.
            $depsProcessed.Remove("$name@$($selected[$name])")
            $selected[$name] = $chosen
            $selectedEntry[$name] = $entry
        }
        elseif (-not $selected.ContainsKey($name)) {
            $selected[$name] = $chosen
            $selectedEntry[$name] = $entry
        }
        else {
            $entry = $selectedEntry[$name]   # an equal/lower version lost the dedupe
        }

        $key = "$name@$($selected[$name])"
        if (-not $depsProcessed.ContainsKey($key)) {
            $depsProcessed[$key] = $true
            foreach ($dep in (Get-EntryDependencies -Entry $entry)) {
                if ($dep.optional) {
                    # Record the floor. When the optional plugin is already in
                    # the set and not pinned, route the floor through the queue
                    # so the standard upgrade machinery applies it (design D2).
                    $depName = [string]$dep.name
                    $depVer = [string]$dep.version
                    $prev = $optionalMin[$depName]
                    if ((-not $prev) -or ((Compare-Version $depVer $prev) -gt 0)) {
                        $optionalMin[$depName] = $depVer
                    }
                    if ($selected.ContainsKey($depName) -and (-not $pinned.ContainsKey($depName))) {
                        $queue.Enqueue(@{ Name = $depName; Pinned = $null; DepMin = $optionalMin[$depName]; FromRequest = $false })
                    }
                    continue
                }
                $queue.Enqueue(@{ Name = [string]$dep.name; Pinned = $null; DepMin = [string]$dep.version; FromRequest = $false })
            }
        }
    }

    return @{ Selected = $selected; SelectedEntry = $selectedEntry; Reasons = $reasons }
}

function Get-DependencyViolations {
    # Cross-checks the resolved set against the dataset the way Jenkins does
    # at plugin-load time: every required dependency must be present at or
    # above its declared minimum, and every optional dependency that IS in the
    # set must be at or above its declared minimum (missing optionals are
    # fine). Returns an array of human-readable violations; empty means clean.
    param($Selected, $SelectedEntry)
    $violations = @()
    foreach ($n in ($Selected.Keys | Sort-Object)) {
        $entry = $SelectedEntry[$n]
        foreach ($dep in (Get-EntryDependencies -Entry $entry)) {
            $depName = [string]$dep.name
            $depMin = [string]$dep.version
            $kind = 'requires'
            if ($dep.optional) {
                if (-not $Selected.ContainsKey($depName)) { continue }
                $kind = 'optionally requires'
            }
            if (-not $Selected.ContainsKey($depName)) {
                $violations += ("{0}@{1} {2} {3} >= {4} but {3} is not in the resolved set" -f $n, $Selected[$n], $kind, $depName, $depMin)
                continue
            }
            if ((Compare-Version $Selected[$depName] $depMin) -lt 0) {
                $violations += ("{0}@{1} {2} {3} >= {4} but {3}@{5} is selected" -f $n, $Selected[$n], $kind, $depName, $depMin, $Selected[$depName])
            }
        }
    }
    return $violations
}

# --- Self test (verification helper: comparisons + resolution scenarios) ------

if ($SelfTest) {
    $failures = 0
    function Assert-True {
        param($Condition, [string]$Message)
        if ($Condition) { Write-Host "PASS: $Message" -ForegroundColor Green }
        else { $script:failures++; Write-Host "FAIL: $Message" -ForegroundColor Red }
    }
    function Assert-FailMessage {
        param([scriptblock]$Block, [string]$ExpectedSubstring, [string]$Message)
        try {
            & $Block
            $script:failures++
            Write-Host "FAIL: $Message (no failure raised)" -ForegroundColor Red
        }
        catch {
            if ("$($_.Exception.Message)" -like "*$ExpectedSubstring*") {
                Write-Host "PASS: $Message" -ForegroundColor Green
            }
            else {
                $script:failures++
                Write-Host "FAIL: $Message (wrong message: $($_.Exception.Message))" -ForegroundColor Red
            }
        }
    }

    # -- version comparison --
    Assert-True ((Compare-Version '2.10' '2.9') -gt 0) "numeric compare: 2.10 > 2.9 (not lexicographic)"
    Assert-True ((Compare-Version '2.164.3' '2.506') -lt 0) "numeric compare: 2.164.3 < 2.506"
    Assert-True ((Compare-Version '2.506' '2.506.0') -eq 0) "padding: 2.506 == 2.506.0"
    Assert-True ((Compare-Version '1.5' '1.4.9') -gt 0) "numeric compare: 1.5 > 1.4.9"
    Assert-True (Test-CoreCompatible -RequiredCore '2.164.3' -TargetCore '2.506') "compatible: required 2.164.3 <= target 2.506"
    Assert-True (-not (Test-CoreCompatible -RequiredCore '2.520' -TargetCore '2.506')) "incompatible: required 2.520 > target 2.506"
    Assert-True ((ConvertTo-VersionTuple '2.6-beta-1')[1] -eq 6) "prefix parse: '2.6-beta-1' -> (2, 6, 0)"
    Assert-True ((Compare-Version '4.5.14-150.v7a_b_9d17134a_5' '4.5.14-269.vfa_2321039a_83') -lt 0) "hyphen separator: 4.5.14-150 < 4.5.14-269 (regression: '-' suffix was dropped by the parser)"
    Assert-True ((Compare-Version '2.30.1.80-261.v00c0e2618ec3' '2.30.1.82-277.v70ca_0b_877184') -lt 0) "deep component: 2.30.1.80-261 < 2.30.1.82-277 (regression: only the first 3 components were compared)"
    Assert-True ((Compare-Version '1.30' '1.30.1') -lt 0) "zero padding: 1.30 < 1.30.1"
    Assert-True ((Compare-Version '4002.v80ca_d0f47d7f' '4303.v8fa_2a_581f0a_6') -lt 0) "jenkins date versions: 4002.v80ca < 4303.v8fa"

    # -- resolution on a synthetic dataset --
    $syntheticJson = @'
{
  "plugins": {
    "app": {
      "1.0": { "requiredCore": "2.400", "dependencies": [
        { "name": "lib",   "optional": false, "version": "2.0" },
        { "name": "opt",   "optional": true,  "version": "1.0" },
        { "name": "base",  "optional": false, "version": "1.0" } ] }
    },
    "other": {
      "1.0": { "requiredCore": "2.350", "dependencies": [ { "name": "base", "optional": false, "version": "1.1" } ] }
    },
    "lib": {
      "1.5": { "requiredCore": "2.300", "dependencies": [] },
      "2.0": { "requiredCore": "2.450", "dependencies": [ { "name": "base", "optional": false, "version": "1.0" } ] },
      "3.0": { "requiredCore": "2.800", "dependencies": [ { "name": "base", "optional": false, "version": "2.0" } ] }
    },
    "base": {
      "1.0": { "requiredCore": "2.200", "dependencies": [] },
      "1.1": { "requiredCore": "2.210", "dependencies": [] },
      "2.0": { "requiredCore": "2.600", "dependencies": [] }
    },
    "toonew": {
      "1.0": { "requiredCore": "2.999", "dependencies": [] }
    },
    "needsnewlib": {
      "1.0": { "requiredCore": "2.400", "dependencies": [ { "name": "lib", "optional": false, "version": "3.0" } ] }
    },
    "lib2": {
      "2.0": { "requiredCore": "2.200", "dependencies": [] },
      "3.0": { "requiredCore": "2.800", "dependencies": [] },
      "3.5": { "requiredCore": "2.400", "dependencies": [] }
    },
    "needsfallback": {
      "1.0": { "requiredCore": "2.400", "dependencies": [ { "name": "lib2", "optional": false, "version": "3.0" } ] }
    },
    "agg": {
      "1.0": { "requiredCore": "2.400", "dependencies": [ { "name": "pipe", "optional": false, "version": "1.0" } ] }
    },
    "kube": {
      "1.0": { "requiredCore": "2.400", "dependencies": [
        { "name": "pipe", "optional": true,  "version": "2.0" },
        { "name": "ext",  "optional": true,  "version": "1.0" } ] }
    },
    "pipe": {
      "1.0": { "requiredCore": "2.300", "dependencies": [] },
      "2.0": { "requiredCore": "2.450", "dependencies": [ { "name": "base", "optional": false, "version": "1.1" } ] },
      "3.0": { "requiredCore": "2.800", "dependencies": [] }
    },
    "ext": {
      "1.0": { "requiredCore": "2.200", "dependencies": [] }
    }
  }
}
'@
    $script:FailAsThrow = $true
    $ds = ConvertFrom-Json $syntheticJson
    $target = '2.506'

    # chain + optional skip: app -> lib@2.0 (newest compatible >= 2.0) -> base@1.0; opt skipped
    $r1 = Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'app'; PinnedVersion = $null }) -TargetCore $target
    Assert-True (($r1.Selected.Keys.Count -eq 3) -and $r1.Selected.ContainsKey('opt') -eq $false) "resolution: optional dependency 'opt' skipped, chain app->lib->base resolved"
    Assert-True ($r1.Selected['lib'] -eq '2.0') "resolution: unpinned lib picks newest core-compatible >= declared (2.0, not 3.0 which needs core 2.800)"
    Assert-True ($r1.Selected['base'] -eq '1.0') "resolution: transitive dep base picked at declared 1.0"
    Assert-True (($r1.Reasons['app'] -eq 'requested') -and ($r1.Reasons['lib'] -eq 'dependency')) "resolution: requested vs dependency reasons tracked"

    # dedupe highest: app declares base>=1.0, other declares base>=1.1 -> base 1.1 once
    $r2 = Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'app'; PinnedVersion = $null }, @{ Name = 'other'; PinnedVersion = $null }) -TargetCore $target
    Assert-True (($r2.Selected['base'] -eq '1.1') -and (@($r2.Selected.Keys | Where-Object { $_ -eq 'base' }).Count -eq 1)) "resolution: conflicting dependency minimums dedupe to highest (base 1.1), single entry"

    # pin to compatible version downloads exactly that version
    $r3 = Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'lib'; PinnedVersion = '1.5' }) -TargetCore $target
    Assert-True ($r3.Selected['lib'] -eq '1.5') "resolution: pinned version used exactly (lib 1.5), not upgraded"

    # declared dependency version incompatible with core -> newest compatible >= declared
    $r4 = Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'needsfallback'; PinnedVersion = $null }) -TargetCore $target
    Assert-True ($r4.Selected['lib2'] -eq '3.5') "resolution: declared dep 3.0 needs core 2.800 -> falls back to newest compatible >= declared (3.5)"

    # optional minimum enforced when the optional plugin is already in the set (design D2)
    $r5 = Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'agg'; PinnedVersion = $null }, @{ Name = 'kube'; PinnedVersion = $null }) -TargetCore $target
    Assert-True ($r5.Selected['pipe'] -eq '2.0') "optional floor: pipe pinned-as-declared 1.0 upgraded to 2.0 by kube's optional >= 2.0 (3.0 needs core 2.800)"
    Assert-True ($r5.Selected['base'] -eq '1.1') "optional floor cascade: upgraded pipe@2.0 pulls base >= 1.1"
    Assert-True ($r5.Selected.ContainsKey('ext') -eq $false) "optional floor: absent optional 'ext' stays absent"

    # explicit pin stays exact even below an optional minimum; the audit reports it
    $r6 = Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'kube'; PinnedVersion = $null }, @{ Name = 'pipe'; PinnedVersion = '1.0' }) -TargetCore $target
    Assert-True ($r6.Selected['pipe'] -eq '1.0') "optional floor: explicit pin (pipe:1.0) stays exact, not upgraded"

    # post-resolution audit
    Assert-True ((@(Get-DependencyViolations -Selected $r5.Selected -SelectedEntry $r5.SelectedEntry)).Count -eq 0) "audit: clean resolved set (r5) reports no violations"
    Assert-True ((@(Get-DependencyViolations -Selected $r1.Selected -SelectedEntry $r1.SelectedEntry)).Count -eq 0) "audit: clean resolved set (r1) reports no violations"
    $v6 = @(Get-DependencyViolations -Selected $r6.Selected -SelectedEntry $r6.SelectedEntry)
    Assert-True (($v6 | Where-Object { $_ -like 'kube@1.0 optionally requires pipe >= 2.0 but pipe@1.0 is selected' }).Count -eq 1) "audit: pin below an optional minimum is reported naming the pair"
    $badSel = @{ 'app' = '1.0'; 'lib' = '2.0' }
    $badEntry = @{ 'app' = $ds.plugins.app.'1.0'; 'lib' = $ds.plugins.lib.'2.0' }
    $v7 = @(Get-DependencyViolations -Selected $badSel -SelectedEntry $badEntry)
    Assert-True (($v7 | Where-Object { $_ -like '*base is not in the resolved set*' }).Count -ge 1) "audit: missing required dependency is reported naming the pair"

    # failure paths
    Assert-FailMessage -Block { Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'ghost'; PinnedVersion = $null }) -TargetCore $target } -ExpectedSubstring "Unknown plugin 'ghost'" "resolution: unknown plugin fails naming the plugin"
    Assert-FailMessage -Block { Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'lib'; PinnedVersion = '3.0' }) -TargetCore $target } -ExpectedSubstring "requires Jenkins core 2.800" "resolution: incompatible pin fails naming plugin, version, required core"
    Assert-FailMessage -Block { Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'toonew'; PinnedVersion = $null }) -TargetCore $target } -ExpectedSubstring "No version of plugin 'toonew' compatible" "resolution: no compatible version fails naming plugin and target"
    Assert-FailMessage -Block { Resolve-PluginSet -Dataset $ds -Requested @(@{ Name = 'needsnewlib'; PinnedVersion = $null }) -TargetCore $target } -ExpectedSubstring "at version >= 3.0" "resolution: unsatisfiable dependency minimum fails with constraint"

    $script:FailAsThrow = $false
    if ($failures -gt 0) { exit 1 }
    Write-Host "All self-tests passed."
    exit 0
}

# --- Main -------------------------------------------------------------------

Write-Info "download-plugins.ps1 - Jenkins air-gap plugin downloader"
Write-Info ("Parameters: PluginsFile='{0}'  OutputDirectory='{1}'  JenkinsVersion='{2}'  RefreshUCData={3}  Proxy='{4}'" -f `
        $PluginsPath, $OutputPath, $JenkinsVersion, [bool]$RefreshUCData, $Proxy)

$requested = Read-PluginList -Path $PluginsPath
if ($requested.Count -eq 0) {
    Write-Info "No plugins requested in $PluginsFile - nothing to do."
    exit 0
}
Write-Info ("Requested plugins: {0}" -f (($requested | ForEach-Object { $_.Name }) -join ', '))

$dataset = Get-UpdateCenterDataset -Refresh:$RefreshUCData
if (-not $dataset.PSObject.Properties['plugins']) {
    Fail "Update-center dataset at $DatasetPath has no 'plugins' section (corrupted cache?). Re-run with -RefreshUCData."
}

$resolved = Resolve-PluginSet -Dataset $dataset -Requested $requested -TargetCore $JenkinsVersion
$selected = $resolved.Selected
$selectedEntry = $resolved.SelectedEntry
$reasons = $resolved.Reasons

# --- Post-resolution audit (fail fast, before any download) ------------------

$violations = @(Get-DependencyViolations -Selected $selected -SelectedEntry $selectedEntry)
if ($violations.Count -gt 0) {
    Fail ("Resolved set violates {0} dependency minimum(s) - the bundle would fail to load in Jenkins:`n  - {1}" -f $violations.Count, ($violations -join "`n  - "))
}

# --- Downloads ---------------------------------------------------------------

if (-not (Test-Path -LiteralPath $OutputPath)) {
    New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
}

$names = @($selected.Keys | Sort-Object)
Write-Info ""
Write-Info ("Resolved {0} plugins for Jenkins core {1}:" -f $names.Count, $JenkinsVersion)
foreach ($n in $names) {
    Write-Info ("  {0} @ {1}  [{2}]" -f $n, $selected[$n], $reasons[$n])
}

$index = 0
foreach ($n in $names) {
    $index++
    $entry = $selectedEntry[$n]
    $version = $selected[$n]

    $urlProp = $entry.PSObject.Properties['url']
    if ($urlProp -and $urlProp.Value) { $url = [string]$urlProp.Value } else { $url = ($DownloadUrlPattern -f $n, $version) }

    $digestProp = $entry.PSObject.Properties['sha256']
    if ((-not $digestProp) -or [string]::IsNullOrWhiteSpace([string]$digestProp.Value)) {
        Fail "Update-center dataset has no sha256 digest for plugin '$n' version $version - cannot verify the download."
    }
    $expectedDigest = [string]$digestProp.Value

    $tmpFile = Join-Path $OutputPath "$n.jpi.tmp"
    Write-Info ("[{0}/{1}] downloading {2}@{3}" -f $index, $names.Count, $n, $version)
    Invoke-ControlledDownload -Url $url -Destination $tmpFile

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead($tmpFile)
        try { $hashBytes = $sha256.ComputeHash($stream) } finally { $stream.Dispose() }
    }
    finally { $sha256.Dispose() }
    $actualDigest = [Convert]::ToBase64String($hashBytes)

    if ($actualDigest -ne $expectedDigest) {
        Remove-Item -LiteralPath $tmpFile -Force -ErrorAction SilentlyContinue
        Fail "SHA-256 mismatch for plugin '$n' version $version (downloaded $actualDigest, expected $expectedDigest). The file was not kept."
    }

    $final = Join-Path $OutputPath "$n.jpi"
    Move-Item -Force -Path $tmpFile -Destination $final
}

# --- Manifest (written only after the complete set succeeded) -----------------

$manifestEntries = @()
foreach ($n in $names) {
    $entry = $selectedEntry[$n]
    $urlProp = $entry.PSObject.Properties['url']
    if ($urlProp -and $urlProp.Value) { $entryUrl = [string]$urlProp.Value } else { $entryUrl = ($DownloadUrlPattern -f $n, $selected[$n]) }
    $manifestEntries += [ordered]@{
        name    = $n
        version = $selected[$n]
        sha256  = [string]$entry.sha256
        url     = $entryUrl
        source  = $reasons[$n]
    }
}
$manifest = [ordered]@{
    generated      = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    jenkinsVersion = $JenkinsVersion
    pluginCount    = $manifestEntries.Count
    plugins        = $manifestEntries
}
$manifestPath = Join-Path $OutputPath "plugins-manifest.json"
$manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

Write-Info ""
Write-Info ("Done. {0} verified plugins in '{1}'. Manifest: {2}" -f $names.Count, $OutputPath, $manifestPath)
exit 0
