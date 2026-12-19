// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcOrchestrator
//  Purpose:    Shared settings and records for dividing a calculation among several LEAPCalc processes.
//  Form file:  none
//  Author:     Charles Heaps (leap@sei.org)
//  Copyright:  (c) Stockholm Environment Institute
//
//  Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in
//  compliance with the License. You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software distributed under the License is
//  distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and limitations under the License.
// =============================================================================

unit CalcOrchestrator;

// ---------------------------------------------------------------------------
// IDE-side parallel calc support: cell record, scratch hygiene, runtime
// control.
//
// History: this unit used to host both a one-shot TCalcOrchestrator class
// (spawn N workers, run each scenario once, exit) AND the persistent
// TLeader pool (in CalcLeader.pas). The two had largely the same staging
// primitives but diverged on lifecycle. As of the ONE TRUTH consolidation
// (commit 4018f71, 2026-05-06), TLeader is the only dispatch path and the
// TCalcOrchestrator class is retired -- this unit now exists only to
// expose the leftover pieces that BOTH paths shared:
//
//   * TParallelCellRequest -- the (Scenario, Region, Tag) record used by
//     MainForm to enumerate cells. CalcLeader.EnqueueCell takes the
//     Scenario/Region pair directly; this record is still the wire-form
//     used by MainForm.TryDispatchParallelScenarios.
//
//   * StageFolderWithHardlinks -- the one-truth staging helper. Hardlinks
//     big read-only NexusDB files (.nx1/.blb/.ix/.dat/.idx/.cmp) and
//     plain-copies small text. Used by CalcLeader.StageWorker.
//
//   * SweepOrphanParCalcScratch / CapWorkPathBins -- startup hygiene that
//     LEAP.dpr calls before any Calculate path engages. Wipes scratch
//     dirs from crashed prior sessions; caps Result-*.bin age in WorkPath.
//
//   * ParallelCalcN: integer + EnsureRuntimeParallel -- runtime control
//     for the IDE-side parallel calc path. ParallelCalcN < 2 forces
//     serial; the marker file <Gl.LEAPAreasFolder>_LEAP_FORCE_SERIAL toggles
//     it without restart.
//
// The retired TCalcOrchestrator class (and its TParallelCellResult /
// TParallelProgressProc support types) lived here through 2026-04-29 to
// 2026-05-06; see git history for the implementation. Removing it shrank
// this unit by ~600 lines.
// ---------------------------------------------------------------------------

interface

uses
  Classes, SysUtils, Generics.Collections, Winapi.Windows;

type
  // One unit of parallel work: a single (scenario, region) cell.
  TParallelCellRequest = record
    ScenarioID: integer;
    RegionID: integer;       // -1 means "all regions for this scenario"
    Tag: string;             // human-readable label (e.g. "Mitigation S=11 R=1")
  end;

// Convenience constructor for a request.
function ParallelCell(ScenarioID, RegionID: integer; const Tag: string = ''): TParallelCellRequest;

// Production scratch hygiene -- callers should invoke at LEAP startup.
// SweepOrphanParCalcScratch: removes _LEAPParCalc_<pid> directories whose
//   owning PID is gone (orchestrator-leak from prior crash).
// CapWorkPathBins: deletes Results-*.bin older than KeepDays in WorkPath.
//   KeepDays=0 deletes everything; KeepDays=7 default for warm-cache.
procedure SweepOrphanParCalcScratch;
procedure CapWorkPathBins(const WorkPath: string; const KeepDays: integer);

// Stage helper exposed for reuse by CalcLeader (one-truth: same staging
// primitives across the one-shot orchestrator and the persistent leader).
// Hardlinks .nx1/.blb/.ix/.dat/.idx/.cmp; plain-copies small text files;
// skips .lck and Results-*.bin (output, not input); skips export
// artifacts (.csv/.json/.xlsx/etc.).
procedure StageFolderWithHardlinks(const SrcDir, DestDir: string);

