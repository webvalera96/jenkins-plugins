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
# Jenkins core and plugin versions are dotted-numeric in practice ("2.506",
# "2.164.3", "5.7.1"). Parse the leading dotted-numeric prefix into a
# (major, minor, patch) tuple; never compare version strings directly,
# because "2.10" sorts below "2.9" as text.

function ConvertTo-VersionTuple {
    param([string]$Version)
    $parts = @()
    if ($Version) {
        foreach ($segment in ($Version -split '\.')) {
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
    param([string]$A, [string]$B)
    $ta = ConvertTo-VersionTuple $A
    $tb = ConvertTo-VersionTuple $B
    for ($i = 0; $i -lt 3; $i++) {
        if ($ta[$i] -lt $tb[$i]) { return -1 }
        if ($ta[$i] -gt $tb[$i]) { return 1 }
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

# --- Resolution ---------------------------------------------------------------

function Resolve-PluginSet {
    # Walks the requested plugins and their non-optional dependencies, choosing
    # versions compatible with $TargetCore. Dependency versions are taken as
    # declared, falling back to the newest compatible >= declared version only
    # when the declared one needs a newer core (design D3). Returns
    #   @{ Selected = name->version; SelectedEntry = name->dataset entry; Reasons = name->requested|dependency }
    # Fails (Fail) on unknown plugins, impossible pins, or unresolvable constraints.
    param($Dataset, $Requested, [string]$TargetCore)

    $selected = @{}        # name -> chosen version
    $selectedEntry = @{}   # name -> dataset entry for the chosen version
    $reasons = @{}         # name -> 'requested' | 'dependency'
    $depsProcessed = @{}   # "name@version" -> $true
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
        }
        elseif ($item.DepMin) {
            # Dependency: use the declared version as-is when it is compatible;
            # otherwise fall back to the newest compatible >= declared.
            $chosen = $null
            $prop = $versions.PSObject.Properties[$item.DepMin]
            if ($prop) {
                $candidate = $prop.Value
                $rc = [string]$candidate.requiredCore
                if ([string]::IsNullOrWhiteSpace($rc)) { $rc = "1.0" }
                if (Test-CoreCompatible -RequiredCore $rc -TargetCore $TargetCore) {
                    $chosen = $item.DepMin
                    $entry = $candidate
                }
            }
            if (-not $chosen) {
                $chosen = Select-NewestCompatibleVersion -Versions $versions -TargetCore $TargetCore -MinVersion $item.DepMin
                if (-not $chosen) {
                    Fail "No version of plugin '$name' compatible with Jenkins core $TargetCore at version >= $($item.DepMin) was found in the update-center dataset."
                }
                $entry = $versions.PSObject.Properties[$chosen].Value
            }
        }
        else {
            $chosen = Select-NewestCompatibleVersion -Versions $versions -TargetCore $TargetCore -MinVersion $null
            if (-not $chosen) {
                Fail "No version of plugin '$name' compatible with Jenkins core $TargetCore was found in the update-center dataset."
            }
            $entry = $versions.PSObject.Properties[$chosen].Value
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
                if ($dep.optional) { continue }
                $queue.Enqueue(@{ Name = [string]$dep.name; Pinned = $null; DepMin = [string]$dep.version; FromRequest = $false })
            }
        }
    }

    return @{ Selected = $selected; SelectedEntry = $selectedEntry; Reasons = $reasons }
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
