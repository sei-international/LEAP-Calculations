# LEAP: Low Emissions Analysis Platform. Calculation engine (LEAPCalc).
# https://leap.sei.org
# Author: Charles Heaps (leap@sei.org)
# Copyright (c) Stockholm Environment Institute
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in
# compliance with the License. You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is
# distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and limitations under the License.

<#
    Generate-LEAPBuildStamp.ps1  -  build-time source-stamp injection for LEAP.

    Hashes the LEAP source tree and writes <repo>\LEAPBuildStamp.inc: a Pascal const
    block that is git-ignored and pulled into the build by LEAPBuildStamp.pas. Both
    Leap.exe and LEAPCalc.exe compile it in, so LEAP can verify at runtime that the
    LEAPCalc.exe sitting next to it was built from the SAME sources.

    Why this matters: Leap.exe dispatches Calculate to N LEAPCalc.exe worker processes.
    The two binaries share their calc sources but NOT their compiler settings - range and
    overflow checking are ON in Leap.dproj and absent from LEAPCalc.dproj - so a stale
    worker is the side that wraps silently and returns a confident, reproducible, WRONG
    answer (see the WATCH block at the top of _leapcalc\LEAPCalc.dpr). A mismatch must drop
    the IDE back to serial in-process calculation rather than trust those workers.

    Wired as a Delphi PreBuildEvent in BOTH Leap.dproj and _leapcalc\LEAPCalc.dproj, so it
    runs for IDE and command-line (msbuild / Build-Leap.ps1 / build_LEAPCalc.bat) builds.

    KEY PROPERTY - only rewrites the .inc when the HASH changes. The two exes are built
    minutes apart; if this file were rewritten on every build (e.g. because it carries a
    timestamp) the second build would embed a different stamp and the two would never
    match. Comparison is against the parsed old hash, never the whole file text.

    Never fails the build: any error yields an empty BuildStampHash plus a warning and
    exit 0, so the project still compiles. An empty stamp is treated by the runtime check
    as "unverifiable", which also falls back to serial - it never passes as a match.
#>
param(
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'

# Repo root = parent of this script's folder (script lives in <repo>\Build).
$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $OutFile) { $OutFile = Join-Path $repoRoot 'LEAPBuildStamp.inc' }

# Read the hash out of an existing .inc so we can compare hash-to-hash rather than
# file-to-file (the UTC line differs on every regeneration by design).
function Get-ExistingHash([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        foreach ($line in Get-Content -LiteralPath $Path) {
            if ($line -match "BuildStampHash\s*=\s*'([0-9A-Fa-f]*)'") { return $matches[1] }
        }
    }
    catch { }
    return $null
}

$hash  = ''
$count = 0