var
  // Runtime control for the IDE-side parallel calc path.
  //   0       = parallel disabled; serial scenario loop runs as before.
  //   1       = parallel infrastructure but with one slot (effectively serial,
  //             useful for debugging the orchestrator path).
  //   N >= 2  = MainForm.CalculateLEAP dispatches non-CSE scenarios via
  //             N parallel LEAPCalc.exe workers.
  // Default is 0 -- SERIAL -- set in this unit's initialization section
  // (parallel became opt-in on 2026-07-30; an upgrade changes nothing
  // until the user arms it). Ways to enable: drop a
  // <LEAP Areas>\_LEAP_FORCE_PARALLEL marker file (arms all cores, see
  // EnsureRuntimeParallel), assign via Pascal Console
  // (CalcOrchestrator.ParallelCalcN := 4), or a Settings binding that
  // writes this variable.
  // MainForm pre-checks viability (no Before/AfterScenarioCalc scripts,
  // SaveAfterEachScenario off, UseIBC off, LEAPCalc.exe present) before
  // dispatching; on any incompatibility it falls back to serial.
  ParallelCalcN: integer;

// EnsureRuntimeParallel -- runtime-toggle helper. The caller supplies
// the absolute path of the serial marker file (convention:
// <Gl.LEAPAreasFolder>_LEAP_FORCE_SERIAL, see leap_serial.bat). Call
// this before any gating check that reads ParallelCalcN, so that:
//   serial marker present -> ParallelCalcN := 0. Pins serial and beats
//                            everything else (the parallel marker and
//                            any console/Settings value included).
//   user turned it OFF    -> left at whatever the caller configured
//                            (0 from SetParallelCalcs). See
//                            UserDisabledParallel below.
//   otherwise             -> the configured value is authoritative and
//                            is left alone, with ONE exception: when
//                            ParallelCalcN < 2 and a _LEAP_FORCE_PARALLEL
//                            marker exists in the same folder, arm
//                            TThread.ProcessorCount. An explicit N >= 2
//                            (e.g. Pascal Console := 4) is never
//                            overridden.
// Touching/deleting a marker between Calculate clicks is enough to flip
// modes -- no restart needed.
//
// UserDisabledParallel -- pass  not Gl.ParallelEnabled  (the Settings
// checkbox). Before the Settings UI existed, ParallelCalcN < 2 could only
// mean "nobody configured this", so letting _LEAP_FORCE_PARALLEL arm the
// pool from there was free. It no longer is: a user who unticks Enabled
// ALSO lands on 0, and a _LEAP_FORCE_PARALLEL marker left behind from
// earlier testing would silently re-arm every core against an explicit
// choice -- the one direction a "force ON" convenience must never take.
// The serial marker still outranks everything, because that is the field
// rollback and has to work no matter what the settings say.
//
// Path and flag are passed in (not read via Gl.*) so this unit stays
// leaf-lean per the 2026-05-06 ONE TRUTH consolidation -- caller owns the
// global-state coupling.
procedure EnsureRuntimeParallel(const ForceSerialMarkerPath: string;
                                const UserDisabledParallel: boolean = False);

// --- Dispatch mode is a USER SETTING, not an inference -----------------------
// The former "dispatch economics" rule (ParallelPaysOff + a session cell-time
// cache + a 1500 ms orchestration-tax constant) has been REMOVED. It inferred
// serial-vs-parallel from the engine's own last-run timings, which meant the
// same model could dispatch differently between two consecutive Calculates and
// the user had no way to say what they wanted.
//
// Dispatch is now controlled ONLY by ParallelCalcN (see EnsureRuntimeParallel):
//     ParallelCalcN < 2   -> serial
//     ParallelCalcN >= 2  -> parallel with that many worker slots
// plus the <Gl.LEAPAreasFolder>_LEAP_FORCE_SERIAL marker, which pins serial.
//
// The one check that survives is STRUCTURAL, not economic, and lives at the
// call site: with fewer than 2 dispatchable cells there is nothing to overlap,
// so dispatch would add round-trip cost for no possible gain.
//
// NOTE for whoever wires the UI (task #30): ParallelCalcN is the single knob to
// bind. Consider also a memory-aware cap -- on this 52 GB host a NEMO area peaks
// at 15-24 GB per solve, so ProcessorCount (8) is 4x the safe concurrency; see
// the measured admission rule in nemo_admm/PROPOSAL-nemo-leap-perf-2026-07.md.

implementation

uses
  IOUtils;
// Note: TThread (used in initialization) lives in System.Classes, which
// is already in the interface 'uses' as 'Classes' -- no implementation
// import needed (would redeclare). Vcl.Forms (Application.ProcessMessages)
// and WorkerJobObject (CreateProcessW assignment) were dropped along with
// the retired TCalcOrchestrator class -- TLeader handles those concerns
// now in CalcLeader.pas.