try {
    # Source kinds that reach either binary. *.dproj is deliberately NOT hashed: the IDE
    # rewrites project files on unrelated actions, and the two projects legitimately
    # differ from each other, so including them would produce constant false mismatches.
    $includeExt = @('.pas', '.dfm', '.inc', '.dpr')

    # Where compiled source actually lives. This is a WHITELIST of roots rather than a
    # whole-tree walk with exclusions, because the repo also contains complete SECOND
    # COPIES of the sources that must never influence the stamp - notably git worktrees
    # under .claude\worktrees\ (595 .pas files of some other branch), plus _stash\ and
    # HTMLZip\. A whole-tree hash picked all of those up: 1187 files / 227 MB / 4.7 s per
    # build, and a stamp that changed when an unrelated branch was checked out in a
    # worktree. The whitelist below is 531 files / 69 MB / ~0.3 s.
    #
    # It is exactly the set the two projects compile from:
    #   <root>       top level only - the bulk of the units, plus LEAP2000.INC and Leap.dpr
    #   engine\      the units of the calculations (on BOTH projects' DCC_UnitSearchPath)
    #   Screens\     the supporting forms of the LEAP program (on Leap.dproj's DCC_UnitSearchPath)
    #   API\         Auto_LEAP* COM wrappers (referenced by Leap.dpr)
    #   _leapcalc\     LEAPCalc.dpr
    #   vendor-patches\  patched third-party units both .dpr files name with `in '...'`
    #                    (gnugettext, StConst, taskdialog, the TMS MCP pipe units, ...).
    #                    Added 2026-10-19; until then edits to them did not change the stamp.
    # Leap.dproj's only non-default search paths are \engine and \Screens, and the `in '...'` clauses
    # reference only <root>, API, engine, Screens and vendor-patches - so a unit outside these roots
    # cannot reach either binary. If a new source root is ever added to either project's
    # search path, add it here too.
    $sourceRoots = @('engine', 'Screens', 'API', '_leapcalc', 'vendor-patches')

    # Files that must not contribute even when they sit in a hashed root.
    $excludeFiles = @(
        'leapbuildstamp.inc',   # our own output - including it makes the hash a
                                # fixed point that never converges
        'leapsecrets.inc'       # machine-local, git-ignored, cannot affect calc results
    )
    # Delphi leaves backup copies of edited units under these; they are not compiled.
    # Under vendor-patches, TeeChart\ (reference copies; TeeChart links from its package DCUs)
    # and TMSAIStudio\stock\ (the unpatched originals) are never compiled.
    $excludeDirs = @('__history\', '__recovery\', 'vendor-patches\teechart\', 'vendor-patches\tmsaistudio\stock\')

    $rootPrefix = (Join-Path $repoRoot '').ToLowerInvariant()

    # Top level of the repo is deliberately NON-recursive; the named roots are recursive.
    $raw = @(Get-ChildItem -LiteralPath $repoRoot -File -Force -ErrorAction SilentlyContinue)
    foreach ($d in $sourceRoots) {
        $p = Join-Path $repoRoot $d
        if (Test-Path -LiteralPath $p) {
            $raw += @(Get-ChildItem -LiteralPath $p -Recurse -File -Force -ErrorAction SilentlyContinue)
        }
    }

    $files = $raw |
        Where-Object { $includeExt -contains $_.Extension.ToLowerInvariant() } |
        ForEach-Object {
            $rel = $_.FullName.ToLowerInvariant()
            if ($rel.StartsWith($rootPrefix)) { $rel = $rel.Substring($rootPrefix.Length) }
            [pscustomobject]@{ Rel = $rel; Full = $_.FullName }
        } |
        Where-Object {
            $r = $_.Rel
            if ($excludeFiles -contains $r) { return $false }
            foreach ($d in $excludeDirs) { if ($r.StartsWith($d) -or $r.Contains('\' + $d)) { return $false } }
            return $true
        } |
        Sort-Object -Property Rel -Culture ([System.Globalization.CultureInfo]::InvariantCulture)

    # One incremental SHA-256 over  <relative path> LF <file bytes>  for every file in
    # sorted order. Hashing the path as well as the content means a pure rename is a
    # change, which it is.
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        foreach ($f in $files) {
            $nameBytes = [System.Text.Encoding]::UTF8.GetBytes($f.Rel + "`n")
            [void]$sha.TransformBlock($nameBytes, 0, $nameBytes.Length, $null, 0)
            $bytes = [System.IO.File]::ReadAllBytes($f.Full)
            if ($bytes.Length -gt 0) {
                [void]$sha.TransformBlock($bytes, 0, $bytes.Length, $null, 0)
            }
            $count++
        }
        [void]$sha.TransformFinalBlock([byte[]]::new(0), 0, 0)
        # First 16 hex chars (64 bits) - ample to catch an accidentally stale build, and
        # short enough to read in a log line or paste into a bug report.
        $hash = (($sha.Hash | ForEach-Object { $_.ToString('X2') }) -join '').Substring(0, 16)
    }
    finally { $sha.Dispose() }
}
catch {
    Write-Warning "LEAP build stamp generation failed: $($_.Exception.Message)"
    Write-Warning "Emitting an EMPTY stamp - LEAP will report the worker as unverifiable and calculate serially."
    $hash  = ''
    $count = 0
}

$existing = Get-ExistingHash $OutFile
if (($null -ne $existing) -and ($existing -eq $hash)) {
    # Unchanged sources. Leave the file completely alone so the exe built next embeds the
    # same stamp (and the same UTC) as the one built before it. This is the whole trick.
    Write-Host "$OutFile already up to date (stamp $hash, $count files)"
    exit 0
}

$utc = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss') + 'Z'

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('{ AUTO-GENERATED - DO NOT EDIT, DO NOT COMMIT.')
[void]$sb.AppendLine('  Written by Build\Generate-LEAPBuildStamp.ps1 (a PreBuildEvent in both')
[void]$sb.AppendLine('  Leap.dproj and _leapcalc\LEAPCalc.dproj) from a SHA-256 of the source tree.')
[void]$sb.AppendLine('  Rewritten ONLY when the hash changes, so Leap.exe and LEAPCalc.exe built')
[void]$sb.AppendLine('  from the same sources carry identical values. Included by LEAPBuildStamp.pas. }')
[void]$sb.AppendLine(("  BuildStampHash  = '{0}';" -f $hash))
[void]$sb.AppendLine(("  BuildStampUTC   = '{0}';" -f $utc))
[void]$sb.AppendLine(("  BuildStampFiles = {0};" -f $count))

Set-Content -LiteralPath $OutFile -Value $sb.ToString() -Encoding Ascii -NoNewline
Write-Host "Generated $OutFile (stamp $hash, $count files)"
exit 0