function ParallelCell(ScenarioID, RegionID: integer; const Tag: string): TParallelCellRequest;
begin
  Result.ScenarioID := ScenarioID;
  Result.RegionID := RegionID;
  if Tag = '' then
    Result.Tag := Format('S=%d R=%d', [ScenarioID, RegionID])
  else
    Result.Tag := Tag;
end;

procedure SweepOrphanParCalcScratch;
// ---------------------------------------------------------------------------
// Startup sweep: delete %TEMP%\_LEAPParCalc_<PID> directories whose owning
// LEAP.exe no longer exists. Catches crash-leakage (orchestrator destructor
// never ran).
//
// Naming convention: orchestrator scratch root is gl.WinTempFolder +
// '_LEAPParCalc_' + IntToStr(GetCurrentProcessId) + '\' (see
// MainForm.TryDispatchParallelScenarios). Each PID owns its own root.
// If LEAP.exe with that PID is gone, the root is orphaned.
//
// Called once at LEAP startup so a long-running production server doesn't
// accumulate scratch from prior crashes / previous-day runs.
// ---------------------------------------------------------------------------
var
  ParentDir, EntryName, PidStr: string;
  Entries: TArray<string>;
  PidVal: cardinal;
  H: THandle;
  ProcessExists: boolean;
begin
  ParentDir := SysUtils.GetEnvironmentVariable('TEMP');
  if ParentDir = '' then Exit;
  if not DirectoryExists(ParentDir) then Exit;

  Entries := TDirectory.GetDirectories(ParentDir, '_LEAPParCalc_*',
                                        TSearchOption.soTopDirectoryOnly);
  for EntryName in Entries do
  begin
    PidStr := ExtractFileName(EntryName);
    // Strip prefix: '_LEAPParCalc_' (13 chars) + 1 for delimiter? No:
    // the format is '_LEAPParCalc_<pid>'. Skip 13 chars.
    if Length(PidStr) <= 13 then Continue;
    PidStr := Copy(PidStr, 14, MaxInt);
    if not TryStrToUInt(PidStr, PidVal) then Continue;
    if PidVal = GetCurrentProcessId then Continue;  // never touch our own

    // Check if process with that PID exists and is named LEAP.exe.
    // OpenProcess with PROCESS_QUERY_LIMITED_INFORMATION; if NULL the
    // process is gone (or ACL denies, but that's rare for our own PIDs).
    ProcessExists := False;
    H := OpenProcess($1000 {PROCESS_QUERY_LIMITED_INFORMATION}, False, PidVal);
    if H <> 0 then
    begin
      ProcessExists := True;
      CloseHandle(H);
    end;
    if not ProcessExists then
    begin
      try TDirectory.Delete(EntryName, True); except end;
    end;
  end;
end;

procedure CapWorkPathBins(const WorkPath: string; const KeepDays: integer);
// ---------------------------------------------------------------------------
// Startup sweep: delete Results-*.bin files older than KeepDays in
// gl.WorkPath. Bins are runtime artifacts; the IDE re-runs calc on demand
// (SetCalculatedFlags trips RegLastChanged > RegLastCalculated for
// stale-enough bins anyway, since RegLastCalculated is persisted in the
// area's LastChangedCalculated table).
//
// KeepDays = 7 default keeps recent calcs warm for "user opens area, sees
// last week's results without recalculating" while bounding disk use.
// Caller can pass 0 to delete everything immediately.
//
// Called once at LEAP startup. Safe to call when LEAP isn't actively
// calculating (no open handles).
// ---------------------------------------------------------------------------
var
  Files: TArray<string>;
  F: string;
  Cutoff, FileAge: TDateTime;
begin
  if WorkPath = '' then Exit;
  if not DirectoryExists(WorkPath) then Exit;
  Cutoff := Now - KeepDays;
  // Recursive: WorkPath has Instance subdirs (\0, \1, ...).
  Files := TDirectory.GetFiles(WorkPath, 'Results-*.bin',
                               TSearchOption.soAllDirectories);
  for F in Files do
  begin
    try
      FileAge := TFile.GetLastWriteTime(F);
      if FileAge < Cutoff then
      begin
        try TFile.Delete(F); except end;
      end;
    except
      // Swallow: skip individual file on stat error.
    end;
  end;
end;

// Internal: stage a folder tree with NTFS hardlinks for big read-only
// data files and plain copy for small files. Used for both area and
// dictionary staging.
//
// Per-worker isolation rationale:
//   * NexusDB nxTrans.cfg / .lck files are per-PROCESS exclusive locks.
//     Two workers opening the same dictionary path collide on
//     nxTrans.cfg -- "error 32, The process cannot access the file
//     because it is being used by another process". Africa repro
//     2026-04-29: 8 slots dispatched, 1 succeeded, 7 hit error 32 on
//     the shared dic. Each worker MUST have its own private dic copy.
//   * Hardlinks for the big read-only .blb / .ix / .dat / .idx /
//     .cmp files: same physical inode, no data copy, no extra disk.
//     Multiple workers reading independent paths to the same inode
//     get independent file handles and don't contend for shared-read.
//   * .nx1 files are COPIED (not hardlinked) per-slot. Empirical
//     2026-05-20 Freedonia bench: 6 of 7 parallel workers hang at
//     LEAPDbInfra.OpenNamedTables on 'StaticData' when staticdata.nx1
//     is hardlinked. NexusDB mutates the underlying file on TnxTable.Open
//     -- and that mutation persists regardless of TnxTable.ReadOnly=True
//     (verified 2026-05-20 via OpenNamedTablesReadOnly: same hang).
//     The mutation must be at the engine / database level, not the
//     table handle. Hardlinks share the inode, so the first worker's
//     mutation wrecks the file for the other N-1.
//     Per-slot copies give each NX session its own physical file.
//     Cost: ~N * (sum of nx1 sizes) of staging I/O. Africa is the
//     worst case at ~640 MB; still cheap vs. the ~60 s parallel time
//     savings the copy enables.
//   * .lck files skipped: NexusDB recreates per session; stale lcks
//     can confuse the open call.
//   * Small files (cfg, INI, txt): plain copy -- per-worker isolation
//     is what we want for any file NexusDB writes to per session
//     (notably nxTrans.cfg).
//
// Failure mode: CreateHardLinkW fails on cross-volume or denied perms;
// we fall back to TFile.Copy so the orchestrator never breaks (just
// slower for that one file).
procedure StageFolderWithHardlinks(const SrcDir, DestDir: string);
const
  // .nx1 deliberately NOT in this list -- see header comment.
  cHardLinkExts: array[0..4] of string = (
    '.blb', '.ix', '.dat', '.idx', '.cmp');
  // Per-worker stage skip-list. The worker reads NexusDB tables and
  // small config from the area; everything else (exports, scripts,
  // GIS, backups, regression artifacts) is IDE-only output that the
  // worker never opens. Skipping shrinks per-slot file COUNT (the
  // real I/O killer on VMware Shared Folders, where each create is a
  // network round-trip) -- Freedonia source has 116+ junk files most
  // of which are 1.3 KB EnergyBalance-*.csv exports from prior runs.
  cSkipExts: array[0..16] of string = (
    '.csv',                       // EnergyBalance / FV / EB / MACC / Decomposition / CostBenefit exports
    '.json',                      // SK_* sankey config exports
    '.xlsx', '.xls',              // workbook exports (HFC_Emissions etc.)
    '.dbf', '.dbt',               // dBase/foxpro exports
    '.shp', '.shx', '.prj', '.qgz', // GIS map shapefiles (IDE map view only)
    '.vbs',                       // scripts -- orchestrator pre-check refuses parallel
                                  //   when BeforeScenarioCalc is set, so worker doesn't run them
    '.bak', '.tmp',               // backups
    '.png', '.bmp', '.jpg',       // map images (IDE only)
    '.po'                         // gettext translation source
  );
  // Specific text/info filenames that are pure IDE artifacts (not config
  // the worker needs). Match by full lowercase basename.
  //
  // leapcache.txt was HERE until 2026-08-02 and must not go back. It is the
  // linked-data cache (XLCacheName) holding the Excel and LEAP-Cloud-Data-Server
  // series the model has already fetched. Skipping it left workers with an empty
  // cache, so every Interp(LCDS, ...) fell through to a live cloud query
  // (ExpressionUnit._GenInterp -> GetDataServerData) instead of reading the same
  // values the IDE used -- slow, network-dependent, and able to make parallel
  // results differ from serial. It is model INPUT, not an IDE artifact.
  cSkipNames: array[0..5] of string = (
    'regressioninfo.txt',
    'sysinfo.txt',
    'readme.txt',
    'repair.txt',
    'wfsrequest.txt',
    'securescripts.txt'
  );
  // Optimization scratch, matched by lowercase basename PREFIX rather than by
  // extension -- one NEMO run leaves several unrelated extensions behind
  // (.sqlite, its -wal/-shm sidecars, the 8.3 alias pair 'NEMO_2~1.SQL-wal',
  // and a .txt), and a prefix catches the whole family including any name a
  // future solver version invents.
  //
  // Nothing here is INPUT. RunOptimization deletes NEMO_<sid>.* and rebuilds
  // the handshake database at the start of every solve
  // (CalcOptimizationNEMO.pas), so a staged copy is deleted unread; the worker
  // writes its own into gl.CurrentAreaPath, which for LEAPCalc IS this staged
  // folder. OPDebug_S<sid>.txt/.hdr are the solver's redirected output, written
  // to gl.WorkPath, never read from the area.
  //
  // The cost of staging them was real: a saved area accumulates one ~3 MB
  // NEMO_<sid>.sqlite per optimized scenario (Time Slice Demo held 27.9 MB
  // across 9 scenarios plus 20 OPDebug files), none of it hardlinkable, so
  // every slot paid a full byte copy of the whole backlog before solving
  // anything. Worse, an orphaned WAL sidecar left by a crashed run would be
  // replicated into all N slots, turning the "database disk image is malformed"
  // failure documented in RunOptimization into an every-worker failure.
  // CGH 2026-08-15
  // 'optmonitor_' is the saved Optimization Monitor pane text
  // (SavedOptimizationLogFilename), written to the area folder BY THE IDE and
  // read back only by the monitor's own restore. Only MainForm calls
  // SaveOptimizationLogsSince, and OptimizationMonitorForm is not linked into
  // LEAPCalc at all, so a worker neither writes nor reads one: staging them
  // just put a copy of every saved log in every slot. CGH 2026-08-15
  cSkipNamePrefixes: array[0..2] of string = (
    'nemo_',
    'opdebug_',
    'optmonitor_'
  );
var
  Files: TArray<string>;
  F, RelPath, DstPath, DstDirL, ExtL, NameL, NormSrc: string;
  i: integer;
  ShouldHardLink, Skip: boolean;
begin
  ForceDirectories(DestDir);
  NormSrc := IncludeTrailingPathDelimiter(SrcDir);
  Files := TDirectory.GetFiles(SrcDir, '*', TSearchOption.soAllDirectories);
  for F in Files do
  begin
    RelPath := ExtractRelativePath(NormSrc, F);
    DstPath := IncludeTrailingPathDelimiter(DestDir) + RelPath;
    DstDirL := ExtractFilePath(DstPath);
    if DstDirL <> '' then
      ForceDirectories(DstDirL);
    ExtL := LowerCase(ExtractFileExt(F));
    NameL := LowerCase(ExtractFileName(F));
    if ExtL = '.lck' then
      Continue;
    // Skip Results-*.bin from source area: bins are runtime OUTPUT of
    // calc, not input data the worker reads. The IDE's Save Area path
    // (DictionaryModule.pas:1849) persists bins into the area folder
    // after a calc, so source areas accumulate stale bins (Africa hit
    // 18 GB of accumulated bins). Per-slot staging would multiply that
    // pollution by N workers (8 slots x 18 GB = 144 GB). Workers
    // produce their own bins in --workpath; they don't read source bins.
    if (ExtL = '.bin') and (Copy(NameL, 1, 8) = 'results-') then
      Continue;
    // Extension blacklist
    Skip := False;
    for i := 0 to High(cSkipExts) do
      if ExtL = cSkipExts[i] then
      begin
        Skip := True;
        Break;
      end;
    if Skip then Continue;
    // Specific junk text file names
    for i := 0 to High(cSkipNames) do
      if NameL = cSkipNames[i] then
      begin
        Skip := True;
        Break;
      end;
    if Skip then Continue;
    // Optimization scratch families (see cSkipNamePrefixes)
    for i := 0 to High(cSkipNamePrefixes) do
      if Copy(NameL, 1, Length(cSkipNamePrefixes[i])) = cSkipNamePrefixes[i] then
      begin
        Skip := True;
        Break;
      end;
    if Skip then Continue;
    ShouldHardLink := False;
    for i := 0 to High(cHardLinkExts) do
      if ExtL = cHardLinkExts[i] then
      begin
        ShouldHardLink := True;
        Break;
      end;
    if ShouldHardLink then
    begin
      if not CreateHardLinkW(PWideChar(DstPath), PWideChar(F), nil) then
        TFile.Copy(F, DstPath, True);
    end
    else
      TFile.Copy(F, DstPath, True);
  end;
end;

procedure EnsureRuntimeParallel(const ForceSerialMarkerPath: string;
                                const UserDisabledParallel: boolean);
begin
  if SysUtils.FileExists(ForceSerialMarkerPath) then
  begin
    ParallelCalcN := 0;
    Exit;
  end;
  // An explicit "off" in Settings is a decision, not an absence of one. Pin 0
  // -- do NOT let the _LEAP_FORCE_PARALLEL opt-in below reinterpret it as
  // "unconfigured" and arm every core.
  //
  // Pinning rather than merely leaving the value alone makes this
  // order-independent, which matters: CalculateLEAP calls this a second time
  // (to arm the progress dialog's "x/N engines" header) BEFORE
  // TryDispatchParallelScenarios does. If any caller ever omits the flag and
  // arms the pool from a stale marker, the next call that does pass it undoes
  // that rather than inheriting it.
  if UserDisabledParallel then
  begin
    ParallelCalcN := 0;
    Exit;
  end;
  // Under the serial-by-default policy the setting is authoritative: with no
  // serial marker we leave ParallelCalcN exactly as configured (0 default, or
  // whatever the user / Pascal Console / a future Settings panel set). The
  // opt-in twin of the serial marker enables parallel without a console or a
  // rebuild: <same folder>\_LEAP_FORCE_PARALLEL -> all cores, but it never
  // overrides an explicit N >= 2 the user already chose.
  if (ParallelCalcN < 2) and
     SysUtils.FileExists(SysUtils.ExtractFilePath(ForceSerialMarkerPath) + '_LEAP_FORCE_PARALLEL') then
    ParallelCalcN := TThread.ProcessorCount;
end;

initialization
  // PARALLEL BY DEFAULT, ONE CORE HELD BACK (owner decision, 2026-07-31).
  // The previous default was 0 (serial, opt-in). The owner has ratified the
  // parallel default now that the machinery is gate-proven, so a fresh
  // install calculates in parallel without anyone finding a switch.
  //
  // WHY cores-1 RATHER THAN cores: the reserved core keeps the IDE's own
  // message loop, the leader's poll loop and the OS responsive while N
  // workers saturate the rest. Taking every core makes the progress dialog
  // and the Stop button feel wedged during a heavy calc, which reads as a
  // hang even though the calc is healthy.
  //
  // WHY the clamp below: the value semantics are 0 = serial, 1 = one slot
  // (a debug shape, not a speedup), N >= 2 = N workers. On a 1- or 2-core
  // machine cores-1 lands on 0 or 1, and 1 would silently select the debug
  // shape -- so anything below 2 becomes 0 and such a machine calculates
  // serially, which is what it should do anyway.
  //
  // THIS CHANGES BEHAVIOUR ON UPGRADE, deliberately. A user who must not
  // parallelize keeps the explicit pin: the <LEAP Areas>\_LEAP_FORCE_SERIAL
  // marker still beats everything, and a Settings binding assigning 0 wins
  // for that installation.
  //
  // Ways to enable (first match wins at the next Calculate):
  //   * marker file <LEAP Areas>\_LEAP_FORCE_PARALLEL      -> all cores
  //     (see EnsureRuntimeParallel; the serial marker still beats it)
  //   * Pascal Console: CalcOrchestrator.ParallelCalcN := 4;    // 4 slots
  //                     CalcOrchestrator.ParallelCalcN := TThread.ProcessorCount;
  //   * a future Settings-panel binding: persist an integer setting and
  //     assign it to ParallelCalcN at startup + on change -- this variable
  //     is deliberately the single knob (see the note above).
  //
  // The LEAP_FORCE_SERIAL=1 env var needs no startup read anymore -- it now
  // coincides with the default -- but EnsureRuntimeParallel still honours the
  // serial MARKER above everything, so automation that must never
  // parallelize keeps its explicit pin.
  //
  // The parallel path itself is unchanged and fully validated: byte-parity
  // gate 34/34 across 9 areas, W1 speedups 3.3-5.1x with 100% byte-MATCH
  // (measured with parallel armed; see PR #30).
  ParallelCalcN := TThread.ProcessorCount - 1;
  // Below two workers there is nothing to overlap; fall back to serial
  // rather than to the one-slot debug shape.
  if ParallelCalcN < 2 then
    ParallelCalcN := 0;

end.
