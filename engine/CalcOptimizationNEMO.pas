// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcOptimizationNEMO
//  Purpose:    Least-cost optimization with NEMO: writes the model's data, runs the solver and reads back its results.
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

unit CalcOptimizationNEMO;

// ---------------------------------------------------------------------------
// NEMO / Julia optimization engine surface.
//
// This unit owns the full Julia / NEMO round-trip: solver selection, writing
// the LP input DB, invoking Julia, parsing debug output, and reading LP
// results back into LEAP. It was extracted from Tdatamodule1 (DM.pas) in
// PR-5.8b.
//
// Before extraction the 8 NEMO methods lived as class methods on Tdatamodule1
// and covered ~5,000 LOC inside a file that already exceeded 21,000 lines.
// The extraction is a pure structural move: every public entry point below
// mirrors the previous Tdatamodule1 method signature. Thin wrappers remain
// on Tdatamodule1 so existing callers (including CalcDataAccessDM's
// ICalcDataAccess delegation) keep working unchanged.
//
// Both the IDE and the headless worker (LEAPCalc.exe) call the same
// CalcOptimizationNEMO unit — one source of truth for the LP input
// generation and result ingestion, no stubs or divergence.
//
// Dependencies remaining on Tdatamodule1:
//   - datamodule1.NEMOConnection (TFDConnection) — the SQLite handshake DB
//     with NEMO. Moved calls reference it as `datamodule1.NEMOConnection`.
//     A future refactor may promote this to a per-call parameter or to an
//     ICalcDataAccess getter so the worker can supply its own connection
//     without a shared global.
//   - datamodule1.CheckTransformationHides — still in DM.pas; called once
//     from CalcOptimization as `datamodule1.CheckTransformationHides(...)`.
// ---------------------------------------------------------------------------

interface

uses
  SysUtils;

/// Validate nodal-distribution share totals before NEMO optimization.
/// For every distribution category branch (module-level and process-level)
/// under the optimized transformation, walks each enabled region and
/// confirms the child distribution shares sum to 100% both in the first
/// scenario year and in the end year. Share mismatches are surfaced via
/// RaiseLPError, which aborts the calc with a located error. No-op when
/// optimization, load shapes, NEMO, or network flows are not active for
/// this scenario.
procedure CheckTransmission(const ScenarioID: integer);

/// Validate transmission-line region orientation before NEMO optimization.
/// Returns true when every transmission line has a consistent From->To region
/// orientation (i.e. no two lines connect the same pair of regions in
/// opposite directions). On failure, SourceBranchID/SourceLineID identify a
/// canonical line in the conflict and ErrBranchID/ErrLineID identify the
/// flipped counterpart; callers pass these to RaiseLPError.
function CheckFromToRegionsforTransmission(var SourceBranchID, SourceLineID, ErrBranchID, ErrLineID: integer): boolean;

/// Parse the Julia/NEMO stdout log (written by BigRunJuliaCommand's shell
/// redirection) looking for solver-status keywords defined in
/// gl.JuliaCondition. Returns true when a "solved" keyword was matched;
/// returns false (with ErrMess populated) when a failure keyword was matched
/// or when no recognized keyword appeared. ShowDebugTxt is set to true
/// whenever the caller should surface the full log to the user.
function DebugNEMO(const Solver, ModuleID, ScenarioID: integer; TheFilename: string; var ErrMess: string; var ShowDebugTxt: boolean): boolean;

/// Resolve the configured model/solver combination from the EnergySystem (or
/// module) optimization variable at (ModuleID, ScenarioID), validate that
/// the environment supports it, and report Model + Solver on success.
/// Returns false when optimization is not configured OR the configuration is
/// unusable (bad combo, OSeMOSYS requested, TS incompatibility, 32-bit OS,
/// NEMO not installed, stale NEMO version). In the "no optimization"
/// (ModelSolverCombination = 0) case the function returns TRUE with
/// Model/Solver unchanged, signalling "nothing to do" — callers decide.
function CheckModelSolver(const ModuleID, ScenarioID: integer; var Model, Solver: integer): boolean;

/// Read LP optimization results from the NEMO SQLite DB back into LEAP result
/// tables. Opens NEMO_<ScenarioID>.sqlite via datamodule1.NEMOConnection,
/// iterates the NEMO result tables (vnewcapacity, vproductionbytechnology,
/// vusebytechnology, vproductionbytechnologyannual, vrateofuse,
/// vtotalcapacityannual, vannualfixedoperatingcost,
/// vannualvariableoperatingcost, vcapitalinvestment, vtransmissionbuilt,
/// vtransmissionbyline), and writes the resulting capacities, dispatch,
/// storage, transmission flows, costs and demand-tech shares back via
/// WriteResult / PutExpression. Insufficient-capacity (ttUnserved) rows raise
/// an LP error or add a diagnostic, per gl.InsufCapHandling. ErrMess is
/// populated on the first unserved-capacity encounter so callers can surface
/// it at the scenario-year granularity the LP loop expects.
procedure ReadNEMOResults(const Solver, ModuleID, ScenarioID, LPLoop: integer; var ErrMess: string);

/// Invoke the Julia/NEMO LP solver for one scenario (and optional single module).
/// Builds the Julia command string for the selected Solver, writes a scenario-
/// unique progress marker, and hands off to BigRunJuliaCommand which in turn
/// runs Julia and redirects stdout into a scenario-unique debug log. A failed Julia invocation is surfaced through RaiseLPError. ShowMode
/// controls console visibility (routed through ICalcUI in headless worker).
/// Presolve / HSD are solver-specific tuning knobs; defaults match the IDE.
procedure RunOptimization(const Solver, ModuleID, ScenarioID: integer; const ShowMode: integer; Presolve: boolean = true; HSD: boolean = false);

/// Emit the full LP problem as NEMO SQLite rows for one scenario (and
/// optionally a single module). Clears/creates NEMO_<ScenarioID>.sqlite at
/// gl.CurrentAreaPath, writes the NEMO default-parameters + region / year /
/// timeslice / technology / storage / mode / emission / fuel / node / line
/// dimension tables, then enumerates LEAP branches to populate every
/// per-(r,y,t,...) parameter table NEMO reads (InputActivityRatio,
/// OutputActivityRatio, CapitalCost, FixedCost, VariableCost, ResidualCapacity,
/// OperationalLife, heat rates, storage energy/charge/discharge limits,
/// emission activity ratios, transmission capacities and costs, reserve margin,
/// renewable targets, peak-demand capacity, etc). Skipped cleanly when
/// optimization, timeslices, or NEMO are not active. On SQLite write failure
/// returns control via TCalcRetryResult so the caller can prompt-and-retry.
procedure WriteOptimizationData(const Model, Solver, ScenarioID: integer; const OneModule: boolean; const TargetModuleID: integer);

/// Orchestrate one LP optimization pass for a scenario (optionally for a
/// single module). Resolves Model/Solver via CheckModelSolver, validates
/// transformation visibility and transmission wiring, hands off to
/// WriteOptimizationData -> RunOptimization -> DebugNEMO -> ReadNEMOResults,
/// and LogMsg's the elapsed time. Errors at any stage are funnelled through
/// datamodule1.RaiseLPError. ModuleID = -1 signals a whole-energy-system
/// optimization; any other value restricts the run to that single module.
/// LPLoop is the iteration index used by nested LP loops (when the outer
/// CalcDemand drives repeat optimizations).
procedure CalcOptimization(const ModuleID, ScenarioID, LPLoop: integer);

/// Remove every file of one scenario's NEMO handshake database from AreaPath:
/// NEMO_<ScenarioID>.sqlite, its .txt, the SQLite -wal/-shm sidecars, and the
/// 8.3 short-name alias family those sidecars can also appear under.
///
/// Two callers, one truth. RunOptimization calls it immediately before
/// recreating the database from the template -- an orphaned WAL that outlives
/// a crashed run is replayed into the fresh database and kills NEMO with
/// "database disk image is malformed", so this must clear the ALIAS family too
/// (the implementation carries the measured 8.3 naming rules).
/// LEAPCalc calls it after a cell completes, so a reused worker slot does not
/// keep a ~3 MB database per scenario it has ever solved for the life of a
/// warm pool.
///
/// Best-effort by design: DeleteFiles cannot remove a file another process
/// holds open, and both callers are correct if nothing is deleted -- the one
/// before a solve recreates the database anyway, and the one after a cell is
/// housekeeping. CGH 2026-08-15
procedure PurgeNEMOScenarioFiles(const AreaPath: string; const ScenarioID: integer);

implementation

{$I LEAPDEFINES.INC}

uses
  // --- Shared (IDE + LEAPCalc) ---
  Classes, Math, Variants, Data.DB, FireDAC.Comp.Client, System.UITypes, gnugettext, nxdb,
  System.JSON, Winapi.Windows, System.Diagnostics,
  LEAPUtil, CalcDataAccess, CalcDiagnostics, CalcProgress, ExpressionUnit, ExprDependency, CalcResults, TranCalc, Results, DM;

var
  // Phase 0 measurement (2026-10-22): milliseconds spent inside the SQLite
  // INSERTs of WriteDataDims, as opposed to scanning the model for the values.
  // Reset per WriteOptimizationData and reported in its timing line.
  GNemoSQLiteMs: UInt64 = 0;
  GNemoSQLiteRows: Int64 = 0;
  // Step-by-step profile of the NEMO input write (2026-11-04). Off unless the marker file
  // _LEAP_PROFILE_NEMOWRITE is in the roaming settings folder; the report is LEAP_nemowrite.log
  // in the same folder, from LEAP and from the parallel workers alike.
  GNemoProfLines: TStringList = nil;
  GNemoProfLast: Int64 = 0;
  GNemoProfBetween: Int64 = 0;
  GNemoProfScanned: Int64 = 0;
  GNemoProfScanTicks: Int64 = 0;

function NemoTicksToMs(const Ticks: Int64): double;
begin
  result := Ticks * 1000.0 / TStopwatch.Frequency;
end;

procedure NemoProfMark(const StepName: string);
var
  T: Int64;
begin
  if GNemoProfLines = nil then
    Exit;
  T := TStopwatch.GetTimestamp;
  GNemoProfLines.Add(Format('  step  %-44s %10.1f ms', [StepName, NemoTicksToMs(T - GNemoProfLast)]));
  GNemoProfLast := T;
end;

procedure NemoProfFlush;
begin
  if GNemoProfLines = nil then
    Exit;
  try
    SafeAppendLogLine(gl.RoamingSettingsPath + 'LEAP_nemowrite.log', TrimRight(GNemoProfLines.Text));
  except
  end;
  FreeAndNil(GNemoProfLines);
end;

function NemoProfFileKB(const FileName: string): Int64;
var
  Attr: TWin32FileAttributeData;
begin
  result := 0;
  if GetFileAttributesEx(PChar(FileName), GetFileExInfoStandard, @Attr) then
    result := ((Int64(Attr.nFileSizeHigh) shl 32) or Attr.nFileSizeLow) div 1024;
end;

procedure PurgeNEMOScenarioFiles(const AreaPath: string; const ScenarioID: integer);

var
  AliasStem: string;

begin
  if Trim(AreaPath) = '' then
    Exit;
  DeleteFiles(AreaPath, 'NEMO_' + Inttostr(ScenarioID) + '.*', '', '', '', false);
  // ALSO purge the 8.3 short-name sidecars. This database is opened under TWO different names:
  // FireDAC uses the long name while Julia/NEMO is handed the SHORT name (ExtractShortPathname
  // in RunOptimization). SQLite derives its -wal/-shm sidecar names from whichever path was used
  // to open it, so one database ends up with two independent sidecar sets. The mask above cannot
  // match the short pair -- 'NEMO_2~1.SQL-wal' has '~' where 'NEMO_2.*' requires '.' -- so a WAL
  // orphaned by a crashed run SURVIVES the delete-and-recreate, and SQLite then replays it into
  // the FRESH database it does not belong to. NEMO dies instantly with "database disk image is
  // malformed"; that failure leaves the WAL behind again, so the area stays permanently broken
  // until someone removes the file by hand.
  //
  // Verified 2026-07-27 on 'sei central asia v120' (53.6 MB WAL orphaned by a 2026-07-23 crash):
  //   fresh db + stale short-path WAL -> "malformed" via the SHORT path, but "ok" via the LONG
  //   path -- which is exactly why LEAP never noticed. Remove the WAL and both paths read fine.
  // 'vermont_pathways_5.45' carried the same 8 MB artefact (see task #79).
  //
  // CRITICAL: the mask must be built from the 8.3 ALIAS BASE, which is the first SIX characters
  // of the stem -- NOT the whole stem. Windows always generates a tilde form here because the
  // 6-character '.sqlite' extension makes every NEMO_<sid>.sqlite non-8.3-conformant regardless
  // of stem length. Measured on this box:
  //     NEMO_2.sqlite   -> NEMO_2~1.SQL
  //     NEMO_25.sqlite  -> NEMO_2~2.SQL      (alias base 'NEMO_2', NOT 'NEMO_25')
  //     NEMO_123.sqlite -> NEMO_1~1.SQL      (alias base 'NEMO_1')
  // So a mask of 'NEMO_' + sid + '~*' matches NOTHING for any ScenarioID >= 10 -- it would have
  // silently protected sei (scenario 2) while leaving aeo9 (scenario 25) and every other
  // multi-digit scenario exposed. Truncating to six characters covers the whole alias family.
  //
  // Over-matching is intentional and safe: 'NEMO_2~*' also covers scenario 25's alias. Orphaned
  // sidecars are garbage by definition; before a solve this runs before the db is recreated from
  // the template and before any connection opens, and after a cell the connection has already
  // been committed and closed (ReadNEMOResults' finally). Each worker owns a PRIVATE area copy
  // (LEAPCalc.dpr sets gl.CurrentAreaPath from --area, which CalcOrchestrator stages per slot),
  // so no other process can be holding a live journal in this folder.
  AliasStem := Copy('NEMO_' + Inttostr(ScenarioID), 1, 6);
  DeleteFiles(AreaPath, AliasStem + '~*', '', '', '', false);
end;

var
  // Set by DebugNEMO: the run failed because the solver ran out of memory, so the error the user
  // sees can say so in its first line instead of only under its details. CGH 2026-10-19
  LastNEMOOutOfMemory: boolean = false;

function DebugNEMO(const Solver, ModuleID, ScenarioID: integer; TheFilename: string; var ErrMess: string; var ShowDebugTxt: boolean): boolean;

const
  // Uppercase, matched as substrings against the solver log. Julia, Gurobi and
  // the Windows allocator each word exhaustion differently, and a run that hits
  // the worker job's memory ceiling (WorkerJobObject) fails through whichever
  // of them asked for the memory first.
  cMemoryFailureTokens: array[0..6] of string = (
    'READONLYMEMORYERROR',        // Julia, writing into memory it could not commit
    'OUTOFMEMORYERROR',           // Julia
    'OUT OF MEMORY',              // Gurobi and others
    'NOT ENOUGH MEMORY',          // Win32 ERROR_NOT_ENOUGH_MEMORY text
    'INSUFFICIENT MEMORY',
    'BAD_ALLOC',                  // C++ solver cores
    'PAGING FILE IS TOO SMALL'    // Win32, when commit is capped
  );

var
  LogLines: TStringList;
  MemoryHit: boolean;
  MemoryToken: string;
  TokenIx: integer;
  LineIx: integer;
  SolverName, txt: string;
  FoundCondition, foundsolved: boolean;
  JC: TJuliaCondition;
  SearchChar: string;
  WholeLineMatch: boolean;
  // #603: a step that did not solve, or an error NEMO reported, in a run that still ended with
  // a "solved" status
  StatusPos: integer;
  StepStatus, BadStepName, BadStepExplanation: string;
  NEMOReportedError: boolean;

const
  cStepStatusMarker = 'SOLVER STATUS = ';         // NEMO: "Solved model. Solver status = OPTIMAL."
  cNEMOErrorMarker = 'NEMO ENCOUNTERED AN ERROR'; // NEMO, when it catches an error of its own

begin
  result := false;
  ShowDebugTxt := true;
  foundsolved := false;
  BadStepName := '';
  BadStepExplanation := '';
  NEMOReportedError := false;
  MemoryHit := false;
  MemoryToken := '';
  ErrMess := '';
  SolverName := GetSolverName(Solver);
  If not fileExists(TheFilename) then
    begin
      ErrMess := Format(_('Debug file "%s" not found.'), [TheFilename]);
      Exit;
    end;
  // NEMO 2.30+ prints its status as a bare token ALONE on a line ("OPTIMAL").
  // Match the WHOLE LINE, not a substring anywhere in it.
  //
  // Substring matching was safe while the log held little but NEMO's own return
  // value (it runs with quiet = true). It no longer is: the file also carries
  // the solver's log and Julia's stderr, which are prose that can contain
  // status words. A real example, from a run that died mid-crossover and never
  // printed a status at all:
  //
  //     Optimal objective 1.66579354e+06        <- Gurobi progress line
  //
  // uppercases to "OPTIMAL OBJECTIVE ...", which CONTAINS OPTIMAL
  // (SolvedStatus = true). The scan below keeps the LAST match, so that line
  // became the verdict: a truncated run reported as SOLVED, after which
  // ReadNEMOResults reads whatever partial state reached the SQLite.
  //
  // Whole-line matching also removes a second hazard: several condition names
  // are substrings of others (INFEASIBLE in DUAL_INFEASIBLE, LOCALLY_SOLVED in
  // ALMOST_LOCALLY_SOLVED, ...) and the inner loop breaks on the first LIST
  // match, so ALMOST_LOCALLY_SOLVED was reported as LOCALLY_SOLVED. Every
  // colliding pair happens to share a SolvedStatus today, so only the message
  // was wrong -- but that is luck, and a new or reordered condition would turn
  // it into a wrong pass/fail.
  //
  // Older NEMO embedded the status in a longer line, prefixed by ':' or '.';
  // those keep the original substring behaviour.
  WholeLineMatch := (gl.NEMOver > 2.29);
  if gl.NEMOver > 2.29 then
    SearchChar := ''
  else if gl.NEMOver < 1.29 then
    SearchChar := ':'
  else
    SearchChar := '.';
  // Shared read, not AssignFile/Reset: this log is written by the solver
  // through shell redirection and stays open for the whole run -- and after a
  // timeout the process we killed can hold it a moment longer. An exclusive
  // open fails there with "used by another process", which is what a timeout
  // reported instead of the real error.
  LogLines := TStringList.Create;
  try
    if not LoadTextFileShared(TheFilename, LogLines) then
      begin
        ErrMess := Format(_('Debug file "%s" could not be read.'), [TheFilename]);
        Exit;
      end;
  for LineIx := 0 to LogLines.Count - 1 do
    begin
      txt := trim(UpperCase(LogLines[LineIx]));
      // Out-of-memory leaves no solver status token at all -- Julia throws
      // before the solve reports anything, and what lands in the log is its own
      // failure (ReadOnlyMemoryError / OutOfMemoryError, sometimes followed by
      // "fatal: error thrown and no exception handler available" and a dump of
      // unknown-function frames). Without this the run was described only as
      // "did not finish ... interrupted or never started", which is true but
      // sends the reader looking for a crash rather than for memory pressure.
      //
      // Scanned in the same pass as the status tokens, and consulted ONLY when
      // nothing solved, so a log that mentions memory and still finishes is
      // reported on its result. CGH 2026-08-15
      if not MemoryHit then
        for TokenIx := 0 to High(cMemoryFailureTokens) do
          if Pos(cMemoryFailureTokens[TokenIx], txt) <> 0 then
            begin
              MemoryHit := true;
              MemoryToken := cMemoryFailureTokens[TokenIx];
              break;
            end;
      // #603: NEMO logs a status for every model it solves. With limited foresight it solves one
      // for each step, and the status it ends with is the last step's. So a step that ran out of
      // memory, hit a limit or was infeasible, followed by steps that solved, ended as OPTIMAL and
      // its results were read as valid. The first step that did not solve is kept here and
      // decides the outcome below. CGH 2026-12-08
      StatusPos := Pos(cStepStatusMarker, txt);
      if (StatusPos > 0) and (BadStepName = '') then
        begin
          StepStatus := trim(Copy(txt, StatusPos + Length(cStepStatusMarker), MaxInt));
          while (StepStatus <> '') and (StepStatus[Length(StepStatus)] = '.') do
            Delete(StepStatus, Length(StepStatus), 1);
          for JC in gl.JuliaCondition do
            if StepStatus = UpperCase(trim(JC.Name)) then
              begin
                if not JC.SolvedStatus then
                  begin
                    BadStepName := JC.Name;
                    BadStepExplanation := JC.Explanation;
                  end;
                break;
              end;
        end;
      if Pos(cNEMOErrorMarker, txt) > 0 then
        NEMOReportedError := true;
      for JC in gl.JuliaCondition do
        begin
          if WholeLineMatch then
            FoundCondition := (txt = UpperCase(trim(JC.Name)))
          else
            FoundCondition := (Pos(SearchChar + JC.Name, txt) <> 0);
          If FoundCondition then
            begin
              foundsolved := JC.SolvedStatus;
              ShowDebugTxt := not foundsolved;
              ErrMess := Format(_('%s reports error: "%s: %s"'), [SolverName, JC.Name, JC.Explanation]);
              break;
            end;
        end;
    end;
  finally
    LogLines.Free;
  end;
  // #603: the run ended with a "solved" status, but one of its steps did not solve or NEMO
  // reported an error on the way. Its results are not to be trusted, so it is a failed run.
  if foundsolved and ((BadStepName <> '') or NEMOReportedError) then
    begin
      foundsolved := false;
      ShowDebugTxt := true;
      if BadStepName <> '' then
        begin
          ErrMess := Format(_('%s reports error in one step of the optimization: "%s: %s"'), [SolverName, BadStepName, BadStepExplanation]);
          if SameText(BadStepName, 'MEMORY_LIMIT') then
            begin
              MemoryHit := true;
              MemoryToken := 'MEMORY_LIMIT';
            end;
        end
      else
        ErrMess := Format(_('%s reported an error during the optimization. See "%s".'), [GetModelName(optNEMO), TheFilename]);
      LogMsg(Format('NEMO run treated as failed although it ended with a solved status: step status "%s", NEMO error %s, in "%s".', [BadStepName, BoolToStr(NEMOReportedError, true), TheFilename]));
    end;
  result := foundsolved;
  LastNEMOOutOfMemory := (not foundsolved) and MemoryHit;
  if (not foundsolved) and MemoryHit then
    begin
      // Say what happened and what it cost. The log path, the matched token and
      // the solver name go to LEAP.log rather than into the message: the reader
      // of the message needs to know the scenario has no optimization results
      // and why, not where to look next.
      ErrMess := Format(_('%s ran out of memory, so this scenario has no optimization results.'),
                        [GetSolverName(Solver)]);
      LogMsg(Format('NEMO out of memory: matched "%s" in "%s" (solver %s). ' +
                    'Fewer parallel workers, or a higher LEAP_WORKER_MEM_LIMIT_GB, ' +
                    'give each solve more room.',
                    [MemoryToken, TheFilename, GetSolverName(Solver)]));
      ShowDebugTxt := true;
    end
  else if (not foundsolved) and (ErrMess = '') then
    begin
      // No status token anywhere in the log. Under whole-line matching this
      // reliably means the solve did not run to completion -- Julia threw, ran
      // out of memory, or the process was killed -- rather than "the word was
      // not found". The old wording blamed the solver window being closed
      // early; that window is now always hidden and cannot be closed by anyone,
      // so it only sent people the wrong way.
      ErrMess := Format(_('%s did not finish: the solver log ends without a completion status, ' +
                          'so the run was interrupted or never started. See "%s".'),
                        [GetSolverName(Solver), TheFilename]);
      ShowDebugTxt := true;
    end;
end;

function CheckModelSolver(const ModuleID, ScenarioID: integer; var Model, Solver: integer): boolean;

var
  ModelSolverCombination: integer;
  ModelName, ErrMess: string;
  OptBrID, OptVarID: integer;
  TotHours: double;

begin
  result := false;
  if ModuleID = -1 then // EnergySysOpti
    begin
      OptBrID := AreaBranchID;
      OptVarID := EnergySystemOptimizationID;
    end
  else
    begin
      OptBrID := ModuleID;
      OptVarID := ModuleOptimizationID;
    end;
  if OptBrID = 0 then
    ModelSolverCombination := 0
  else
    ModelSolverCombination := Trunc(GetResult(OptBrID, OptVarID, FirstRegionID, ScenarioID, gl.FirstScenarioYear));
  if ModelSolverCombination = 0 then
    begin
      result := true;
      Exit;
    end
  else if not GetModelSolverFromCombination(ModelSolverCombination, Model, Solver) then
    CalcAlert(Format(_('Unknown optimizing framework/solver combination (%d)'), [ModelSolverCombination]), '', cmtError)
  else if (Model = optOSEMOSYS) then
    CalcAlert(_('OSeMOSYS is no longer supported: Please use NEMO instead.'), '', cmtError)
  else if datamodule1.CheckAllRegionsSameasFirst(OptBrID, OptVarID, ScenarioID, ErrMess) <> -1 then
    // CheckAllRegionsSameasFirst remains a Tdatamodule1 method (not part of
    // the NEMO surface). Explicit `datamodule1.` qualification replaces the
    // implicit-Self call that worked before the extraction.
    CalcAlert(ErrMess, '', cmtError)
  else
    begin
      ModelName := GetModelName(Model);
      if (not IsTSConfigOKForNemo(TotHours)) then
        CalcAlert(Format(_('%s does not support your current time slice configuration.'), [ModelName]) + crlf + _('Please edit your time slice settings or choose another modeling methodology.'), '', cmtError)
      else if not Is64BitOS then
        CalcAlert(_('NEMO requires a 64-bit operating system.'), '', cmtError)
      // Both say where NEMO comes from: LEAP's setup, which Help > Check for
      // Updates runs with NEMO ticked when NEMO is missing, unusable or older than
      // the release offers (2026-10-19). The too-old one sent the user to the
      // website with a note about signing in, the shape of the NEMO update check
      // retired 2026-08-08; NEMO now comes with LEAP's setup, without signing in.
      else if not gl.FastNEMOInstalled then
        CalcAlert(_('NEMO or some of its required components such as Julia or required Julia packages are not properly installed.') + crlf + crlf + _('To install NEMO, use Help > Check for Updates.'), '', cmtError)
      else if (gl.NEMOver < MinNEMOVer) then
        CalcAlert(Format(_('This version of LEAP requires NEMO v%s or higher. You are using v%s.'), [FloattostrF(MinNEMOVer, ffNumber, 15, 2), FloattostrF(gl.NEMOver, ffNumber, 15, 2)]) + crlf + crlf + _('To update NEMO, use Help > Check for Updates.'), '', cmtError)
      else
        result := true;
    end;
end;

function CheckFromToRegionsforTransmission(var SourceBranchID, SourceLineID, ErrBranchID, ErrLineID: integer): boolean;

var
  l1, l2, FromRegionID, ToRegionID, FromRegionID2, ToRegionID2: integer;
  FromNode, ToNode, FromNode2, ToNode2: TNodeRecord;

begin
  result := true;
  if gl.ShowTransformation and gl.ShowLoadShapes and gl.FastNEMOInstalled and gl.NetworkFlows then
    begin
      for l1 := 0 to High(LineArray) do
        begin
          FromNode := GetTransmissionNode(LineArray[l1].FromNodeID);
          FromRegionID := GetRegion(FromNode.RegionID).ID;
          ToNode := GetTransmissionNode(LineArray[l1].ToNodeID);
          ToRegionID := GetRegion(ToNode.RegionID).ID;
          SourceBranchID := LineArray[l1].LineBranchID;
          if SourceBranchID > 0 then
            begin
              SourceLineID := LineArray[l1].ID;
              // look through all lines to see if there is any case where these exiat but are flipped
              // Don't allow that as will cause confusion in interpreting results
              for l2 := 0 to High(LineArray) do
                if l2 <> l1 then
                  begin
                    FromNode2 := GetTransmissionNode(LineArray[l2].FromNodeID);
                    FromRegionID2 := GetRegion(FromNode2.RegionID).ID;
                    ToNode2 := GetTransmissionNode(LineArray[l2].ToNodeID);
                    ToRegionID2 := GetRegion(ToNode2.RegionID).ID;
                    if (FromRegionID2 = ToRegionID) and (ToRegionID2 = FromRegionID) and (FromRegionID2 <> ToRegionID2) then
                      begin
                        result := false;
                        ErrBranchID := LineArray[l2].LineBranchID;
                        ErrLineID := LineArray[l2].ID;
                        Exit;
                      end;
                  end;
            end;
        end;
    end;
  ErrBranchID := -1;
  ErrLineID := -1;
  SourceBranchID := -1;
  SourceLineID := -1;
end;

procedure CheckTransmission(const ScenarioID: integer);

var
  TempQuery: TnxQuery;
  ModuleID, CT, CatID, ProcID, c, b, r, BID, RID, FirstBID: integer;
  ChildIDArray: TIntegerArray;
  Share, TotShareFSY, TotShareEY: double;
  DistribDiffer, AnyVis: boolean;

Const
  EnergyReqNodesModule = 0;
  EnergyReqNodesProcess = 1;

begin
  if gl.ShowTransformation and gl.ShowLoadShapes and gl.FastNEMOInstalled and gl.NetworkFlows and GetAllTransformationOptimized(ScenarioID) then
    begin
      TempQuery := TnxQuery.create(nil);
      try
        for c := 0 to 1 do
          begin
            if c = EnergyReqNodesModule then
              CT := BTypeReqDistributionCategory
            else
              CT := BTypeProcessDistributionCategory;
            TempQuery.database := CalcData.nxDatabase;
            TempQuery.SQL.Clear;
            TempQuery.SQL.Add(Format('SELECT BranchID from MasterStructure WHERE (BranchType=%d)', [CT]));
            TempQuery.Open;
            while not TempQuery.eof do
              begin
                CatID := TempQuery.FieldByName('BranchID').AsInteger;
                if BranchExists(CatID) then
                  begin
                    if c = 0 then
                      begin
                        ModuleID := GetParentID(CatID);
                        ProcID := -1;
                      end
                    else
                      begin
                        ModuleID := GetParentID(CatID, 3);
                        ProcID := GetParentID(CatID);
                        Assert(GetBranch(ProcID).BranchType = BTypeProcess, Format('BranchID:%d is not process in CheckTransmission', [ProcID]));
                      end;
                    Assert(GetBranch(ModuleID).BranchType = BTypeModule, Format('BranchID:%d is not module in CheckTransmission', [ModuleID]));
                    DistribDiffer := StaticGetExpressionB(ModuleID, ProcessNodesDistribDifferID); // static

                    if (c = EnergyReqNodesModule) or (DistribDiffer) then
                      begin
                        FirstBID := -1;
                        for r := 0 to High(RegionArray) do
                          if RegionArray[r].IncludeInResults then
                            begin
                              RID := RegionArray[r].ID;
                              if FastIsBranchVisible(CatID, RID) and FastIsBranchVisible(ModuleID, RID) and ((ProcID = -1) or FastIsBranchVisible(ProcID, RID)) then
                                begin
                                  begin
                                    ChildIDArray := GetChildIDArray(CatID);
                                    TotShareFSY := 0;
                                    TotShareEY := 0;
                                    AnyVis := false;
                                    for b := 0 to High(ChildIDArray) do
                                      begin
                                        BID := ChildIDArray[b];
                                        if ((CT = BTypeProcessDistributionCategory) and (GetBranch(BID).BranchType = BTypeProcessDistribution)) or ((CT = BTypeReqDistributionCategory) and (GetBranch(BID).BranchType = BTypeReqDistribution)) and FastIsBranchVisible(BID, RID) then
                                          begin
                                            AnyVis := true;
                                            if b = 0 then
                                              FirstBID := BID;
                                            if c = 0 then
                                              Assert(GetBranch(BID).BranchType = BTypeReqDistribution, Format('Not BTypeReqDistribution branch type (%d) in CheckTransmission', [BID]))
                                            else
                                              Assert(GetBranch(BID).BranchType = BTypeProcessDistribution, Format('Not BTypeProcessDistribution branch type (%d) in CheckTransmission', [BID]));
                                            Share := GetResult(BID, NodalDistributonShareID, RID, ScenarioID, gl.FirstScenarioYear) / 100;
                                            TotShareFSY := TotShareFSY + Share;
                                            Share := GetResult(BID, NodalDistributonShareID, RID, ScenarioID, gl.endyear) / 100;
                                            TotShareEY := TotShareEY + Share;
                                          end;
                                      end;
                                    if AnyVis then
                                      begin
                                        if not ShareSumOK(TotShareFSY) then // reported at the first branch (arbitrary)
                                          ReportShareSum(FirstBID, NodalDistributonShareID, RID, ScenarioID, gl.FirstScenarioYear, Format(_('Nodal Distribution shares sum to %s%%.'), [FloatToStr(TotShareFSY * 100)]), _('Shares must sum to 100%% in each region.'));
                                        // the end year's check used to report the first scenario year's sum, in the first scenario year
                                        if not ShareSumOK(TotShareEY) then
                                          ReportShareSum(FirstBID, NodalDistributonShareID, RID, ScenarioID, gl.EndYear, Format(_('Nodal Distribution shares sum to %s%%.'), [FloatToStr(TotShareEY * 100)]), _('Shares must sum to 100%% in each region.'));
                                      end;
                                  end;
                                end;
                            end;
                      end;
                  end;
                TempQuery.Next;
              end;
          end;
        TempQuery.Close;
      finally
        TempQuery.free;
      end;
    end;
end;

var
  // How long the last NEMO run waited for a place (#603), for LogNemoTiming: the time it reports
  // for Julia is taken around RunOptimization, which the wait is part of.
  LastNEMOWaitMs: UInt64 = 0;

procedure RunOptimization(const Solver, ModuleID, ScenarioID: integer; const ShowMode: integer; Presolve: boolean = true; HSD: boolean = false);

var
  IsLocal: boolean;
  PathType, OptBrID, OptVarID, NumGroups: integer;
  ModelStr: string;
  ForceMipStr, runfolder, RegFN, YearCalcStr, vars2save, runparms: string;
  NumProcStr, Title, DebugFN, CommandStr, NEMODBFileName, SolverStr, PackagesStr, PreSolveStr, SumString: string;
  ContinuousBuild, SolverTimedOut: boolean;
  TimeoutMsg: string;
  SolverInfo: TSolverInfo;
  ResultList, Params: TStringList;
  NEMOPlace: THandle;
  NEMOPlaces: Integer;
  NEMOPlaceKey: string;
  NEMOWaitStart: UInt64;
  NEMOWaitSaid, JuliaRan: boolean;

label
  Retry, Retry2;

const
  CPLEXCommandFileName = 'cplexcmd.txt';

begin
  IsLocal := IsLocalPath(gl.LEAPAreasFolder, PathType);
  if PathType = ptyUNC then
    RaiseLPError(ModuleID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, ModuleOptimizationID, 0, Format(_('LEAP Areas folder "%s" is specified in UNC format.'), [gl.LEAPAreasFolder]), _('UNC format paths are not supported in optimization calculations.'), false, false);

  Params := TStringList.create;
  ResultList := TStringList.create;
  runfolder := IncludeTrailingPathDelimiter(gl.Workpath);
  // The scenario_S<id>.tmp progress marker written here (51420 on entry, 51520
  // in the finally below) has been removed. Nothing read it: a search of the
  // Pascal, VBScript, PowerShell and batch sources found the two writes and no
  // reader, and nothing ever deleted the files either, so one seven-byte marker
  // accumulated in the roaming settings folder per scenario ID ever optimized.
  // It appears to be the remains of an external progress watcher; making the
  // name scenario-unique for parallel workers kept it alive without anyone
  // asking whether it still had a consumer. Stale ones are cleared by
  // PurgeOldWorkerLogs. CGH 2026-08-16

  if ModuleID = -1 then // EnergySysOpti
    begin
      OptBrID := AreaBranchID;
      OptVarID := EnergySystemOptimizationID;
    end
  else
    begin
      OptBrID := ModuleID;
      OptVarID := ModuleOptimizationID;
    end;

  try
    SolverInfo := GetSolverInfo(Solver);
    NEMODBFileName := DOSToJulia(ExtractShortPathname(gl.CurrentAreaPath + 'NEMO_' + Inttostr(ScenarioID) + '.sqlite'));
    PreSolveStr := '';
    ForceMipStr := '';
    case Solver of
      lpsGLPK:
        begin
          ModelStr := 'direct_model';
          if Presolve then
            PreSolveStr := 'presolve=true'
          else
            PreSolveStr := '';
          if gl.NEMOver < 1.29 then
            begin
              PackagesStr := 'NemoMod, JuMP, GLPKMathProgInterface';
              SolverStr := Format('solver=GLPKSolverMIP(%s)', [PreSolveStr]);
            end
          else
            begin
              PackagesStr := 'NemoMod, JuMP, GLPK';
              SolverStr := 'optimizer_with_attributes(GLPK.Optimizer, \"presolve\" => true)';
            end;
        end;
      lpsCPLEX:
        begin
          ModelStr := 'direct_model';
          PackagesStr := 'NemoMod, JuMP, CPLEX';
          if not Presolve then
            PreSolveStr := '\"CPXPARAM_Preprocessing_Presolve\"=>0'
          else
            PreSolveStr := '\"CPXPARAM_Preprocessing_Presolve\"=>1';
          if gl.NEMOver < 1.29 then
            SolverStr := Format('solver=CplexSolver(%s)', [PreSolveStr])
          else
            begin
              if HSD then
                SolverStr := Format('optimizer_with_attributes(CPLEX.Optimizer, %s,  \"CPXPARAM_LPMethod\"=>4,  \"CPXPARAM_Barrier_Algorithm\"=>1)', [PreSolveStr])
              else
                SolverStr := Format('optimizer_with_attributes(CPLEX.Optimizer, %s)', [PreSolveStr]);
            end;
        end;
      lpsGurobi:
        begin
          ModelStr := 'direct_model';
          PackagesStr := 'NemoMod, JuMP, Gurobi';
          if not Presolve then
            PreSolveStr := '\"Presolve\" => 0'
          else
            PreSolveStr := '\"Presolve\" => -1';
          if gl.NEMOver < 1.29 then
            SolverStr := Format('solver=GurobiSolver(%s)', [PreSolveStr])
          else
            begin
              if HSD then
                SolverStr := Format('optimizer_with_attributes(Gurobi.Optimizer, %s,  \"NumericFocus\" => 1, \"Method\"=>2, \"BarHomogeneous\" => 1 )', [PreSolveStr])
              else
                SolverStr := Format('optimizer_with_attributes(Gurobi.Optimizer, %s,  \"NumericFocus\" => 1)', [PreSolveStr]);
            end;
        end;
      lpsXpress:
        begin
          ModelStr := 'direct_model';
          PackagesStr := 'NemoMod, JuMP, Xpress';
          if not Presolve then
            PreSolveStr := 'PRESOLVE=0'
          else
            PreSolveStr := 'PRESOLVE=1';
          if gl.NEMOver < 1.29 then
            SolverStr := Format('solver=Xpress.XpressSolver(%s)', [PreSolveStr])
          else
            SolverStr := 'Xpress.Optimizer()';
        end;
      lpsHIGHS:
        begin
          ModelStr := 'Model'; // 'direct_model';  //Model
          PackagesStr := 'NemoMod, JuMP, HiGHS';
          if not Presolve then
            PreSolveStr := 'PRESOLVE=0'
          else
            PreSolveStr := 'PRESOLVE=1';
          // Determinism partial fix (2026-04-28): OptEx S=6 LP is degenerate
          // (multiple equally-optimal vertices). Pre-fix 5x smoke produced
          // 3 distinct sha16 prefixes (354f / e9b6 / f947) on the same
          // Results bin. random_seed=1 is the JuMP/HiGHS-standard idiom for
          // deterministic vertex choice on degenerate LPs and reduces the
          // distribution to 2 distinct shas (4/5 e9b6, 1/5 354f). It costs
          // nothing and is structurally correct. NOTE: it does NOT achieve
          // 5/5 byte-MATCH on its own, and neither does adding parallel=off
          // nor threads=1 (each tested 5x; same 4-of-5 distribution). Bisect
          // proved the residual non-determinism is UPSTREAM of HiGHS: the
          // NEMO_*.sqlite written by the worker has a different sha on
          // every run (1884160 bytes, 3 distinct content shas across 3
          // runs), and on the runs where the SQLite physical layout
          // happens to change row visitation order in NemoMod queries, the
          // LP basis differs even with random_seed=1. The fix for the
          // remaining 1/5 lives in the SQLite-writer determinism, not in
          // HiGHS options. See feedback_highs_options.md for the full
          // bisect log + research on large-LP HiGHS performance options.
          SolverStr := 'optimizer_with_attributes(HiGHS.Optimizer, \"random_seed\" => 1), add_bridges=false';
        end;
      lpsMOSEK:
        begin
          ModelStr := 'direct_model';
          if Presolve then
            PreSolveStr := 'MSK_IPAR_PRESOLVE_USE=1'
          else
            PreSolveStr := 'MSK_IPAR_PRESOLVE_USE=0';
          if gl.NEMOver < 1.29 then
            begin
              PackagesStr := 'NemoMod, JuMP, Mosek';
              SolverStr := Format('solver=MosekSolver(%s)', [PreSolveStr]);
            end
          else
            begin
              PackagesStr := 'NemoMod, JuMP, MosekTools';
              SolverStr := 'Mosek.Optimizer()';
            end;
        end;
      lpsCBC:
        begin
          ModelStr := 'Model';
          PackagesStr := 'NemoMod, JuMP, Cbc';
          if not Presolve then
            PreSolveStr := 'Presolve=0'
          else
            PreSolveStr := 'Presolve=1';
          if gl.NEMOver < 1.29 then
            SolverStr := Format('solver=CbcSolver(%s)', [PreSolveStr])
          else
            SolverStr := 'Cbc.Optimizer, add_bridges=false';
        end;
    end;
//    if (gl.NEMONumProcs = 0) or (gl.NEMOver >= 1.70) then
    NumProcStr := '';
//    else
//      NumProcStr := Format(', numprocs=%d', [gl.NEMONumProcs]);

    YearCalcStr := GetNEMOYearCalcString(ModuleID, ScenarioID, SumString, NumGroups);
    vars2save := 'vrateofuse, vproductionbytechnology, vnewcapacity, vusebytechnology, vproductionbytechnologyannual, vusebytechnologyannual, vtotalcapacityannual';
    if gl.NetworkFlows then
      begin
        vars2save := vars2save + ', vtransmissionbyline, vtransmissionexists, vtransmissionbuilt, vtransmissionannual, vtotalcapacityannual';
        ContinuousBuild := (gl.NetworkFlowsModel = nfContinuous);
        runparms := Format('quiet = true, continuoustransmission = %s', [BooleanToStr(ContinuousBuild)]);
      end
    else
      begin
        runparms := 'quiet = true'
      end;
    if GetRegionalTradeAllowed(ScenarioID) and (gl.NumRegions > 1) then
      vars2save := vars2save + ', vtrade, vtradeannual'; // #21: optimized inter-region fuel trade results
    vars2save := vars2save + ', vcapitalinvestment, vannualfixedoperatingcost, vannualvariableoperatingcost, vdiscountedoperatingcost, vdiscountedcapitalinvestment, vdiscountedtechnologyemissionspenalty, vdiscountedsalvagevalue';
    CommandStr := Format('using %s; NemoMod.calculatescenario(\"%s\"; jumpmodel=%s(%s), varstosave = \"%s\"%s %s, %s %s)', [PackagesStr, NEMODBFileName, ModelStr, SolverStr, vars2save, YearCalcStr, NumProcStr, runparms, ForceMipStr]);
//    LogMsg(Format('Running julia with command: "%s"', [CommandStr]));
//    Title := Format('Optimizing LEAP scenario "%s" using %s/%s', [GetScenario(ScenarioID).Name, GetModelName(optNEMO), GetSolverName(Solver)]);
    DebugFN := OptimizationDebugFilename(ScenarioID);
    // showmode 0 = hidden, ALWAYS. The solver's own console window is replaced
    // by the NEMO monitor, which shows the same output for every concurrent
    // solve instead of just one -- and in parallel there is no console to show
    // anyway, since workers are spawned CREATE_NO_WINDOW. ShowMode
    // (gl.OptimizationWindow) now governs the monitor, not this window; passing
    // it here would also re-enable the batch's PAUSE, which in a hidden console
    // waits forever on a keystroke nobody can send.
    // #603: take a place before starting NEMO, and wait while they are all taken, so that no more
    // NEMO runs are in memory at once than LEAP worked out there is room for (see WriteNEMOPlaces
    // in LEAPUtil). Nothing is held when there is no limit, which is also the case in a serial
    // calculation. The Stop button is looked at while waiting.
    NEMOPlace := 0;
    LastNEMOWaitMs := 0;
    NEMOPlaces := ReadNEMOPlaces(gl.Workpath, NEMOPlaceKey);
    if NEMOPlaces > 0 then
      begin
        NEMOWaitStart := GetTickCount64;
        NEMOWaitSaid := false;
        try
        repeat
          NEMOPlace := TryTakeNEMOPlace(NEMOPlaceKey, NEMOPlaces);
          if NEMOPlace = 0 then
            begin
              if not NEMOWaitSaid then
                begin
                  NEMOWaitSaid := true;
                  MarkNEMOWaiting(gl.Workpath, true);
                  LogMsg(Format('NEMO for scenario %d waits for memory: all %d places are taken.', [ScenarioID, NEMOPlaces]));
                  AppendSolverLogLine(DebugFN, _('Waiting for memory: other optimizations are running.'));
                end;
              RefreshCalcDialog(_('Waiting for memory to optimize'), OptBrID, gl.FirstScenarioYear, FirstRegionID, ScenarioID, true, true);
              TestForStopBtn(ScenarioID, FirstRegionID);
              Sleep(500);
            end;
        until NEMOPlace <> 0;
        finally
          if NEMOWaitSaid then
            MarkNEMOWaiting(gl.Workpath, false);
        end;
        if NEMOWaitSaid then
          begin
            LastNEMOWaitMs := GetTickCount64 - NEMOWaitStart;
            LogMsg(Format('NEMO for scenario %d waited %d s for memory.', [ScenarioID, LastNEMOWaitMs div 1000]));
          end;
      end;
    try
      JuliaRan := BigRunJuliaCommand(Title, DebugFN, ModuleID, ScenarioID, Solver, CommandStr, ResultList, SolverTimedOut, 0 {hidden}, 1, '', NumGroups);
    finally
      ReleaseNEMOPlace(NEMOPlace);
    end;
    if not JuliaRan then
      RaiseLPError(OptBrID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, OptVarID, 0, _('Failed to run Julia/NEMO.'), '', false, true);
    // Say WHY when the solver was stopped for running too long. Without this
    // the only symptom is DebugNEMO finding no completion status in the log and
    // reporting that the run "was interrupted or never started" -- true, but it
    // sends the user to the log to work out something LEAP already knows. With
    // a user-settable limit a timeout is an ordinary thing to hit, so it is
    // worth naming, along with where to change it.
    if SolverTimedOut then
      begin
        // The CAUSE only. The "adjust timeouts" advice is added once per run by
        // the IDE (MainForm.ReportCalcFailures): it is the same sentence
        // whatever timed out, and seven timed-out scenarios repeated it seven
        // times, in every pane and every diagnostic row.
        //
        // Rationing it HERE cannot work. In parallel a scenario may get its own
        // worker PROCESS, so "once per process" is once per scenario -- exactly
        // what it was meant to avoid.
        TimeoutMsg := Format(_('Calculation timed out after %s mins.'),
                             [FloatToStrF(gl.CalcTimeoutMins, ffGeneral, 6, 2)]);
        // Append to the solver log itself, so the reason appears in the
        // Optimization Monitor pane -- which is where the user is watching --
        // and in the copy saved with the area. The pane otherwise just stops
        // mid-sentence with nothing to say why.
        AppendSolverLogLine(DebugFN, '*** ' + TimeoutMsg + ' ***');
        // And as a diagnostic, so it survives the dialog being dismissed.
        // Continue-on-error records failures itself; this covers stop-on-error
        // too, where nothing else would write one.
        // Only when nothing else will record it. In continue-on-error mode
        // MainForm.RecordScenarioFailure writes its own diagnostic for every
        // failed scenario, so adding one here too put TWO rows per scenario in
        // the table -- "Calculation timed out..." and "Scenario X could not be
        // calculated: Calculation timed out...".
        if not ContinuePastCalcErrors(ScenarioID) then
          try
            AddDiagNosticMessage(OptBrID, -1, FirstRegionID, ScenarioID,
                                 gl.FirstScenarioYear, cmtError, TimeoutMsg, true);
          except
          end;
        // errSolverTimeout so the IDE can recognise this in a failure it did not
        // raise. The advice rides in the dialog's detail text, shown once and
        // only in stop-on-error mode -- continue-on-error suppresses the dialog.
        RaiseLPError(OptBrID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, OptVarID,
                     errSolverTimeout, TimeoutMsg,
                     _('Adjust timeouts in the Settings: Optimization screen.'),
                     false, true);
      end;
  finally
    Params.free;
    ResultList.free;
  end;
end;

function DemandUnitCapacityGW(const BranchID, RegionID, ScenarioID: integer): double;
// The output capacity of ONE device of an optimized demand technology, in GW.  This single factor
// carries demand-side capacity between LEAP's device counts and NEMO's power units:
//   devices * factor       = the GW written to NEMO (exogenous, min/max devices and additions)
//   GW read back / factor  = devices
//   cost per device / factor = the cost per GW written to NEMO (capital and fixed O&M)
// Demand technologies used to be given a per-branch CapacityToActivityUnit instead, chosen so
// that NEMO's capacity variable WAS the device count.  That put device counts (millions) next to
// per-device costs and activities (tiny) in the same LP and scaled badly - see bug 391.  Now every
// technology, demand or transformation, uses NEMO's default CapacityToActivityUnit (31.536
// PJ/GW-yr) and the LP is the same one up to a rescaling, so results are unchanged.
// The factor is fixed at the first scenario year, as the old CapacityToActivityUnit was: NEMO
// keeps a device's capacity for its whole life, so a year-varying factor would misreport device
// counts on read-back.  Unit capacity "of input" is turned into output capacity with the
// efficiency, because a demand technology's activity in NEMO is its useful-energy output.
// CGH 2026-09-03
var
  UnitCapacity, EffVal: double;
begin
  UnitCapacity := GetResult(BranchID, DMDUnitCapacityID, RegionID, ScenarioID, gl.FirstScenarioYear) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDUnitCapacityScale)) *
    CalcData.SameClassConvUnits(StaticGetExpressionI(BranchID, DMDUnitCapacityUnitID), KiloWattsUnit); // kW
  if UnitCapacity <= 0 then
    datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, gl.FirstScenarioYear, DMDUnitCapacityID, 0, Format(_('Unit demand capacity is %s kW. It must be greater than zero.'), [FloattostrF(UnitCapacity, ffFixed, 15, 3)]), '', true, true);
  if (StaticGetExpressionI(BranchID, DMDUnitCapacityOfTypeID) = 1) then // its per input so *Eff to get output cap
    begin
      EffVal := GetResult(BranchID, DMDEfficiencyID, RegionID, ScenarioID, gl.FirstScenarioYear) / 100;
      if EffVal <= 0 then
        datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, gl.FirstScenarioYear, DMDEfficiencyID, 0, Format(_('Demand efficiency is %s%%. It must be greater than zero.'), [FloattostrF(EffVal * 100, ffFixed, 15, 2)]), '', true, true);
      UnitCapacity := UnitCapacity * EffVal; // kW of output
    end;
  result := UnitCapacity * CalcData.SameClassConvUnits(KiloWattsUnit, GigawattsUnit); // GW per device
end;

procedure ReadNEMOResults(const Solver, ModuleID, ScenarioID, LPLoop: integer; var ErrMess: string);

const
  BlankVal = 0;
  OMProduction = 0; // Opmodes
  OMConsumption = 1;
  LPPrecision = 7;

type
  TWithinAreaFlowRec = record // #233 Part 2: one per (region, LEAP fuel, year) within-area trade bucket
    RegionID, LEAPFuelID, YearID, BranchID: integer;
    ImportGJ, ExportGJ: double;
  end;

var
  DateStr, NEMOFileName, NEMOFileNameShort, NEMOTableName, TermStr, ValString, Expression, SolverName, AxName, RegStr: string;
  LastVal, ProdFactor, TheVal, AnnVal, FromAnnValkWHr, ToAnnValkWHr, TotVal, MaxCap, FracBuilt, CumFracBuilt, CapConvFactor, EnergyConvFactor, kWVal, kWHrVal: double;
  c, CatID, TlID, CatIndex, NumDemandTech, OpMode, f, k, b, r, y, ts, TSID, RegID, FuelID, LEAPFuelID, LEAPFuelIndex, NEMOFuelID, NumTimeSlices, NumTech, NumSupply, NumOutFuels, TranModuleID, BranchID, tl, BranchType, BranchOrder, DemandOrder, FlowSign, NumYears, FromRegID, ToRegID,
    YearID, CapScaleID, CapUnitID, LastBranchID, CapDenomUnitID, ItemIndex, RSCBranchID, BalFuelID: integer;
  SomeOptimized, AlreadyCapacityDiagnostic, AlreadyProductionDiagnostic, stackable, HasTransmissionResults, AllDMDTechZero, UseSystemShape: boolean;
  DmdShape: TFuelLoadShape;
  DemandGJ: double;
  Tech, RegInfo, FuelInfo, TimeSliceInfo: TechRecordType;
  TechField, RegField, TSField, FuelField, YearField, ValField: TField;
  TechBranches: TIntegerArray;
  CapVals: T2DimDoubleArray;
  TranLine: TLineRecord;
  FromTranNode, ToTranNode: TNodeRecord;
  RegRec, RegionRecord, FromRegionRecord, ToRegionRecord: TRegionRecord;

  ResultValTechDemands, ResultValCatDemands: T3DimDoubleArray;
  PrimReqTimeSlicedGJ: T4DimDoubleArray;
  TradeTSGJ: T4DimDoubleArray; // #21: net time-sliced trade per [region, fuel, year, time slice] -> RSCTradeFlowID
  AllZero, AllValsSame: boolean;
  SetItem: TSetItemRecord;
  OptDMDCatArray: TIntegerArray;
  DateFormatSettings: TFormatSettings;
  TSRecord: TimeSliceRecord;
  TempNEMOTable: TFDTable;
  NemoQuery: TFDQuery;
  WAFlows: array of TWithinAreaFlowRec; // #233 Part 2: within-area import/export accumulator
  WAFlowCount: integer;
  LineEff, WASendGJ, WARecvGJ, NetGJ: double;

  procedure _RequireNemoTable(const TableName: string);
  // Guards every "SELECT ... from <NEMO table>" read below. NEMO can report a scenario
  // as solved and LEAP can still find one of its results tables missing: NEMO writes
  // the tables requested in varstosave one at a time, and the solved status it reports
  // is set before that writing finishes, so a run that dies partway through saving
  // results (out of memory, disk, a locked file) still looks solved to LEAP. Reading a
  // table that was never written throws a raw, uncaught FireDAC "no such table" error
  // straight at the user with no LEAP context -- so every table this code assumes
  // exists needs to be checked here first and reported as a normal LEAP error instead.
  begin
    TempNEMOTable.Close;
    TempNEMOTable.TableName := TableName;
    if not TempNEMOTable.Exists then
      begin
        TempNEMOTable.Close;
        datamodule1.RaiseLPError(ModuleID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, ModuleOptimizationID, 0,
          Format(_('Optimization results for scenario "%s" are incomplete.'), [GetScenario(ScenarioID).Name]),
          Format(_('Required NEMO SQLite table "%s" not found.'),[TableName]),
          false, true);
      end;
    TempNEMOTable.Close;
  end;

  procedure _AddWithinAreaFlow(const aRegionID, aLEAPFuelID, aYearID, aBranchID: integer; const aImportGJ, aExportGJ: double);
  // #233 Part 2: accumulate gross within-area import/export energy (GJ) per (region, LEAP fuel, year),
  // summing across all inter-region transmission lines and all NEMO fuels that map to the same LEAP fuel.
  var
    j: integer;
  begin
    for j := 0 to WAFlowCount - 1 do
      if (WAFlows[j].RegionID = aRegionID) and (WAFlows[j].LEAPFuelID = aLEAPFuelID) and (WAFlows[j].YearID = aYearID) then
        begin
          WAFlows[j].ImportGJ := WAFlows[j].ImportGJ + aImportGJ;
          WAFlows[j].ExportGJ := WAFlows[j].ExportGJ + aExportGJ;
          Exit;
        end;
    if WAFlowCount > High(WAFlows) then
      SetLength(WAFlows, WAFlowCount + 64);
    WAFlows[WAFlowCount].RegionID := aRegionID;
    WAFlows[WAFlowCount].LEAPFuelID := aLEAPFuelID;
    WAFlows[WAFlowCount].YearID := aYearID;
    WAFlows[WAFlowCount].BranchID := aBranchID;
    WAFlows[WAFlowCount].ImportGJ := aImportGJ;
    WAFlows[WAFlowCount].ExportGJ := aExportGJ;
    Inc(WAFlowCount);
  end;

  procedure ReadDemandData(TabName: string; VarIDa, ExID1a, ExID2a: integer; ScFac: double = 1; TwoVars: boolean = false; ForExVarID: integer = 0; VarIDb: integer = 0; ExID1b: integer = 0; ExID2b: integer = 0;
    GWToDevices: boolean = false); // GWToDevices: the NEMO value is a capacity in GW; divide by the unit capacity to report devices. CGH 2026-09-03

  var
    IR, TheVal, DomFrac, AnnFac, CostVal: double;
    TheBranchOrder, TheYearID, t, yy, Lifetime: integer;
    RegRecord: TRegionRecord;
    TheTechField, TheRegField, TheYearField, TheValField: TField;
    TheTech, TheRegInfo: TechRecordType;

  begin
    _RequireNemoTable(TabName);
    NemoQuery.SQL.Text := Format('SELECT * from %s ORDER by r, y, t', [TabName]);
    NemoQuery.Open();
    TheRegField := NemoQuery.FieldByName('r');
    TheTechField := NemoQuery.FieldByName('t');
    TheYearField := NemoQuery.FieldByName('y');
    TheValField := NemoQuery.FieldByName('val');
    try
      while not NemoQuery.eof do
        begin
          TheTech := datamodule1.TechFromName(TheTechField.AsString);
          if (TheTech.TechType in [ttDemand]) then
            begin
              TheBranchOrder := GetOrdFromSetItems(TheTech.ID, SetArray[oDimTechnologySet]);
              Assert(TheBranchOrder >= 0, Format(_('Field (%s) is not a valid branch in NEMO results table "%s" in database "%s".'), [TheTechField.AsString, TabName, NEMOFileNameShort]));
              TheRegInfo := datamodule1.TechFromName(TheRegField.AsString);
              Assert(TheRegInfo.TechType = ttRegion, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [TheRegField.AsString, TabName, NEMOFileNameShort]));
              RegRecord := GetRegion(TheRegInfo.ID);
              Assert(RegRecord.ID > 0, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [TheRegField.AsString, TabName, NEMOFileNameShort]));
              TheYearID := TheYearField.AsInteger;
              Assert(Between(TheYearID, gl.BaseYear, gl.endyear), Format(_('Bad year value (%d) in NEMO results table "%s" in database "%s".'), [TheYearID, TabName, NEMOFileNameShort]));
              TheVal := TheValField.AsFloat * ScFac;
              if GWToDevices then
                TheVal := TheVal / DemandUnitCapacityGW(TheTech.ID, RegRecord.ID, ScenarioID);
              AnnFac := 1;
              if ExID1a = CapCostDimID then
                begin
                  Assert(TwoVars, 'Not TwoVars');
                  IR := GetResult(TheTech.ID, DMDInterestRateID, RegRecord.ID, ScenarioID, TheYearID) / 100;
                  if IR < 0 then
                    IR := 0;
                  Lifetime := Trunc(GetResult(TheTech.ID, DMDLifetimeID, RegRecord.ID, ScenarioID, gl.FirstScenarioYear));
                end;
              if TwoVars and gl.ShowForEx then
                DomFrac := 1 - (GetResult(TheTech.ID, ForExVarID, RegRecord.ID, ScenarioID, TheYearID) / 100)
              else
                DomFrac := 1;
              if ExID1a = CapCostDimID then
                begin
                  // write invest cost
                  WriteResult(TheTech.ID, RegRecord.ID, ScenarioID, TheYearID, InvestmentCostID, ExogCapacity, CostDomesticID, TheVal * DomFrac);
                  if gl.ShowForEx then
                    WriteResult(TheTech.ID, RegRecord.ID, ScenarioID, TheYearID, InvestmentCostID, ExogCapacity, CostForeignID, TheVal * (1 - DomFrac));
                  // write annualized capital costs forward over lifetime of plant but not beyonf last cost year
                  // ... and only into result years: the loop steps through every year of the lifetime, and
                  // a year the area does not calculate was given a cost no other result has (bug 572).
                  // CGH 2026-11-03
                  for t := 0 to Lifetime - 1 do
                    begin
                      yy := TheYearID + t;
                      if OKtoSaveYearCosts(yy) and IsResultYear(yy) then
                        begin
                          AnnFac := GetAnnualizationFactor(gl.AnnualizationMethod, 1, 0, IR, Lifetime, t + 1);
                          CostVal := ReadResult(TheTech.ID, RegRecord.ID, ScenarioID, yy, SocialCostID, CapCostDimID, CostDomesticID);
                          CostVal := CostVal + (TheVal * DomFrac * AnnFac);
                          if OKtoSaveYearCosts(yy) then
                            WriteResult(TheTech.ID, RegRecord.ID, ScenarioID, yy, SocialCostID, CapCostDimID, CostDomesticID, CostVal);
                          if gl.ShowForEx then
                            begin
                              CostVal := ReadResult(TheTech.ID, RegRecord.ID, ScenarioID, yy, SocialCostID, CapCostDimID, CostForeignID);
                              CostVal := CostVal + (TheVal * AnnFac * (1 - DomFrac));
                              if OKtoSaveYearCosts(yy) then
                                WriteResult(TheTech.ID, RegRecord.ID, ScenarioID, yy, SocialCostID, CapCostDimID, CostForeignID, CostVal);
                            end;
                        end;
                    end;
                end
              else
                begin
                  WriteResult(TheTech.ID, RegRecord.ID, ScenarioID, TheYearID, VarIDa, ExID1a, ExID2a, TheVal * DomFrac);
                  if TwoVars and gl.ShowForEx then
                    WriteResult(TheTech.ID, RegRecord.ID, ScenarioID, TheYearID, VarIDb, ExID1b, ExID2b, TheVal * (1 - DomFrac));
                end;
            end;
          NemoQuery.Next;
        end;
    finally
      NemoQuery.Close;
    end;
  end;

  procedure _WriteCapVals(const RID: integer);

  var
    b, BID, BType, yy, LocalModuleID: integer;
    CapVal, CapLastVal, CFactor: double;
    CapAllValsSame, CapAllZero: boolean;
    VStr, TStr, CapExp: string;
    ModRec: TBranchData;

  begin
    for b := 0 to High(SetArray[oDimProcessSet].Items) do
      begin
        BID := SetArray[oDimProcessSet].Items[b].ID;
        BType := GetBranch(BID).BranchType;
        Assert((BType in [BTypeProcess, BTypeDemandTechnology]), Format('Branch %d is not process in _WriteCapVals', [BID]));
        if BType = BTypeProcess then
          begin
            LocalModuleID := GetParentID(BID, 2);
            ModRec := GetBranch(LocalModuleID);
            if BranchExists(BID) and FastIsBranchVisible(BID, RID) then
              begin
                CFactor := CalcData.SameClassConvUnits(StaticGetExpressionI(LocalModuleID, mDataCapacityUnit), GigawattsUnit) * DataScaleFactor(StaticGetExpressionI(LocalModuleID, mDataCapacityScale));
                CapExp := fnPrefix + StrRight('000' + Inttostr(DataFn), 3) + '(' + ExpQuote; // use data fn so that 0 additions handled properly
                TStr := '';
                CapAllZero := true;
                CapAllValsSame := true;
                CapLastVal := -99999;
                for yy := gl.FirstScenarioYear to gl.endyear do
                  if IsResultYear(yy) then
                    begin
                      CapVal := CapVals[b, yy - gl.BaseYear] / CFactor; // SetArray[oDimProcessSet].Items[b].IX
                      if (yy > gl.FirstScenarioYear) and (CapVal <> CapLastVal) then
                        CapAllValsSame := false;
                      if not SameValue(CapVal, BlankVal, SameValueEpsilon) then
                        begin
                          if TStr <> '' then
                            TStr := TStr + gl.ListSeparator + ' ';
                          VStr := FloatToStr(EliminateArbitraryPrecision(CapVal, LPPrecision));
                          TStr := TStr + Inttostr(yy) + gl.ListSeparator + ' ' + VStr;
                          CapAllZero := false;
                        end;
                      CapLastVal := CapVal;
                    end;
                CapExp := CapExp + TStr + ExpQuote + ')';
                if CapAllZero then
                  CapExp := Format('0 %s %s (NEMO/%s)', [CalcOptimizationComment2, DateStr, SolverName])
                else if CapAllValsSame then
                  CapExp := Format('%s %s %s (NEMO/%s)', [trim(ConvertExpressionToEnglish(FloatToStr(EliminateArbitraryPrecision(CapVal, LPPrecision)))), CalcOptimizationComment2, DateStr, SolverName])
                else
                  CapExp := Format('%s %s %s (NEMO/%s)', [trim(ConvertExpressionToEnglish(CapExp)), CalcOptimizationComment2, DateStr, SolverName]);
                PutExpression(BID, ProcessOptimizedNewCapacityID, RID, ScenarioID, CapExp);
              end;
          end;
      end;
  end;

begin
  TempNEMOTable := TFDTable.create(nil);
  NemoQuery := TFDQuery.create(nil);
  try
    NEMOFileNameShort := 'NEMO_' + Inttostr(ScenarioID) + '.sqlite';
    NEMOFileName := gl.CurrentAreaPath + NEMOFileNameShort;
    AlreadyCapacityDiagnostic := false;
    AlreadyProductionDiagnostic := false;
    NumTech := Length(SetArray[oDimTechnologySet].Items);
    NumOutFuels := Length(SetArray[oDimOutputFuelSet].Items);
    NumSupply := Length(SetArray[oDimSupplySet].Items);
    NumDemandTech := Length(SetArray[oDimDemandTechSet].Items);
    OptDMDCatArray := datamodule1.GetOptimizedDemandBranches(ModuleID <> -1, ScenarioID, true); // gets list of all optimized useful demand categories
    DateFormatSettings.DateSeparator := '/';
    DateFormatSettings.TimeSeparator := ':';
    DateFormatSettings.ShortDateFormat := 'mm/dd/yyyy';
    DateFormatSettings.LongTimeFormat := 'hh:nn'; // 24 hr
    DateStr := DateTimetoStr(Now, DateFormatSettings);
    NumYears := gl.endyear - gl.BaseYear + 1;
    NumTimeSlices := Length(TimeSliceArray);
    SolverName := GetSolverName(Solver);

    try
      datamodule1.NEMOConnection.Connected := false;
      datamodule1.NEMOConnection.Params.Values['Database'] := NEMOFileName;
      datamodule1.NEMOConnection.Connected := true;
      TempNEMOTable.Connection := datamodule1.NEMOConnection;
      NemoQuery.Connection := datamodule1.NEMOConnection;
    Except
      On E: Exception do
        RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, Format(_('Could not open NEMO Database: "%s".'), [NEMOFileName]), E.Message, false, false);
    end;
    datamodule1.NEMOConnection.StartTransaction;
    try
      // write zeros for all technologies
      for r := 0 to High(UsedRegionArray) do
        begin
          RegRec := GetRegion(UsedRegionArray[r]);
          for k := 0 to High(SetArray[oDimProcessSet].Items) do
            begin
              BranchID := SetArray[oDimProcessSet].Items[k].ID;
              BranchType := GetBranch(BranchID).BranchType;
              if (BranchType = BTypeProcess) and FastIsBranchVisible(BranchID, RegRec.ID) then
                PutExpression(BranchID, ProcessOptimizedNewCapacityID, RegionArray[r].ID, ScenarioID, Format('0 %s %s (NEMO/%s)', [CalcOptimizationComment2, DateStr, SolverName]));
            end;
        end;

      TempNEMOTable.Close;
      TempNEMOTable.TableName := 'vtransmissionbuilt';
      HasTransmissionResults := TempNEMOTable.Exists;
      TempNEMOTable.Close;

      NEMOTableName := 'vnewcapacity';
      _RequireNemoTable(NEMOTableName);
      for r := 0 to High(UsedRegionArray) do
        begin
          RegRec := GetRegion(UsedRegionArray[r]);
          Init2DoubleArray(CapVals, Length(SetArray[oDimProcessSet].Items), NumYears);
          RegStr := Format('R%d', [RegRec.ID]);
          for YearID := gl.FirstScenarioYear to gl.endyear do
            if IsResultYear(YearID) then
              begin
                NemoQuery.SQL.Text := Format('SELECT t, val from %s WHERE (r=%s) and (y=%d) ORDER by t', [NEMOTableName, QuotedStr(RegStr), YearID]);
                NemoQuery.Open;
                TechField := NemoQuery.FieldByName('t');
                ValField := NemoQuery.FieldByName('val');
                NemoQuery.First;
                while not NemoQuery.eof do
                  begin
                    Tech := datamodule1.TechFromName(TechField.AsString);
                    Assert(Tech.TechType in [ttDemand, ttProc, ttFuel, ttStorage, ttUnserved], Format(_('Bad technology (%s) in NEMO results table "%s" in database "%s".'), [TechField.AsString, NEMOTableName, NEMOFileNameShort]));
                    if Tech.TechType = ttUnserved then
                      begin
                        if ValField.AsFloat > smallnumber then
                          begin
                            if gl.NumRegions > 1 then
                              ErrMess := Format(_('Optimization unable to build all needed capacity in region "%s" in year %d.'), [RegRec.Name, YearID])
                            else
                              ErrMess := Format(_('Optimization unable to build all needed capacity in year %d.'), [YearID]);
                            if gl.InsufCapHandling = InsufCapLEAPWarning then
                              begin
                                if not AlreadyCapacityDiagnostic then
                                  begin
                                    datamodule1.AddDiagnosticMessage(ModuleID, -1, RegRec.ID, ScenarioID, YearID, TMsgDlgType.mtWarning, ErrMess);
                                    AlreadyCapacityDiagnostic := true;
                                  end;
                              end
                            else
                              RaiseLPError(ModuleID, RegRec.ID, ScenarioID, YearID, ModuleOptimizationID, 0, ErrMess, '', false, true);
                          end;
                      end
                    else if Tech.TechType in [ttProc, ttStorage] then
                      begin
                        SetItem := GetSetItemByID(oDimProcessSet, Tech.ID, ItemIndex);
                        Assert(SetItem.ID >= 0, Format('Bad set item (%d) in ReadNEMOResults', [SetItem.ID]));
                        CapVals[ItemIndex, YearID - gl.BaseYear] := ValField.AsFloat;
                      end;
                    NemoQuery.Next;
                  end;
                NemoQuery.Close;
              end;
          _WriteCapVals(RegRec.ID);
        end;
      TempNEMOTable.Close;

      // demand devices
      ReadDemandData('vtotalcapacityannual', DMDDevicesResultID, -1, -1, 1, false, 0, 0, 0, 0, true); // GW in NEMO, reported as devices
      ReadDemandData('vannualfixedoperatingcost', SocialCostID, FixOMCostDimID, CostDomesticID, 1E6, true, DMDFixOMForExID, SocialCostID, FixOMCostDimID, CostForeignID); // million $ total fixed OM for optimized demand devices
      ReadDemandData('vannualvariableoperatingcost', SocialCostID, VarOMCostDimID, CostDomesticID, 1E6, true, DMDVarOMForEXID, SocialCostID, VarOMCostDimID, CostForeignID); // million $ total var OM for optimized demand devices
      ReadDemandData('vcapitalinvestment', SocialCostID, CapCostDimID, CostDomesticID, 1E6, true, DMDCapForExID, SocialCostID, CapCostDimID, CostForeignID); // million $ total Capital cost for optimized demand devices
      ProdFactor := 1 / gl.GJ2PJ; // CalcData.SameClassConvUnits(PetajoulesUnit, GigajoulesUnit);
      // Timesliced production    //read in timesliced production, imports?
      for OpMode := OMProduction to OMConsumption do
        begin
          if OpMode = OMProduction then
            NEMOTableName := 'vproductionbytechnology'
          else
            NEMOTableName := 'vusebytechnology'; // Only need for storage -

          _RequireNemoTable(NEMOTableName);
          NemoQuery.SQL.Text := Format('SELECT * from %s ORDER by r, f, y, t, l', [NEMOTableName]);
          NemoQuery.Open();
          TechField := NemoQuery.FieldByName('t');
          RegField := NemoQuery.FieldByName('r');
          TSField := NemoQuery.FieldByName('l');
          FuelField := NemoQuery.FieldByName('f');
          YearField := NemoQuery.FieldByName('y');
          ValField := NemoQuery.FieldByName('val');
          try
            while not NemoQuery.eof do
              begin
                Tech := datamodule1.TechFromName(TechField.AsString);
                Assert(Tech.TechType in [ttDemand, ttProc, ttStorage, ttFuel, ttUnserved], Format(_('Field (%s) is not a valid TechType in NEMO results table "%s" in database "%s".'), [TechField.AsString, NEMOTableName, NEMOFileNameShort]));
                if Tech.TechType in [ttProc, ttStorage] then
                  begin
                    BranchOrder := GetOrdFromSetItems(Tech.ID, SetArray[oDimTechnologySet]);
                    Assert(BranchOrder >= 0, Format(_('Field (%s) is not a valid branch in NEMO results table "%s" in database "%s".'), [TechField.AsString, NEMOTableName, NEMOFileNameShort]));
                    RegInfo := datamodule1.TechFromName(RegField.AsString);
                    Assert(RegInfo.TechType = ttRegion, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
                    RegionRecord := GetRegion(RegInfo.ID);
                    Assert(RegionRecord.ID > 0, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
                    YearID := YearField.AsInteger;
                    Assert(Between(YearID, gl.BaseYear, gl.endyear), Format(_('Bad year value (%d) in NEMO results table "%s" in database "%s".'), [YearID, NEMOTableName, NEMOFileNameShort]));
                    TimeSliceInfo := datamodule1.TechFromName(TSField.AsString);
                    Assert(TimeSliceInfo.TechType = ttTimeSlice, Format(_('Field (%s) is not a valid time slice in NEMO results table "%s" in database "%s".'), [TSField.AsString, NEMOTableName, NEMOFileNameShort]));
                    TSRecord := GetTimeSlice(TimeSliceInfo.ID);
                    Assert((TSRecord.index >= 0) and (TSRecord.index <= High(TimeSliceArray)), Format(_('Bad time slice (%s) in NEMO results table "%s" in database "%s".'), [TSField.AsString, NEMOTableName, NEMOFileNameShort]));
                    FuelInfo := datamodule1.TechFromName(FuelField.AsString);
                    Assert(FuelInfo.TechType = ttFuel, Format(_('Fuel field (%s) is not a valid fuel in NEMO results table "%s" in database "%s".'), [FuelField.AsString, NEMOTableName, NEMOFileNameShort]));
                    LEAPFuelID := GetNemoFuel(FuelInfo.ID).LEAPFuelID;
                    Assert(LEAPFuelID <> -1, Format(_('Bad fuel (%s) in NEMO results table "%s" in database "%s".'), [FuelInfo.Name]));
                    TheVal := ValField.AsFloat * ProdFactor; // both prod ad cons should be pos values so remeber to subtract sub from prod
                    if (OpMode = OMProduction) then
                      begin
                        WriteResult(Tech.ID, RegionRecord.ID, ScenarioID, YearID, TRNOptimizedDispatchTimeGJID, LEAPFuelID, TSRecord.ID, TheVal);
                        WriteResult(Tech.ID, RegionRecord.ID, ScenarioID, YearID, TRNOptimizedStorageTimeGJID, LEAPFuelID, TSRecord.ID, 0);
                      end
                    else if (OpMode = OMConsumption) and (Tech.TechType = ttStorage) then
                      WriteResult(Tech.ID, RegionRecord.ID, ScenarioID, YearID, TRNOptimizedStorageTimeGJID, LEAPFuelID, TSRecord.ID, TheVal);
                  end;
                NemoQuery.Next;
              end;
          finally
            NemoQuery.Close;
          end;
        end;

      // Non-Timesliced production
      NEMOTableName := 'vproductionbytechnologyannual';
      _RequireNemoTable(NEMOTableName);
      NemoQuery.SQL.Text := Format('SELECT * from %s ORDER by r, f, y, t', [NEMOTableName]);
      NemoQuery.Open();
      TechField := NemoQuery.FieldByName('t');
      RegField := NemoQuery.FieldByName('r');
      FuelField := NemoQuery.FieldByName('f');
      YearField := NemoQuery.FieldByName('y');
      ValField := NemoQuery.FieldByName('val');
      try
        while not NemoQuery.eof do
          begin
            Tech := datamodule1.TechFromName(TechField.AsString);
            Assert(Tech.TechType in [ttDemand, ttProc, ttStorage, ttFuel, ttUnserved], Format(_('Field (%s) is not a valid TechType in NEMO results table "%s" in database "%s".'), [TechField.AsString, NEMOTableName, NEMOFileNameShort]));
            if Tech.TechType in [ttProc, ttStorage] then // only read other stuff if its a process
              begin
                BranchOrder := GetOrdFromSetItems(Tech.ID, SetArray[oDimTechnologySet]);
                Assert(BranchOrder >= 0, Format(_('Field (%s) is not a valid branch in NEMO results table "%s" in database "%s".'), [TechField.AsString, NEMOTableName, NEMOFileNameShort]));
                RegInfo := datamodule1.TechFromName(RegField.AsString);
                Assert(RegInfo.TechType = ttRegion, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
                RegionRecord := GetRegion(RegInfo.ID);
                Assert(RegionRecord.ID > 0, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
                YearID := YearField.AsInteger;
                Assert(Between(YearID, gl.BaseYear, gl.endyear), Format(_('Bad year value (%d) in NEMO results table "%s" in database "%s".'), [YearID, NEMOTableName, NEMOFileNameShort]));
                FuelInfo := datamodule1.TechFromName(FuelField.AsString);
                Assert(FuelInfo.TechType = ttFuel, Format(_('Fuel field (%s) is not a valid fuel in NEMO results table "%s" in database "%s".'), [FuelField.AsString, NEMOTableName, NEMOFileNameShort]));
                LEAPFuelID := GetNemoFuel(FuelInfo.ID).LEAPFuelID;
                TheVal := ValField.AsFloat * ProdFactor;
                WriteResult(Tech.ID, RegionRecord.ID, ScenarioID, YearID, TRNOptimizedDispatchAnnualGJID, LEAPFuelID, -1, TheVal);
              end;
            NemoQuery.Next;
          end;
      finally
        NemoQuery.Close;
      end;

      NEMOTableName := 'vrateofuse'; // [r,l,f,y]    PJ/year
      _RequireNemoTable(NEMOTableName);
      for f := 0 to High(UsedFuelArray) do
        begin
          LEAPFuelID := UsedFuelArray[f];
          SetLength(PrimReqTimeSlicedGJ, 0);
          RSCBranchID := datamodule1.GetRscBranchIDFromFuelID(LEAPFuelID);
          NEMOFuelID := GetLastNemoFuel(LEAPFuelID).ID;
          if (RSCBranchID <> 0) and BranchExists(RSCBranchID) and (not GetNemoFuel(NEMOFuelID).TRNOutputFuel) then
            begin
              LEAPFuelIndex := GetFuel(LEAPFuelID).UsedIndex;
              SetLength(PrimReqTimeSlicedGJ, 0);
              Init4DoubleArray(PrimReqTimeSlicedGJ, Length(UsedRegionArray), NumYears, Length(TimeSliceArray), 2, 0);
              // #356: EndogLoadShapeArray is the system load curve summed up from the demand branches,
              // and a demand only adds to it for a fuel whose system load shape is taken from demand.
              // For any other fuel it holds nothing at all - or, where a time sliced demand method
              // contributed, only part of the total - so reading it here reported the demand side of the
              // time sliced primary supply as zero while the transformation side was right. Where the
              // fuel carries its own system load shape, spread that fuel's annual demand by that shape
              // instead: the same shape the rest of the calculation uses for it. CGH 2026-08-26
              DmdShape := GetFuelLoadShapeFromFuelID(LEAPFuelID);
              UseSystemShape := (DmdShape.FuelID <> -1) and (DmdShape.LoadShapeMethod <> YearlyShapeFromDemand) and (DmdShape.LoadShapeMethod <> YearlyShapeNone);
              for y := gl.BaseYear to gl.endyear do
                if IsResultYear(y) then
                  for r := 0 to High(UsedRegionArray) do
                    begin
                      RegRec := GetRegion(UsedRegionArray[r]);
                      if UseSystemShape then
                        begin
                          DemandGJ := ResultsModule.GetOneYearAggResult2(DemandBranchID, ScenarioID, RegRec.ID, DMDFinalEnergyDemandID, FuelDimID, 0, LEAPFuelID, 0, y, GigajoulesUnit, GigajoulesUnit);
                          for ts := 0 to High(TimeSliceArray) do
                            PrimReqTimeSlicedGJ[RegRec.UsedIndex, y - gl.BaseYear, ts, 0] := DemandGJ * DmdShape.LoadShape[y - gl.BaseYear, RegRec.UsedIndex, ts];
                        end
                      else
                        for ts := 0 to High(TimeSliceArray) do
                          PrimReqTimeSlicedGJ[RegRec.UsedIndex, y - gl.BaseYear, ts, 0] := EndogLoadShapeArray[RegRec.UsedIndex, LEAPFuelIndex, y - gl.BaseYear, ts];
                    end;
              NemoQuery.SQL.Text := Format('SELECT * from %s WHERE (f=%s)', [NEMOTableName, QuotedStr(Format('F%d', [NEMOFuelID]))]);
              // MySendDebug(NemoQuery.SQL.Text);
              NemoQuery.Open();
              RegField := NemoQuery.FieldByName('r');
              TSField := NemoQuery.FieldByName('l');
              FuelField := NemoQuery.FieldByName('f');
              YearField := NemoQuery.FieldByName('y');
              ValField := NemoQuery.FieldByName('val');
              while not NemoQuery.eof do
                begin
                  RegInfo := datamodule1.TechFromName(RegField.AsString);
                  Assert(RegInfo.TechType = ttRegion, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
                  RegionRecord := GetRegion(RegInfo.ID);
                  Assert(RegionRecord.ID > 0, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
                  YearID := YearField.AsInteger;
                  Assert(Between(YearID, gl.BaseYear, gl.endyear), Format(_('Bad year value (%d) in NEMO results table "%s" in database "%s".'), [YearID, NEMOTableName, NEMOFileNameShort]));
                  TimeSliceInfo := datamodule1.TechFromName(TSField.AsString);
                  Assert(TimeSliceInfo.TechType = ttTimeSlice, Format(_('Field (%s) is not a valid time slice in NEMO results table "%s" in database "%s".'), [TSField.AsString, NEMOTableName, NEMOFileNameShort]));
                  TSRecord := GetTimeSlice(TimeSliceInfo.ID);
                  Assert(TSRecord.ID >= 0, Format(_('Bad time slice (%s) in NEMO results table "%s" in database "%s".'), [TSField.AsString, NEMOTableName, NEMOFileNameShort]));
                  TheVal := ValField.AsFloat * ProdFactor * (TSRecord.Hours / 8760);
                  PrimReqTimeSlicedGJ[RegionRecord.UsedIndex, YearID - gl.BaseYear, TSRecord.index, 1] := TheVal;
                  NemoQuery.Next;
                end;
              NemoQuery.Close;
              // #356: this used to write RSCPrimarySupplyTimeSliced here. It no longer does, because the
              // read-back runs in the FIRST pass of the LP loop and the annual Primary Supply that
              // survives is rewritten in the second - so the two results were a pass apart and could not
              // agree. What NEMO knows that nothing else does is the SHAPE of transformation use across
              // the slices, so keep that and let the resource pass apply it to the final annual numbers.
              // Normalized per region and year; left at zero where NEMO produced nothing, which the
              // resource pass reads as "fall back to the fuel's own system load shape".
              // Only where NEMO actually time sliced the fuel. A fuel with no load shape is not time
              // sliced in the model at all (NemoFuelArray[].TimeSliced := FuelArray[].HasLoadShape),
              // so vrateofuse comes back annual and the Hours/8760 above spreads it evenly. Captured,
              // that flat line would look like a real dispatch profile and would beat the far better
              // answer available back in the resource pass - the generation of the processes that burn
              // the fuel. Which is exactly what wind and solar need. CGH 2026-08-27
              if (LEAPFuelIndex >= 0) and GetNemoFuel(NEMOFuelID).TimeSliced then
                for y := gl.BaseYear to gl.endyear do
                  if IsResultYear(y) then
                    for r := 0 to High(UsedRegionArray) do
                      begin
                        RegRec := GetRegion(UsedRegionArray[r]);
                        TotVal := 0;
                        for ts := 0 to High(TimeSliceArray) do
                          TotVal := TotVal + PrimReqTimeSlicedGJ[RegRec.UsedIndex, y - gl.BaseYear, ts, 1];
                        if TotVal <> 0 then
                          for ts := 0 to High(TimeSliceArray) do
                            NemoTranProfile[LEAPFuelIndex, RegRec.UsedIndex, ts, y - gl.BaseYear] :=
                              PrimReqTimeSlicedGJ[RegRec.UsedIndex, y - gl.BaseYear, ts, 1] / TotVal;
                      end;
            end;
        end;
      SetLength(PrimReqTimeSlicedGJ, 0);

      // Optimized Imports and Domestic Production

      SetLength(ResultValTechDemands, 0);
      SetLength(ResultValCatDemands, 0);
      Init3DoubleArray(ResultValTechDemands, NumDemandTech, Length(UsedRegionArray), NumYears, BlankVal);
      Init3DoubleArray(ResultValCatDemands, Length(OptDMDCatArray), Length(UsedRegionArray), NumYears, BlankVal);

      TempNEMOTable.Close;
      NEMOTableName := 'vproductionbytechnologyannual';
      _RequireNemoTable(NEMOTableName);
      NemoQuery.SQL.Text := Format('SELECT * from %s ORDER by r, f, t, y', [NEMOTableName]);
      NemoQuery.Open();

      try
        RegField := NemoQuery.FieldByName('r');
        TechField := NemoQuery.FieldByName('t');
        FuelField := NemoQuery.FieldByName('f');
        YearField := NemoQuery.FieldByName('y');
        ValField := NemoQuery.FieldByName('val');
        while not NemoQuery.eof do
          begin
            RegInfo := datamodule1.TechFromName(RegField.AsString);
            Assert(RegInfo.TechType = ttRegion, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
            RegionRecord := GetRegion(RegInfo.ID);
            Assert(RegionRecord.ID > 0, Format(_('Field (%s) is not a valid region in NEMO results table "%s" in database "%s".'), [RegField.AsString, NEMOTableName, NEMOFileNameShort]));
            Tech := datamodule1.TechFromName(TechField.AsString);
            Assert(Tech.TechType in [ttDemand, ttProc, ttStorage, ttFuel, ttUnserved], Format(_('Field (%s) is not a valid TechType in NEMO results table "%s" in database "%s".'), [TechField.AsString, NEMOTableName, NEMOFileNameShort]));
            FuelInfo := datamodule1.TechFromName(FuelField.AsString);
            Assert(FuelInfo.TechType = ttFuel, Format(_('Fuel field (%s) is not a valid fuel in NEMO results table "%s" in database "%s".'), [FuelField.AsString, NEMOTableName, NEMOFileNameShort]));
            LEAPFuelID := GetNemoFuel(FuelInfo.ID).LEAPFuelID;
            Assert(IsInteger(YearField.AsString, false), Format(_('Field (%s) is not an integer in NEMO results table "%s" in database "%s".'), [YearField.AsString, NEMOTableName, NEMOFileNameShort]));
            YearID := SafeStrToInt(YearField.AsString);
            Assert(Between(YearID, gl.BaseYear, gl.endyear), Format(_('Bad year value (%d) in NEMO results table "%s" in database "%s".'), [YearID, NEMOTableName, NEMOFileNameShort]));
            if (Tech.TechType in [ttDemand]) then
              begin
                DemandOrder := GetOrdFromSetItems(Tech.ID, SetArray[oDimDemandTechSet]);
                Assert(DemandOrder >= 0, Format(_('Tech field (%s) is not a valid demand branch in NEMO results table "%s" in database "%s".'), [TechField.AsString, NEMOTableName, NEMOFileNameShort]));
                BranchID := Tech.ID;
                BranchType := GetBranch(BranchID).BranchType;
                Assert(BranchType = BTypeDemandTechnology, Format('Bad branchtype (%) in ReadNemoResults:vproductionbytechnologyannual', [BranchType]));
                CatID := GetParentID(BranchID);
                CatIndex := IsInArray(CatID, OptDMDCatArray);
                Assert(CatIndex <> -1, Format('Demand tech ID %d does not have a matching useful category in ReadNEMOResults', [BranchID]));
                if FastIsBranchVisible(BranchID, RegionRecord.ID) then
                  begin
                    ResultValTechDemands[DemandOrder, RegionRecord.UsedIndex, YearID - gl.BaseYear] := ValField.AsFloat;
                    ResultValCatDemands[CatIndex, RegionRecord.UsedIndex, YearID - gl.BaseYear] := ResultValCatDemands[CatIndex, RegionRecord.UsedIndex, YearID - gl.BaseYear] + ValField.AsFloat;
                  end;
              end
            else if (Tech.TechType in [ttFuel]) then // only if its for fuels
              begin
                if (LEAPFuelID <> NonEnergyFuelID) then
                  begin
                    BranchID := GetResourcebyFuelID(LEAPFuelID).BranchID;
                    if BranchID <> -1 then
                      begin
                        BranchType := GetBranch(BranchID).BranchType;
                        Assert(BranchType = BTypeResource, Format('Bad branchtype (%) in ReadNemoResults:vproductionbytechnologyannual', [BranchType]));
                        if FastIsBranchVisible(BranchID, RegionRecord.ID) then
                          begin
                            if Tech.IsImportVal = OptStImports then
                              WriteResult(BranchID, RegionRecord.ID, ScenarioID, YearID, TRNOptimizedImportsGJID, -1, -1, ValField.AsFloat * ProdFactor)
                            else
                              WriteResult(BranchID, RegionRecord.ID, ScenarioID, YearID, TRNOptimizedIndigenousProductionGJID, -1, -1, ValField.AsFloat * ProdFactor)
                          end;
                      end;
                  end;
              end;
            NemoQuery.Next;
          end;
      finally
        NemoQuery.Close;
      end;
      // write demand shares back to activity level expression
      // Save to LEAP
      // One cache invalidation and one reset of the parallel-blocker answers for all the writes: each
      // invalidation walks every stored value. Nothing in this loop reads what the writes change.
      // CGH 2026-11-04
      ExprCacheBeginInvalidateBatch;
      BeginBulkExpressionWrites;
      try
      for r := 0 to High(UsedRegionArray) do
        begin
          RegRec := GetRegion(UsedRegionArray[r]);
          for c := 0 to High(OptDMDCatArray) do
            begin
              TechBranches := GetChildIDArray(OptDMDCatArray[c]);
              AllDMDTechZero := true;
              SomeOptimized := false;
              LastBranchID := -999;
              for b := 0 to High(TechBranches) do
                begin
                  BranchID := TechBranches[b];
                  CatID := GetParentID(BranchID);
                  BranchType := GetBranch(BranchID).BranchType;
                  if (BranchType in [BTypeDemandTechnology]) and FastIsBranchVisible(BranchID, RegRec.ID) then
                    begin
                      if GetIsDemandBranchOptimized(GetParentID(BranchID), ScenarioID, RegRec.ID) then // dont write results back if region
                        begin
                          LastBranchID := BranchID;
                          SomeOptimized := true;
                          DemandOrder := GetOrdFromSetItems(BranchID, SetArray[oDimDemandTechSet]);
                          CatIndex := IsInArray(CatID, OptDMDCatArray);
                          // Interp, not Data: NEMO only returns the optimization years, so in an Every-N-years or
                          // custom-years model the Data function gave a share of zero for every year in between.
                          // A share is a level, not an event, so it interpolates. CGH 2026-09-03
                          Expression := fnPrefix + StrRight('000' + Inttostr(Interpfn), 3) + '(' + ExpQuote;
                          TermStr := '';
                          AllZero := true;
                          AllValsSame := true;
                          LastVal := -99999;
                          // MySendDebug(Format('CatIndex:%d, DemandOrder:%d, RegIndex:%d, YX:%d', [CatIndex, DemandOrder, RegRec.UsedIndex, y - gl.BaseYear]));
                          for y := gl.FirstScenarioYear to gl.endyear do
                            begin
                              TotVal := ResultValCatDemands[CatIndex, RegRec.UsedIndex, y - gl.BaseYear];
                              TheVal := ResultValTechDemands[DemandOrder, RegRec.UsedIndex, y - gl.BaseYear];
                              // A year NEMO reported nothing for (not an optimization year) gets no point, so
                              // Interp bridges it. A year it did report gets a point even when this technology's
                              // share is 0: the blank sentinel is 0 too, and a 0 share used to be dropped like a
                              // missing year, so Interp bridged it from the neighboring years while the siblings
                              // were right, the shares summed above 100 and the last technology's Remainder(100)
                              // went negative (bug 451). CGH 2026-10-17
                              if TotVal = 0 then
                                Continue;
                              AnnVal := 100 * TheVal / TotVal;
                              if (TermStr <> '') and (not SameValue(AnnVal, LastVal, SameValueEpsilon)) then
                                AllValsSame := false;
                              if TermStr <> '' then
                                TermStr := TermStr + gl.ListSeparator + ' ';
                              ValString := FloatToStr(EliminateArbitraryPrecision(AnnVal, LPPrecision));
                              TermStr := TermStr + Inttostr(y) + gl.ListSeparator + ' ' + ValString;
                              if not SameValue(AnnVal, 0, SameValueEpsilon) then
                                AllZero := false;
                              LastVal := AnnVal;
                            end;
                          Expression := Expression + TermStr + ExpQuote + ')';
                          if AllZero then
                            Expression := '0 ' + Format('%s %s (NEMO/%s)', [CalcOptimizationComment2, DateStr, GetSolverName(Solver)])
                          else if AllValsSame then
                            begin
                              Expression := trim(ConvertExpressionToEnglish(FloatToStr(EliminateArbitraryPrecision(AnnVal, LPPrecision)))) + ' ' + Format('%s %s (NEMO/%s)', [CalcOptimizationComment2, DateStr, GetSolverName(Solver)]);
                              AllDMDTechZero := false;
                            end
                          else
                            begin
                              Expression := trim(ConvertExpressionToEnglish(Expression)) + ' ' + Format('%s %s (NEMO/%s)', [CalcOptimizationComment2, DateStr, GetSolverName(Solver)]);
                              AllDMDTechZero := false;
                            end;
                          PutExpression(BranchID, DMDActivityLevelID, RegRec.ID, ScenarioID, Expression); // put back into leap
                        end;
                    end;
                end;
              if SomeOptimized and (LastBranchID <> -999) then
                begin
                  Expression := '@F009(100) ' + Format('%s %s (NEMO/%s)', [CalcOptimizationComment2, DateStr, GetSolverName(Solver)]);
                  PutExpression(LastBranchID, DMDActivityLevelID, RegRec.ID, ScenarioID, Expression); // put back into leap
                end;
              if SomeOptimized and AllDMDTechZero then
                datamodule1.AddDiagnosticMessage(OptDMDCatArray[c], DMDActivityLevelID, RegRec.ID, ScenarioID, gl.FirstScenarioYear, TMsgDlgType.mtWarning, Format(_('Optimization calculated zero shares for all technologies under demand branch "%s".'), [GetBranchName(OptDMDCatArray[c])]));
            end;
        end;
      finally
        EndBulkExpressionWrites;
        ExprCacheEndInvalidateBatch;
      end;

      SetLength(ResultValTechDemands, 0);
      SetLength(ResultValCatDemands, 0);
      // #233/#21: rebuild the shared within-area store from scratch for this NEMO read. Both the transmission
      // read-back (below) and the optimized-trade read-back deposit into it; the final accounting pass consumes
      // it. Cleared here unconditionally so it is fresh even when a scenario trades but has no transmission.
      ClearNemoWithinAreaFlows;
      if gl.NetworkFlows and HasTransmissionResults then
        begin
          NEMOTableName := 'vtransmissionbuilt';
          for tl := 0 to High(SetArray[oDimLineSet].Items) do
            begin
              TlID := SetArray[oDimLineSet].Items[tl].ID;
              TranLine := GetTransmissionLine(TlID);
              TranModuleID := GetParentID(TranLine.LineBranchID, 2);
              FromTranNode := GetTransmissionNode(TranLine.FromNodeID);
              RegID := GetRegion(FromTranNode.RegionID).ID;
              Assert(GetBranch(TranModuleID).BranchType = BTypeModule, Format('Bad module (%d) when writing vtransmissionbuilt in ReadNEMOResults', [TranModuleID]));
              NemoQuery.SQL.Text := Format('SELECT * from %s WHERE (tr=%s) ORDER by y', [NEMOTableName, QuotedStr(Format('T%d', [TlID]))]);
              NemoQuery.Open;
              YearField := NemoQuery.FieldByName('y');
              ValField := NemoQuery.FieldByName('val');
              datamodule1.TRNGetUnitsandStacking(TranLine.LineBranchID, TransmissionCapacityID, AxName, stackable, CapScaleID, CapUnitID, CapDenomUnitID);
              MaxCap := GetResult(TranLine.LineBranchID, TransmissionCapacityID, RegID, ScenarioID, gl.FirstScenarioYear) * CalcData.SameClassConvUnits(CapUnitID, KiloWattsUnit) * DataScaleFactor(CapScaleID);
              CumFracBuilt := 0;
              FuelID := FromTranNode.FuelID;
              LEAPFuelID := GetNemoFuel(FuelID).LEAPFuelID;
              if GetRegion(FromTranNode.RegionID).IncludeInResults then
                while not NemoQuery.eof do
                  begin
                    YearID := YearField.AsInteger;
                    Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('Bad year value (%d) in NEMO results table "%s" in database "%s".', [YearID, NEMOTableName, NEMOFileNameShort]));
                    Assert(FastIsBranchVisible(TranLine.LineBranchID, RegID), Format('Branch not vis reading transmission line data in NEMO results table "%s" in database "%s".', [NEMOTableName, NEMOFileNameShort]));
                    FracBuilt := ValField.AsFloat;
                    CumFracBuilt := CumFracBuilt + FracBuilt; // running total kept only for the sanity check below
                    Assert(Between(FracBuilt, 0, 1.00000001), Format('Bad fraction built in NEMO Transmission line results in table "%s" in database "%s".', [NEMOTableName, NEMOFileNameShort]));
                    Assert(Between(CumFracBuilt, 0, 1.0000001), Format('Bad total fraction built in NEMO Transmission line results in table "%s" in database "%s".', [NEMOTableName, NEMOFileNameShort]));
                    // #271: report the capacity ADDED this year (NEMO's annual vtransmissionbuilt increment), not the
                    // cumulative amount built to date. FracBuilt is the fraction of the full line built in this year.
                    WriteResult(TranLine.LineBranchID, RegID, ScenarioID, YearID, TransmissionCapacityAddedID, LEAPFuelID, -1, MaxCap * FracBuilt);
                    NemoQuery.Next;
                  end;
              NemoQuery.Close;
            end;
          NemoQuery.Close;
          // #273: report the TOTAL installed capacity per line/year from NEMO's vtransmissionexists
          // (fraction of the line existing that year). Unlike cumulating annual additions, this reflects
          // exogenous construction years and retirement/lifetime, so it can be non-monotonic. No accumulation.
          NEMOTableName := 'vtransmissionexists';
          _RequireNemoTable(NEMOTableName);
          for tl := 0 to High(SetArray[oDimLineSet].Items) do
            begin
              TlID := SetArray[oDimLineSet].Items[tl].ID;
              TranLine := GetTransmissionLine(TlID);
              TranModuleID := GetParentID(TranLine.LineBranchID, 2);
              FromTranNode := GetTransmissionNode(TranLine.FromNodeID);
              RegID := GetRegion(FromTranNode.RegionID).ID;
              Assert(GetBranch(TranModuleID).BranchType = BTypeModule, Format('Bad module (%d) when writing vtransmissionexists in ReadNEMOResults', [TranModuleID]));
              NemoQuery.SQL.Text := Format('SELECT * from %s WHERE (tr=%s) ORDER by y', [NEMOTableName, QuotedStr(Format('T%d', [TlID]))]);
              NemoQuery.Open;
              YearField := NemoQuery.FieldByName('y');
              ValField := NemoQuery.FieldByName('val');
              datamodule1.TRNGetUnitsandStacking(TranLine.LineBranchID, TransmissionCapacityID, AxName, stackable, CapScaleID, CapUnitID, CapDenomUnitID);
              MaxCap := GetResult(TranLine.LineBranchID, TransmissionCapacityID, RegID, ScenarioID, gl.FirstScenarioYear) * CalcData.SameClassConvUnits(CapUnitID, KiloWattsUnit) * DataScaleFactor(CapScaleID);
              FuelID := FromTranNode.FuelID;
              LEAPFuelID := GetNemoFuel(FuelID).LEAPFuelID;
              if GetRegion(FromTranNode.RegionID).IncludeInResults then
                while not NemoQuery.eof do
                  begin
                    YearID := YearField.AsInteger;
                    Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('Bad year value (%d) in NEMO results table "%s" in database "%s".', [YearID, NEMOTableName, NEMOFileNameShort]));
                    Assert(FastIsBranchVisible(TranLine.LineBranchID, RegID), Format('Branch not vis reading transmission line data in NEMO results table "%s" in database "%s".', [NEMOTableName, NEMOFileNameShort]));
                    FracBuilt := ValField.AsFloat;
                    Assert(Between(FracBuilt, 0, 1.00000001), Format('Bad fraction existing in NEMO Transmission line results in table "%s" in database "%s".', [NEMOTableName, NEMOFileNameShort]));
                    WriteResult(TranLine.LineBranchID, RegID, ScenarioID, YearID, TransmissionLineCapacityID, LEAPFuelID, -1, MaxCap * FracBuilt);
                    NemoQuery.Next;
                  end;
              NemoQuery.Close;
            end;
          NemoQuery.Close;
          NEMOTableName := 'vtransmissionbyline'; // mw
          _RequireNemoTable(NEMOTableName);
          CapConvFactor := CalcData.SameClassConvUnits(MegawattsUnit, KiloWattsUnit);
          EnergyConvFactor := CalcData.SameClassConvUnits(KilowattHoursUnit, GigajoulesUnit);
          WAFlowCount := 0; // #233 Part 2: reset within-area import/export accumulator for this scenario read
          SetLength(WAFlows, 0);
          for tl := 0 to High(SetArray[oDimLineSet].Items) do
            begin
              TlID := SetArray[oDimLineSet].Items[tl].ID;
              TranLine := GetTransmissionLine(TlID);
              TranModuleID := GetParentID(TranLine.LineBranchID, 2);
              Assert(GetBranch(TranModuleID).BranchType = BTypeModule, Format('Bad module (%d) when writing vtransmissionbyline in ReadNEMOResults', [TranModuleID]));
              FromTranNode := GetTransmissionNode(TranLine.FromNodeID);
              ToTranNode := GetTransmissionNode(TranLine.ToNodeID);
              FuelID := FromTranNode.FuelID;
              LEAPFuelID := GetNemoFuel(FuelID).LEAPFuelID;
              // #233 Part 2: GetFuel-valid LEAP fuel id for the energy-balance import/export results. The loop's
              // LEAPFuelID above (via GetNemoFuel(node.FuelID)) is not a valid GetFuel() id, so the balance's
              // fuel-category bucketing drops the rows. Resolve the fuel from the node's output branch instead.
              BalFuelID := CalcData.GetFuelIDFromBranchID(FromTranNode.OutputBranchID);
              FromRegID := FromTranNode.RegionID;
              FromRegionRecord := GetRegion(FromRegID);
              Assert(FromRegionRecord.ID > 0, 'Not a valid from region getting vtransmissionbyline in ReadNEMOResults.');
              ToRegID := ToTranNode.RegionID;
              ToRegionRecord := GetRegion(ToRegID);
              Assert(ToRegionRecord.ID > 0, 'Not a valid to region getting vtransmissionbyline in ReadNEMOResults.');
              if GetRegion(FromTranNode.RegionID).IncludeInResults and GetRegion(ToTranNode.RegionID).IncludeInResults then
                begin
                  // #233 Part 2: line efficiency (0..1) so within-area IMPORTS are metered at the receiving end
                  // (delivered = sent x efficiency); exports stay at the sending end. 1.0 = lossless.
                  NemoQuery.SQL.Text := Format('SELECT efficiency FROM TransmissionLine WHERE id=%s', [QuotedStr(Format('T%d', [TlID]))]);
                  NemoQuery.Open;
                  if not NemoQuery.eof then
                    LineEff := NemoQuery.FieldByName('efficiency').AsFloat
                  else
                    LineEff := 1.0;
                  NemoQuery.Close;
                  if not Between(LineEff, 0.0000001, 1.0) then
                    LineEff := 1.0;
                  for YearID := gl.FirstScenarioYear to gl.endyear do
                    if IsResultYear(YearID) then
                      begin
                        NemoQuery.SQL.Text := Format('SELECT l, Val from %s WHERE (TR=%s) and (y=%d)', [NEMOTableName, QuotedStr(Format('T%d', [TlID])), YearID]);
                        NemoQuery.Open;
                        TSField := NemoQuery.FieldByName('l');
                        ValField := NemoQuery.FieldByName('val');
                        FromAnnValkWHr := 0;
                        ToAnnValkWHr := 0;
                        NemoQuery.First;
                        while not NemoQuery.eof do
                          begin
                            TimeSliceInfo := datamodule1.TechFromName(TSField.AsString);
                            Assert(TimeSliceInfo.TechType = ttTimeSlice, Format(_('Field (%s) is not a valid time slice in NEMO results table "%s" in database "%s".'), [TSField.AsString, NEMOTableName, NEMOFileNameShort]));
                            TSRecord := GetTimeSlice(TimeSliceInfo.ID);
                            Assert(TSRecord.ID >= 0, Format(_('Bad time slice (%s) in NEMO results table "%s" in database "%s".'), [TSField.AsString, NEMOTableName, NEMOFileNameShort]));
                            kWVal := ValField.AsFloat * CapConvFactor; // gets in kw for the slice
                            kWHrVal := kWVal * TSRecord.Hours;
                            if kWVal > 0 then // flow from fromnode
                              begin
                                RegID := FromRegID;
                                FlowSign := 1;
                                FromAnnValkWHr := FromAnnValkWHr + kWHrVal;
                              end
                            else
                              begin
                                RegID := ToRegID;
                                FlowSign := 1;
                                ToAnnValkWHr := ToAnnValkWHr + (kWHrVal * FlowSign);
                              end;
                            WriteResult(TranLine.LineBranchID, RegID, ScenarioID, YearID, TransmissionPowerFlowID, LEAPFuelID, TSRecord.ID, (kWVal * FlowSign));
                            WriteResult(TranLine.LineBranchID, RegID, ScenarioID, YearID, TransmissionEnergyFlowID, LEAPFuelID, TSRecord.ID, (kWHrVal * EnergyConvFactor * FlowSign));
                            // #233 Part 2: accumulate within-area flows for INTER-region lines only. The sending
                            // region's EXPORT is the sent energy; the receiving region's IMPORT is the delivered
                            // energy (sent x line efficiency). ImportGJ therefore holds gross receiving-end inflow
                            // and ExportGJ gross sending-end outflow, per region; the NET is taken at write-out.
                            if FromRegID <> ToRegID then
                              begin
                                WASendGJ := abs(kWHrVal) * EnergyConvFactor; // sending end
                                WARecvGJ := WASendGJ * LineEff; // receiving end (delivered)
                                if kWVal > 0 then // flow From -> To: From exports (send), To imports (recv)
                                  begin
                                    _AddWithinAreaFlow(FromRegID, BalFuelID, YearID, TranModuleID, 0, WASendGJ);
                                    _AddWithinAreaFlow(ToRegID, BalFuelID, YearID, TranModuleID, WARecvGJ, 0);
                                  end
                                else // flow To -> From: To exports (send), From imports (recv)
                                  begin
                                    _AddWithinAreaFlow(ToRegID, BalFuelID, YearID, TranModuleID, 0, WASendGJ);
                                    _AddWithinAreaFlow(FromRegID, BalFuelID, YearID, TranModuleID, WARecvGJ, 0);
                                  end;
                              end;
                            NemoQuery.Next;
                          end;
                        NemoQuery.Close;
                        // Annual (non-time-sliced) energy flow per line: the From region carries the gross
                        // From->To energy (positive) and the To region the gross To->From energy (negative), so
                        // aggregating across regions for a line gives its NET annual flow (positive = net From->To).
                        WriteResult(TranLine.LineBranchID, FromRegID, ScenarioID, YearID, TransmissionAnnualEnergyFlowID, LEAPFuelID, -1, FromAnnValkWHr * EnergyConvFactor);
                        WriteResult(TranLine.LineBranchID, ToRegID, ScenarioID, YearID, TransmissionAnnualEnergyFlowID, LEAPFuelID, -1, ToAnnValkWHr * EnergyConvFactor);
                      end; // year
                end;
            end; // line
          // #233 Part 2: deposit the accumulated within-area (inter-region) flows, one entry per (region, LEAP
          // fuel, year), into the shared store for the final accounting pass to consume. Keyed by LEAP fuel so
          // NEMO fuels/lines mapping to the same LEAP fuel aggregate. NET per region = receiving-end inflow
          // (ImportGJ) - sending-end outflow (ExportGJ): a net importer deposits a within-area import, a net
          // exporter a within-area export. (Depositing rather than writing RSCImport/ExportResultID here, because
          // ReadNEMOResults runs in the optimization pass and the later accounting pass would overwrite it.)
          for k := 0 to WAFlowCount - 1 do
            begin
              NetGJ := WAFlows[k].ImportGJ - WAFlows[k].ExportGJ;
              if NetGJ >= 0 then
                AddNemoWithinAreaFlow(ScenarioID, WAFlows[k].RegionID, WAFlows[k].LEAPFuelID, WAFlows[k].YearID, NetGJ, 0)
              else
                AddNemoWithinAreaFlow(ScenarioID, WAFlows[k].RegionID, WAFlows[k].LEAPFuelID, WAFlows[k].YearID, 0, -NetGJ);
            end;
          NemoQuery.Close;
        end; // transmisssion stuff

      // #21: optimized inter-region trade read-back. ANNUAL trade (vtradeannual) -> shared within-area store,
      // consumed by the final accounting pass exactly like transmission (net per region; trade routes are
      // lossless so no efficiency). TIME-SLICED trade (vtrade) -> RSCTradeFlowID (net per region/fuel/slice,
      // positive = net import) for Results View. Gated by "Regional Trade Allowed" + full energy-system optimization.
      if GetRegionalTradeAllowed(ScenarioID) and (gl.NumRegions > 1) and GetAllTransformationOptimized(ScenarioID) then
        begin
          TempNEMOTable.TableName := 'vtradeannual';
          if TempNEMOTable.Exists then
            begin
              NemoQuery.SQL.Text := 'SELECT r, rr, f, y, val from vtradeannual';
              NemoQuery.Open;
              while not NemoQuery.eof do
                begin
                  FromRegionRecord := GetRegion(datamodule1.TechFromName(NemoQuery.FieldByName('r').AsString).ID); // exporter
                  ToRegionRecord := GetRegion(datamodule1.TechFromName(NemoQuery.FieldByName('rr').AsString).ID); // importer
                  FuelInfo := datamodule1.TechFromName(NemoQuery.FieldByName('f').AsString);
                  YearID := SafeStrToInt(NemoQuery.FieldByName('y').AsString);
                  LEAPFuelID := GetNemoFuel(FuelInfo.ID).LEAPFuelID;
                  TheVal := NemoQuery.FieldByName('val').AsFloat * ProdFactor; // val in PJ -> GJ
                  if FromRegionRecord.IncludeInResults then
                    AddNemoWithinAreaFlow(ScenarioID, FromRegionRecord.ID, LEAPFuelID, YearID, 0, TheVal); // export from r
                  if ToRegionRecord.IncludeInResults then
                    AddNemoWithinAreaFlow(ScenarioID, ToRegionRecord.ID, LEAPFuelID, YearID, TheVal, 0); // import to rr
                  NemoQuery.Next;
                end;
              NemoQuery.Close;
            end;

          TempNEMOTable.TableName := 'vtrade';
          if TempNEMOTable.Exists then
            begin
              Init4DoubleArray(TradeTSGJ, Length(UsedRegionArray), Length(UsedFuelArray), NumYears, Length(TimeSliceArray), 0);
              NemoQuery.SQL.Text := 'SELECT r, rr, l, f, y, val from vtrade';
              NemoQuery.Open;
              while not NemoQuery.eof do
                begin
                  FromRegionRecord := GetRegion(datamodule1.TechFromName(NemoQuery.FieldByName('r').AsString).ID);
                  ToRegionRecord := GetRegion(datamodule1.TechFromName(NemoQuery.FieldByName('rr').AsString).ID);
                  FuelInfo := datamodule1.TechFromName(NemoQuery.FieldByName('f').AsString);
                  TSRecord := GetTimeSlice(datamodule1.TechFromName(NemoQuery.FieldByName('l').AsString).ID);
                  YearID := SafeStrToInt(NemoQuery.FieldByName('y').AsString);
                  LEAPFuelID := GetNemoFuel(FuelInfo.ID).LEAPFuelID;
                  LEAPFuelIndex := GetFuel(LEAPFuelID).UsedIndex;
                  TheVal := NemoQuery.FieldByName('val').AsFloat * ProdFactor;
                  // r exports (net import -), rr imports (net import +)
                  if FromRegionRecord.IncludeInResults and (LEAPFuelIndex >= 0) and (TSRecord.index >= 0) then
                    TradeTSGJ[FromRegionRecord.UsedIndex, LEAPFuelIndex, YearID - gl.BaseYear, TSRecord.index] := TradeTSGJ[FromRegionRecord.UsedIndex, LEAPFuelIndex, YearID - gl.BaseYear, TSRecord.index] - TheVal;
                  if ToRegionRecord.IncludeInResults and (LEAPFuelIndex >= 0) and (TSRecord.index >= 0) then
                    TradeTSGJ[ToRegionRecord.UsedIndex, LEAPFuelIndex, YearID - gl.BaseYear, TSRecord.index] := TradeTSGJ[ToRegionRecord.UsedIndex, LEAPFuelIndex, YearID - gl.BaseYear, TSRecord.index] + TheVal;
                  NemoQuery.Next;
                end;
              NemoQuery.Close;
              // write out net time-sliced trade
              for r := 0 to High(UsedRegionArray) do
                begin
                  RegRec := GetRegion(UsedRegionArray[r]);
                  if not RegRec.IncludeInResults then
                    Continue;
                  for f := 0 to High(UsedFuelArray) do
                    begin
                      RSCBranchID := datamodule1.GetRscBranchIDFromFuelID(UsedFuelArray[f]);
                      if (RSCBranchID = 0) or (not BranchExists(RSCBranchID)) then
                        Continue;
                      for y := gl.BaseYear to gl.endyear do
                        if IsResultYear(y) then
                          for ts := 0 to High(TimeSliceArray) do
                            if TradeTSGJ[RegRec.UsedIndex, f, y - gl.BaseYear, ts] <> 0 then
                              WriteResult(RSCBranchID, RegRec.ID, ScenarioID, y, RSCTradeFlowID, UsedFuelArray[f], TimeSliceArray[ts].ID, TradeTSGJ[RegRec.UsedIndex, f, y - gl.BaseYear, ts]);
                    end;
                end;
            end;
        end; // #21 trade read-back
    finally
      if datamodule1.NEMOConnection.Connected then
        begin
          datamodule1.NEMOConnection.Commit;
          datamodule1.NEMOConnection.Close;
        end;
    end;
  finally
    TempNEMOTable.free;
    NemoQuery.free;
  end;
end;

procedure WriteOptimizationData(const Model, Solver, ScenarioID: integer; const OneModule: boolean; const TargetModuleID: integer);

var
  f: Textfile;
  SolverStr, DicFileName, TextFileName, NEMOFileName: string;
  NEMODBVer, FY, LY: integer;
  OptDMDTechArray, ProcArray, OutputIDArray: TIntegerArray;
  MinStorage, FoundVer: double;
  PackageStat: integer;
  resp: TCalcRetryResult;
  ConstraintsTable: TnxTable;
  WriteDataDimsTimeTakenStr, WriteDataDimsTimeSum, OverallTimeSum, OverallTimeTakenStr, OverallRecordsPerSecStr: string;
  OverallSecondsTaken, WriteDataDimsTime: double;
  OverallTimeStart: TDateTime;

label Retry;
// NEMO Dimension IDs
const
  oDimRegionField = 'r';
  oDimTradeRouteField = 'rr';
  oDimTimeSliceField = 'l';
  oDimYearField = 'y';
  oDimTechnologyField = 't';
  oDimStorageField = 's';
  oDimModeOperationField = 'm';
  oDimEmissionField = 'e';
  oDimFuelField = 'f';
  oDimBoundaryInstancesField = 'b';
  // not used
  oDimTimeSliceGroup1Field = 'tg1';
  oDimTimeSliceGroup2Field = 'tg2';
  oDimNodeField = 'n';
  oDimLineField = 'tr';

  ReserveMarginTagFuel = -100;
  RETagTechnology = -101;
  RETagFuel = -102;
  REMinProductionTarget = -103;
  EmissionsPenalty = -104;
  YearSplit = -107;
  SpecifiedDemandProfile = -108;
  SpecifiedAnnualDemand = -109;
  TechWithCapacityNeededToMeetPeakTS = -110;
  OutputActivityRatio = -111;
  AnnualExogenousEmission = -113;
  TechnologyToStorage = -120;
  TechnologyFromStorage = -121;
  OperationalLifeStorage = -124;
  InputActivityRatio = -126;
  ResidualStorageCapacityEnergy = -128;
  TotalTechnologyAnnualActivityUpperLimit = -130;
  TotalTechnologyAnnualActivityLowerLimit = -131;
  AccumulatedAnnualDemand = -132;
  CapacityToActivityUnit = -133;
  NodalDistributionStorageCapacity = -134;
  NodalDistributionTechnologyCapacity = -135;

  ProcessTech = 1;
  SupplyTech = 2;
  UnservedTech = 3;
  StorageTech = 4;
  DemandTech = 5;

  procedure SetTableDefault2(const TableName: string; const DefaultVal: double);

  var
    TempNEMOTable: TFDTable;

  begin
    TempNEMOTable := TFDTable.create(nil);
    try
      TempNEMOTable.Connection := datamodule1.NEMOConnection;
      TempNEMOTable.TableName := 'DefaultParams';
      Assert(TempNEMOTable.Exists, Format('SQLite Table "%s" missing in database: "%s".', ['DefaultParams', datamodule1.NEMOConnection.Params.Values['Database']]));
      try
        TempNEMOTable.Open;
        try
          TempNEMOTable.First;
          if DefaultVal = -999 then
            begin
              if TempNEMOTable.Locate('tablename', TableName, [loCaseInsensitive]) then
                TempNEMOTable.Delete;
            end
          else
            begin
              if TempNEMOTable.Locate('tablename', TableName, [loCaseInsensitive]) then
                TempNEMOTable.Edit
              else
                TempNEMOTable.Append;
              TempNEMOTable.FieldByName('tablename').AsString := TableName;
              TempNEMOTable.FieldByName('val').AsFloat := DefaultVal;
              TempNEMOTable.Post;
            end;
        finally
          TempNEMOTable.Close;
        end;
      Except
        On E: Exception do
          datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, EnergySystemOptimizationID, 0, Format(_('Error writing default values for table "%s".'), [TableName]), E.Message, false, false);
      end;
    finally
      TempNEMOTable.free;
    end;
  end;

  function _GetNEMODBVersion: integer;

  var
    TempNEMOTable: TFDTable;

  begin
    result := 0;
    TempNEMOTable := TFDTable.create(nil);
    try
      with TempNEMOTable do
        begin
          Connection := datamodule1.NEMOConnection;
          TableName := 'version';
          if Exists then
            begin
              Open;
              try
                First;
                result := FieldByName('version').AsInteger;
              finally
                Close;
              end;
            end;
        end;
    finally
      TempNEMOTable.free;
    end;
  end;

  procedure SetupVariables;

  var
    RESFuelIndex, ModuleID, NumAF, FSBranchID, NumFF, AuxCategoryID, AuxCatIndex, AuxBranchID, FSModuleID, FeedCategoryID, FeedCatIndex, FeedstockBranchID, FeedstockBranchIndex, OutputID, ProcessID, m, r, k, i, CatIndex, FuelID, OutputFuelID, NumProc, f, NumOut, ff, p, o,
      ProcessCategoryID, OutputCategoryID, ProcessDistributionCategoryID, LEAPFuelID, LastNEMOFuelID, ReqDistributionCategoryID, TransmissionLinesCategoryID, UsefulBranchID: integer;
    ModuleIDArray, PArray, OArray, OutFuelArray, InputFuelArrray, ChildIDArray, FeedArray: TIntegerArray;
    ModRec: TBranchData;
    DFWasAdd: boolean; // #356
    DFRec: TNEMOFuelRecord; // #356
    DFResBranchID, DFIndex: integer; // #356

    function _AddNemoFuel(const RootBranchID, BranchID, LEAPFuelID: integer; const IsInput, IsOutput, IsUseful: boolean; const ForceAdd: boolean): integer;

    var
      WasAdd: boolean;
      BX: integer;
      FuelRec: TFuelRecord;
      NemoFuelRec: TNEMOFuelRecord;
      Comment: string;

    begin
      BX := GetBranch(BranchID).index;
      if IsUseful then
        begin
          if IsOutput then
            begin
              // Useful outputs keyed to a LEAP branchID - not a fuel ID
              // Was hardcoded true, so a useful demand fuel was always time sliced whatever the
              // fuels below it said. It can only carry a profile if they all have load shapes.
              // Bug #347. CGH 2026-08-21
              NemoFuelRec := GetAddNEMOFuel(BranchID, BranchID, BranchID, ForceAdd, datamodule1.UsefulDemandIsTimeSliced(BranchID), Comment, WasAdd);
              result := NemoFuelRec.index;
              NemoFuelArray[result].UsefulDemand := true;
              NemoFuelArray[result].RootID := BranchID;
              NemoFuelArray[result].TRNInputFuel := false;
              NemoFuelArray[result].TRNOutputFuel := true;
              NemoFuelArray[result].TRNAllFuel := true;
              BranchArray[BX].NEMOOutputFuelID := NemoFuelRec.ID;
              if WasAdd then
                begin
                  NemoFuelArray[result].Comment := Format('Useful demand for %s', [GetBranch(BranchID).Name]);
                end;
            end
          else // IsInput
            begin
              FuelRec := GetFuel(LEAPFuelID);
              Assert(FuelRec.ID <> -1, Format('Bad LEAP fuel from ID %d in _AddNemoFuel', [LEAPFuelID]));
              NemoFuelRec := GetAddNEMOFuel(BranchID, BranchID, LEAPFuelID, ForceAdd, FuelRec.HasLoadShape, Comment, WasAdd);
              result := NemoFuelRec.index;
              NemoFuelArray[result].UsefulDemand := false;
              NemoFuelArray[result].RootID := RootBranchID;
              NemoFuelArray[result].TRNOutputFuel := false;
              NemoFuelArray[result].TRNInputFuel := true;
              NemoFuelArray[result].TRNAllFuel := true;
              BranchArray[BX].NEMOInputFuelID := NemoFuelRec.ID;
              if WasAdd then
                NemoFuelArray[result].Comment := Format('%s input to %s:%s', [GetFuel(LEAPFuelID).Name, GetBranch(GetParentID(BranchID)).Name, GetBranch(BranchID).Name]);
            end;
        end
      else
        begin
          FuelRec := GetFuel(LEAPFuelID);
          Assert(FuelRec.ID <> -1, Format('Bad LEAP fuel from ID %d in _AddNemoFuel', [LEAPFuelID]));
          NemoFuelRec := GetAddNEMOFuel(RootBranchID, BranchID, LEAPFuelID, ForceAdd, FuelRec.HasLoadShape, Comment, WasAdd);
          result := NemoFuelRec.index;
          NemoFuelArray[result].UsefulDemand := false;
          NemoFuelArray[result].TRNAllFuel := true;
          if IsOutput then
            begin
              NemoFuelArray[result].TRNOutputFuel := true;
              NemoFuelArray[result].RootID := RootBranchID;
              BranchArray[BX].NEMOOutputFuelID := NemoFuelRec.ID;
              NemoFuelArray[result].Comment := Format('%s output from "%s"', [GetFuel(LEAPFuelID).Name, GetBranch(RootBranchID).Name]);
            end
          else // IsInput
            begin
              NemoFuelArray[result].RootID := RootBranchID;
              NemoFuelArray[result].TRNInputFuel := true;
              BranchArray[BX].NEMOInputFuelID := NemoFuelRec.ID;
              NemoFuelArray[result].Comment := Format('%s input to "%s"', [GetFuel(LEAPFuelID).Name, GetBranch(RootBranchID).Name]);
            end;
        end;
    end;

    function _AssignNEMOSourceFuel(const RootBranchID, LEAPFuelID, BranchID: integer): integer;

    var
      BX: integer;
      NemoFuelRec: TNEMOFuelRecord;

    begin
      BX := GetBranch(BranchID).index;
      NemoFuelRec := GetNemoFuelfromRootID(RootBranchID, LEAPFuelID);
      result := NemoFuelRec.index;
      if NemoFuelRec.ID <> -1 then
        begin
          NemoFuelArray[result].TRNInputFuel := true;
          NemoFuelArray[result].TRNAllFuel := true;
          BranchArray[BX].NEMOInputFuelID := NemoFuelRec.ID;
        end
      else
        result := -1;
    end;

  begin
    Assert(BranchesCached, 'Branches not cached in SetupVariables');
    // SetLength(EffectUsed, Length(EffectArray));
    // for E := 0 to High(EffectUsed) do
    // EffectUsed[E] := false;
    ChildIDArray := GetChildIDArray(EmissionConstraintBranchID);
    // for i := 0 to High(ChildIDArray) do
    // begin
    // EffectID := GetEffectIDFromBranchID(ChildIDArray[i]);
    // If EffectID >= 0 then
    // EffectUsed[EffectID] := true;
    // end;
    SetLength(NemoFuelArray, 0);
    if NEMOFuelIXDictionary <> nil then
      FreeAndNil(NEMOFuelIXDictionary);
    NEMOFuelIXDictionary := TIntDictionary.create;

    if OneModule then
      begin
        SetLength(NemoFuelArray, Length(FuelArray));
        // initialize all
        for ff := 0 to High(NemoFuelArray) do
          begin
            NemoFuelArray[ff].LEAPFuelID := -1;
            NemoFuelArray[ff].TRNInputFuel := false;
            NemoFuelArray[ff].TRNOutputFuel := false;
            NemoFuelArray[ff].TRNSupplyFuel := false;
            NemoFuelArray[ff].DMDOnlyFuel := false;
            NemoFuelArray[ff].Comment := '';
            NemoFuelArray[ff].ID := -1;
            NemoFuelArray[ff].Order := 0;
          end;

        for ff := 0 to High(FuelArray) do
          begin
            NemoFuelArray[ff].ID := FuelArray[ff].ID;
            NemoFuelArray[ff].LEAPFuelID := FuelArray[ff].ID;
            NemoFuelArray[ff].index := ff;
            NemoFuelArray[ff].Order := 0;
            NemoFuelArray[ff].TRNInputFuel := false;
            NemoFuelArray[ff].TRNOutputFuel := false;
            NemoFuelArray[ff].TRNSupplyFuel := false;
            NemoFuelArray[ff].DMDOnlyFuel := false;
            NemoFuelArray[ff].TimeSliced := FuelArray[ff].HasLoadShape;
            NEMOFuelIXDictionary.Add(NemoFuelArray[ff].ID, ff);
          end;
      end;
    for i := 0 to High(BranchArray) do
      begin
        BranchArray[i].NEMOInputFuelID := -1; // none
        BranchArray[i].NEMOOutputFuelID := -1; // none
      end;

    RESFuelIndex := 0;
    ModuleIDArray := GetChildIDArray(TransformationBranchID);
    SetLength(ProcArray, 0);
    SetLength(OutputIDArray, 0);
    NumProc := 0;
    NumOut := 0;
    OptDMDTechArray := datamodule1.GetOptimizedDemandBranches(OneModule, ScenarioID, false);
    if Length(OptDMDTechArray) >= 1 then
      for i := 0 to High(OptDMDTechArray) do
        begin
          UsefulBranchID := GetParentID(OptDMDTechArray[i]);
          FuelID := CalcData.GetFuelIDFromBranchID(OptDMDTechArray[i]);
          _AddNemoFuel(UsefulBranchID, UsefulBranchID, UsefulBranchID, false, true, true, false);
          // the output - a useful energy demand - only add once
          _AddNemoFuel(UsefulBranchID, OptDMDTechArray[i], FuelID, true, false, true, false); // the fuel for the tech that potentially meets the UED
        end;

    for m := 0 to High(ModuleIDArray) do
      begin
        ModuleID := ModuleIDArray[m];
        ModRec := GetBranch(ModuleID);
        // NEMO's sets (TECHNOLOGY, FUEL) are shared by every region - only its PARAMETERS are
        // per-region - so the sets must be the UNION over the included regions, not whatever the
        // first region happens to show.  Building them from the first region alone meant a module or
        // process hidden there but visible elsewhere lost its resource input fuel, and its primary
        // energy was silently reported as a beyond-area import rather than production.  A branch
        // hidden in a given region stays inert there without any help from the set: its
        // InputActivityRatio and OutputActivityRatio are zero in that region, and its capacity is
        // now bounded at zero too (see the ProcessMaxCapacityID case).  CGH 2026-07-22
        if ((not OneModule) or (ModuleID = TargetModuleID)) and BranchExists(ModuleID) and ModuleVisibleInAnyRegion(ModuleID) then
          begin
            SetLength(PArray, 0);
            GetProcessOutputCategoryID(ModuleID, ProcessCategoryID, OutputCategoryID, ReqDistributionCategoryID, TransmissionLinesCategoryID);
            PArray := GetChildIDArray(ProcessCategoryID);
            if ModRec.LSimple then
              begin
                SetLength(OArray, 0);
                SetLength(OutFuelArray, 0);
                for p := 0 to High(PArray) do
                  begin
                    ProcessID := PArray[p];
                    if BranchExists(ProcessID) and ModuleVisibleInAnyRegion(ProcessID) then // union across regions - see note above
                      begin
                        OutputFuelID := StaticGetExpressionI(ProcessID, ProcessDataSimpleOutputFuelID);
                        AddToIntegerArray(OArray, OutputFuelID);
                        Assert(not OneModule, 'Unexpected simple module during partial optimization in SetupVariables');
                        _AddNemoFuel(ModuleID, ProcessID, OutputFuelID, false, true, false, false); // dont force a new id as this meets any earlier demands
                        GetFeedAuxCategoryID(ProcessID, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID);
                        if FeedCategoryID <> -1 then // no aux fuels in simple modules - just feedstocks
                          begin
                            FeedCatIndex := GetBranch(FeedCategoryID).index;
                            NumFF := Length(BranchArray[FeedCatIndex].ChildID);
                            for k := 0 to NumFF - 1 do
                              begin
                                FSBranchID := BranchArray[FeedCatIndex].ChildID[k];
                                if BranchExists(FSBranchID) then
                                  begin
                                    FuelID := CalcData.GetFuelIDFromBranchID(FSBranchID);
                                    FSModuleID := Trunc(GetResult(FSBranchID, FuelSourceID, FirstRegionID, ScenarioID, gl.FirstScenarioYear)); // if zero get from sourcebelow, otherwise get from the FSmoduleID
                                    if FSModuleID = 0 then //
                                      _AddNemoFuel(ModuleID, FSBranchID, FuelID, true, false, false, FuelID = OutputFuelID)
                                    else
                                      begin
                                        if _AssignNEMOSourceFuel(FSModuleID, FuelID, FSBranchID) = -1 then
                                          datamodule1.RaiseLPError(FSBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, FuelSourceID, 0, Format(_('Could not assign fuel source for module "%s" feedstock fuel "%s".'), [GetBranch(ModuleID).Name, GetFuel(FuelID).Name]), '', false, true);
                                      end;
                                  end;
                              end;
                          end;
                      end;
                  end;
              end
            else // not simple
              begin
                OArray := GetChildIDArray(OutputCategoryID);
                // Same phantom-id problem the process list had - see the BranchExists filter on
                // PArray below and bug #300. GetChildIDArray can hand back ids for branches that
                // InitBranches has dropped, and while the loop under this one guards each id, the
                // wholesale AddToIntegerArray2(OutputIDArray, OArray) further down did not - so a
                // phantom output reached the NEMO sets and SummarizeSet -> GetResult -> NeedEval
                // indexed BranchArray[-1]. Filter here rather than at the add, so OutFuelArray is
                // built without a slot for the phantom too. Only this arm holds branch ids; the
                // LSimple arm above puts fuel ids in OArray. Bug #383. CGH 2026-08-21
                k := 0;
                for o := 0 to High(OArray) do
                  if BranchExists(OArray[o]) then
                    begin
                      OArray[k] := OArray[o];
                      Inc(k);
                    end;
                SetLength(OArray, k);
                SetLength(OutFuelArray, Length(OArray));
                for o := 0 to High(OArray) do
                  begin
                    OutputID := OArray[o];
                    if BranchExists(OutputID) then
                      begin
                        OutputFuelID := GetBranch(OutputID).FuelID;
                        OutFuelArray[o] := OutputFuelID;
                        _AddNemoFuel(ModuleID, OutputID, OutputFuelID, false, true, false, false); // dont force a new one - just get last usedID for this fuel
                      end;
                  end;
                if ModRec.LCoProductData then
                  begin
                    OutputFuelID := ModRec.CoProductFuelID;
                    _AddNemoFuel(ModuleID, ModuleID, OutputFuelID, false, true, false, false);
                  end;
              end;
            SetLength(InputFuelArrray, 0);
            for p := 0 to High(PArray) do
              begin
                ProcessID := PArray[p];
                if BranchExists(ProcessID) and ModuleVisibleInAnyRegion(ProcessID) then // union across regions - see note above
                  begin
                    for r := 0 to High(RegionArray) do // Set marker - if visble after running then something went wrong
                      if RegionArray[r].IncludeInResults then
                        PutExpression(ProcessID, ProcessOptimizedNewCapacityID, RegionArray[r].ID, ScenarioID, '0 ? Optimization did not run correctly.');
                    if not GetBranch(ProcessID).IsStorageProcess then
                      begin
                        GetFeedAuxCategoryID(ProcessID, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID);
                        if AuxCategoryID = -1 then
                          NumAF := 0
                        else
                          begin
                            AuxCatIndex := GetBranch(AuxCategoryID).index;
                            NumAF := Length(BranchArray[AuxCatIndex].ChildID);
                          end;
                        if FeedCategoryID = -1 then
                          begin
                            NumFF := 0;
                            FeedCatIndex := 0;
                          end
                        else
                          begin
                            FeedCatIndex := GetBranch(FeedCategoryID).index;
                            NumFF := Length(BranchArray[FeedCatIndex].ChildID);
                          end;
                        CatIndex := GetBranch(FeedCategoryID).index;
                        SetLength(FeedArray, 0);
                        if FeedCategoryID <> -1 then
                          for k := 0 to NumFF - 1 do // feedstocks
                            begin
                              FeedstockBranchID := BranchArray[CatIndex].ChildID[k];
                              if BranchExists(FeedstockBranchID) then
                                begin
                                  FeedstockBranchIndex := GetBranch(FeedstockBranchID).index;
                                  FuelID := CalcData.GetFuelIDFromBranchID(FeedstockBranchID);
                                  if FuelID <> -1 then
                                    begin
                                      FSModuleID := Trunc(GetResult(FeedstockBranchID, FuelSourceID, FirstRegionID, ScenarioID, gl.FirstScenarioYear)); // if zero get from sourcebelow, otherwise get from the FSmoduleID
                                      if FSModuleID = 0 then
                                        _AddNemoFuel(ModuleID, FeedstockBranchID, FuelID, true, false, false, InIntegerArray(FuelID, OutFuelArray) and (not InIntegerArray(FuelID, InputFuelArrray)))
                                        // DO force new ID if feed is one of outputs or if already an input fuel to this module
                                      else
                                        begin
                                          if _AssignNEMOSourceFuel(FSModuleID, FuelID, FeedstockBranchID) = -1 then
                                            datamodule1.RaiseLPError(FeedstockBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, FuelSourceID, 0, Format(_('Could not assign fuel source for module "%s" feedstock fuel "%s".'), [GetBranch(ModuleID).Name, GetFuel(FuelID).Name]), '', false, true);
                                        end;
                                      AddToIntegerArray(InputFuelArrray, FuelID, -1, false);
                                      AddToIntegerArray(FeedArray, FuelID, -1, false);
                                    end;
                                end;
                            end;
                        CatIndex := GetBranch(AuxCategoryID).index;
                        if AuxCategoryID <> -1 then
                          for k := 0 to NumAF - 1 do // aux fuels
                            begin
                              AuxBranchID := BranchArray[CatIndex].ChildID[k];
                              if BranchExists(AuxBranchID) then
                                begin
                                  FuelID := CalcData.GetFuelIDFromBranchID(AuxBranchID);
                                  Assert(FuelID <> -1, 'Bad FuelID in SetupVariables/Auxiliary fuels');
                                  if FuelID <> -1 then
                                    begin
                                      if InIntegerArray(FuelID, FeedArray) then
                                        datamodule1.RaiseLPError(AuxBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, AuxFuelUseID, 0, Format(_('Fuel "%s" cannot be both a feedstock fuel and an auxiliary fuel in module "%s".'), [GetFuelName(FuelID), GetBranch(ModuleID).Name]), '',
                                          false, false)
                                      else
                                        begin
                                          FSModuleID := Trunc(GetResult(AuxBranchID, FuelSourceID, FirstRegionID, ScenarioID, gl.FirstScenarioYear)); // if zero get from sourcebelow, otherwise get from the FSmoduleID
                                          if FSModuleID = 0 then
                                            _AddNemoFuel(ModuleID, AuxBranchID, FuelID, true, false, false, InIntegerArray(FuelID, OutFuelArray) and (not InIntegerArray(FuelID, InputFuelArrray))) // DO force new ID if feed is one of outputs or if already an input fuel to this module
                                          else
                                            begin
                                              if _AssignNEMOSourceFuel(FSModuleID, FuelID, AuxBranchID) = -1 then
                                                datamodule1.RaiseLPError(AuxBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, FuelSourceID, 0, Format(_('Could not assign fuel source for module "%s" auxiliary fuel "%s".'), [GetBranch(ModuleID).Name, GetFuel(FuelID).Name]), '', false, true);
                                            end;
                                          AddToIntegerArray(InputFuelArrray, FuelID, -1, false);
                                        end;
                                    end;
                                end;
                            end;
                      end;
                  end;
              end;
            // Drop phantom ids before this wholesale add. A branch dropped by InitBranches can
            // linger in its parent's ChildID (the 2nd pass adds a child checking only that the
            // PARENT exists), so GetChildIDArray(ProcessCategoryID) can hand back ids that are not
            // real branches. Every per-process loop above guards with BranchExists; this add did
            // not, so the phantom reached the NEMO sets (oDimStorageSet etc.) where SummarizeSet ->
            // GetResult -> NeedEval indexed BranchArray[-1] (bug #300, Optimization Exercise).
            // CGH 2026-07-17
            k := 0;
            for p := 0 to High(PArray) do
              if BranchExists(PArray[p]) then
                begin
                  PArray[k] := PArray[p];
                  Inc(k);
                end;
            SetLength(PArray, k);
            NumProc := NumProc + AddToIntegerArray2(ProcArray, PArray);
            NumOut := NumOut + AddToIntegerArray2(OutputIDArray, OArray);
          end;
      end;
    // #356: every fuel in the Resources list has to reach NEMO, even one no module produces or
    // consumes. Under full energy system optimization ALL supply goes through NEMO, but the fuel set
    // is assembled from module inputs and outputs alone - so a fuel that only demand burns (gasoline,
    // in a model with no refinery) never entered it. NEMO then had no way to supply it and LEAP
    // reported no requirements, no imports, no production and no unmet against real demand. Partial
    // optimization never showed this because everything outside the optimized module is simulated,
    // and because NemoFuelArray is pre-filled with every fuel in that mode.
    //
    // Added here, before the TRNSupplyFuel loop below, so they pick up supply technologies and are
    // bounded by the resource constraint variables like any other fuel. Anchored on the Resources
    // branch because that is where Maximum Imports and Maximum Production live; a fuel with no
    // resource branch has nothing to constrain it and is left alone. CGH 2026-08-27
    if not OneModule then
      for ff := 0 to High(FuelArray) do
        if FuelArray[ff].UsedInArea and (GetLastNemoFuel(FuelArray[ff].ID).ID = -1) then
          begin
            DFResBranchID := GetResourcebyFuelID(FuelArray[ff].ID).BranchID;
            if DFResBranchID <> -1 then
              begin
                DFRec := GetAddNemoFuel(DFResBranchID, DFResBranchID, FuelArray[ff].ID, false, FuelArray[ff].HasLoadShape,
                  Format('%s supply', [FuelArray[ff].Name]), DFWasAdd);
                if DFWasAdd then
                  begin
                    DFIndex := DFRec.index;
                    NemoFuelArray[DFIndex].UsefulDemand := false;
                    NemoFuelArray[DFIndex].TRNAllFuel := true;
                    NemoFuelArray[DFIndex].TRNInputFuel := false;
                    NemoFuelArray[DFIndex].TRNOutputFuel := false;
                  end;
              end;
          end;
    // add in any demand fuels not produced at all -those might need to be imported.
    for f := 0 to High(NemoFuelArray) do
      begin
        LEAPFuelID := NemoFuelArray[f].LEAPFuelID;
        LastNEMOFuelID := GetLastNemoFuel(LEAPFuelID).ID;
        // check that fuel is (an input and not an output) or that if its an output its the very last one (e.g. for elec imports) - but only if doing ESO
        if (trim(NemoFuelArray[f].Comment) <> '') and ((NemoFuelArray[f].TRNInputFuel and (not NemoFuelArray[f].TRNOutputFuel)) or ((not OneModule) and (LastNEMOFuelID = NemoFuelArray[f].ID))) then
          NemoFuelArray[f].TRNSupplyFuel := true
        else
          NemoFuelArray[f].TRNSupplyFuel := false;
      end;
  end;

  Procedure SetUpSets;

  var
    Count, oDimSet, i, j, ID, OutputBranchID, LEAPFuelID, LEAPFuelType: integer;
    SetStr, FuelName, ScopeWord: string;
    FoundVar: boolean;
    ChildIDArray: TIntegerArray;
    validVariable: TVariableList;
    NFRec: TNEMOFuelRecord;
    FromNode, ToNode: TNodeRecord;

    procedure _Additem(const _ID: integer; const _ItemName, _LongName: string; _TimeSliced: boolean = false; _Tag1: integer = 0; _Tag2: integer = 0; _Tag3: integer = 0; _LEAPID: integer = -1);

    begin
      if SetStr <> '' then
        SetStr := SetStr + ' ';
      SetStr := SetStr + _ItemName;
      Inc(Count);
      SetLength(SetArray[oDimSet].Items, Count);
      SetArray[oDimSet].Items[Count - 1].Name := _ItemName;
      SetArray[oDimSet].Items[Count - 1].LongName := _LongName;
      SetArray[oDimSet].Items[Count - 1].ID := _ID;
      SetArray[oDimSet].Items[Count - 1].Tag := _Tag1;
      SetArray[oDimSet].Items[Count - 1].Tag2 := _Tag2;
      SetArray[oDimSet].Items[Count - 1].Tag3 := _Tag3;
      SetArray[oDimSet].Items[Count - 1].LEAPFuelID := _LEAPID;
      SetArray[oDimSet].Items[Count - 1].TimeSliced := iif(_TimeSliced, 1, 0);
    end;

    procedure _InitSet(const _SetID: integer; const _Name, _Description: string);

    begin
      oDimSet := _SetID;
      SetArray[oDimSet].Name := _Name;
      SetArray[oDimSet].Description := _Description;
      SetStr := '';
      Count := 0;
      // WATCH -- DELIBERATE DIVERGENCE FROM UPSTREAM (origin/main DM.pas:3206-3214,
      // where this line is absent). Do not "restore" it during a vendor sync.
      //
      // INVARIANT: after _InitSet, SetArray[oDimSet].Items must be EMPTY.
      // Count := 0 alone does not achieve that. SetArray is a process GLOBAL
      // (DM.pas:774) and _Additem is the only thing that ever resizes Items --
      //   Inc(Count); SetLength(SetArray[oDimSet].Items, Count)
      // -- so it truncates leftovers only if it is called AT LEAST ONCE. A set
      // that is EMPTY in the current area never calls _Additem, so Items silently
      // keeps the PREVIOUS AREA's entries for the whole process lifetime.
      //
      // CONSEQUENCE (measured 2026-07-28): SummarizeSet iterates
      // `for i := 0 to High(...Items)` -- High, not Count -- and passes those
      // foreign branch IDs to GetResult, reaching
      // NeedEval (ExpressionUnit.pas:3180) `BranchArray[GetBranch(BranchID).Index]`.
      // A foreign ID indexes BranchArray out of range:
      //   * IDE     (range checks ON,  Leap.dproj)         -> ERangeError, calc aborts, no bin;
      //   * worker  (range checks OFF, LEAPCalc.dproj)     -> SILENT out-of-bounds read,
      //     garbage DMDMethod/BranchType fed into the optimization.
      // A foreign ID that lands in range instead computes silently WRONG values.
      // Repro: calculate a NEMO area, then any area lacking one of its sets, in one
      // process (leap.exe stays alive across areas under COM).
      SetLength(SetArray[oDimSet].Items, 0);
    end;

    function _Item(Prefix: string; ID: integer; Suffix: string = ''): string;

    begin
      // result := Format('%s%s%s', [Prefix, PadL(Inttostr(ID), 5, '0'), Suffix]);  //if you want to pad the IDs
      result := Format('%s%s%s', [Prefix, Inttostr(ID), Suffix]);
    end;

  begin
    ScopeWord := iif(OneModule, Format('module %s', [GetBranch(TargetModuleID).Name]), 'System');
    FY := iif(IsCA(ScenarioID), gl.BaseYear, gl.FirstScenarioYear);
    LY := iif(IsCA(ScenarioID), gl.FirstScenarioYear - 1, gl.endyear);
    _InitSet(oDimFuelSet, 'FUEL', Format('All fuels used in %s', [ScopeWord]));
    for i := 0 to High(NemoFuelArray) do
      if NemoFuelArray[i].TRNAllFuel then
        begin
          if NemoFuelArray[i].UsefulDemand then // The LEAPfuelID is actually a branchID
            FuelName := Format('%s:%s', [GetBranch(GetParentID(NemoFuelArray[i].LEAPFuelID)).Name, GetBranch(NemoFuelArray[i].LEAPFuelID).Name])
          else
            FuelName := GetFuel(NemoFuelArray[i].LEAPFuelID).Name;
          _Additem(NemoFuelArray[i].ID, _Item('F', NemoFuelArray[i].ID), Format('%s [LEAP ID:%d]', [NemoFuelArray[i].Comment, NemoFuelArray[i].LEAPFuelID]), NemoFuelArray[i].TimeSliced, 0, 0, 0, NemoFuelArray[i].LEAPFuelID);
        end;
    SetArray[oDimSet].SetStr := SetStr;

    if gl.NetworkFlows then
      begin
        _InitSet(oDimNodeSet, 'NODE', Format('All Transmission nodes used in %s', [ScopeWord]));
        for i := 0 to High(NodeArray) do
          begin
            OutputBranchID := NodeArray[i].OutputBranchID;
            if GetRegion(NodeArray[i].RegionID).IncludeInResults then
              begin
                // the output branch that produces the fuel transmitted by the node - maybe -1 of node not used
                if OutputBranchID <> -1 then
                  begin
                    NFRec := GetNemoFuelFromOutputBranchID(OutputBranchID); // the nemo fuel for the node
                    Assert(NFRec.ID <> -1, Format('NEMO fuel not properly set for Transmisssion node %d:%s in SetUpSets', [NodeArray[i].ID, NodeArray[i].Name]));
                    _Additem(NodeArray[i].ID, _Item('N', NodeArray[i].ID), NodeArray[i].Name, false, NodeArray[i].RegionID, NodeArray[i].FuelID, NFRec.ID);
                  end;
              end;
          end;
        SetArray[oDimSet].SetStr := SetStr;

        _InitSet(oDimLineSet, 'LINE', Format('All Transmission lines used in %s', [ScopeWord]));
        for i := 0 to High(LineArray) do
          if LineArray[i].Enabled then
            begin
              FromNode := GetTransmissionNode(LineArray[i].FromNodeID);
              ToNode := GetTransmissionNode(LineArray[i].ToNodeID);
              if GetRegion(FromNode.RegionID).IncludeInResults and GetRegion(ToNode.RegionID).IncludeInResults then
                // #351: the prefix is "T", matching the id column of the TransmissionLine table, which is what
                // NEMO resolves these against. "TR" is the name of the DIMENSION column (oDimLineField = 'tr'),
                // not the row-id prefix, and every other set here uses a single letter.
                _Additem(LineArray[i].ID, _Item('T', LineArray[i].ID), LineArray[i].Name, false, LineArray[i].FromNodeID, LineArray[i].ToNodeID, LineArray[i].LineBranchID);
            end;
        SetArray[oDimSet].SetStr := SetStr;
      end;

    _InitSet(oDimBoundaryInstances, 'BOUNDARY_INSTANCES', 'Boundary Instances');

    _InitSet(oDimRegionSet, 'REGION', 'The calculated regions in the model.');
    for i := 0 to High(RegionArray) do
      if RegionArray[i].IncludeInResults then
        _Additem(RegionArray[i].ID, _Item('R', RegionArray[i].ID), RegionArray[i].Name);
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimTimeSliceSet, 'TIMESLICE', 'The subdivisions of each year.');
    for i := 0 to High(TimeSliceArray) do
      _Additem(TimeSliceArray[i].ID, _Item('L', TimeSliceArray[i].ID), TimeSliceArray[i].Name);
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimYearSet, 'YEAR', 'The years to be calculated.');
    for i := FY to LY do
      if IsOptimizationYear(i) then
        _Additem(i, Inttostr(i), Inttostr(i));
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimTechnologySet, 'TECHNOLOGY', 'The processes being optimized, the fuels feeding those processes, and dummy UNSERVED technologies for unserved demands.');

    if not OneModule then
      for i := 0 to High(OptDMDTechArray) do
        begin
          ID := OptDMDTechArray[i];
          _Additem(ID, _Item('D', ID), Format('%s:%s', [GetBranch(GetParentID(ID)).Name, GetBranch(ID).Name]), false, DemandTech);
        end;
    for i := 0 to High(ProcArray) do
      begin
        ID := ProcArray[i];
        if GetBranch(ID).IsStorageProcess then
          _Additem(ID, _Item('P', ID), GetBranchName(GetParentID(ID, 2)) + ': ' + GetBranchName(ID), false, StorageTech)
        else
          _Additem(ID, _Item('P', ID), GetBranchName(GetParentID(ID, 2)) + ': ' + GetBranchName(ID), false, ProcessTech);
      end;
    for i := 0 to High(NemoFuelArray) do
      if ((NemoFuelArray[i].TRNSupplyFuel) or (NemoFuelArray[i].DMDOnlyFuel)) and (not NemoFuelArray[i].UsefulDemand) then
        begin
          FuelName := GetFuel(NemoFuelArray[i].LEAPFuelID).Name;
          if OneModule then
            _Additem(NemoFuelArray[i].ID, _Item('S', NemoFuelArray[i].ID, 'D'), Format('%s', [FuelName]), false, SupplyTech, OptStDomesticProdn, 0, NemoFuelArray[i].LEAPFuelID)
          else
            begin
              LEAPFuelID := NemoFuelArray[i].LEAPFuelID;
              LEAPFuelType := GetFuel(LEAPFuelID).FuelTypeID;
              if not(LEAPFuelType in SecondaryFuelTypes) then
                _Additem(NemoFuelArray[i].ID, _Item('S', NemoFuelArray[i].ID, 'D'), Format('%s: %s', [FuelName, 'Domestic Production']), false, SupplyTech, OptStDomesticProdn, 0, NemoFuelArray[i].LEAPFuelID);
              _Additem(NemoFuelArray[i].ID, _Item('S', NemoFuelArray[i].ID, 'I'), Format('%s: %s', [FuelName, 'Imports']), false, SupplyTech, OptStImports, 0, NemoFuelArray[i].LEAPFuelID);
            end;
        end;
    if (gl.InsufCapHandling <> InsufCapSolverError) then
      _Additem(-1, 'Unserved', 'Unserved', false, UnservedTech);

    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimOutputFuelSet, 'OUTPUT_FUEL', 'Output fuels of modules.');
    for i := 0 to High(NemoFuelArray) do
      if NemoFuelArray[i].TRNOutputFuel then
        begin
          if NemoFuelArray[i].UsefulDemand then // The LEAPfuelID is actually a branchID
            FuelName := Format('%s:%s', [GetBranch(GetParentID(NemoFuelArray[i].LEAPFuelID)).Name, GetBranch(NemoFuelArray[i].LEAPFuelID).Name])
          else
            FuelName := GetFuel(NemoFuelArray[i].LEAPFuelID).Name;
          _Additem(NemoFuelArray[i].ID, _Item('F', NemoFuelArray[i].ID), FuelName, false, 0, 0, 0, NemoFuelArray[i].LEAPFuelID);
        end;
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimModeOperationSet, 'MODE_OF_OPERATION', 'Mode of Operation: generation (1) or storage (2).');
    _Additem(Mode_Generation, _Item('M', Mode_Generation), 'Generation');
    _Additem(Mode_Storage, _Item('M', Mode_Storage), 'Storage');
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimEmissionSet, 'EMISSION', Format('The pollutants from %s.', [ScopeWord]));

    for i := 0 to High(UsedEffectArray) do
      begin
        ID := UsedEffectArray[i];
        _Additem(ID, _Item('E', ID), GetEffect(ID).Name);
      end;

    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimConstraintSet, 'EMISSION_CONSTRAINTS', 'Model constraints');
    ChildIDArray := GetChildIDArray(EmissionConstraintBranchID);
    for i := 0 to High(ChildIDArray) do
      begin
        ID := GetEffectIDFromBranchID(ChildIDArray[i]);
        CalcData.GetValidVariablesForBranch(ChildIDArray[i], ScenarioID, validVariable);
        FoundVar := false;
        for j := 0 to High(validVariable) do
          if validVariable[j].ID = EmissionConstraintID then
            begin
              FoundVar := true;
              break;
            end;
        If FoundVar then
          _Additem(ID, _Item('E', ID), GetEffectName(ID));
      end;
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimExternalitySet, 'EMISSION_EXTERNALITIES', 'Externality values');
    for i := 0 to High(ChildIDArray) do
      begin
        ID := GetEffectIDFromBranchID(ChildIDArray[i]);
        CalcData.GetValidVariablesForBranch(ChildIDArray[i], ScenarioID, validVariable);
        FoundVar := false;
        for j := 0 to High(validVariable) do
          if validVariable[j].ID = EmissionExternalityCostID then
            begin
              FoundVar := true;
              break;
            end;
        If FoundVar then
          _Additem(ID, _Item('E', ID), GetEffectName(ID));
      end;
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimProcessSet, 'PROCESS', 'Processes (inc demand techs, not including supply fuels & unserved)');

    if not OneModule then
      for i := 0 to High(OptDMDTechArray) do
        begin
          ID := OptDMDTechArray[i];
          _Additem(ID, _Item('D', ID), Format('%s:%s', [GetBranch(GetParentID(ID)).Name, GetBranch(ID).Name]), false, DemandTech);
        end;
    for i := 0 to High(ProcArray) do
      begin
        ID := ProcArray[i];
        if GetBranch(ID).IsStorageProcess then
          _Additem(ProcArray[i], _Item('P', ProcArray[i]), GetBranchName(ID), false, StorageTech)
        else
          _Additem(ProcArray[i], _Item('P', ProcArray[i]), GetBranchName(ID), false, ProcessTech);
      end;
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimStorageTechSet, 'STORAGETECH', 'Storage only technologies');

    for i := 0 to High(ProcArray) do
      begin
        ID := ProcArray[i];
        if GetBranch(ID).IsStorageProcess then
          _Additem(ID, _Item('P', ID), GetBranchName(ID), false, StorageTech);
      end;
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimStorageSet, 'STORAGE', 'Storage technologies');
    for i := 0 to High(ProcArray) do
      begin
        ID := ProcArray[i];
        if GetBranch(ID).IsStorageProcess then
          _Additem(ID, _Item('P', ID), GetBranchName(ID), false, StorageTech);
      end;
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimProcessAndUnservedSet, 'PROCESS_AND_UNSERVED', 'Processes (inc demand & storage) plus dummy unserved technologies');
    if not OneModule then
      for i := 0 to High(OptDMDTechArray) do
        begin
          ID := OptDMDTechArray[i];
          _Additem(ID, _Item('D', ID), Format('%s:%s', [GetBranch(GetParentID(ID)).Name, GetBranch(ID).Name]), false, DemandTech);
        end;
    for i := 0 to High(ProcArray) do
      begin
        ID := ProcArray[i];
        if GetBranch(ID).IsStorageProcess then
          _Additem(ID, _Item('P', ID), GetBranchName(ID), false, StorageTech)
        else
          _Additem(ID, _Item('P', ID), GetBranchName(ID), false, ProcessTech);
      end;
    _Additem(-1, 'Unserved', 'Unserved', false, UnservedTech);
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimDemandTechSet, 'DEMAND_TECHS', 'Optimized demand technologies');
    if not OneModule then
      for i := 0 to High(OptDMDTechArray) do
        begin
          ID := OptDMDTechArray[i];
          _Additem(ID, _Item('D', ID), Format('%s:%s', [GetBranch(GetParentID(ID)).Name, GetBranch(ID).Name]), false, DemandTech);
        end;
    SetArray[oDimSet].SetStr := SetStr;

    _InitSet(oDimSupplySet, 'SUPPLY_FUEL', 'Supply fuels'); // is this even used
    for i := 0 to High(NemoFuelArray) do
      if NemoFuelArray[i].TRNSupplyFuel and (not NemoFuelArray[i].UsefulDemand) then
        begin
          FuelName := GetFuel(NemoFuelArray[i].LEAPFuelID).Name;
          if OneModule then
            _Additem(NemoFuelArray[i].ID, _Item('S', NemoFuelArray[i].ID, 'D'), Format('%s', [FuelName]), false, SupplyTech, OptStDomesticProdn, 0, NemoFuelArray[i].LEAPFuelID)
          else
            begin
              _Additem(NemoFuelArray[i].ID, _Item('S', NemoFuelArray[i].ID, 'D'), Format('%s %s', [FuelName, 'Domestic Production']), false, SupplyTech, OptStDomesticProdn, 0, NemoFuelArray[i].LEAPFuelID);
              _Additem(NemoFuelArray[i].ID, _Item('S', NemoFuelArray[i].ID, 'I'), Format('%s %s', [FuelName, 'Imports']), false, SupplyTech, OptStImports, 0, NemoFuelArray[i].LEAPFuelID);
            end;
        end;

    SetArray[oDimSet].SetStr := SetStr;
  end;

  function DimFieldNameFromSet(const DimSet: integer): string;

  begin
    case DimSet of
      oDimRegionSet:
        result := oDimRegionField;
      oDimTimeSliceSet:
        result := oDimTimeSliceField;
      oDimYearSet:
        result := oDimYearField;
      oDimTechnologySet, oDimProcessSet, oDimProcessAndUnservedSet, oDimStorageTechSet:
        result := oDimTechnologyField;
      oDimFuelSet, oDimOutputFuelSet, oDimSupplySet:
        result := oDimFuelField;
      oDimStorageSet:
        result := oDimStorageField;
      oDimModeOperationSet:
        result := oDimModeOperationField;
      oDimEmissionSet, oDimExternalitySet, oDimConstraintSet:
        result := oDimEmissionField;
      oDimBoundaryInstances:
        result := oDimBoundaryInstancesField;
      oDimTimeSliceGroup1Set:
        result := oDimTimeSliceGroup1Field;
      oDimTimeSliceGroup2Set:
        result := oDimTimeSliceGroup2Field;
      oDimTradeRouteSet:
        result := oDimTradeRouteField;
      oDimNodeSet:
        result := oDimNodeField;
      oDimLineSet:
        result := oDimLineField;

    else
      result := '';
      Assert(false, Format('Bad DimSet:%d DimFieldNameFromSet', [DimSet]));
    end;
  end;

  procedure SaveNEMOTransmissionNodes;

  var
    TempNEMOTable: TFDTable;
    i: integer;

  begin
    // Here could also check if node lat, long is within the region it claims
    // Use Mapwingis PointinShape function for that
    // only do check if user has specified a global shapefile and regions associated with shapes
    TempNEMOTable := TFDTable.create(nil);
    try
      TempNEMOTable.Connection := datamodule1.NEMOConnection;
      with TempNEMOTable do
        begin
          TableName := 'NODE';
          Open;
          try
            for i := 0 to High(NodeArray) do
              if GetRegion(NodeArray[i].RegionID).IncludeInResults then
                begin
                  Append;
                  FieldByName('desc').AsString := Format('%s', [NodeArray[i].Name]);
                  FieldByName('r').AsString := Format('R%d', [NodeArray[i].RegionID]);
                  FieldByName('val').AsString := Format('N%d', [NodeArray[i].ID]);
                  Post;
                end;
          finally
            Close;
          end;
        end;
    finally
      TempNEMOTable.free;
    end;
  end;

  procedure CheckTransmissionConnections;

  var
    AllFuels, AllModules, OutFuels, AllFuelsModule: TIntegerArray;
    FuelRec: TFuelRecord;
    l, FuelID, f, m, ModuleID, FirstOutputFuelID: integer;
    TranConn: boolean;

  begin
    with datamodule1 do
      begin
        if gl.NetworkFlows and GetAllTransformationOptimized(ScenarioID) then
          begin
            if gl.NumCalcRegions <= 1 then
              datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, DMDActivityLevelID, 0, _('Transmission modeling requires more than one region.'), '', false, true)
            else if gl.NodeCount < 2 then
              datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, DMDActivityLevelID, 0, _('Transmission modeling requires two or more Transmission nodes to be defined.'), '', false, true)
            else if gl.LineCount < 1 then
              datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, DMDActivityLevelID, 0, _('Transmission modeling requires one or more Transmission lines to be defined.'), '', false, true);

            SetLength(AllFuels, 0);
            SetLength(AllModules, 0);
            for l := 0 to High(LineArray) do
              begin
                if LineArray[l].Enabled then
                  begin
                    FuelID := LineArray[l].FuelID;
                    if FuelID > 0 then
                      AddToIntegerArray(AllFuels, FuelID, -1, false);
                  end;
              end;
            InitIntegerArray(AllFuelsModule, Length(AllFuels));
            AllModules := GetChildIDArray(TransformationBranchID);
            // check that each fuel connected to only one module.
            for m := 0 to High(AllModules) do
              begin
                ModuleID := AllModules[m];
                TranConn := StaticGetExpressionB(ModuleID, TransmissionConnectionPointID);
                FirstOutputFuelID := GetFirstOutputFuelID(ModuleID); // transmission only allowed if fuel has a load shape.
                FuelRec := GetFuel(FirstOutputFuelID);
                if TranConn and (FuelRec.ID <> -1) and (FuelRec.HasLoadShape) then
                  begin
                    OutFuels := GetModuleOutputFuels(ModuleID, FirstRegionID, true);
                    for f := 0 to High(OutFuels) do
                      if InIntegerArray(OutFuels[f], AllFuels) then // found a ModuleID that produces one of the transmitted fuels
                        begin
                          if AllFuelsModule[f] <> 0 then // an earlier module already produces this fuel - should only be one
                            datamodule1.RaiseLPError(ModuleID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, DMDActivityLevelID, 0, Format(_('Multiple modules connect to transmitted fuel "%s".'), [GetFuel(OutFuels[f]).Name]), _('Each fuel should connect to only one module.'), false, false)
                          else
                            AllFuelsModule[f] := ModuleID;
                        end
                  end
                else if TranConn then
                  // The properties wizard now hides the transmission-connection option for modules whose
                  // output fuel has no load shape, but a legacy model may still have one flagged. Warn
                  // rather than silently dropping it from the transmission network.
                  AddDiagnosticMessage(ModuleID, -1, FirstRegionID, ScenarioID, gl.FirstScenarioYear, TMsgDlgType.mtWarning, Format(_('The transmission connection at module "%s" is ignored because its output fuel does not have a load shape defined.'), [GetBranchName(ModuleID)]));
              end;
            // warn but not error if fuel not connected to any module
            for f := 0 to High(OutFuels) do
              if AllFuelsModule[f] = 0 then
                datamodule1.AddDiagnosticMessage(TransformationBranchID, -1, FirstRegionID, ScenarioID, gl.FirstScenarioYear, TMsgDlgType.mtWarning, Format(_('No Transformation modules connect to transmitted fuel "%s".'), [GetFuel(OutFuels[f]).Name]));
          end;
      end;
  end;

  procedure SaveNEMOTransmissionModelingEnabled;

  var
    TempNEMOTable: TFDTable;
    q: TnxQuery;
    r, RegionID, TranLinesCategoryBranchID, SimMethod, t, LineID, NodeID, ID, y, OutputBranchID: integer;
    TranLinesArray: TIntegerArray;
    NodeRec, ToNodeRec: TNodeRecord;
    NemoFuel: TNEMOFuelRecord;
    FuelsVisited: TIntegerArray;

  begin
    if gl.NetworkFlows and GetAllTransformationOptimized(ScenarioID) then
      begin
        TempNEMOTable := TFDTable.create(nil);
        q := TnxQuery.create(nil);
        try
          q.database := CalcData.nxDatabase;

          TempNEMOTable.Connection := datamodule1.NEMOConnection;
          with TempNEMOTable do
            begin
              TableName := 'TransmissionModelingEnabled';
              TempNEMOTable.Open;
              q.SQL.Clear;
              q.SQL.Add(Format('SELECT BranchID from MasterStructure WHERE (BranchType=%d)', [BTypeTransmissionLineCategory]));
              // get all the trans line categry branches
              q.Open;
              ID := 1;
              try
                while not q.eof do
                  begin
                    TranLinesCategoryBranchID := q.FieldByName('BranchID').AsInteger;
                    if BranchExists(TranLinesCategoryBranchID) then
                      begin
                        for r := 0 to High(RegionArray) do
                          if RegionArray[r].IncludeInResults then
                            begin
                              RegionID := RegionArray[r].ID;
                              if FastIsBranchVisible(TranLinesCategoryBranchID, RegionID) then
                                begin
                                  TranLinesArray := GetChildIDArray(TranLinesCategoryBranchID); // check to see if there are any tran lines for this region
                                  SetLength(FuelsVisited, 0);
                                  if Length(TranLinesArray) > 0 then
                                    begin
                                      SimMethod := Trunc(GetResult(TranLinesCategoryBranchID, TransmissionSimTypeID, RegionID, ScenarioID, gl.FirstScenarioYear));
                                      if SimMethod = 1 then
                                        SimMethod := tnstDCOPF;

                                      if SimMethod in [tnstPipeline, tnstDCOPF] then
                                        begin
                                          for t := 0 to High(TranLinesArray) do
                                            begin
                                              LineID := GetBranch(TranLinesArray[t]).LineID;
                                              Assert(LineID <> -1, Format('Bad LineID for branch %d in SaveNEMOTransmissionModelingEnabled', [TranLinesArray[t]]));
                                              NodeID := GetTransmissionLine(LineID).FromNodeID;
                                              NodeRec := GetTransmissionNode(NodeID);
                                              ToNodeRec := GetTransmissionNode(GetTransmissionLine(LineID).ToNodeID);
                                              // Only enable transmission modelling of this fuel for region r if r actually OWNS a node
                                              // on this line (its from- or to-node). Previously this was written for EVERY region where
                                              // the transmission-lines category was merely visible, so a region with NO transmission node
                                              // (e.g. an isolated "non-trading" region) had its fuel flagged transmission-modelled with no
                                              // nodal balance -> the fuel became an unconstrained "phantom" supply and the region's own
                                              // generation/imports never ran to meet demand. (from-node fuel is used for both, since a line
                                              // carries a single fuel; checking to-node too covers consumer regions that only own to-nodes.)
                                              if ((NodeRec.RegionID = RegionID) or (ToNodeRec.RegionID = RegionID)) and GetRegion(NodeRec.RegionID).IncludeInResults then
                                                begin
                                                  Assert(NodeRec.ID <> -1, Format('Bad Node for branch %d in SaveNEMOTransmissionModelingEnabled', [TranLinesArray[t]]));
                                                  OutputBranchID := NodeRec.OutputBranchID;
                                                  // the output branch that produces the fuel transmitted by the node
                                                  Assert(OutputBranchID <> -1, Format('Output branch not set for Transmisssion node %d:%s in SaveNEMOTransmissionModelingEnabled', [NodeRec.ID, NodeRec.Name]));
                                                  NemoFuel := GetNemoFuelFromOutputBranchID(OutputBranchID); // the nemo fuel for the node
                                                  Assert(NemoFuel.ID <> -1, Format('NEMO fuel not properly set for Transmisssion node %d:%s in SaveNEMOTransmissionModelingEnabled', [NodeRec.ID, NodeRec.Name]));
                                                  if not InIntegerArray(NemoFuel.ID, FuelsVisited) then // prevent duplicate fuelIDs for a given
                                                    begin
                                                      AddToIntegerArray(FuelsVisited, NemoFuel.ID, -1, false);
                                                      for y := gl.FirstScenarioYear to gl.endyear do
                                                        if IsOptimizationYear(y) then
                                                          begin
                                                            Append;
                                                            FieldByName('id').AsInteger := ID;
                                                            FieldByName('r').AsString := Format('R%d', [RegionID]);
                                                            FieldByName('f').AsString := Format('F%d', [NemoFuel.ID]);;
                                                            FieldByName('y').AsString := Inttostr(y);
                                                            FieldByName('type').AsInteger := SimMethod;
                                                            Post;
                                                            Inc(ID);
                                                          end;
                                                    end;
                                                end;
                                            end;
                                        end;
                                    end;
                                end;

                            end;
                      end;
                    q.Next;
                  end;

              finally
                q.Close;
                TempNEMOTable.Close;
              end;
            end;
        finally
          TempNEMOTable.free;
          q.free;
        end;
      end;
  end;

  procedure SaveNEMONodalSupplyDistribution;
  // #233: distribute each supply/resource ("S") technology's regional capacity across the
  // transmission nodes of ITS fuel, so domestic-production and import technologies are usable in
  // nodal (DCOPF/pipeline) modeling. Otherwise NodalDistributionTechnologyCapacity only receives
  // rows for BTypeProcess technologies (see the WriteDataDims call + the _GetDimVal case that gates
  // on BranchType = BTypeProcess), leaving supply techs unnodalized so resources cannot serve nodal
  // demand. Writes one row per (node, S-tech, year) with val = 1/(number of nodes of that fuel in the
  // region). Driven off the TransmissionModelingEnabled(r,f,y) rows written by
  // SaveNEMOTransmissionModelingEnabled, so the (r,f,y) enablement condition matches exactly. MUST run
  // AFTER the process-tech WriteDataDims(NodalDistributionTechnologyCapacity) write so the id sequence
  // continues without collision.
  var
    t: TFDTable;
    q: TFDQuery;
    i, s, NextID, RegionID, fNemoID, n, LastRegionID, LastFuelID: integer;
    rStr, fStr, yStr: string;
    FuelNodes: TIntegerArray;
    NFRec: TNEMOFuelRecord;
  begin
    if not(gl.NetworkFlows and GetAllTransformationOptimized(ScenarioID)) then
      Exit;
    t := TFDTable.create(nil);
    q := TFDQuery.create(nil);
    try
      q.Connection := datamodule1.NEMOConnection;
      // continue the id sequence after the process-tech rows already written to this table
      q.SQL.Text := 'SELECT COALESCE(MAX(id),-1) AS mx FROM NodalDistributionTechnologyCapacity';
      q.Open;
      NextID := q.FieldByName('mx').AsInteger + 1;
      q.Close;

      q.SQL.Text := 'SELECT r, f, y FROM TransmissionModelingEnabled ORDER BY r, f, y';
      q.Open;
      if not q.eof then
        begin
          t.Connection := datamodule1.NEMOConnection;
          t.TableName := 'NodalDistributionTechnologyCapacity';
          t.Open;
          LastRegionID := -1;
          LastFuelID := -1;
          SetLength(FuelNodes, 0);
          while not q.eof do
            begin
              rStr := q.FieldByName('r').AsString; // 'R<RegionID>'
              fStr := q.FieldByName('f').AsString; // 'F<NemoFuelID>'
              yStr := q.FieldByName('y').AsString; // written straight through so it matches the enablement rows
              RegionID := StrToIntDef(Copy(rStr, 2, Length(rStr) - 1), -1);
              fNemoID := StrToIntDef(Copy(fStr, 2, Length(fStr) - 1), -1);
              if (RegionID > 0) and (fNemoID >= 0) then
                begin
                  // (re)build the fuel's node list only when region/fuel changes (rows are ordered by r,f,y)
                  if (RegionID <> LastRegionID) or (fNemoID <> LastFuelID) then
                    begin
                      SetLength(FuelNodes, 0);
                      for i := 0 to High(NodeArray) do
                        if (NodeArray[i].RegionID = RegionID) and GetRegion(NodeArray[i].RegionID).IncludeInResults then
                          begin
                            NFRec := GetNemoFuelFromOutputBranchID(NodeArray[i].OutputBranchID);
                            if NFRec.ID = fNemoID then // only nodes carrying this fuel
                              AddToIntegerArray(FuelNodes, NodeArray[i].ID, -1, false);
                          end;
                      LastRegionID := RegionID;
                      LastFuelID := fNemoID;
                    end;
                  n := Length(FuelNodes);
                  if n > 0 then
                    // Iterate the TECHNOLOGY set (authoritative), NOT oDimSupplySet: the TECHNOLOGY set
                    // omits the domestic-production (S<f>D) tech for SECONDARY fuels (e.g. electricity is
                    // produced by transformation processes, not a domestic-supply tech), whereas
                    // oDimSupplySet always contains both S<f>D and S<f>I. Writing a nodal row for a tech
                    // NEMO never declared would be incorrect. Tag = SupplyTech guards against a demand/
                    // process tech whose branch ID happens to equal this NEMO fuel ID.
                    for s := 0 to High(SetArray[oDimTechnologySet].Items) do
                      if (SetArray[oDimTechnologySet].Items[s].Tag = SupplyTech) and (SetArray[oDimTechnologySet].Items[s].ID = fNemoID) then // the S<f>D / S<f>I techs of this fuel
                        for i := 0 to High(FuelNodes) do
                          begin
                            t.Append;
                            t.FieldByName('id').AsInteger := NextID;
                            t.FieldByName('n').AsString := Format('N%d', [FuelNodes[i]]);
                            t.FieldByName('t').AsString := SetArray[oDimTechnologySet].Items[s].Name;
                            t.FieldByName('y').AsString := yStr;
                            t.FieldByName('val').AsFloat := 1 / n;
                            t.Post;
                            Inc(NextID);
                          end;
                end;
              q.Next;
            end;
        end;
    finally
      if t.Active then
        t.Close;
      t.free;
      q.Close;
      q.free;
    end;
  end;

  procedure SaveNEMOTradeRoutes;
  // #21: write NEMO's TradeRoute table for fuels the user has enabled for optimized (non-capacity-limited)
  // inter-region trade via the "Trading Allowed" (RSCTradingAllowedID) Yes/No variable. Master-gated by
  // the per-scenario "Regional Trade Allowed" root variable and full energy-system optimization. A region
  // "joins the trading pool" for a fuel
  // in a year; all pool members become fully connected (a row per ordered region pair, both directions, per
  // NEMO's two-row rule). Fuels already handled by transmission modelling are skipped (transmission takes
  // precedence). Trade is currently free (no TradeRouteCost - not yet supported by NEMO); the table default
  // is 0 (SetTableDefault2) so only the enabled 1s are written.
  var
    t: TFDTable;
    i, y, a, b, RSCBranchID, LEAPFuelID, NEMOFuelID, ID: integer;
    EnabledRegions: TIntegerArray;
  begin
    if not(GetRegionalTradeAllowed(ScenarioID) and (gl.NumRegions > 1) and GetAllTransformationOptimized(ScenarioID)) then
      Exit;
    t := TFDTable.create(nil);
    try
      t.Connection := datamodule1.NEMOConnection;
      t.TableName := 'TradeRoute';
      t.Open;
      ID := 1;
      for i := 0 to High(NemoFuelArray) do
        begin
          NEMOFuelID := NemoFuelArray[i].ID;
          LEAPFuelID := NemoFuelArray[i].LEAPFuelID;
          // Fuels handled by transmission modelling trade via NEMO's TransmissionLine, not TradeRoute -
          // transmission takes precedence. Gate on the actual transmission-network fuels, NOT on
          // TRNOutputFuel: that flag is set for EVERY transformation output too, so it wrongly excluded
          // traded secondary fuels (e.g. biodiesel, ethanol produced by refineries) - bug #343.
          if InIntegerArray(LEAPFuelID, TransmissionNetworkFuelArray) then
            Continue;
          RSCBranchID := datamodule1.GetRscBranchIDFromFuelID(LEAPFuelID);
          if (RSCBranchID = 0) or (not BranchExists(RSCBranchID)) then
            Continue; // fuel has no resource branch (Trading Allowed only lives on resource branches)
          for y := gl.FirstScenarioYear to gl.endyear do
            if IsOptimizationYear(y) then
              begin
                SetLength(EnabledRegions, 0);
                for a := 0 to High(RegionArray) do
                  if RegionArray[a].IncludeInResults and FastIsBranchVisible(RSCBranchID, RegionArray[a].ID) and (GetResult(RSCBranchID, RSCTradingAllowedID, RegionArray[a].ID, ScenarioID, y) > 0.5) then
                    AddToIntegerArray(EnabledRegions, RegionArray[a].ID, -1, false);
                if Length(EnabledRegions) >= 2 then
                  for a := 0 to High(EnabledRegions) do
                    for b := 0 to High(EnabledRegions) do
                      if a <> b then
                        begin
                          t.Append;
                          t.FieldByName('id').AsInteger := ID;
                          t.FieldByName('r').AsString := Format('R%d', [EnabledRegions[a]]);
                          t.FieldByName('rr').AsString := Format('R%d', [EnabledRegions[b]]);
                          t.FieldByName('f').AsString := Format('F%d', [NEMOFuelID]);
                          t.FieldByName('y').AsString := Inttostr(y);
                          t.FieldByName('val').AsFloat := 1;
                          t.Post;
                          Inc(ID);
                        end;
              end;
        end;
    finally
      if t.Active then
        t.Close;
      t.free;
    end;
  end;

  procedure SaveNEMOTransmissionLines;

  var
    TempNEMOTable: TFDTable;

    ConstrucYear, i, LineBranchID, OutputBranchID, BType, LineParentID, ModuleID, MBranchType, TransmissionNetworkCostsMeth, TransmissionNetworkLossesMeth, SimMethod, ScaleID, numunitid, DenomUnitID, GovVariableID, CapScaleID, CapUnitID, CapDenomUnitID: integer;
    FromNode, ToNode: TNodeRecord;
    Y1Val, Y2Val, CostConvFactor, UnitCost, TotCost, Capacity, Efficiency: double;
    stackable: boolean;
    AxName: string;
    NFRec: TNEMOFuelRecord;

    function _GetYVal(const BranchID, VariableID, TheYear: integer; RegID: integer = 0): double;

    begin
      if RegID = 0 then
        RegID := FromNode.RegionID;
      result := GetResult(BranchID, VariableID, RegID, ScenarioID, TheYear)
    end;

    procedure _TestY1Y2(const BranchID, VariableID: integer; const Y1V, Y2V: double; RegID: integer = 0);

    begin
      if RegID = 0 then
        RegID := FromNode.RegionID;
      if not SameValue(Y1V, Y2V, 0.001) then
        datamodule1.AddDiagnosticMessage(BranchID, VariableID, RegID, ScenarioID, gl.FirstScenarioYear, TMsgDlgType.mtWarning, Format(_('Values for "%s" vary across years. NEMO requires them to be constant. Only the first scenario year value will be used.'), [GetVariableName(VariableID)]));
    end;

  begin
    TempNEMOTable := TFDTable.create(nil);
    try
      TempNEMOTable.Connection := datamodule1.NEMOConnection;
      with TempNEMOTable do
        begin
          TableName := 'TransmissionLine';
          Open;
          try
            for i := 0 to High(LineArray) do
              if LineArray[i].Enabled then
                begin
                  LineBranchID := LineArray[i].LineBranchID;
                  BType := GetBranch(LineBranchID).BranchType;
                  FromNode := GetTransmissionNode(LineArray[i].FromNodeID);
                  if FastIsBranchVisible(LineBranchID, FromNode.RegionID) then
                    begin
                      ToNode := GetTransmissionNode(LineArray[i].ToNodeID);
                      if GetRegion(FromNode.RegionID).IncludeInResults and GetRegion(ToNode.RegionID).IncludeInResults then
                        begin
                          Assert(BranchExists(LineBranchID), Format('Branch ID=%d missing in SaveNEMOTransmissionLines', [LineBranchID]));
                          Assert(BType = BTypeTransmissionLine, Format('Bad branch type (%d) for Branch ID=%d in SaveNEMOTransmissionLines', [BType, LineBranchID]));
                          Assert(FromNode.ID <> -1, Format('Bad FromNode for LineID=%d in SaveNEMOTransmissionLines', [LineBranchID]));
                          Assert(ToNode.ID <> -1, Format('Bad ToNode for LineID=%d in SaveNEMOTransmissionLines', [LineBranchID]));

                          ModuleID := GetParentID(LineBranchID, 2);
                          LineParentID := GetParentID(LineBranchID);
                          MBranchType := GetBranch(ModuleID).BranchType;
                          Assert(MBranchType = BTypeModule, Format('BranchID %d is not a module (%d)', [ModuleID, MBranchType]));
                          TransmissionNetworkCostsMeth := StaticGetExpressionI(ModuleID, TransmissionNetworkCostsMethID); // 0=total, 1=per unit distance, 2 per MW
                          TransmissionNetworkLossesMeth := StaticGetExpressionI(ModuleID, TransmissionNetworkLossesMethID); // 0=efficiencies , 1=losses, 2=losses/unit distance

                          Y1Val := _GetYVal(LineParentID, TransmissionSimTypeID, gl.FirstScenarioYear, FirstRegionID);
                          Y2Val := _GetYVal(LineParentID, TransmissionSimTypeID, gl.endyear, FirstRegionID);
                          _TestY1Y2(LineBranchID, TransmissionLineReactanceID, Y1Val, Y2Val, FirstRegionID);
                          SimMethod := Trunc(Y1Val);
                          // Simulation Type (0 None, 1 Pipeline Flow, 2 DCOPF)

                          Append;
                          FieldByName('id').AsString := Format('T%d', [LineArray[i].ID]);
                          FieldByName('n1').AsString := Format('N%d', [FromNode.ID]);
                          FieldByName('n2').AsString := Format('N%d', [ToNode.ID]);
                          OutputBranchID := FromNode.OutputBranchID;
                          // the output branch that produces the fuel transmitted by the node
                          Assert(OutputBranchID <> -1, Format('Output branch not set for Transmisssion node %d:%s in SaveNEMOTransmissionLines', [FromNode.ID, FromNode.Name]));
                          NFRec := GetNemoFuelFromOutputBranchID(OutputBranchID); // the nemo fuel for the node
                          Assert(NFRec.ID <> -1, Format('NEMO fuel not properly set for Transmisssion node %d:%s in SaveNEMOTransmissionLines', [NodeArray[i].ID, NodeArray[i].Name]));
                          FieldByName('f').AsString := Format('F%d', [NFRec.ID]); // The fuelID is a nemo fuel ID

                          Y1Val := _GetYVal(LineBranchID, TransmissionLineReactanceID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, TransmissionLineReactanceID, gl.endyear);
                          _TestY1Y2(LineBranchID, TransmissionLineReactanceID, Y1Val, Y2Val);
                          FieldByName('reactance').AsFloat := Y1Val; // Ohms

                          Y1Val := _GetYVal(LineBranchID, TransmissionLineConstrucYearID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, TransmissionLineConstrucYearID, gl.endyear);
                          _TestY1Y2(LineBranchID, TransmissionLineConstrucYearID, Y1Val, Y2Val);
                          ConstrucYear := Trunc(Y1Val);
                          // Year
                          if ConstrucYear = 0 then
                            FieldByName('yconstruction').Clear
                          else
                            FieldByName('yconstruction').AsFloat := ConstrucYear;

                          Y1Val := _GetYVal(LineBranchID, TransmissionLineLifetimeID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, TransmissionLineLifetimeID, gl.endyear);
                          _TestY1Y2(LineBranchID, TransmissionLineLifetimeID, Y1Val, Y2Val);
                          FieldByName('operationallife').AsFloat := Trunc(Y1Val);
                          // years

                          Y1Val := _GetYVal(LineBranchID, TransmissionLineInterestRateID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, TransmissionLineInterestRateID, gl.endyear);
                          _TestY1Y2(LineBranchID, TransmissionLineInterestRateID, Y1Val, Y2Val);
                          FieldByName('interestrate').AsFloat := Y1Val / 100;
                          // 0-1

                          // Capital cost
                          if TransmissionNetworkCostsMeth = tnctCostsTotal then // tot cost so dont care about demom
                            GovVariableID := TransmissionCapitalCostID
                          else if TransmissionNetworkCostsMeth = tnctCostsPerDistance then
                            GovVariableID := TransmissionCapitalCostPerDistanceID
                          else // if TransmissionNetworkCostsMeth = tnctCostsPerCapacity then
                            GovVariableID := TransmissionCapitalCostPerCapacityID;
                          datamodule1.TRNGetUnitsandStacking(LineBranchID, GovVariableID, AxName, stackable, ScaleID, numunitid, DenomUnitID);
                          CostConvFactor := CalcData.SameClassConvUnits(numunitid, DollarsUnit) * DataScaleFactor(ScaleID);
                          Y1Val := _GetYVal(LineBranchID, GovVariableID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, GovVariableID, gl.endyear);
                          _TestY1Y2(LineBranchID, GovVariableID, Y1Val, Y2Val);
                          UnitCost := Y1Val * CostConvFactor; // $/tot

                          if TransmissionNetworkCostsMeth = tnctCostsPerDistance then
                            begin
                              UnitCost := UnitCost / CalcData.SameClassConvUnits(DenomUnitID, KilometerUnit);
                              TotCost := UnitCost * LineArray[i].Distance; // line array dist always in km
                            end
                          else if TransmissionNetworkCostsMeth = tnctCostsPerCapacity then // $/mw
                            begin
                              UnitCost := UnitCost / CalcData.SameClassConvUnits(DenomUnitID, MegawattsUnit);
                              datamodule1.TRNGetUnitsandStacking(LineBranchID, TransmissionCapacityID, AxName, stackable, CapScaleID, CapUnitID, CapDenomUnitID);
                              Y1Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.FirstScenarioYear);
                              Y2Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.endyear);
                              _TestY1Y2(LineBranchID, TransmissionCapacityID, Y1Val, Y2Val);
                              Capacity := Y1Val * CalcData.SameClassConvUnits(CapUnitID, MegawattsUnit) * DataScaleFactor(CapScaleID);
                              TotCost := UnitCost * Capacity;
                            end
                          else
                            TotCost := UnitCost;
                          FieldByName('capitalcost').AsFloat := TotCost / 1E6; // needs to be in million dollars

                          // Fixed OM cost
                          if TransmissionNetworkCostsMeth = tnctCostsTotal then // tot cost so dont care about demom
                            GovVariableID := TransmissionFixedOMCostID
                          else if TransmissionNetworkCostsMeth = tnctCostsPerDistance then
                            GovVariableID := TransmissionFixedOMCostPerDistanceID
                          else // tnctCostsPerPower then
                            GovVariableID := TransmissionFixedOMCostPerCapacityID;
                          datamodule1.TRNGetUnitsandStacking(LineBranchID, GovVariableID, AxName, stackable, ScaleID, numunitid, DenomUnitID);
                          CostConvFactor := CalcData.SameClassConvUnits(numunitid, DollarsUnit) * DataScaleFactor(ScaleID);
                          Y1Val := _GetYVal(LineBranchID, GovVariableID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, GovVariableID, gl.endyear);
                          _TestY1Y2(LineBranchID, GovVariableID, Y1Val, Y2Val);
                          UnitCost := Y1Val * CostConvFactor; // $/tot

                          if TransmissionNetworkCostsMeth = tnctCostsPerDistance then
                            begin
                              UnitCost := UnitCost / CalcData.SameClassConvUnits(DenomUnitID, KilometerUnit);
                              TotCost := UnitCost * LineArray[i].Distance; // line array dist always in km
                            end
                          else if TransmissionNetworkCostsMeth = tnctCostsPerCapacity then // $/mw
                            begin
                              UnitCost := UnitCost / CalcData.SameClassConvUnits(DenomUnitID, MegawattsUnit);
                              datamodule1.TRNGetUnitsandStacking(LineBranchID, TransmissionCapacityID, AxName, stackable, CapScaleID, CapUnitID, CapDenomUnitID);
                              Y1Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.FirstScenarioYear);
                              Y2Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.endyear);
                              _TestY1Y2(LineBranchID, TransmissionCapacityID, Y1Val, Y2Val);
                              Capacity := Y1Val * CalcData.SameClassConvUnits(CapUnitID, MegawattsUnit) * DataScaleFactor(CapScaleID);
                              TotCost := UnitCost * Capacity;
                            end
                          else
                            TotCost := UnitCost;
                          FieldByName('fixedcost').AsFloat := TotCost / 1E6; // million $

                          // Variable OM cost
                          if TransmissionNetworkCostsMeth = tnctCostsTotal then // tot cost so dont care about demom
                            GovVariableID := TransmissionVariableOMCostID
                          else if TransmissionNetworkCostsMeth = tnctCostsPerDistance then
                            GovVariableID := TransmissionVariableOMCostPerDistanceID
                          else // tnctCostsPerPower then
                            GovVariableID := TransmissionVariableOMCostPerCapacityID;
                          datamodule1.TRNGetUnitsandStacking(LineBranchID, GovVariableID, AxName, stackable, ScaleID, numunitid, DenomUnitID);
                          CostConvFactor := CalcData.SameClassConvUnits(numunitid, DollarsUnit) * DataScaleFactor(ScaleID);
                          Y1Val := _GetYVal(LineBranchID, GovVariableID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, GovVariableID, gl.endyear);
                          _TestY1Y2(LineBranchID, GovVariableID, Y1Val, Y2Val);
                          UnitCost := Y1Val * CostConvFactor;

                          if TransmissionNetworkCostsMeth = tnctCostsPerDistance then
                            begin
                              UnitCost := UnitCost / CalcData.SameClassConvUnits(DenomUnitID, KilometerUnit);
                              TotCost := UnitCost * LineArray[i].Distance; // line array dist always in km
                            end
                          else if TransmissionNetworkCostsMeth = tnctCostsPerCapacity then // $/mw
                            begin
                              UnitCost := UnitCost / CalcData.SameClassConvUnits(DenomUnitID, MegawattsUnit);
                              datamodule1.TRNGetUnitsandStacking(LineBranchID, TransmissionCapacityID, AxName, stackable, CapScaleID, CapUnitID, CapDenomUnitID);
                              Y1Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.FirstScenarioYear);
                              Y2Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.endyear);
                              _TestY1Y2(LineBranchID, TransmissionCapacityID, Y1Val, Y2Val);
                              Capacity := Y1Val * CalcData.SameClassConvUnits(CapUnitID, MegawattsUnit) * DataScaleFactor(CapScaleID);
                              TotCost := UnitCost * Capacity;
                            end
                          else
                            TotCost := UnitCost;
                          FieldByName('variablecost').AsFloat := TotCost / 1E6; // million $

                          // Efficiency
                          if TransmissionNetworkLossesMeth = tnltEfficiency then
                            GovVariableID := TransmissionEfficiencyID
                          else if TransmissionNetworkLossesMeth = tnltLosses then
                            GovVariableID := TransmissionLossesID
                          else // tnltLossesPerDistance
                            GovVariableID := TransmissionLossesPerDistanceID;
                          Y1Val := _GetYVal(LineBranchID, GovVariableID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, GovVariableID, gl.endyear);
                          _TestY1Y2(LineBranchID, GovVariableID, Y1Val, Y2Val);
                          if TransmissionNetworkLossesMeth = tnltEfficiency then
                            Efficiency := Y1Val
                          else if TransmissionNetworkLossesMeth = tnltLosses then
                            Efficiency := 100 - Y1Val
                          else // tnltLossesPerDistance
                            Efficiency := 100 * Power(1 - (Y1Val / 100), LineArray[i].Distance); // compound % losses/km over number of km
                          FieldByName('efficiency').AsFloat := Efficiency / 100; // max flow (MW)
                          if not Between(Efficiency, 0.01, 100) then
                            datamodule1.RaiseLPError(LineBranchID, FromNode.RegionID, ScenarioID, gl.FirstScenarioYear, GovVariableID, 0, Format(_('Transmission efficiency (%s) is not between 0% and 100%.'), [FloattostrF(Efficiency, ffNumber, 8, 2)]), '', true, true);

                          // capacity /maxflow
                          datamodule1.TRNGetUnitsandStacking(LineBranchID, TransmissionCapacityID, AxName, stackable, CapScaleID, CapUnitID, CapDenomUnitID);
                          Y1Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.FirstScenarioYear);
                          Y2Val := _GetYVal(LineBranchID, TransmissionCapacityID, gl.endyear);
                          _TestY1Y2(LineBranchID, TransmissionCapacityID, Y1Val, Y2Val);
                          Capacity := Y1Val * CalcData.SameClassConvUnits(CapUnitID, MegawattsUnit) * DataScaleFactor(CapScaleID);
                          FieldByName('maxflow').AsFloat := Capacity; // max flow (MW)
                          Post;
                          if Capacity < 0 then
                            datamodule1.RaiseLPError(LineBranchID, FromNode.RegionID, ScenarioID, gl.FirstScenarioYear, TransmissionCapacityID, 0, Format(_('Transmission capacity (%s MW) must be greater than 0.'), [FloattostrF(Capacity, ffNumber, 8, 2)]), '', true, true);
                        end;
                    end;
                end;
          finally
            Close;
          end;
        end;
    finally
      TempNEMOTable.free;
    end;
  end;

  procedure SaveNEMOTimeSliceGroups;

  var
    l: integer;
    TopMult, BottomMult: double;
    TempNEMOTable: TFDTable;

    procedure _SaveTSGroup(Lev: integer);

    var
      i, GLev, H: integer;
      Prefix, theName: string;

    begin
      GLev := Lev;
      if Lev = 0 then
        Prefix := 'TGA'
      else
        begin
          Prefix := 'TGB';
          if gl.TSConfigArray[0] = tsc365Days then
            Inc(GLev); // skip a level for 365 days cos no weekeds
        end;
      with TempNEMOTable do
        begin
          TableName := Format('TSGroup%d', [Lev + 1]);
          Open;
          if gl.TSConfigArray[0] = tsc8760Hours then
            H := 0
          else
            H := High(TSGroupArray[GLev]);
          for i := 0 to H do
            begin
              Append;
              if gl.TSConfigArray[0] = tsc8760Hours then
                begin
                  theName := Format('%s%d', [Prefix, 1]);
                  FieldByName('name').AsString := theName;
                  FieldByName('desc').AsString := Format('%s%d', [Prefix, 1]);
                  FieldByName('order').AsInteger := 1 + i;
                  FieldByName('multiplier').AsFloat := 1;
                end
              else
                begin
                  theName := Format('%s%d', [Prefix, TSGroupArray[GLev, i].ID]);
                  FieldByName('name').AsString := theName;
                  FieldByName('desc').AsString := Format('%s (Hrs:%d)', [TSGroupArray[GLev, i].Name, Trunc(TSGroupArray[GLev, i].Hours)]);
                  FieldByName('order').AsInteger := 1 + i;
                  if GLev = 0 then
                    FieldByName('multiplier').AsFloat := TSGroupArray[GLev, i].Multiplier * TopMult
                  else
                    FieldByName('multiplier').AsFloat := TSGroupArray[GLev, i].Multiplier * BottomMult;
                end;
              Post;
            end;
          Close;
        end;
    end;

    procedure _SaveTimeSlices;

    var
      i, TSG3ID: integer;

    begin
      with TempNEMOTable do
        begin
          TableName := 'LTSGroup';
          Open;
          try
            for i := 0 to High(TimeSliceArray) do
              begin
                Append;
                FieldByName('id').AsInteger := TimeSliceArray[i].ID;
                FieldByName('l').AsString := Format('L%s', [Inttostr(TimeSliceArray[i].ID)]);
                // FieldByName('l').AsString := Format('L%s', [PadL(Inttostr(TimeSliceArray[i].ID), 5, '0')]);
                if gl.TSConfigArray[0] = tsc8760Hours then
                  begin
                    FieldByName('tg1').AsString := Format('%s%d', ['TGA', 1]);
                    FieldByName('tg2').AsString := Format('%s%d', ['TGB', 1]);
                    FieldByName('lorder').AsInteger := 1 + i;
                  end
                else
                  begin
                    FieldByName('tg1').AsString := Format('%s%d', ['TGA', TimeSliceArray[i].TSGroupID[0]]);
                    FieldByName('tg2').AsString := Format('%s%d', ['TGB', TimeSliceArray[i].TSGroupID[1]]);
                    TSG3ID := TimeSliceArray[i].TSGroupID[2];
                    FieldByName('lorder').AsInteger := 1 + GetTimeSliceGroup(3, TSG3ID).index;
                  end;
                Post;
              end;
          finally
            Close;
          end;
        end;
    end;

  begin
    TempNEMOTable := TFDTable.create(nil);
    TopMult := 1;
    BottomMult := 1;
    if gl.TSConfigArray[0] = tsc8760Hours then
      BottomMult := 1
    else if gl.TSConfigArray[2] = tscNoHourly then
      BottomMult := 24;
    if gl.TSConfigArray[0] = tsc365Days then
      begin
        TopMult := 365;
        BottomMult := 24;
      end;

    try
      TempNEMOTable.Connection := datamodule1.NEMOConnection;
      for l := 0 to 1 do // only 3 levels in leap but 2 in nemo
        _SaveTSGroup(l);
      _SaveTimeSlices;
    finally
      TempNEMOTable.free;
    end;
  end;

  procedure SummarizeSet(const SetIX: integer; const DefaultStr: string = '');

  var
    HourlyCarryOver, SeasonalCarryOver, AnnualCarryOver, i, StorageID: integer;
    TheTableName: string;
    TempNEMOTable: TFDTable;
    ValField, DescField, NetzeroyearField, Netzerotg1Field, Netzerotg2Field, TimeSlicedField: TField;

  begin
    TempNEMOTable := TFDTable.create(nil);
    with TempNEMOTable do
      try
        TheTableName := SetArray[SetIX].Name;
        Connection := datamodule1.NEMOConnection;
        TableName := TheTableName;
        Assert(Exists, Format('SQLite Table "%s" missing in database: "%s".', [TheTableName, datamodule1.NEMOConnection.Params.Values['Database']]));
        Open;
        ValField := FieldByName('val');
        DescField := FieldByName('desc');
        if (SetIX = oDimStorageSet) then
          begin
            NetzeroyearField := FieldByName('netzeroyear');
            Netzerotg1Field := FieldByName('netzerotg1');
            Netzerotg2Field := FieldByName('netzerotg2');
          end
        else if (SetIX = oDimFuelSet) then
          TimeSlicedField := FieldByName('timesliced');
        try
          for i := 0 to High(SetArray[SetIX].Items) do
            begin
              Assert(SetArray[SetIX].Items[i].Name <> '', 'Bad record in  SummarizeSet');
              StorageID := SetArray[SetIX].Items[i].ID;
              // MySendDebug('Set: ' + SetArray[SetIX].Name + ': ' + SetArray[SetIX].Description);
              begin
                Append;
                ValField.AsString := SetArray[SetIX].Items[i].Name;
                DescField.AsString := SetArray[SetIX].Items[i].LongName;
                if (SetIX = oDimFuelSet) then
                  TimeSlicedField.AsInteger := SetArray[SetIX].Items[i].TimeSliced
                else if (SetIX = oDimStorageSet) then
                  begin
                    AnnualCarryOver := Trunc(GetResult(StorageID, ProcessAnnualStorageCarryoverID, FirstRegionID, CurrentAccountsID, gl.BaseYear)); // always viz
                    if (gl.TSConfigArray[0] <> tsc8760Hours) and (not((gl.TSConfigArray[0] = tscYear) and (gl.TSConfigArray[1] = tscNoHourly))) then // always viz if you have seasons or any type of weekday/weekend arrangement
                      SeasonalCarryOver := Trunc(GetResult(StorageID, ProcessSeasonalStorageCarryOverID, FirstRegionID, CurrentAccountsID, gl.BaseYear)) // read the yes/no value user specified
                    else if (gl.TSConfigArray[0] = tsc8760Hours) then
                      SeasonalCarryOver := 1 // carryover allowed (even though seasons not explicitly defined)
                    else
                      SeasonalCarryOver := 0; // carryover between seasons or day types NOT allowed (as they are not defined)
                    if (gl.TSConfigArray[0] <> tsc8760Hours) and (not(gl.TSConfigArray[2] = tscNoHourly)) then // not viz if 8760 hrs or if otherwise no hourly or multi-hourly periods (ie whole days only)
                      HourlyCarryOver := Trunc(GetResult(StorageID, ProcessHourlyStorageCarryoverID, FirstRegionID, CurrentAccountsID, gl.BaseYear)) // read the yes/no value user specified
                    else if (gl.TSConfigArray[0] = tsc8760Hours) then
                      HourlyCarryOver := 1
                    else
                      HourlyCarryOver := 0; // carryover between hours not allowed (as they are not defined)
                    NetzeroyearField.AsInteger := iif(AnnualCarryOver = 0, 1, 0);
                    Netzerotg1Field.AsInteger := iif(SeasonalCarryOver = 0, 1, 0);
                    Netzerotg2Field.AsInteger := iif(HourlyCarryOver = 0, 1, 0);
                  end;
                Post;
              end;
            end;
        finally
          Close;
        end;
      finally
        TempNEMOTable.free;
      end;
  end;

  procedure WriteHeader(const ParamName, HelpStr1, HelpStr2, HelpStr3: string; DefaultVal: double; ShowDefault: boolean; AppendSemiColon: boolean = false);

  var
    ValStr: string;

  begin
    if HelpStr1 <> '' then
      Writeln(f, '# ' + HelpStr1);
    if HelpStr2 <> '' then
      Writeln(f, '# ' + HelpStr2);
    if HelpStr3 <> '' then
      Writeln(f, '# ' + HelpStr3);
    Writeln(f);
    ValStr := ConvertExpressionToEnglish(RemoveThousandsSeparator(FloattostrF(DefaultVal, ffFixed, 15, 3)));
    Writeln(f, 'param ' + ParamName + iif(ShowDefault, ' default ' + ValStr, '') + ' := ' + iif(AppendSemiColon, ';', ''));
  end;

  function WriteDataDims(const VariableID: integer; const ParamName, HelpStr1, HelpStr2, HelpStr3: string; DefaultVal: double; const ShowDefault: boolean; const DimID: TIntegerArray; const UseData: boolean = false; const NDP: integer = 5; DataTag: integer = 0): double;

  Type
    DimRec = record
      Name, Item, FldStr: string;
      ID, Count: integer;
      SetItemsArray: TSetItemsArray;
    end;

    WriteRecord = record
      KeyFld: array [0 .. 4] of string;
      ValFld: double;
    end;

  Const
    ErrID = -99;

  var
    TableName, SetStr, HeaderStr, ValStr: string;
    CurWriteLength, NumScanned, NumWritten, NumDims, row, col, i, j, d2, d3, d4, d, hd2, hd3, hd4, c: integer;
    TheVal: double;   // MaxAvail went with the #384 scaling. CGH 2026-08-22
    TimeSum, TimeTakenStr, RecordsPerSecStr: string;
    SecondsTaken: double;
    TimeStart: TDateTime;
    DimArray: array [0 .. 4] of DimRec;
    WriteArray: array of WriteRecord;
    NemoQuery: TFDQuery;
    ShapeCache: array of array of TFuelLoadShape; // SpecifiedDemandProfile load-shape cache, keyed [row=region, col=fuel]. CGH 2026-06-27
    ShapeCacheYear: array of array of integer; // year each ShapeCache entry is valid for (-1 = empty). CGH 2026-06-27
    ProfT0, ProfTScan, ProfTBound, ProfTDone, ProfDefaultTicks: Int64; // NEMO write profile
    CellState: array of array of Byte; // technology x fuel: 0 = not tested, 1 = may hold a value, 2 = cannot. CGH 2026-11-04
    SkipEmptyCells: boolean;

    function _GetItemID(DimIndex, ItemIndex: integer; ErrOnNone: boolean = true): integer;

    begin
      // Assert(DimIndex >= 0, 'DimIndex < 0 in _GetItemID');
      // Assert(DimIndex <= High(DimArray), Format('DimIndex %d too large in _GetItemID', [DimIndex]));
      // Assert(ItemIndex >= 0, 'Bad ItemIndex < 0 in _GetItemID');
      // Assert(ItemIndex <= High(DimArray[DimIndex].SetItemsArray), 'Bad ItemIndex in _GetItemID');
      result := DimArray[DimIndex].SetItemsArray[ItemIndex].ID
    end;

    function _UsefulDemandPJ(const NemoFuel: TNEMOFuelRecord; const RegionID, YearID: integer): double;
    // The useful energy demand for one region and year, in PJ. Written to SpecifiedAnnualDemand
    // when the fuel is time sliced and to AccumulatedAnnualDemand when it is not, so both callers
    // work it out the same way. Bug #347. CGH 2026-08-21

    var
      BranchID: integer;
      TotalAc, UEIGJ: double;

    begin
      result := 0;
      BranchID := NemoFuel.RootID;
      if FastIsBranchVisible(BranchID, RegionID) then
        begin
          TotalAc := GetResult(BranchID, DMDTotalActivityID, RegionID, ScenarioID, YearID);
          UEIGJ := GetResult(BranchID, DMDUsefulEnergyIntensityID, RegionID, ScenarioID, YearID);
          if UEIGJ <= 0 then
            datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, DMDUsefulEnergyIntensityID, 0, Format(_('Useful energy intensity (%s GJ) must be greater than zero.'), [FloattostrF(UEIGJ, ffFixed, 15, 3)]), '', true, true);
          result := TotalAc * UEIGJ * GetPutConvFactor(BranchID, DMDUsefulEnergyIntensityID) * gl.GJ2PJ;
        end;
    end;

    function _GetItemName(DimIndex, ItemIndex: integer): string;

    begin
      // Assert(DimIndex >= 0, 'DimIndex < 0 in _GetItemName');
      // Assert(DimIndex <= High(DimArray), Format('DimIndex %d too large in _GetItemName', [DimIndex]));
      // Assert(ItemIndex >= 0, 'ItemIndex < 0 in _GetItemName');
      if ItemIndex <= High(DimArray[DimIndex].SetItemsArray) then
        result := DimArray[DimIndex].SetItemsArray[ItemIndex].Name
      else
        result := '';
    end;

    function _IsCheckYear(const TY: integer): boolean;

    var
      TestInterval: integer;

    begin
      TestInterval := iif(gl.WriteResultsEvery = 1, 10, gl.WriteResultsEvery);
      result := (TY = gl.FirstScenarioYear) or (TY = gl.endyear) or ((TY mod TestInterval) = 0);
    end;

    function _GetItemTag(DimIndex, ItemIndex: integer; WhichTag: integer = 1): integer; // by default gets first tag

    begin
      // Assert(DimIndex >= 0, 'DimIndex < 0 in _GetItemTag');
      // Assert(DimIndex <= High(DimArray), Format('DimIndex %d too large in _GetItemTag', [DimIndex]));
      // Assert(ItemIndex >= 0, 'ItemIndex < 0 in _GetItemTag');
      if WhichTag = 0 then
        result := DimArray[DimIndex].SetItemsArray[ItemIndex].LEAPFuelID
      else if WhichTag = 1 then
        result := DimArray[DimIndex].SetItemsArray[ItemIndex].Tag
      else if WhichTag = 2 then
        result := DimArray[DimIndex].SetItemsArray[ItemIndex].Tag2
      else if WhichTag = 3 then
        result := DimArray[DimIndex].SetItemsArray[ItemIndex].Tag3
      else
        result := -1;
    end;

    function _GetDimVal: double;

    var
      l, EffBranchID, PerUnitType, EffectUnitID, DenomUnitID, OutputBranchID, OutputNEMOFuelID, E, DefNumUnitID, cats, CatID, CatIndex, BranchID, RegionID, EffectID, FuelID, LEAPFuelID, TimeSliceID, YearID, ScaleID, numunitid, ExpLoadShapeMethod, FuelOrder, OutFuelID, FuelIndex, ff,
        UseAdditionSize, UnmetReqRule, b, StorageID, CoProdFuelID, ModeID, ModuleID, AuxBranchID, RBranchID, FeedBranchID, OptSupplyTechType, LEAPVariableID, Tag, NodeID, ProcessID, LineID, ShapeType, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID, SubBranchID, fScenarioID,
        fRegionID: integer;

      IsVis, IsOut, LDistribSame, SingleOutput, TrnStackable: boolean;
      TrnUnitID, TrnScaleID, TrnDenomID: integer;
      TrnAxName: string;
      fComment, Exp, DontCare: string;
      hrs, cap, TotFactor, EmissionFactor, UnitFuelCost, UnitFeedCost, NumFactor, DenomFactor, UnitAuxCost, EmisDenomConvfactor, HeatRate, HeatRateConvFactor, AllocVal, EffVal, ConvFactor, AddStock, StartingStorage, CapConvFactor, FixOMCostConvFactor, CostConvFactor, DemandPJ, ExportsPJ,
        TotalAc, UEIGJ, DeviceGW, PRMargin, PLRatio, compareval, CFac: double;
      LoadShape: TFuelLoadShape;
      FuelRec: TFuelRecord;
      OutBranchArray, OutNEMOFuelArray, EffArray, TranNodeArray: TIntegerArray;
      RegionRecord: TRegionRecord;
      EffectUnit, DenomUnitRecord: TUnitRecord;
      ResourceRecord: ResourceFuelDataType;
      CatBranch, BranchRec, EffBranchRec, ModRec, SubBranchRec: TBranchData;
      OutNFRec, NemoFuel: TNEMOFuelRecord;
      Node: TNodeRecord;
      TranLine: TLineRecord;

      procedure _NoteVariableConstraint;
      // Test if Var is a non-default constraint and if so add to constraints table

      var
        VariableRecord: TVariableRecord;
        Exp, Comment: string;
        fScenarioID, fRegionID: integer;

      begin
        if (LEAPVariableID <= 0) and (RegionID <= 0) then
          Exit;
        VariableRecord := GetVariable(LEAPVariableID);
        if (VariableRecord.IsExpression) and (VariableRecord.ConstraintType <> 0) and BranchExists(BranchID) and FastIsBranchVisible(BranchID, RegionID) and datamodule1.IsValidLEAPVar(BranchID, ScenarioID, LEAPVariableID) then
          begin
            Exp := trim(RemoveComment(GetExpression(BranchID, LEAPVariableID, RegionID, ScenarioID, fScenarioID, fRegionID), Comment));
            if not Sametext(Exp, VariableRecord.DefaultCAExpression) then
              begin
                if not ConstraintsTable.Locate('BranchID;RegionID;VariableID', VarArrayOf([BranchID, RegionID, LEAPVariableID]), []) then
                  begin
                    ConstraintsTable.Append;
                    ConstraintsTable.FieldByName('BranchID').AsInteger := BranchID;
                    ConstraintsTable.FieldByName('RegionID').AsInteger := RegionID;
                    ConstraintsTable.FieldByName('VariableID').AsInteger := LEAPVariableID;
                    ConstraintsTable.FieldByName('Remove').AsBoolean := true;
                    ConstraintsTable.Post;
                  end;
              end;
          end;
      end;

    begin
      result := 0;
      LEAPVariableID := VariableID;
      case VariableID of
        InputActivityRatio: // special constructed variable for efficiency [oDimRegionSet, oDimTechnologySet, oDimFuelSet, oDimModeOperationSet, oDimYearSet]
          // InputActivityRatio{r in Region, t in Technology, f in Fuel, m in ModeOfOperation, y in Year}  Units: Ratio', // HelpStr1
          // The input (use) of fuel per unit of activity for each technology.', // HelpStr2
          // 100/efficiency term used in LEAP. 100% for supplies/fuels', // HelpStr3
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            LEAPVariableID := 0;
            Tag := _GetItemTag(1, col); // type of branch
            // Only a branch-backed technology can be tested for visibility.  A supply technology's
            // "BranchID" here is really a synthetic NEMO fuel ID (1, 2, 3 ...) from GetAddNemoFuel,
            // which shares a numeric space with real branch IDs (DemandBranchID = 1,
            // TransformationBranchID = 26 ...).  Testing it therefore asked about an unrelated
            // branch: hiding that branch in a region silently zeroed the activity ratios of
            // whichever NEMO fuel happened to share its ID, removing that fuel's supply there.
            // The same point is already noted in the TotalTechnologyAnnualActivityUpperLimit case:
            // "supply techs are not branches visibility is not appropriate".  CGH 2026-07-22
            if (Tag in [DemandTech, ProcessTech, StorageTech]) and (not FastIsBranchVisible(BranchID, RegionID)) then
              Exit;
            ModeID := _GetItemID(3, d3);
            YearID := _GetItemID(4, d4);

            FuelID := _GetItemID(2, d2);
            NemoFuel := GetNemoFuel(FuelID);
            BranchRec := GetBranch(BranchID);
            if (Tag = DemandTech) and (not NemoFuel.UsefulDemand) then
              begin
                Assert(GetFuel(NemoFuel.LEAPFuelID).ID <> -1, Format('Bad NEMO to LEAP Fuel Mapping in _GetDimVal (%d)', [NemoFuel.LEAPFuelID]));
                if (BranchRec.NEMOInputFuelID = NemoFuel.ID) and GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  begin
                    EffVal := GetResult(BranchID, DMDEfficiencyID, RegionID, ScenarioID, YearID) / 100;
                    if EffVal <> 0 then
                      result := 1 / EffVal;
                  end;
              end
            else if (Tag in [ProcessTech, StorageTech]) and (not NemoFuel.UsefulDemand) then
              begin
                Assert(BranchRec.BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (InputActivityRatio)');
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                LEAPFuelID := NemoFuel.LEAPFuelID;
                if (Tag = StorageTech) then
                  begin
                    Assert(ModRec.BranchType = BTypeModule, Format('Bad branch type for branch %d in WriteDataDims: InputActivityRatio', [BranchID]));
                    IsOut := false;
                    if ModRec.LSimple then
                      begin
                        SetLength(OutNEMOFuelArray, 0);
                        OutputNEMOFuelID := GetBranch(BranchID).NEMOOutputFuelID;
                        IsOut := (OutputNEMOFuelID = FuelID);
                      end
                    else
                      begin
                        OutputNEMOFuelID := -1;
                        OutBranchArray := GetChildIDArray(ModRec.OutputCategoryID);
                        SetLength(OutNEMOFuelArray, Length(OutBranchArray));
                        for b := 0 to High(OutBranchArray) do
                          OutNEMOFuelArray[b] := GetBranch(OutBranchArray[b]).NEMOOutputFuelID;
                        IsOut := InIntegerArray(FuelID, OutNEMOFuelArray);
                      end;
                    if (ModeID = Mode_Storage) and IsOut then
                      begin
                        If ModRec.EfficiencyMethod = efmEfficiency then
                          EffVal := GetResult(BranchID, ProcessEfficiencyID, RegionID, ScenarioID, YearID) / 100
                        else if ModRec.EfficiencyMethod = efmLosses then
                          EffVal := (100 - GetResult(BranchID, ProcessLossesID, RegionID, ScenarioID, YearID)) / 100
                        else if ModRec.EfficiencyMethod = efmHeatRate then
                          begin
                            if CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit) <> 0 then
                              HeatRateConvFactor := CalcData.SameClassConvUnits(ModRec.HRNumUnitID, GigajoulesUnit) * DataScaleFactor(ModRec.HRScale) / CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit)
                            else
                              HeatRateConvFactor := 0;
                            HeatRate := GetResult(BranchID, ProcessHeatRateID, RegionID, ScenarioID, YearID) * HeatRateConvFactor;
                            if HeatRate <> 0 then
                              EffVal := 1 / HeatRate
                            else
                              EffVal := 0;
                          end;
                        if EffVal <> 0 then
                          result := 1 / EffVal
                        else
                          result := 0;
                      end
                    else
                      result := 0;
                  end
                else
                  // processes or unserved
                  begin
                    if (ModeID = Mode_Storage) then
                      result := 0
                    else
                      begin
                        If ModRec.EfficiencyMethod = efmEfficiency then
                          EffVal := GetResult(BranchID, ProcessEfficiencyID, RegionID, ScenarioID, YearID) / 100
                        else if ModRec.EfficiencyMethod = efmLosses then
                          EffVal := (100 - GetResult(BranchID, ProcessLossesID, RegionID, ScenarioID, YearID)) / 100
                        else if ModRec.EfficiencyMethod = efmHeatRate then
                          begin
                            if CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit) <> 0 then
                              HeatRateConvFactor := CalcData.SameClassConvUnits(ModRec.HRNumUnitID, GigajoulesUnit) * DataScaleFactor(ModRec.HRScale) / CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit)
                            else
                              HeatRateConvFactor := 0;
                            HeatRate := GetResult(BranchID, ProcessHeatRateID, RegionID, ScenarioID, YearID) * HeatRateConvFactor;
                            if HeatRate <> 0 then
                              EffVal := 1 / HeatRate
                            else
                              EffVal := 0;
                          end;
                        if EffVal <> 0 then
                          EffVal := 1 / EffVal;
                        for cats := 0 to High(GetBranch(BranchID).ChildID) do
                          begin
                            CatID := GetBranch(BranchID).ChildID[cats];
                            CatIndex := GetBranch(CatID).index;
                            if BranchArray[CatIndex].BranchType = BTypeAuxCategory then
                              begin
                                for l := 0 to High(BranchArray[CatIndex].ChildID) do
                                  begin
                                    AuxBranchID := BranchArray[CatIndex].ChildID[l];
                                    if GetBranch(AuxBranchID).NEMOInputFuelID = FuelID then
                                      begin
                                        FuelRec := GetFuel(LEAPFuelID);
                                        NumFactor := CalcData.SameClassConvUnits(StaticGetExpressionI(AuxBranchID, AuxFuelNumUnitID), GigajoulesUnit);
                                        CalcData.ConvertUnits(StaticGetExpressionI(AuxBranchID, AuxFuelDenomUnitID), GigajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.numunitid, FuelRec.UnitID, 0, true, DenomFactor, FuelID);
                                        result := GetResult(AuxBranchID, AuxFuelUseID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(AuxBranchID, AuxFuelScaleID)) * NumFactor / DenomFactor;
                                        /// divide by EFF if per unit consumed here
                                        break;
                                      end;
                                  end;
                              end
                            else if BranchArray[CatIndex].BranchType = BTypeFeedstockCategory then
                              begin
                                for l := 0 to High(BranchArray[CatIndex].ChildID) do
                                  begin
                                    FeedBranchID := BranchArray[CatIndex].ChildID[l];
                                    if GetBranch(FeedBranchID).NEMOInputFuelID = FuelID then
                                      begin
                                        result := EffVal * GetResult(FeedBranchID, FeedstockShareID, RegionID, ScenarioID, YearID) / 100;
                                        break;
                                      end;
                                  end;
                              end;
                          end;
                      end;
                  end;
              end;
          end;
        NodalDistributionStorageCapacity:
          // NodalDistributionStorageCapacity{n in Node, s in Storage, y in Year} Units: Fraction of overall demand (0 to 1
          begin
            NodeID := _GetItemID(0, row);
            StorageID := _GetItemID(1, col);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('YearID (%d )out of range writing NodalDistributionStorageCapacity', [YearID]));

            Node := GetTransmissionNode(NodeID);
            BranchID := Node.ReqNodeBranchID;
            BranchRec := GetBranch(BranchID);
            Assert(BranchRec.BranchType = BTypeReqDistribution, Format('Branch %d is not ReqDistribution  writing NodalDistributionStorageCapacity)', [BranchID]));
            ModuleID := BranchRec.GrandParentID;
            Assert(GetBranch(ModuleID).BranchType = BTypeModule, Format('Branch %d is not module  writing NodalDistributionStorageCapacity)', [ModuleID]));
            LDistribSame := not StaticGetExpressionB(ModuleID, ProcessNodesDistribDifferID);
            RegionID := Node.RegionID;
            OutputBranchID := Node.OutputBranchID;
            // the output branch that produces the fuel transmitted by the node
            Assert(OutputBranchID <> -1, Format('Output branch not set for Transmisssion node %d:%s writing NodalDistributionStorageCapacity', [Node.ID, Node.Name]));
            OutNFRec := GetNemoFuelFromOutputBranchID(OutputBranchID); // the nemo fuel for the node
            Assert(OutNFRec.ID <> -1, Format('NEMO fuel not properly set for Transmisssion node %d:%s in writing NodalDistributionStorageCapacity', [Node.ID, Node.Name]));
            result := GetResult(BranchID, NodalDistributonShareID, RegionID, ScenarioID, YearID) / 100
          end;

        TransmissionMaxAvailabilityID: // TransmissionAvailabilityFactor{tr in Transmission Line, l in TIMESLICE, y in Year} Units: Fraction (0 to 1)
          begin
            LineID := _GetItemID(0, row);
            TimeSliceID := _GetItemID(1, col);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('YearID (%d ) out of range writing TransmissionMaxAvailabilityID', [YearID]));
            TranLine := GetTransmissionLine(LineID);
            if (TranLine.LineBranchID > 0) and TranLine.Enabled then
              begin
                BranchID := TranLine.LineBranchID;
                RegionID := GetTransmissionNode(TranLine.FromNodeID).RegionID;
                result := GetResult(BranchID, TransmissionMaxAvailabilityID, RegionID, ScenarioID, YearID) / 100;
              end
            else
              result := 0;
          end;
        TransmissionMaxCapAddedID: // TransmissionAnnualMaxCapacityInvestment{tr in Transmission Line, y in Year} Units: MW
          begin
            LineID := _GetItemID(0, row);
            YearID := _GetItemID(1, col);
            Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('YearID (%d) out of range writing TransmissionMaxCapAddedID', [YearID]));
            result := DefaultVal; // MassiveNum = unbounded; unset lines are skipped so NEMO uses its own default
            TranLine := GetTransmissionLine(LineID);
            if (TranLine.LineBranchID > 0) and TranLine.Enabled then
              begin
                BranchID := TranLine.LineBranchID;
                RegionID := GetTransmissionNode(TranLine.FromNodeID).RegionID;
                if FastIsBranchVisible(BranchID, RegionID) then
                  begin
                    Exp := trim(RemoveComment(GetExpression(BranchID, TransmissionMaxCapAddedID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                    if not Sametext(Exp, '@F165') then // @F165 = no maximum
                      begin
                        datamodule1.TRNGetUnitsandStacking(BranchID, TransmissionMaxCapAddedID, TrnAxName, TrnStackable, TrnScaleID, TrnUnitID, TrnDenomID);
                        result := GetResult(BranchID, TransmissionMaxCapAddedID, RegionID, ScenarioID, YearID) * CalcData.SameClassConvUnits(TrnUnitID, MegawattsUnit) * DataScaleFactor(TrnScaleID);
                      end;
                  end;
              end;
          end;
        TransmissionMinCapAddedID: // TransmissionAnnualMinCapacityInvestment{tr in Transmission Line, y in Year} Units: MW
          begin
            LineID := _GetItemID(0, row);
            YearID := _GetItemID(1, col);
            Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('YearID (%d) out of range writing TransmissionMinCapAddedID', [YearID]));
            result := DefaultVal; // 0 = no minimum
            TranLine := GetTransmissionLine(LineID);
            if (TranLine.LineBranchID > 0) and TranLine.Enabled then
              begin
                BranchID := TranLine.LineBranchID;
                RegionID := GetTransmissionNode(TranLine.FromNodeID).RegionID;
                if FastIsBranchVisible(BranchID, RegionID) then
                  begin
                    datamodule1.TRNGetUnitsandStacking(BranchID, TransmissionMinCapAddedID, TrnAxName, TrnStackable, TrnScaleID, TrnUnitID, TrnDenomID);
                    result := GetResult(BranchID, TransmissionMinCapAddedID, RegionID, ScenarioID, YearID) * CalcData.SameClassConvUnits(TrnUnitID, MegawattsUnit) * DataScaleFactor(TrnScaleID);
                    if _IsCheckYear(YearID) then // only check some years to keep things fast
                      begin
                        datamodule1.TRNGetUnitsandStacking(BranchID, TransmissionMaxCapAddedID, TrnAxName, TrnStackable, TrnScaleID, TrnUnitID, TrnDenomID);
                        compareval := GetResult(BranchID, TransmissionMaxCapAddedID, RegionID, ScenarioID, YearID) * CalcData.SameClassConvUnits(TrnUnitID, MegawattsUnit) * DataScaleFactor(TrnScaleID);
                        if result > compareval then
                          RaiseLPError(BranchID, RegionID, ScenarioID, YearID, TransmissionMinCapAddedID, 0, _('Minimum Transmission Capacity Additions constraint exceeds Maximum Transmission Capacity Additions.'), '', true, true);
                      end;
                  end;
              end;
          end;
        NodalDistributionTechnologyCapacity: // NodalDistributionTechnologyCapacity{n in Node, t in Technology, y in Year} Units: Fraction of overall demand (0 to 1
          begin
            NodeID := _GetItemID(0, row);
            ProcessID := _GetItemID(1, col);
            result := 0;
            If GetBranch(ProcessID).BranchType = BTypeProcess then
              begin
                YearID := _GetItemID(2, d2);
                Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('YearID (%d ) out of range writing NodalDistributionTechnologyCapacity', [YearID]));
                Node := GetTransmissionNode(NodeID);
                BranchID := Node.ReqNodeBranchID;
                BranchRec := GetBranch(BranchID);
                Assert(BranchRec.BranchType = BTypeReqDistribution, Format('Branch %d is not ReqDistribution writing NodalDistributionTechnologyCapacity', [BranchID]));
                ModuleID := BranchRec.GrandParentID;
                Assert(GetBranch(ModuleID).BranchType = BTypeModule, Format('Branch %d is not module writing NodalDistributionTechnologyCapacity', [ModuleID]));
                LDistribSame := not StaticGetExpressionB(ModuleID, ProcessNodesDistribDifferID);
                RegionID := Node.RegionID;
                OutputBranchID := Node.OutputBranchID;
                // the output branch that produces the fuel transmitted by the node
                Assert(OutputBranchID <> -1, Format('Output branch not set for Transmisssion node %d:%s writing NodalDistributionTechnologyCapacity', [Node.ID, Node.Name]));
                OutNFRec := GetNemoFuelFromOutputBranchID(OutputBranchID); // the nemo fuel for the node
                Assert(OutNFRec.ID <> -1, Format('NEMO fuel not properly set for Transmisssion node %d:%s writing NodalDistributionTechnologyCapacity', [Node.ID, Node.Name]));
                if LDistribSame then
                  result := GetResult(BranchID, NodalDistributonShareID, RegionID, ScenarioID, YearID) / 100
                else
                  begin
                    // get from the Transmission Share nodes under the processid
                    GetFeedAuxCategoryID(ProcessID, FeedCategoryID, AuxCategoryID, ProcessDistributionCategoryID);
                    if ProcessDistributionCategoryID = -1 then // no distrib branches
                      result := 0
                    else
                      begin
                        TranNodeArray := GetChildIDArray(ProcessDistributionCategoryID);
                        for b := 0 to High(TranNodeArray) do
                          begin
                            BranchID := TranNodeArray[b];
                            Assert(GetBranch(BranchID).BranchType = BTypeProcessDistribution, Format('Branch %d not ProcessDistribution in WriteDataDims(NodalDistributionTechnologyCapacity)', [BranchID]));
                            if (NodeID = GetBranch(BranchID).NodeID) and FastIsBranchVisible(BranchID, RegionID) then
                              begin
                                result := GetResult(BranchID, NodalDistributonShareID, RegionID, ScenarioID, YearID) / 100;
                                break;
                              end;
                          end;
                      end;
                  end;
              end;
          end;

        NodalDistributonShareID: // NodalDistributionDemand{n in Node, f in Fuel, y in Year} Units: Fraction of overall demand (0 to 1)
          begin
            NodeID := _GetItemID(0, row);
            FuelID := _GetItemID(1, col); // This should be a nemo fuel - only save results if its one of the output fuels of the module
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, gl.BaseYear, gl.endyear), Format('YearID (%d ) out of range writing NodalDistributonShareID', [YearID]));
            Node := GetTransmissionNode(NodeID);
            BranchID := Node.ReqNodeBranchID;
            BranchRec := GetBranch(BranchID);
            Assert(BranchRec.BranchType = BTypeReqDistribution, Format('Branch %d is not ReqDistribution writing NodalDistributonShareID', [BranchID]));
            ModuleID := BranchRec.GrandParentID;
            Assert(GetBranch(ModuleID).BranchType = BTypeModule, Format('Branch %d is not module writing NodalDistributonShareID', [ModuleID]));
            // LDistribSame := not StaticGetExpressionB(ModuleID, ProcessNodesDistribDifferID);
            RegionID := Node.RegionID;
            OutputBranchID := Node.OutputBranchID; // the output branch that produces the fuel transmitted by the node
            Assert(OutputBranchID <> -1, Format('Output branch not set for Transmisssion node %d:%s writing NodalDistributonShareID', [Node.ID, Node.Name]));
            OutNFRec := GetNemoFuelFromOutputBranchID(OutputBranchID); // the nemo fuel for the node
            Assert(OutNFRec.ID <> -1, Format('NEMO fuel not properly set for Transmisssion node %d:%s writing NodalDistributonShareID', [Node.ID, Node.Name]));
            if FuelID <> OutNFRec.ID then
              result := 0
            else
              result := GetResult(BranchID, NodalDistributonShareID, RegionID, ScenarioID, YearID) / 100;
          end;

        CapacityToActivityUnit: // CapacityToActivityUnit{t in Technology, r in Region};  Units: PJ/GW-YR', // HelpStr1
          begin
            BranchID := _GetItemID(0, row);
            RegionID := _GetItemID(1, col);
            result := DefaultVal;   //31.536 PJ/GWyr: level of energy production in PJ produced from 1 GW operating for 1 year (1GW * 8760)', // HelpStr3
            // Optimized demand technologies used to get a per-branch value here (the PJ one device
            // produces in a year) so that NEMO's capacity variable was a count of devices.  They now
            // take the default like every other technology and their capacities, capital and fixed
            // costs are written in GW through DemandUnitCapacityGW instead - see that function.
            // CGH 2026-09-03
          end;
        DMDMinShareID, DMDMaxShareID:
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            FuelID := _GetItemID(2, d2);
            YearID := _GetItemID(3, d3);
            result := DefaultVal;
            NemoFuel := GetNemoFuel(FuelID);
            BranchRec := GetBranch(BranchID);
            if (Tag = DemandTech) and (NemoFuel.RootID = BranchRec.ParentID) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                if GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  result := GetResult(BranchID, VariableID, RegionID, ScenarioID, YearID) / 100
              end
            else if (Tag in [ProcessTech]) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                OutBranchArray := GetChildIDArray(ModRec.OutputCategoryID);
                LEAPFuelID := NemoFuel.LEAPFuelID;
                SetLength(OutNEMOFuelArray, Length(OutBranchArray));
                IsOut := false;
                for b := 0 to High(OutBranchArray) do
                  begin
                    OutFuelID := GetBranch(OutBranchArray[b]).FuelID;
                    if OutFuelID = LEAPFuelID then
                      begin
                        IsOut := true;
                        break;
                      end;
                  end;
                if IsOut then
                  begin
                    if VariableID = DMDMinShareID then
                      result := GetResult(BranchID, ProcessMinimumProductionShareID, RegionID, ScenarioID, YearID) / 100
                    else
                      result := GetResult(BranchID, ProcessMaximumProductionShareID, RegionID, ScenarioID, YearID) / 100
                  end;
              end;
          end;

        OutputActivityRatio: // OutputActivityRatio{r in Region, t in Technology, f in Fuel, m in ModeOfOperation, y in Year}
          // Should be 1 for power plants/matched to outputs, 1 for supply technologies and their respective fuels and zero for rest.', // HelpStr3
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            result := 0;
            LEAPVariableID := 0;
            Tag := _GetItemTag(1, col);
            // Supply technologies are not branches - see the note in the InputActivityRatio case
            // above.  CGH 2026-07-22
            if (Tag in [DemandTech, ProcessTech, StorageTech]) and (not FastIsBranchVisible(BranchID, RegionID)) then
              Exit;
            FuelID := _GetItemID(2, d2);
            NemoFuel := GetNemoFuel(FuelID);
            if (Tag = DemandTech) and (NemoFuel.UsefulDemand) then
              begin
                BranchRec := GetBranch(BranchID);
                if (BranchRec.ParentID = NemoFuel.RootID) and GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  result := 1;
              end
            else if (Tag in [ProcessTech, StorageTech]) and (not NemoFuel.UsefulDemand) then
              begin
                LEAPFuelID := NemoFuel.LEAPFuelID;
                FuelRec := GetFuel(LEAPFuelID);
                Assert(FuelRec.ID <> -1, 'Bad fuel LEAPFuelID writing OutputActivityRatio in  _GetDimVal');
                ModeID := _GetItemID(3, d3);
                YearID := _GetItemID(4, d4);
                CoProdFuelID := -1;
                BranchRec := GetBranch(BranchID);
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                Assert(ModRec.BranchType = BTypeModule, Format('Bad branch type for branch %d in WriteDataDims: OutputActivityRatio', [BranchID]));
                OutputBranchID := -1;
                if ModRec.LSimple then
                  begin
                    SetLength(OutNEMOFuelArray, 0);
                    OutputNEMOFuelID := GetBranch(BranchID).NEMOOutputFuelID;
                    SetLength(OutBranchArray, 0);
                  end
                else
                  begin
                    OutputNEMOFuelID := -1;
                    OutBranchArray := GetChildIDArray(ModRec.OutputCategoryID);
                    SetLength(OutNEMOFuelArray, Length(OutBranchArray));
                    for b := 0 to High(OutBranchArray) do
                      begin
                        OutNEMOFuelArray[b] := GetBranch(OutBranchArray[b]).NEMOOutputFuelID;
                        if OutNEMOFuelArray[b] = FuelID then
                          begin
                            OutputBranchID := OutBranchArray[b];
                            break;
                          end;
                      end;
                    if ModRec.LCoProductData then
                      CoProdFuelID := GetBranch(ModuleID).NEMOOutputFuelID;
                  end;
                if (Tag = ProcessTech) then
                  begin
                    if (ModeID <> Mode_Storage) then
                      begin
                        if ModRec.LSimple and (FuelID = OutputNEMOFuelID) then
                          result := 1
                        else if (not ModRec.LSimple) and (InIntegerArray(FuelID, OutNEMOFuelArray)) then
                          begin
                            if Length(OutBranchArray) = 1 then
                              result := 1
                            else
                              // case where multiple fuels exist
                              result := GetResult(OutputBranchID, OutputShareID, RegionID, ScenarioID, YearID) / 100;
                          end
                        else if ModRec.LCoProductData and (FuelID = CoProdFuelID) then
                          begin
                            If ModRec.EfficiencyMethod = efmEfficiency then
                              EffVal := GetResult(BranchID, ProcessEfficiencyID, RegionID, ScenarioID, YearID) / 100
                            else if ModRec.EfficiencyMethod = efmLosses then
                              EffVal := (100 - GetResult(BranchID, ProcessLossesID, RegionID, ScenarioID, YearID)) / 100
                            else if ModRec.EfficiencyMethod = efmHeatRate then
                              begin
                                if CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit) <> 0 then
                                  HeatRateConvFactor := CalcData.SameClassConvUnits(ModRec.HRNumUnitID, GigajoulesUnit) * DataScaleFactor(ModRec.HRScale) / CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit)
                                else
                                  HeatRateConvFactor := 0;
                                HeatRate := GetResult(BranchID, ProcessHeatRateID, RegionID, ScenarioID, YearID) * HeatRateConvFactor;
                                if HeatRate <> 0 then
                                  EffVal := 1 / HeatRate
                                else
                                  EffVal := 1;
                              end;
                            result := (GetResult(BranchID, ProcessCoProductEfficiencyID, RegionID, ScenarioID, YearID) / 100) / EffVal;
                          end;
                      end;
                  end
                else if Tag = StorageTech then
                  begin
                    if (ModeID = Mode_Generation) then
                      begin
                        if ModRec.LSimple and (FuelID = OutputNEMOFuelID) then
                          result := 1
                        else if (not ModRec.LSimple) and (InIntegerArray(FuelID, OutNEMOFuelArray)) then
                          result := 1;
                      end;
                  end;
                SetLength(OutNEMOFuelArray, 0);
                SetLength(OutBranchArray, 0);
              end
            else if Tag = SupplyTech then
              begin
                LEAPFuelID := NemoFuel.LEAPFuelID;
                if (ModeID <> Mode_Storage) and (SetArray[DimID[1]].Items[col].ID = FuelID) then
                  begin
                    if FuelRec.FuelTypeID in SecondaryFuelTypes then
                      begin
                        ResourceRecord := GetResourcebyFuelID(LEAPFuelID);
                        if ResourceRecord.BranchID = -1 then
                          result := 0
                        else
                          begin
                            UnmetReqRule := Trunc(GetResult(ResourceRecord.BranchID, RscUnmetRequirementsID, RegionID, ScenarioID, gl.FirstScenarioYear));
                            result := iif(UnmetReqRule = RQMImports, 1, 0);
                          end;
                      end
                    else
                      result := 1;
                  end;
              end
            else if Tag = UnservedTech then
              begin
                if (ModeID <> Mode_Storage) and GetNemoFuel(FuelID).TRNOutputFuel and IsVis then // switch off in hidden in regionthen
                  result := 1;
              end;
          end;
        YearSplit:
          begin
            TimeSliceID := _GetItemID(0, row);
            YearID := _GetItemID(1, col);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := GetTimeSlice(TimeSliceID).Hours / 8760;
          end;
        ProcessMinChargeID:
          // MinStorageCharge{r in REGION, s in STORAGE, y in YEAR} Fraction
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col, false);
            result := DefaultVal;
            if (BranchID <> ErrID) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                Assert(GetBranch(BranchID).BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (MinStorageCharge)');
                Assert(GetBranch(BranchID).IsStorageProcess, 'Storage process is NOT marked as energy storage in _GetDimVal');
                YearID := _GetItemID(2, d2);
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                StartingStorage := GetResult(BranchID, ProcessStartingChargeID, RegionID, CurrentAccountsID, gl.BaseYear) / 100;
                MinStorage := GetResult(BranchID, ProcessMinChargeID, RegionID, ScenarioID, YearID) / 100;
                result := 0;
                if StartingStorage < MinStorage then
                  datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, ProcessMinChargeID, 0, Format(_('Starting storage (%s%%) is less than minimum storage (%s%%).'), [FloattostrF(100 * StartingStorage, ffNumber, 8, 1), FloattostrF(100 * MinStorage, ffNumber, 8, 1)]), '', true, true)
                else
                  result := MinStorage;
              end;
          end;
        ProcessStartingChargeID: // StorageLevelStart{r in REGION, s in STORAGE}  //This should be energy
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col, false);
            result := DefaultVal;
            if (BranchID <> ErrID) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                Assert(GetBranch(BranchID).BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (StorageLevelStart)');
                Assert(GetBranch(BranchID).IsStorageProcess, 'Storage process is NOT marked as energy storage in _GetDimVal');
                result := GetResult(BranchID, ProcessStartingChargeID, RegionID, CurrentAccountsID, gl.BaseYear) / 100
              end;
          end;
        OperationalLifeStorage:
          begin
            LEAPVariableID := ProcessLifetimeID;
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col, false);
            if (BranchID <> ErrID) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                Assert(GetBranch(BranchID).BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (OperationalLifeStorage)');
                Assert(GetBranch(BranchID).IsStorageProcess, 'Storage process is NOT marked as energy storage in _GetDimVal');
                result := GetResult(BranchID, ProcessLifetimeID, RegionID, CurrentAccountsID, gl.BaseYear)
              end
            else
              result := 0;
          end;
        ProcessFullLoadHoursID: // StorageFullLoadHours{r in REGION, s in STORAGE, y in YEAR}
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col, false);
            if (BranchID <> ErrID) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                Assert(GetBranch(BranchID).BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (StorageFullLoadHours)');
                YearID := _GetItemID(2, d2);;
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                Assert(GetBranch(BranchID).IsStorageProcess, 'Storage process is NOT marked as energy storage in _GetDimVal');
                result := GetResult(BranchID, ProcessFullLoadHoursID, RegionID, ScenarioID, YearID)
              end
            else
              result := 0;
          end;
        TechnologyToStorage, TechnologyFromStorage:
          // TechnologyToStorage{r in REGION, t in TECHNOLOGY, s in STORAGE, m in MODE_OF_OPERATION}  //just do for s to s - not all techs
          begin
            LEAPVariableID := 0;
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            StorageID := _GetItemID(2, d2, false);
            result := 0;
            if StorageID = BranchID then
              begin
                Assert(GetBranch(StorageID).BranchType = BTypeProcess, Format('Bad BranchType (%d )in WriteDataDims (TechnologyToStorage, TechnologyFromStorage)', [GetBranch(StorageID).BranchType]));
                if FastIsBranchVisible(BranchID, RegionID) and FastIsBranchVisible(StorageID, RegionID) then
                  begin
                    ModeID := _GetItemID(3, d3);;
                    if (VariableID = TechnologyFromStorage) and (ModeID = Mode_Generation) then
                      result := 1
                    else if (VariableID = TechnologyToStorage) and (ModeID = Mode_Storage) then
                      result := 1;
                  end;
              end;
          end;
        ProcessAdditionSizeID:
          begin
            // {r in REGION, t in TECHNOLOGY, y in YEAR}; Unit: GW
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            YearID := _GetItemID(2, d2);
            result := DefaultVal;
            if (Tag in [ProcessTech, StorageTech]) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                Assert(GetBranch(BranchID).BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (CapacityOfOneTechnologyUnit)');
                ModuleID := GetBranch(BranchID).GrandParentID;
                ModRec := GetBranch(ModuleID);
                result := 0;
                if (not ModRec.LSimple) and (ModRec.CapacityData) then
                  begin
                    CapConvFactor := CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit) * DataScaleFactor(ModRec.CapacityScale);
                    Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                    UseAdditionSize := Trunc(GetResult(ModRec.BranchID, ModuleUseAdditionSizeMIPID, FirstRegionID, ScenarioID, gl.FirstScenarioYear));
                    if UseAdditionSize <> 0 then
                      result := GetResult(BranchID, ProcessAdditionSizeID, RegionID, ScenarioID, YearID) * CapConvFactor;
                  end;
              end;
          end;
        ProcessMinAdditionID: // TotalAnnualMinCapacityInvestment{r in Region, t in Technology, y in Year} Units: GW
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            if (Tag = DemandTech) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                if GetIsDemandBranchOptimized(GetBranch(BranchID).ParentID, ScenarioID, RegionID) then
                  begin
                    DeviceGW := DemandUnitCapacityGW(BranchID, RegionID, ScenarioID); // devices to GW
                    result := GetResult(BranchID, DMDMinDeviceAdditionsID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDMinDeviceAdditionsScaleID)) * DeviceGW;
                    if _IsCheckYear(YearID) then // only checks some years to keep things fast
                      begin
                        compareval := GetResult(BranchID, DMDMaxDeviceAdditionsID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDMaxDeviceAdditionsScaleID)) * DeviceGW;
                        if result > compareval then
                          datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, DMDMinDeviceAdditionsID, 0, _('Minimum Device Additions constraint exceeds Maximum Device Additions.'), '', true, true);
                      end;
                  end
              end
            else if (Tag in [ProcessTech, StorageTech]) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                ModuleID := GetBranch(BranchID).GrandParentID;
                ModRec := GetBranch(ModuleID);
                CapConvFactor := CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit) * DataScaleFactor(ModRec.CapacityScale);
                result := GetResult(BranchID, ProcessMinAdditionID, RegionID, ScenarioID, YearID) * CapConvFactor;
                if _IsCheckYear(YearID) then // only checks some years to keep things fast
                  begin
                    compareval := GetResult(BranchID, ProcessMaxAdditionID, RegionID, ScenarioID, YearID) * CapConvFactor;
                    if result > compareval then
                      datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, ProcessMinAdditionID, 0, _('Minimum Capacity Additions constraint exceeds Maximum Capacity Additions.'), '', true, true);
                  end;
              end;
          end;
        ProcessMaxCapacityID: // GW (demand devices are converted to GW)
          begin // {r in Region, t in Technology, y in Year} Units: GW
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            result := DefaultVal;
            YearID := _GetItemID(2, d2);;
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            // A branch hidden in this region is already inert here - InputActivityRatio and
            // OutputActivityRatio both default to zero for it - but the default max capacity is
            // unbounded and CapitalCost defaults to zero, which leaves a FREE, UNBOUNDED capacity
            // variable in the LP.  Nothing rewards building it, but nothing penalises it either, so
            // a solver may return any value at a degenerate vertex and NEMO would then report
            // capacity in a region where the user hid the process.  Bound it at zero; that also
            // lets NEMO presolve drop the variable.  Supply technologies are not branches, so
            // visibility does not apply to them.  CGH 2026-07-22
            if not FastIsBranchVisible(BranchID, RegionID) then
              begin
                if (Tag in [DemandTech, ProcessTech, StorageTech]) then
                  result := 0;
              end
            else
              begin
                if (Tag = DemandTech) then
                  begin
                    if GetIsDemandBranchOptimized(GetBranch(BranchID).ParentID, ScenarioID, RegionID) then
                      begin
                        Exp := trim(RemoveComment(GetExpression(BranchID, DMDMaxDevicesID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                        if not Sametext(Exp, '@F165') then
                          result := GetResult(BranchID, DMDMaxDevicesID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDMaxDevicesScaleID)) * DemandUnitCapacityGW(BranchID, RegionID, ScenarioID); // devices to GW
                      end;
                  end
                else
                  begin
                    BranchRec := GetBranch(BranchID);
                    ModuleID := BranchRec.GrandParentID;
                    ModRec := GetBranch(ModuleID);
                    Assert(BranchRec.BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (TotalAnnualMaxCapacity)');
                    if (not ModRec.LSimple) and (ModRec.CapacityData) then
                      begin
                        Exp := trim(RemoveComment(GetExpression(BranchID, ProcessMaxCapacityID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                        if not Sametext(Exp, '@F165') then
                          begin
                            CapConvFactor := CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit) * DataScaleFactor(ModRec.CapacityScale);
                            result := GetResult(BranchID, ProcessMaxCapacityID, RegionID, ScenarioID, YearID) * CapConvFactor;
                          end;
                      end;
                  end;
              end;
          end;
        ProcessMinCapacityID: // GW (demand devices are converted to GW)
          begin // {r in Region, t in Technology, y in Year} Units: GW
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            if (Tag = DemandTech) and IsVis then
              begin
                BranchRec := GetBranch(BranchID);
                if GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  begin
                    DeviceGW := DemandUnitCapacityGW(BranchID, RegionID, ScenarioID); // devices to GW
                    result := GetResult(BranchID, DMDMinDevicesID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDMinDevicesScaleID)) * DeviceGW;
                    if _IsCheckYear(YearID) then // only checks some years to keep things fast
                      begin
                        compareval := GetResult(BranchID, DMDMaxDevicesID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDMaxDevicesScaleID)) * DeviceGW;
                        if result > compareval then
                          datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, DMDMinDevicesID, 0, _('Minimum Devices constraint exceeds Maximum Devices.'), '', true, true);
                      end;
                  end;
              end
            else if IsVis then
              begin
                BranchRec := GetBranch(BranchID);
                Assert(BranchRec.BranchType = BTypeProcess, 'Bad BranchType in WriteDataDims (TotalAnnualMinCapacity)');
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                if (not ModRec.LSimple) and (ModRec.CapacityData) then
                  begin
                    CapConvFactor := CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit) * DataScaleFactor(ModRec.CapacityScale);
                    result := GetResult(BranchID, ProcessMinCapacityID, RegionID, ScenarioID, YearID) * CapConvFactor;
                    if _IsCheckYear(YearID) then // only checks some years to keep things fast
                      begin
                        compareval := GetResult(BranchID, ProcessMaxCapacityID, RegionID, ScenarioID, YearID) * CapConvFactor;
                        if result > compareval then
                          datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, ProcessMinCapacityID, 0, _('Minimum Capacity constraint exceeds Maximum Capacity.'), '', true, true);
                      end;
                  end;
              end;
          end;
        EmissionConstraintID:
          // tonnes of each pollutant
          begin // AnnualEmissionLimit{r in Region, e in Emission, y in Year} Units: Tonnes of Pollutant
            RegionID := _GetItemID(0, row);
            EffectID := _GetItemID(1, col);
            result := DefaultVal;
            if EffectID <> ErrID then
              begin
                YearID := _GetItemID(2, d2);;
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                EffArray := GetChildIDArray(EmissionConstraintBranchID);
                if gl.IncludeEmissionConstraints and (EffectID > 0) then
                  for E := 0 to High(EffArray) do
                    begin
                      if GetEffectIDFromBranchID(EffArray[E]) = EffectID then
                        begin
                          BranchID := EffArray[E];
                          if FastIsBranchVisible(BranchID, RegionID) then
                            begin
                              Exp := trim(RemoveComment(GetExpression(BranchID, EmissionConstraintID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                              if Sametext(Exp, '@F165') then
                                begin
                                  result := DefaultVal;
                                  break;
                                end
                              else
                                begin
                                  result := GetResult(BranchID, EmissionConstraintID, RegionID, ScenarioID, YearID);
                                  ConvFactor := CalcData.SameClassConvUnits(StaticGetExpressionI(BranchID, EmissionConstraintUnitID), TonnesUnit) * DataScaleFactor(StaticGetExpressionI(BranchID, EmissionConstraintScaleID));
                                  result := result * ConvFactor;
                                  break;
                                end;
                            end
                          else
                            begin
                              // Not an error: the effect set is built for the whole area (see
                              // oDimConstraintSet) but a constraint branch can legitimately be
                              // hidden in one region.  No constraint there = no limit, so leave
                              // result at DefaultVal and let WriteDataDims skip the row.
                              break;
                            end;
                        end;
                    end;
              end;
          end;
        AnnualExogenousEmission:
          begin
            // {r in Region, e in Emission, y in Year} Units: Tonnes of Pollutant
            LEAPVariableID := 0;
            RegionID := GetRegion(_GetItemID(0, row)).ID;
            EffectID := GetEffect(_GetItemID(1, col)).ID;
            result := DefaultVal;
            if EffectID <> ErrID then
              begin
                YearID := _GetItemID(2, d2);;
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                Assert(EffectID <> -1, 'Bad EffectID getting val for AnnualExogenousEmission');
                RegionRecord := GetRegion(RegionID);
                result := NonOptimizedEmissions[GetEffect(EffectID).UsedIndex, RegionRecord.UsedIndex, YearID - gl.BaseYear] * CalcData.SameClassConvUnits(KilogrammesUnit, TonnesUnit);
              end;
          end;
        EmissionsPenalty:
          begin
            // {r in Region, e in Emission, y in Year} Units: Million $/Tonne of Pollutant
            RegionID := _GetItemID(0, row);
            EffectID := _GetItemID(1, col);
            result := DefaultVal;
            if EffectID <> ErrID then
              begin
                YearID := _GetItemID(2, d2);;
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                RegionRecord := GetRegion(RegionID);
                if gl.showcosts and gl.ExternalityCosts and NonZeroExternality(RegionRecord.ID, EffectID) then
                  begin
                    EffectUnit := GetUnit(GetEffect(EffectID).UnitID);
                    // RegionRecord.ID, not .Index. GetExternalityCost takes a region ID and looks the region up
                    // by it; handing it the array position asked for a region whose ID happens to equal that
                    // position - another region's externality cost, or no region at all. The guard on the line
                    // above already had it right. Only fires when externality costs are switched on and
                    // non-zero, which is why it stayed hidden. CGH 2026-09-01
                    result := (GetExternalityCost(RegionRecord.ID, ScenarioID, EffectID, YearID) * 1000) / 1E6; // mill $/denom unit
                  end;
              end;
          end;
        AccumulatedAnnualDemand: // use for non time sliced demand and exports - only in ESO mode
          // AccumulatedAnnualDemand{r in Region, f in Fuel, y in Year}  Units: PJ
          begin
            LEAPVariableID := 0;
            RegionID := _GetItemID(0, row);
            FuelID := _GetItemID(1, col);
            NemoFuel := GetNemoFuel(FuelID);
            YearID := _GetItemID(2, d2);;
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := 0;
            if NemoFuel.UsefulDemand then
              begin
                // A useful demand that is not time sliced belongs here rather than in
                // SpecifiedAnnualDemand - NEMO reads one or the other according to the fuel's
                // timesliced flag, so writing it in the wrong one loses the demand entirely.
                // Bug #347. CGH 2026-08-21
                if NemoFuel.TimeSliced then
                  result := 0
                else
                  result := _UsefulDemandPJ(NemoFuel, RegionID, YearID);
              end
            else
              begin
                LEAPFuelID := NemoFuel.LEAPFuelID;
                FuelOrder := NemoFuel.Order;
                if (not OneModule) then // only write requirements on the particular module - not entire demands
                  begin
                    // demands -only first occ of fuel
                    if FuelOrder = 0 then // only write demands for first occurrence of the nemo fuels  - is this right for exports also?
                      begin
                        LoadShape := GetFuelLoadShapeFromFuelID(LEAPFuelID);
                        if LoadShape.LoadShapeMethod = YearlyShapeNone then // only for fuels without loadshapes
                          DemandPJ := ResultsModule.GetOneYearAggResult2(DemandBranchID, ScenarioID, RegionID, DMDFinalEnergyDemandID, FuelDimID, 0, LEAPFuelID, 0, YearID, GigajoulesUnit, PetajoulesUnit)
                        else
                          DemandPJ := 0;
                        ResourceRecord := GetResourcebyFuelID(LEAPFuelID);
                        if ResourceRecord.FuelID <> -1 then
                          begin
                            ExpLoadShapeMethod := GetShapeFromExpression(ResourceRecord.BranchID, RScExportLoadShapeID, RegionID, ScenarioID, ShapeType);
                            if ExpLoadShapeMethod = YearlyShapeNone then
                              ExportsPJ := GetResult(ResourceRecord.BranchID, RscExportsID, RegionID, ScenarioID, YearID) * GetPutConvFactor(ResourceRecord.BranchID, RscExportsID) * gl.GJ2PJ
                            else
                              ExportsPJ := 0;
                          end
                        else
                          ExportsPJ := 0;
                      end
                    else
                      begin
                        DemandPJ := 0;
                        ExportsPJ := 0;
                      end;
                    result := DemandPJ + ExportsPJ;
                  end
                else
                  result := 0;
              end;
          end;
        SpecifiedAnnualDemand:
          // SpecifiedAnnualDemand{r in Region, f in Fuel, y in Year}  Units: PJ
          // The annual requirement for each output fuel
          begin
            LEAPVariableID := 0;
            RegionID := _GetItemID(0, row);
            FuelID := _GetItemID(1, col);
            NemoFuel := GetNemoFuel(FuelID);
            YearID := _GetItemID(2, d2);;
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            if NemoFuel.UsefulDemand then
              begin
                // Only when the fuel is time sliced; otherwise the demand goes to
                // AccumulatedAnnualDemand instead. Bug #347. CGH 2026-08-21
                if NemoFuel.TimeSliced then
                  result := _UsefulDemandPJ(NemoFuel, RegionID, YearID)
                else
                  result := 0;
              end
            else
              begin
                LEAPFuelID := NemoFuel.LEAPFuelID;
                FuelOrder := NemoFuel.Order;
                if OneModule then // only write requirements on the particular module - not entire demands
                  begin
                    if FastIsBranchVisible(TargetModuleID, RegionID) then
                      result := ReadResult(TargetModuleID, RegionID, ScenarioID, YearID, TRNModuleRequirementsID, LEAPFuelID) / 1E6 // from GJ to PJ
                    else
                      result := 0;
                  end
                else // ESO only write this if fuel has a loadshape - otherwise use AccumulatedAnnualDemand which is NOT timesliced
                  begin
                    if FuelOrder = 0 then // only write demands for first occurrence of the nemo fuels  - is this write for exports also?
                      begin
                        LoadShape := GetFuelLoadShapeFromFuelID(LEAPFuelID);
                        if LoadShape.LoadShapeMethod = YearlyShapeNone then
                          DemandPJ := 0
                        else
                          DemandPJ := ResultsModule.GetOneYearAggResult2(DemandBranchID, ScenarioID, RegionID, DMDFinalEnergyDemandID, FuelDimID, 0, LEAPFuelID, 0, YearID, GigajoulesUnit, PetajoulesUnit);
                        ResourceRecord := GetResourcebyFuelID(LEAPFuelID);
                        if ResourceRecord.FuelID <> -1 then
                          begin
                            ExpLoadShapeMethod := GetShapeFromExpression(ResourceRecord.BranchID, RScExportLoadShapeID, RegionID, ScenarioID, ShapeType);
                            if ExpLoadShapeMethod = YearlyShapeNone then
                              ExportsPJ := 0
                            else
                              ExportsPJ := GetResult(ResourceRecord.BranchID, RscExportsID, RegionID, ScenarioID, YearID) * GetPutConvFactor(ResourceRecord.BranchID, RscExportsID) * gl.GJ2PJ;
                          end
                        else
                          // No Resources branch (a non-energy fuel has none): no exports, but the demand
                          // stays, as in AccumulatedAnnualDemand above. This zeroed the demand too, so a
                          // time-sliced non-energy fuel's demand reached NEMO nowhere. CGH 2026-10-18 (bug 440)
                          ExportsPJ := 0;
                      end
                    else
                      begin
                        DemandPJ := 0;
                        ExportsPJ := 0;
                      end;
                    result := DemandPJ + ExportsPJ;
                  end;
              end;
          end;
        SpecifiedDemandProfile: // used in conjunction with SpecifiedAnnualDemand for time-sliced demand and exports
          // SpecifiedDemandProfile{r in Region, f in Fuel, l in Timeslice, y in Year} Units: Fraction', // HelpStr1
          // Indicates the proportion of energy demand required in each time slice. For each year the sum must be equal to 1.', // HelpStr2
          begin
            LEAPVariableID := 0;
            RegionID := _GetItemID(0, row);
            FuelID := _GetItemID(1, col);
            NemoFuel := GetNemoFuel(FuelID);
            LEAPFuelID := NemoFuel.LEAPFuelID;
            TimeSliceID := _GetItemID(2, d2);;
            YearID := _GetItemID(3, d3);;
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            If YearID = gl.BaseYear then // huh?
              YearID := YearID + 1;
            if NemoFuel.UsefulDemand then
              begin
                // The shape spans all time slices and does not depend on TimeSliceID, so reuse the
                // cached shape for this (region,fuel); rebuild only when the year changes. CGH 2026-06-27
                if ShapeCacheYear[row, col] = YearID then
                  LoadShape := ShapeCache[row, col]
                else
                  begin
                    MakeOneLoadShape(NemoFuel.RootID, DMDLoadShapeID, RegionID, ScenarioID, YearID, -1, NemoFuel.Comment, LoadShape);
                    ShapeCache[row, col] := LoadShape;
                    ShapeCacheYear[row, col] := YearID;
                  end;
                if (LoadShape.LoadShapeMethod = YearlyShapeNone) then
                  result := 0
                else
                  result := LoadShape.OneLoadShape[GetTimeSlice(TimeSliceID).index];
              end
            else
              begin
                FuelOrder := NemoFuel.Order;
                FuelIndex := GetFuel(LEAPFuelID).UsedIndex;
                LoadShape := GetFuelLoadShapeFromFuelID(LEAPFuelID);
                if (LoadShape.LoadShapeMethod = YearlyShapeNone) then
                  result := 0
                else
                  result := OptimizationLoadShape[FuelIndex, GetRegion(RegionID).UsedIndex, GetTimeSlice(TimeSliceID).index, YearID - gl.BaseYear];
              end;
          end;
        ReserveMarginTagFuel: // {r in Region, f in Fuel, y in Year} Units: 1=yes, 0=no
          result := 1; // yes for all output fuels
        RETagFuel: // Not used in NEMO v8 or later
          result := 1; // yes for all output fuels
        REMinProductionTarget: // now set for each fuel and at each module
          begin
            RegionID := _GetItemID(0, row);
            NemoFuel := GetNemoFuel(_GetItemID(1, col));
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            if not NemoFuel.UsefulDemand then
              begin
                LEAPFuelID := NemoFuel.LEAPFuelID;
                result := DefaultVal;
                ModuleID := -1; // look for most likely module that produces this nemo fuel
                if not NemoFuel.UsefulDemand then
                  begin
                    Assert(GetBranch(NemoFuel.RootID).BranchType = BTypeModule, 'NEMO root branch is not module in  _GetDimVal');
                    SearchForCapacityModule(NemoFuel.RootID, RegionID, NemoFuel.LEAPFuelID, ModuleID, false);
                    if (ModuleID = -1) then
                      result := DefaultVal
                    else
                      begin
                        result := GetResult(ModuleID, LShpRenewableTargetID, RegionID, ScenarioID, YearID) / 100; // express as a fraction
                      end;
                  end;
              end;
          end;
        AvgPollutionID:
          begin // EmissionActivityRatio {r in Region, t in Technology, e in Emission, m in ModeOfOperation, y in Year}  Units: Tonnes/PJ Output
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            EffectID := _GetItemID(2, d2);
            result := DefaultVal;
            if IsVis and (Tag in [DemandTech, ProcessTech, StorageTech]) then
              begin
                BranchRec := GetBranch(BranchID);
                if EffectID <> ErrID then
                  begin
                    ModeID := _GetItemID(3, d3); // mode not used
                    YearID := _GetItemID(4, d4);
                    Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                    if Tag in [ProcessTech, StorageTech] then
                      begin
                        ModuleID := BranchRec.GrandParentID;
                        ModRec := GetBranch(ModuleID);
                        If ModRec.EfficiencyMethod = efmEfficiency then
                          EffVal := GetResult(BranchID, ProcessEfficiencyID, RegionID, ScenarioID, YearID) / 100
                        else if ModRec.EfficiencyMethod = efmLosses then
                          EffVal := (100 - GetResult(BranchID, ProcessLossesID, RegionID, ScenarioID, YearID)) / 100
                        else if ModRec.EfficiencyMethod = efmHeatRate then
                          begin
                            if CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit) <> 0 then
                              HeatRateConvFactor := CalcData.SameClassConvUnits(ModRec.HRNumUnitID, GigajoulesUnit) * DataScaleFactor(ModRec.HRScale) / CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit)
                            else
                              HeatRateConvFactor := 0;
                            HeatRate := GetResult(BranchID, ProcessHeatRateID, RegionID, ScenarioID, YearID) * HeatRateConvFactor;
                            if HeatRate <> 0 then
                              EffVal := 1 / HeatRate
                            else
                              EffVal := 0;
                          end;
                      end
                    else // DemandTech
                      EffVal := GetResult(BranchID, DMDEfficiencyID, RegionID, ScenarioID, YearID) / 100;
                    If EffVal = 0 then
                      RaiseLPError(BranchID, RegionID, ScenarioID, YearID, AvgPollutionID, 0, _('Cannot specify zero efficiency when using optimization'), '', false, true);
                    TotFactor := 0;
                    if Tag in [DemandTech] then
                      begin
                        LEAPFuelID := BranchRec.FuelID;
                        FuelRec := GetFuel(LEAPFuelID);
                        for E := 0 to High(BranchRec.ChildID) do
                          begin
                            EffBranchID := BranchRec.ChildID[E];
                            EffBranchRec := GetBranch(EffBranchID);
                            if EffBranchRec.EffectID = EffectID then
                              begin
                                PerUnitType := EffBranchRec.EffectPerUnitType;
                                EffectUnitID := EffBranchRec.EffectNumUnitID;
                                DenomUnitID := EffBranchRec.EffectDenomUnitID;
                                if EffectUnitID <= 0 then
                                  datamodule1.RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Invalid numerator unit for emissions factor.'), '', false, true);
                                EffectUnit := GetUnit(EffectUnitID);
                                If not(EffectUnit.UClassID in [ucMass, ucVolume, ucArea]) then
                                  datamodule1.RaiseLPError(AreaBranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, Format(_('Effect numerator has invalid unit: %s'), [EffectUnit.UClassName]),
                                    _('When using optimization, all effect unit numerators must be mass, volume or area units. Check the General: Effects screen to see these units.'), false, true);
                                If EffectUnit.UClassID = ucMass then
                                  DefNumUnitID := TonnesUnit
                                else
                                  DefNumUnitID := GetUnitClass(EffectUnit.UClassID).DefaultUnitID;
                                EmissionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, YearID) * CalcData.SameClassConvUnits(EffectUnitID, DefNumUnitID);
                                if PerUnitType in [perConsumed] then
                                  begin
                                    DenomUnitRecord := GetUnit(DenomUnitID);
                                    if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                                      datamodule1.RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, Format(_('Invalid effect numerator unit: %s.'), [EffectUnit.Name]), _('An energy, mass or volume unit is required.'), false, true);
                                    if (FuelRec.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                                      datamodule1.RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, Format(_('Invalid denominator unit: %s.'), [DenomUnitRecord.Name]), _('An energy unit is required.'), false, false);
                                    CalcData.ConvertUnits(DenomUnitID, PetajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.numunitid, FuelRec.UnitID, 0, true, EmisDenomConvfactor, LEAPFuelID);
                                    if EmisDenomConvfactor = 0 then
                                      EmisDenomConvfactor := 1;
                                    EmissionFactor := EmissionFactor / EmisDenomConvfactor;
                                  end
                                else
                                  datamodule1.RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Demand emission factors must be specified per unit energy consumed when using optimization.'), '', false, true);
                                TotFactor := TotFactor + (EmissionFactor / EffVal);
                              end;
                          end;
                      end
                    else // not demand  [ProcessTech, StorageTech]
                      begin
                        for cats := 0 to High(BranchRec.ChildID) do
                          begin
                            CatID := BranchRec.ChildID[cats];
                            CatBranch := GetBranch(CatID);
                            if CatBranch.BranchType in [BTypeAuxCategory, BTypeFeedstockCategory] then
                              begin
                                for ff := 0 to High(CatBranch.ChildID) do // aux fuels
                                  begin
                                    SubBranchID := CatBranch.ChildID[ff];
                                    SubBranchRec := GetBranch(SubBranchID);
                                    LEAPFuelID := SubBranchRec.FuelID;
                                    if CatBranch.BranchType = BTypeAuxCategory then
                                      AllocVal := GetResult(SubBranchRec.BranchID, AuxFuelUseID, RegionID, ScenarioID, YearID) * DataScaleFactor(SubBranchRec.ScaleID) * CalcData.SameClassConvUnits(SubBranchRec.UnitID, SubBranchRec.DenomUnitID)
                                    else
                                      AllocVal := GetResult(SubBranchRec.BranchID, FeedstockShareID, RegionID, ScenarioID, YearID) / 100;
                                    for E := 0 to High(SubBranchRec.ChildID) do
                                      begin
                                        EffBranchID := SubBranchRec.ChildID[E];
                                        EffBranchRec := GetBranch(EffBranchID);
                                        if EffBranchRec.EffectID = EffectID then
                                          begin
                                            PerUnitType := EffBranchRec.EffectPerUnitType;
                                            EffectUnitID := EffBranchRec.EffectNumUnitID;
                                            DenomUnitID := EffBranchRec.EffectDenomUnitID;
                                            if EffectUnitID <= 0 then
                                              datamodule1.RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Invalid numerator unit for emissions factor.'), '', false, true);
                                            EffectUnit := GetUnit(EffectUnitID);
                                            If not(EffectUnit.UClassID in [ucMass, ucVolume, ucArea]) then
                                              datamodule1.RaiseLPError(AreaBranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, Format(_('Effect numerator has unit: %s'), [EffectUnit.Name]),
                                                _('When using optimization effect numerator units must be mass, volume or area units. Check the General: Effects screen to see these units.'), false, true);
                                            If EffectUnit.UClassID = ucMass then
                                              DefNumUnitID := TonnesUnit
                                            else
                                              DefNumUnitID := GetUnitClass(EffectUnit.UClassID).DefaultUnitID;
                                            EmissionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, YearID) * CalcData.SameClassConvUnits(EffectUnitID, DefNumUnitID);
                                            FuelRec := GetFuel(LEAPFuelID);
                                            if PerUnitType in [perConsumed, perProduced, perLost] then
                                              begin
                                                DenomUnitRecord := GetUnit(DenomUnitID);
                                                if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                                                  datamodule1.RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, Format(_('Effect numerator has unit: %s'), [EffectUnit.Name]), _('An energy, mass, or volume unit is required.'), false, true);
                                                if (FuelRec.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                                                  datamodule1.RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, _('Invalid denominator unit for emissions factor.'), '', false, false);
                                                CalcData.ConvertUnits(DenomUnitID, PetajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.numunitid, FuelRec.UnitID, 0, true, EmisDenomConvfactor, LEAPFuelID);
                                                if EmisDenomConvfactor = 0 then
                                                  EmisDenomConvfactor := 1;
                                                EmissionFactor := EmissionFactor / EmisDenomConvfactor;
                                              end
                                            else if PerUnitType in [perCapacity] then
                                              datamodule1.RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Emissions per unit capacity not allowed in optimization calculations.'), '', false, true);
                                            case PerUnitType of
                                              perProduced: // factor already per unit energy produced (NEMO's basis) - use as-is
                                                TotFactor := TotFactor + (EmissionFactor * AllocVal);
                                              perLost: // per unit energy lost -> convert to per unit produced
                                                TotFactor := TotFactor + (EmissionFactor * AllocVal * (1 - EffVal) / EffVal);
                                            else // perConsumed - divide by efficiency to convert to per unit produced
                                              TotFactor := TotFactor + (EmissionFactor * AllocVal / EffVal);
                                            end;
                                          end;
                                      end;
                                  end;
                              end;
                          end;
                        // #276: emission factors on the module's OUTPUT fuels also apply, per unit
                        // of energy produced, to every technology in the module. Only single-output
                        // modules are supported: NEMO's EmissionActivityRatio is per unit of activity,
                        // which equals the produced output only when the module has one output fuel and
                        // no co-products. Multi-output / co-product modules are skipped with a warning.
                        OutBranchArray := GetChildIDArray(ModRec.OutputCategoryID);
                        SingleOutput := (Length(OutBranchArray) = 1) and (not ModRec.LCoProductData);
                        for b := 0 to High(OutBranchArray) do
                          begin
                            SubBranchID := OutBranchArray[b];
                            if not BranchExists(SubBranchID) then
                              Continue;
                            SubBranchRec := GetBranch(SubBranchID);
                            LEAPFuelID := SubBranchRec.FuelID;
                            for E := 0 to High(SubBranchRec.ChildID) do
                              begin
                                EffBranchID := SubBranchRec.ChildID[E];
                                EffBranchRec := GetBranch(EffBranchID);
                                if EffBranchRec.EffectID = EffectID then
                                  begin
                                    if not SingleOutput then
                                      begin
                                        datamodule1.AddDiagnosticMessage(ModuleID, AvgPollutionID, RegionID, ScenarioID, YearID, TMsgDlgType.mtWarning, Format(_('Emission factors on the output fuels of module "%s" are not passed to optimization: only modules with a single output fuel (no co-products) are supported.'),
                                          [GetBranchName(ModuleID)]));
                                        Continue;
                                      end;
                                    PerUnitType := EffBranchRec.EffectPerUnitType;
                                    EffectUnitID := EffBranchRec.EffectNumUnitID;
                                    DenomUnitID := EffBranchRec.EffectDenomUnitID;
                                    if EffectUnitID <= 0 then
                                      RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Invalid numerator unit for emissions factor.'), '', false, true);
                                    EffectUnit := GetUnit(EffectUnitID);
                                    If not(EffectUnit.UClassID in [ucMass, ucVolume, ucArea]) then
                                      RaiseLPError(AreaBranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDActivityLevelID, 0, Format(_('Effect numerator has unit: %s'), [EffectUnit.Name]),
                                        _('When using optimization effect numerator units must be mass, volume or area units. Check the General: Effects screen to see these units.'), false, true);
                                    If EffectUnit.UClassID = ucMass then
                                      DefNumUnitID := TonnesUnit
                                    else
                                      DefNumUnitID := GetUnitClass(EffectUnit.UClassID).DefaultUnitID;
                                    // An output-fuel factor is inherently per unit of energy produced (NEMO's basis).
                                    if PerUnitType <> perProduced then
                                      RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, _('Output fuel emission factors must be specified per unit energy produced when using optimization.'), '', false, true);
                                    EmissionFactor := GetResult(EffBranchID, AvgPollutionID, RegionID, ScenarioID, YearID) * CalcData.SameClassConvUnits(EffectUnitID, DefNumUnitID);
                                    FuelRec := GetFuel(LEAPFuelID);
                                    DenomUnitRecord := GetUnit(DenomUnitID);
                                    if not(DenomUnitRecord.UClassID in [ucEnergy, ucMass, ucVolume]) then
                                      RaiseLPError(EffBranchID, RegionID, CurrentAccountsID, gl.BaseYear, AvgPollutionID, 0, Format(_('Effect numerator has unit: %s'), [EffectUnit.Name]), _('An energy, mass, or volume unit is required.'), false, true);
                                    if (FuelRec.StateID = EnergyState) and (DenomUnitRecord.UClassID <> ucEnergy) then
                                      RaiseLPError(BranchID, RegionID, CurrentAccountsID, gl.BaseYear, DMDEnergyIntensityID, 0, _('Invalid denominator unit for emissions factor.'), '', false, false);
                                    CalcData.ConvertUnits(DenomUnitID, PetajoulesUnit, FuelRec.EnergyContent, FuelRec.Density, 0, FuelRec.numunitid, FuelRec.UnitID, 0, true, EmisDenomConvfactor, LEAPFuelID);
                                    if EmisDenomConvfactor = 0 then
                                      EmisDenomConvfactor := 1;
                                    EmissionFactor := EmissionFactor / EmisDenomConvfactor;
                                    // per unit energy produced = NEMO's basis: no efficiency or feedstock-share scaling
                                    TotFactor := TotFactor + EmissionFactor;
                                  end;
                              end;
                          end;
                      end;
                    result := TotFactor;
                  end;
              end;
          end;
        RETagTechnology:
          // RETagTechnology{r in Region,t in Technology, y in Year} Units: 0 (not al all)..1 (fully qual)', // HelpStr1
          // Flags technologies that are allowed to contribute to the renewable capacity of the system.', // HelpStr2
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            result := DefaultVal;
            if IsVis and (Tag in [ProcessTech, StorageTech]) then
              begin
                YearID := _GetItemID(2, d2);;
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                if Tag = StorageTech then
                  result := 1 // Need to include storage techs here too - even though they have no fuels so implictly allowed to meet RE targets
                else
                  result := GetResult(BranchID, ProcessRPSQualifiedID, RegionID, ScenarioID, YearID) / 100
              end;
          end;
        TechWithCapacityNeededToMeetPeakTS:
          begin
            result := 1;
            LEAPVariableID := 0;
          end;
        ProcessMaxAdditionID:
          begin // {r in Region, t in Technology, y in Year} Units: GW (demand devices are converted to GW)
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            YearID := _GetItemID(2, d2);;
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            // Hidden in this region: bound new capacity at zero rather than leaving the unbounded
            // default - see the note in the ProcessMaxCapacityID case above.  CGH 2026-07-22
            if (not IsVis) and (Tag in [DemandTech, ProcessTech, StorageTech]) then
              result := 0;
            BranchRec := GetBranch(BranchID);
            if IsVis and (Tag = DemandTech) then
              begin
                if GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  begin
                    Exp := trim(RemoveComment(GetExpression(BranchID, DMDMaxDeviceAdditionsID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                    if not Sametext(Exp, '@F165') then
                      result := GetResult(BranchID, DMDMaxDeviceAdditionsID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDMaxDeviceAdditionsScaleID)) * DemandUnitCapacityGW(BranchID, RegionID, ScenarioID); // devices to GW
                  end;
              end
            else if IsVis and (Tag in [ProcessTech, StorageTech]) then
              begin
                Exp := trim(RemoveComment(GetExpression(BranchID, ProcessMaxAdditionID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                if not Sametext(Exp, '@F165') then
                  begin
                    ModuleID := BranchRec.GrandParentID;
                    ModRec := GetBranch(ModuleID);
                    CapConvFactor := CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit) * DataScaleFactor(ModRec.CapacityScale);
                    result := GetResult(BranchID, ProcessMaxAdditionID, RegionID, ScenarioID, YearID) * CapConvFactor;
                  end;
              end;
          end;
        ProcessCapitalCostID:
          begin { r in Region, t in Technology, y in Year }
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            if (Tag = UnservedTech) then
              result := LargeNum
            else if IsVis and (Tag = DemandTech) then
              begin
                BranchRec := GetBranch(BranchID);
                if GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  begin
                    CalcData.GetDataUnit(BranchID, 0, DMDCapitalCostID, ScaleID, numunitid, DenomUnitID, DontCare);
                    CostConvFactor := CalcData.SameClassConvUnits(numunitid, DollarsUnit) * DataScaleFactor(ScaleID);
                    result := GetResult(BranchID, DMDCapitalCostID, RegionID, ScenarioID, YearID) * CostConvFactor / 1E6 / DemandUnitCapacityGW(BranchID, RegionID, ScenarioID); // mill $/device -> mill $/GW
                  end;
              end
            else if IsVis and (Tag in [ProcessTech, StorageTech]) then
              begin
                BranchRec := GetBranch(BranchID);
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                CostConvFactor := CalcData.SameClassConvUnits(ModRec.CapCostUnit, DollarsUnit) * DataScaleFactor(ModRec.CapCostScale) / CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit);
                result := GetResult(BranchID, VariableID, RegionID, ScenarioID, YearID) * CostConvFactor / 1E6;
              end;
          end;
        ProcessFixedOMCostID: // {r in Region, t in Technology, y in Year} Units: $/GW of Capacity
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            if (Tag = UnservedTech) then
              result := LargeNum
            else if IsVis and (Tag = DemandTech) then
              begin
                BranchRec := GetBranch(BranchID);
                if GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  begin
                    CalcData.GetDataUnit(BranchID, 0, DMDFixedOMCostID, ScaleID, numunitid, DenomUnitID, DontCare);
                    CostConvFactor := CalcData.SameClassConvUnits(numunitid, DollarsUnit) * DataScaleFactor(ScaleID);
                    result := GetResult(BranchID, DMDFixedOMCostID, RegionID, ScenarioID, YearID) * CostConvFactor / 1E6 / DemandUnitCapacityGW(BranchID, RegionID, ScenarioID); // mill $/device-yr -> mill $/GW-yr
                  end;
              end
            else if IsVis and (Tag in [ProcessTech, StorageTech]) then
              begin
                BranchRec := GetBranch(BranchID);
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                FixOMCostConvFactor := CalcData.SameClassConvUnits(ModRec.FixOMCostUnit, DollarsUnit) * DataScaleFactor(ModRec.FixOMCostScale) / CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit);
                result := GetResult(BranchID, VariableID, RegionID, ScenarioID, YearID) * FixOMCostConvFactor / 1E6;;
              end;
          end;
        LShpPlanningReserveMarginID: // {r in Region, f in Fuel, y in Year} Units: Ratio (Installed/Peak)
          begin
            RegionID := _GetItemID(0, row);
            NemoFuel := GetNemoFuel(_GetItemID(1, col));
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            ModuleID := -1; // look for most likely module that produces this nemo fuel
            if (not NemoFuel.UsefulDemand) and (NemoFuel.TimeSliced) then
              begin
                Assert(GetBranch(NemoFuel.RootID).BranchType = BTypeModule, 'NEMO root branch is not module in  _GetDimVal');
                SearchForCapacityModule(NemoFuel.RootID, RegionID, NemoFuel.LEAPFuelID, ModuleID, false);
                if (ModuleID = -1) then
                  result := DefaultVal
                else
                  begin
                    PRMargin := GetResult(ModuleID, LShpPlanningReserveMarginID, RegionID, ScenarioID, YearID) / 100;
                    PLRatio := GetResult(ModuleID, LShpPeakLoadRatioID, RegionID, ScenarioID, YearID) / 100;
                    if not Between(PLRatio, 0.01, 1) then
                      datamodule1.RaiseLPError(ModuleID, RegionID, ScenarioID, YearID, LShpPeakLoadRatioID, 0, Format(_('Peak Load Ratio (%s%%) must be above 0% and less than or equal to 100%.'), [FloattostrF(PLRatio * 100, ffFixed, 15, 2)]), '')
                    else
                      result := 1 + (PRMargin / PLRatio);
                  end;
              end;
          end;
        ProcessLifetimeID:
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            result := DefaultVal;
            if IsVis and (Tag = DemandTech) then
              begin
                BranchRec := GetBranch(BranchID);
                if GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  result := GetResult(BranchID, DMDLifetimeID, RegionID, ScenarioID, gl.FirstScenarioYear)
              end
            else if IsVis and (Tag in [ProcessTech, StorageTech]) then
              result := GetResult(BranchID, ProcessLifetimeID, RegionID, CurrentAccountsID, gl.BaseYear);
          end;
        ProcessCapacityCreditID:
          // ReserveMarginTagTechnology{r in Region, t in Technology, f in fuel, y in Year} Units: fraction
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            result := DefaultVal;
            if (Tag in [ProcessTech, StorageTech]) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                BranchRec := GetBranch(BranchID);
                FuelID := _GetItemID(2, d2);
                YearID := _GetItemID(3, d3);
                Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
                LEAPFuelID := GetNemoFuel(FuelID).LEAPFuelID;
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                Assert(ModRec.BranchType = BTypeModule, Format('Bad branch type for branch %d in WriteDataDims: OutputActivityRatio', [BranchID]));
                OutputNEMOFuelID := -1;
                OutBranchArray := GetChildIDArray(ModRec.OutputCategoryID);
                SetLength(OutNEMOFuelArray, Length(OutBranchArray));
                // check if the fuel is an output of the module
                for b := 0 to High(OutBranchArray) do
                  OutNEMOFuelArray[b] := GetBranch(OutBranchArray[b]).NEMOOutputFuelID;
                if InIntegerArray(FuelID, OutNEMOFuelArray) then
                  result := GetResult(BranchID, ProcessCapacityCreditID, RegionID, ScenarioID, YearID) / 100;
              end;
          end;
        ProcessVariableOMCostID:
          // VariableCost{r in Region, t in Technology, m in ModeOfOperation, y in Year} Units: Million $/PJ (ie $/GJ)', // HelpStr1
          begin
            result := DefaultVal; //0
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            ModeID := _GetItemID(2, d2); // Mode not used in osemosys
            YearID := _GetItemID(3, d3);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            if Tag = UnservedTech then
              result := LargeNum
            else if (Tag = DemandTech) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                BranchRec := GetBranch(BranchID);
                if GetIsDemandBranchOptimized(BranchRec.ParentID, ScenarioID, RegionID) then
                  begin
                    CalcData.GetDataUnit(BranchID, 0, DMDVarOMCostID, ScaleID, numunitid, DenomUnitID, DontCare);
                    CostConvFactor := CalcData.SameClassConvUnits(numunitid, DollarsUnit) * DataScaleFactor(ScaleID) / CalcData.SameClassConvUnits(DenomUnitID, PetajoulesUnit);
                    result := GetResult(BranchID, DMDVarOMCostID, RegionID, ScenarioID, YearID) * CostConvFactor / 1E6;
                  end;
              end
            else if (Tag = ProcessTech) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                BranchRec := GetBranch(BranchID);
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                CostConvFactor := CalcData.SameClassConvUnits(ModRec.VarOMCostUnit, DollarsUnit) * DataScaleFactor(ModRec.VarOMCostScale) / CalcData.SameClassConvUnits(ModRec.VarOMCostDenomUnit, PetajoulesUnit);
                result := GetResult(BranchID, ProcessVariableOMCostID, RegionID, ScenarioID, YearID) * CostConvFactor / 1E6;
                // if doing single mod opt, then add in fuel cost to variable OM cost
                if OneModule then
                  begin
                    GetUnitFeedStockAndAuxCosts(BranchID, RegionID, ScenarioID, YearID, UnitFeedCost, UnitAuxCost); // $/GJ
                    If ModRec.EfficiencyMethod = efmEfficiency then
                      EffVal := GetResult(BranchID, ProcessEfficiencyID, RegionID, ScenarioID, YearID) / 100
                    else if ModRec.EfficiencyMethod = efmLosses then
                      EffVal := (100 - GetResult(BranchID, ProcessLossesID, RegionID, ScenarioID, YearID)) / 100
                    else if ModRec.EfficiencyMethod = efmHeatRate then
                      begin
                        if CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit) <> 0 then
                          HeatRateConvFactor := CalcData.SameClassConvUnits(ModRec.HRNumUnitID, GigajoulesUnit) * DataScaleFactor(ModRec.HRScale) / CalcData.SameClassConvUnits(ModRec.HRDenomUnitID, GigajoulesUnit)
                        else
                          HeatRateConvFactor := 0;
                        HeatRate := GetResult(BranchID, ProcessHeatRateID, RegionID, ScenarioID, YearID) * HeatRateConvFactor;
                        if HeatRate <> 0 then
                          EffVal := 1 / HeatRate
                        else
                          EffVal := 0;
                      end;
                    If EffVal = 0 then
                      datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, AvgPollutionID, 0, _('Cannot specify zero efficiency value in optimization calculations.'), '', false, true);
                    UnitFuelCost := (UnitFeedCost + UnitAuxCost) * CalcData.SameClassConvUnits(PetajoulesUnit, GigajoulesUnit) / 1E6;
                    UnitFuelCost := UnitFuelCost / EffVal;
                    result := result + UnitFuelCost;
                  end;
              end
            else if (Tag = SupplyTech) then
              begin
                if OneModule then
                  result := 0
                  // fuel costs accounted for within process O&m costs in onemodule optimization
                else
                  begin
                    LEAPFuelID := _GetItemTag(1, col, 0); // the LEAP fuel corresponding to this supply tech
                    FuelRec := GetFuel(LEAPFuelID);
                    OptSupplyTechType := _GetItemTag(1, col, 2); // OptStDomesticProdn = 1 or OptStImports = 2;
                    ResourceRecord := GetResourcebyFuelID(LEAPFuelID);
                    RBranchID := ResourceRecord.BranchID;
                    if (RBranchID <> -1) and FastIsBranchVisible(RBranchID, RegionID) then
                      begin
                        if OKtoSaveYearCosts(YearID) then
                          begin
                            if (OptSupplyTechType = OptStDomesticProdn) then
                              begin
                                if (not (FuelRec.FuelTypeID in SecondaryFuelTypes)) then
                                  result := GetResult(RBranchID, RscIndigCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(RBranchID, RscIndigCostID);
                              end
                            else
                              result := GetResult(RBranchID, RscImportCostID, RegionID, ScenarioID, YearID) * GetPutConvFactor(RBranchID, RscImportCostID)
                          end;
                      end;
                  end;
              end;
          end;
        TotalTechnologyAnnualActivityUpperLimit:
          // TotalTechnologyAnnualActivityUpperLimit{r in Region, t in Technolog, y in Year} Units: PJ
          // Maximum production from a technology in a year (annual potential of renewable resources).
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            IsVis := FastIsBranchVisible(BranchID, RegionID);
            YearID := _GetItemID(2, d2);
            result := DefaultVal;
            // Hidden in this region: hold activity at zero rather than leaving the unbounded
            // default - see the note in the ProcessMaxCapacityID case above.  CGH 2026-07-22
            if (not IsVis) and (Tag in [DemandTech, ProcessTech, StorageTech]) then
              result := 0;
            if IsVis and (Tag = ProcessTech) then
              begin
                LEAPVariableID := ProcessMaximumProductionID;
                Exp := trim(RemoveComment(GetExpression(BranchID, LEAPVariableID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                if Sametext(Exp, '@F165') then
                  result := DefaultVal
                else
                  result := GetResult(BranchID, LEAPVariableID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, LEAPVariableID) * gl.GJ2PJ;
              end
            else if (Tag = SupplyTech) and (not OneModule) then // supply techs are not branches: visibility is inappropriate
              begin
                LEAPFuelID := _GetItemTag(1, col, 0);
                // the LEAP fuel corresponding to this supply tech
                OptSupplyTechType := _GetItemTag(1, col, 2); // OptStDomesticProdn = 1 or OptStImports = 2;
                FuelRec := GetFuel(LEAPFuelID);
                ResourceRecord := GetResourcebyFuelID(LEAPFuelID);
                BranchID := ResourceRecord.BranchID;
                result := DefaultVal;
                if BranchID <> -1 then
                  begin
                    if (not (FuelRec.FuelTypeID in SecondaryFuelTypes)) and (not FuelRec.ByLandType) and (OptSupplyTechType = OptStDomesticProdn) then
                      begin
                        LEAPVariableID := RSCMaxProductionID;
                        Exp := trim(RemoveComment(GetExpression(BranchID, LEAPVariableID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                        if not Sametext(Exp, '@F165') then
                          result := GetResult(BranchID, LEAPVariableID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RSCMaxProductionID) * gl.GJ2PJ;
                      end
                    else if (not FuelRec.ByLandType) and (OptSupplyTechType = OptStImports) then
                      begin
                        LEAPVariableID := RSCMaximumImportsID;
                        Exp := trim(RemoveComment(GetExpression(BranchID, LEAPVariableID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                        if not Sametext(Exp, '@F165') then
                          result := GetResult(BranchID, LEAPVariableID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RSCMaximumImportsID) * gl.GJ2PJ;
                      end;
                  end;
              end;
          end;
        TotalTechnologyAnnualActivityLowerLimit:
          // TotalTechnologyAnnualActivityLowerLimit{r in Region, t in Technolog, y in Year} Units: PJ
          // Minimum production from a technology in a year.
          begin
            result := 0;
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            YearID := _GetItemID(2, d2);
            result := DefaultVal;
            if (Tag = ProcessTech) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                Exp := trim(RemoveComment(GetExpression(BranchID, ProcessMinimumProductionID, RegionID, ScenarioID, fScenarioID, fRegionID), fComment));
                if Sametext(Exp, '@F165') then
                  result := DefaultVal
                else
                  begin
                    CFac := GetPutConvFactor(BranchID, ProcessMinimumProductionID) * gl.GJ2PJ;
                    result := GetResult(BranchID, ProcessMinimumProductionID, RegionID, ScenarioID, YearID) * CFac;
                    if _IsCheckYear(YearID) then // only checks some years to keep things fast
                      begin
                        compareval := GetResult(BranchID, ProcessMaximumProductionID, RegionID, ScenarioID, YearID) * CFac;
                        if result > compareval then
                          datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, ProcessMinimumProductionID, 0, _('Minimum Production exceeds Maximum Production.'), '', true, true);
                      end;
                  end;
              end
            else if (Tag = SupplyTech) and (not OneModule) then // supply techs are not branches visisbility is not appropriate
              begin
                LEAPFuelID := _GetItemTag(1, col, 0); // the LEAP fuel corresponding to this supply tech
                OptSupplyTechType := _GetItemTag(1, col, 2); // OptStDomesticProdn = 1 or OptStImports = 2;
                FuelRec := GetFuel(LEAPFuelID);
                ResourceRecord := GetResourcebyFuelID(LEAPFuelID);
                BranchID := ResourceRecord.BranchID;
                result := DefaultVal;
                if BranchID <> -1 then
                  begin
                    if (not (FuelRec.FuelTypeID in SecondaryFuelTypes)) and (not FuelRec.ByLandType) and (OptSupplyTechType = OptStDomesticProdn) then
                      begin
                        CFac := GetPutConvFactor(BranchID, RSCMinProductionID) * gl.GJ2PJ;
                        result := GetResult(BranchID, RSCMinProductionID, RegionID, ScenarioID, YearID) * CFac;
                        if _IsCheckYear(YearID) then // only checks some years to keep things fast
                          begin
                            compareval := GetResult(BranchID, RSCMaxProductionID, RegionID, ScenarioID, YearID) * CFac;
                            if result > compareval then
                              datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, RSCMinProductionID, 0, _('Resource Minimum Production exceeds Resource Maximum Production.'), '', true, true);
                          end;
                      end
                    else if (not FuelRec.ByLandType) and (OptSupplyTechType = OptStImports) then
                      begin
                        CFac := GetPutConvFactor(BranchID, RSCMinimumImportsID) * gl.GJ2PJ;
                        result := GetResult(BranchID, RSCMinimumImportsID, RegionID, ScenarioID, YearID) * CFac;
                        if _IsCheckYear(YearID) then // only checks some years to keep things fast
                          begin
                            compareval := GetResult(BranchID, RSCMaximumImportsID, RegionID, ScenarioID, YearID) * CFac;
                            if result > compareval then
                              datamodule1.RaiseLPError(BranchID, RegionID, ScenarioID, YearID, RSCMinimumImportsID, 0, _('Resource Minimum Imports exceeds Resource Maximum Imports.'), '', true, true);
                          end;
                      end;
                  end;
              end;
          end;
        RscStockID:
          // TotalTechnologyModelPeriodActivityUpperLimit{r in Region, t in Technology} Units: PJ',
          // Maximum output of a technology over whole period  (base year reserves + additions of fosil resources).
          begin
            result := DefaultVal;
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            if (Tag = SupplyTech) then
              begin
                LEAPFuelID := _GetItemTag(1, col, 0); // the LEAP fuel corresponding to this supply tech
                OptSupplyTechType := _GetItemTag(1, col, 2); // OptStDomesticProdn = 1 or OptStImports = 2;
                FuelRec := GetFuel(LEAPFuelID);
                if (FuelRec.FuelTypeID in FossilResourceTypes) and (not FuelRec.ByLandType) and (OptSupplyTechType = OptStDomesticProdn) then
                  begin
                    ResourceRecord := GetResourcebyFuelID(LEAPFuelID);
                    BranchID := ResourceRecord.BranchID;
                    if BranchID = -1 then
                      result := DefaultVal
                    else
                      begin
                        Exp := trim(RemoveComment(GetExpression(BranchID, RscStockID, RegionID, CurrentAccountsID, fScenarioID, fRegionID), fComment));
                        if Sametext(Exp, '@F165') then
                          result := DefaultVal
                        else
                          begin
                            result := GetResult(BranchID, RscStockID, RegionID, CurrentAccountsID, gl.BaseYear) * GetPutConvFactor(BranchID, RscStockID) * gl.GJ2PJ;
                            for YearID := gl.BaseYear + 1 to gl.endyear do
                              begin
                                AddStock := GetResult(BranchID, RscAdditionsID, RegionID, ScenarioID, YearID) * GetPutConvFactor(BranchID, RscAdditionsID);
                                result := result + AddStock;
                              end;
                          end;
                      end;
                  end
                else
                  result := DefaultVal; // no limits on
              end
            else
              result := DefaultVal;
          end;
        ProcessMaxAvailabilityID:
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            result := DefaultVal;
            TimeSliceID := _GetItemID(2, d2);
            YearID := _GetItemID(3, d3);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            gl.CurrentTimeSliceID := TimeSliceID;
            if (Tag in [DemandTech, ProcessTech, StorageTech]) and FastIsBranchVisible(BranchID, RegionID) then
              result := GetResult(BranchID, ProcessMaxAvailabilityID, RegionID, ScenarioID, YearID) / 100;
          end;
        ProcessInterestRateID:
          begin
            // {r in Region, t in Technology, y in Year} Units: fraction
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := DefaultVal;
            if (Tag = DemandTech) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                if GetIsDemandBranchOptimized(GetBranch(BranchID).ParentID, ScenarioID, RegionID) then
                  result := GetResult(BranchID, DMDInterestRateID, RegionID, ScenarioID, YearID) / 100;
              end
            else if (Tag = ProcessTech) and FastIsBranchVisible(BranchID, RegionID) then
              result := GetResult(BranchID, ProcessInterestRateID, RegionID, ScenarioID, YearID) / 100;
          end;
        ProcessMinUtilizationID:
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            TimeSliceID := _GetItemID(2, d2);
            YearID := _GetItemID(3, d3);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            gl.CurrentTimeSliceID := TimeSliceID;
            result := DefaultVal;
            if (Tag in [DemandTech, ProcessTech, StorageTech]) and FastIsBranchVisible(BranchID, RegionID) then
              // #384: write the value as given. NEMO's MinimumUtilization is already a fraction of
              // AVAILABLE capacity, so scaling it by Maximum Availability applied availability twice
              // and made every value smaller than the user asked for - availability 10% with minimum
              // utilization 100% reached NEMO as 0.01 rather than 1. The table header here has always
              // said "Fraction of Available Capacity in the time slice", which is NEMO's definition
              // and what is now written. (It divided by Maximum Availability before 2024.6.0.3, so
              // this value has been wrong in one direction or the other throughout.) The variable's
              // description in the dictionary has been reworded to match. CGH 2026-08-22
              result := GetResult(BranchID, ProcessMinUtilizationID, RegionID, ScenarioID, YearID) / 100;
          end;
        ResidualStorageCapacityEnergy: // region, branch, year
          begin
            LEAPVariableID := 0;
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col, false);
            YearID := _GetItemID(2, d2);;
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := 0;
            if FastIsBranchVisible(BranchID, RegionID) then
              begin
                BranchRec := GetBranch(BranchID);
                Assert(BranchRec.IsStorageProcess, 'Storage process is NOT marked as energy storage in _GetDimVal');
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                CapConvFactor := CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit) * DataScaleFactor(ModRec.CapacityScale);
                hrs := GetResult(BranchID, ProcessFullLoadHoursID, RegionID, ScenarioID, YearID);
                cap := GetResult(BranchID, ProcessExogCapacityID, RegionID, ScenarioID, YearID) * CapConvFactor;
                result := hrs * cap * CalcData.SameClassConvUnits(GigaWattHoursUnit, GigajoulesUnit) / 1E6; // GWhr to GJ to PJ
              end;
          end;
        ProcessExogCapacityID: // {r in Region, t in Technology, y in Year} Units: GW
          begin
            RegionID := _GetItemID(0, row);
            BranchID := _GetItemID(1, col);
            Tag := _GetItemTag(1, col);
            YearID := _GetItemID(2, d2);
            Assert(Between(YearID, minyear, maxyear), 'YearID is not a year');
            result := 0;
            if (Tag = DemandTech) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                if GetIsDemandBranchOptimized(GetBranch(BranchID).ParentID, ScenarioID, RegionID) then
                  result := GetResult(BranchID, DMDExogDevicesID, RegionID, ScenarioID, YearID) * DataScaleFactor(StaticGetExpressionI(BranchID, DMDExogDevicesScaleID)) * DemandUnitCapacityGW(BranchID, RegionID, ScenarioID); // devices to GW
              end
            else if (Tag in [ProcessTech, StorageTech]) and FastIsBranchVisible(BranchID, RegionID) then
              begin
                BranchRec := GetBranch(BranchID);
                ModuleID := BranchRec.GrandParentID;
                ModRec := GetBranch(ModuleID);
                CapConvFactor := CalcData.SameClassConvUnits(ModRec.CapacityUnit, GigawattsUnit) * DataScaleFactor(ModRec.CapacityScale);
                result := GetResult(BranchID, ProcessExogCapacityID, RegionID, ScenarioID, YearID) * CapConvFactor;
              end;
          end;
      else
        Assert(false, Format('Bad variableID (%d) in _GetDimVal', [VariableID]));
      end; // case
      if YearID = gl.FirstScenarioYear then
        _NoteVariableConstraint;
    end; // _getdimval



    procedure _TestCell(const ACol, AFuelIx: integer);
    // Fills CellState for a technology and fuel in the parameters where nearly every combination is
    // empty. Marks a cell empty only where the matching case in _GetDimVal returns the default without
    // reading anything; every other combination is left to _GetDimVal. The first fuel is always
    // evaluated, so _NoteVariableConstraint still sees each technology. CGH 2026-11-04

    var
      TechTag, TechID: integer;
      Fuel: TNEMOFuelRecord;
      Empty: boolean;

    begin
      Empty := false;
      if AFuelIx > 0 then
        begin
          TechTag := _GetItemTag(1, ACol);
          if VariableID = ProcessCapacityCreditID then
            Empty := not (TechTag in [ProcessTech, StorageTech])
          else if TechTag = DemandTech then
            begin
              TechID := _GetItemID(1, ACol);
              Fuel := GetNemoFuel(_GetItemID(2, AFuelIx));
              case VariableID of
                InputActivityRatio:
                  Empty := Fuel.UsefulDemand or (GetBranch(TechID).NEMOInputFuelID <> Fuel.ID);
                OutputActivityRatio:
                  Empty := (not Fuel.UsefulDemand) or (GetBranch(TechID).ParentID <> Fuel.RootID);
                DMDMinShareID, DMDMaxShareID:
                  Empty := GetBranch(TechID).ParentID <> Fuel.RootID;
              end;
            end
          else if (VariableID = DMDMinShareID) or (VariableID = DMDMaxShareID) then
            Empty := TechTag <> ProcessTech;
        end;
      if Empty then
        CellState[ACol, AFuelIx] := 2
      else
        CellState[ACol, AFuelIx] := 1;
    end;

  // procedure WriteDataDims(const VariableID: integer; const ParamName, HelpStr1, HelpStr2, HelpStr3: string; DefaultVal: double; const ShowDefault: boolean; const DimID: TIntegerArray; const UseData: boolean = false; const NDP: integer = 5; DataTag: integer = 0);

  begin
    // MySendDebug(ParamName);
    result := 0;
    NumWritten := 0;
    NumScanned := 0;
    TimeStart := Now;
    ProfT0 := TStopwatch.GetTimestamp;
    ProfTScan := ProfT0;
    ProfTBound := 0;
    ProfTDone := 0;
    ProfDefaultTicks := 0;
    if GNemoProfLines <> nil then
      Inc(GNemoProfBetween, ProfT0 - GNemoProfLast);
    NumDims := Length(DimID);
    SetLength(WriteArray, 0);
    CurWriteLength := 0;
    // ID := 0; // unique ID of record in table
    try
      for i := 0 to High(DimID) do
        begin
          DimArray[i].ID := DimID[i];
          DimArray[i].Item := SetArray[DimID[i]].Name;
          DimArray[i].SetItemsArray := SetArray[DimID[i]].Items;
          DimArray[i].FldStr := DimFieldNameFromSet(DimID[i]);
        end;
      for i := High(DimID) + 1 to 4 do
        begin
          DimArray[i].ID := 0;
          DimArray[i].Item := '';
          DimArray[i].Count := 0;
        end;
      // For SpecifiedDemandProfile the per (region,fuel) load shape spans all time slices and
      // varies only by year, but the scan loops time slice outside region/fuel - so cache the
      // shapes and rebuild only on a year change instead of once per time slice. CGH 2026-06-27
      if VariableID = SpecifiedDemandProfile then
        begin
          SetLength(ShapeCache, Length(DimArray[0].SetItemsArray), Length(DimArray[1].SetItemsArray));
          SetLength(ShapeCacheYear, Length(DimArray[0].SetItemsArray), Length(DimArray[1].SetItemsArray));
          for i := 0 to High(ShapeCacheYear) do
            for j := 0 to High(ShapeCacheYear[i]) do
              ShapeCacheYear[i, j] := -1;
        end;
      SkipEmptyCells := (VariableID = InputActivityRatio) or (VariableID = OutputActivityRatio) or (VariableID = DMDMinShareID) or
        (VariableID = DMDMaxShareID) or (VariableID = ProcessCapacityCreditID);
      if SkipEmptyCells then
        SetLength(CellState, Length(DimArray[1].SetItemsArray), Length(DimArray[2].SetItemsArray));
      try
        TableName := ParamName;
        if ShowDefault then
          begin
            SetTableDefault2(ParamName, DefaultVal);
            ProfDefaultTicks := TStopwatch.GetTimestamp - ProfT0;
          end;
        hd4 := High(DimArray[4].SetItemsArray);
        if hd4 = -1 then
          hd4 := 0;
        hd3 := High(DimArray[3].SetItemsArray);
        if hd3 = -1 then
          hd3 := 0;
        hd2 := High(DimArray[2].SetItemsArray);
        if hd2 = -1 then
          hd2 := 0;
        for d4 := 0 to hd4 do
          for d3 := 0 to hd3 do
            for d2 := 0 to hd2 do
              begin
                for row := 0 to High(DimArray[0].SetItemsArray) do
                  begin
                    SetStr := '';
                    for col := 0 to High(DimArray[1].SetItemsArray) do
                      begin
                        Inc(NumScanned);
                        if SkipEmptyCells then
                          begin
                            if CellState[col, d2] = 0 then
                              _TestCell(col, d2);
                            if CellState[col, d2] = 2 then
                              Continue;
                          end;
                        TheVal := _GetDimVal;
                        if (not SameValue(TheVal, DefaultVal, 1E-12)) then  //was 1E-6 but got complaints internallya s people wan to put in really tiny values - Hmm
                          begin
                            if NumWritten >= CurWriteLength then
                              begin
                                CurWriteLength := CurWriteLength + 50000;
                                SetLength(WriteArray, CurWriteLength);
                              end;
                            for d := 0 to NumDims - 1 do
                              with DimArray[d] do
                                begin
                                  if d = 0 then
                                    WriteArray[NumWritten].KeyFld[0] := _GetItemName(d, row)
                                  else if d = 1 then
                                    WriteArray[NumWritten].KeyFld[1] := _GetItemName(d, col)
                                  else if d = 2 then
                                    WriteArray[NumWritten].KeyFld[2] := _GetItemName(d, d2)
                                  else if d = 3 then
                                    WriteArray[NumWritten].KeyFld[3] := _GetItemName(d, d3)
                                  else if d = 4 then
                                    WriteArray[NumWritten].KeyFld[4] := _GetItemName(d, d4)
                                end;
                            WriteArray[NumWritten].ValFld := TheVal;
                            Inc(NumWritten);
                          end;
                      end;
                  end;
              end;
      finally
        ProfTScan := TStopwatch.GetTimestamp;
        if NumWritten > 0 then
          begin
            HeaderStr := 'id';
            for i := 0 to NumDims - 1 do
              AddComma(HeaderStr, DimArray[i].FldStr, ', ');
            AddComma(HeaderStr, 'val', ', ');
            ValStr := '';
            for i := 0 to NumDims + 1 do
              AddComma(ValStr, Format(':f%d', [i + 1]), ', ');
            NemoQuery := TFDQuery.create(nil);
            try
              NemoQuery.Connection := datamodule1.NEMOConnection;
              NemoQuery.Params.Clear;
              NemoQuery.SQL.Text := Format('INSERT INTO %s (%s) values (%s)', [TableName, HeaderStr, ValStr]);
              NemoQuery.Params[0].DataType := ftInteger;
              for i := 0 to NumDims - 1 do
                NemoQuery.Params[i + 1].DataType := ftString;
              NemoQuery.Params[NumDims + 1].DataType := ftFloat;
              NemoQuery.Params.ArraySize := NumWritten;
              c := 0;

              for i := 0 to NumWritten - 1 do
                // if (not SameValue(WriteArray[i].ValFld, DefaultVal, 1 / 1000000)) then // only write non-default records
                begin
                  NemoQuery.Params[0].AsIntegers[c] := c;
                  for j := 0 to NumDims - 1 do
                    NemoQuery.Params[j + 1].AsStrings[c] := WriteArray[i].KeyFld[j];
                  NemoQuery.Params[NumDims + 1].AsFloats[c] := WriteArray[i].ValFld;
                  Inc(c);
                end;
              if c <> 0 then
                begin
                  NemoQuery.Params.ArraySize := c;
                  ProfTBound := TStopwatch.GetTimestamp;
                  var T0 := GetTickCount64;
                  NemoQuery.Execute(c);
                  Inc(GNemoSQLiteMs, GetTickCount64 - T0);
                  Inc(GNemoSQLiteRows, c);
                  ProfTDone := TStopwatch.GetTimestamp;
                end;
            finally
              NemoQuery.free;
            end;
          end;
        SecondsTaken := (Now - TimeStart) * 24 * 60 * 60;
        result := SecondsTaken;
        if GNemoProfLines <> nil then
          begin
            GNemoProfLast := TStopwatch.GetTimestamp;
            Inc(GNemoProfScanned, NumScanned);
            Inc(GNemoProfScanTicks, ProfTScan - ProfT0 - ProfDefaultTicks);
            if ProfTDone = 0 then
              begin
                ProfTBound := ProfTScan;
                ProfTDone := ProfTScan;
              end;
            GNemoProfLines.Add(Format('  param %-44s scanned %10d  wrote %8d  default %7.1f  scan %9.1f  (%7.2f us/cell)  bind %8.1f  insert %8.1f ms',
              [ParamName, NumScanned, NumWritten, NemoTicksToMs(ProfDefaultTicks), NemoTicksToMs(ProfTScan - ProfT0 - ProfDefaultTicks),
               NemoTicksToMs(ProfTScan - ProfT0 - ProfDefaultTicks) * 1000 / Max(NumScanned, 1),
               NemoTicksToMs(ProfTBound - ProfTScan), NemoTicksToMs(ProfTDone - ProfTBound)]));
          end;
//        TimeTakenStr := FloattostrF(SecondsTaken, ffNumber, 15, 3);
//        RecordsPerSecStr := FloattostrF(NumScanned / SecondsTaken, ffNumber, 15, 1);
//        TimeSum := Format(_('Scanned: %d, Wrote %d recs to %s in %s seconds. (%s scanned/sec)'), [NumScanned, c, TableName, TimeTakenStr, RecordsPerSecStr]);
//        LogMsg(TimeSum);
      end;
    finally
      SetLength(WriteArray, 0);
    end;
  end;

  procedure WriteDataNoDim(const ParamName, HelpStr1, HelpStr2, HelpStr3: string; const DefaultVal: double; const ShowDefault: boolean);

  begin
    if ShowDefault then
      SetTableDefault2(ParamName, DefaultVal);
  end;


// procedure WriteOptimizationData(const Model, Solver, ScenarioID: integer; const OneModule: boolean; const TargetModuleID: integer);

begin
  OverallTimeStart := Now;
  WriteDataDimsTime := 0;
  GNemoSQLiteMs := 0;
  GNemoSQLiteRows := 0;
  FreeAndNil(GNemoProfLines);
  if FileExists(gl.RoamingSettingsPath + '_LEAP_PROFILE_NEMOWRITE') then
    begin
      GNemoProfLines := TStringList.Create;
      GNemoProfLast := TStopwatch.GetTimestamp;
      GNemoProfBetween := 0;
      GNemoProfScanned := 0;
      GNemoProfScanTicks := 0;
      GNemoProfLines.Add(Format('=== %s %s pid %d area "%s" scenario %d (%s) module %d',
        [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), ExtractFileName(ParamStr(0)), GetCurrentProcessId, gl.CurrentArea, ScenarioID, GetScenario(ScenarioID).Name, TargetModuleID]));
    end;
  InitBranches;
  NemoProfMark('InitBranches');
  SolverStr := GetSolverName(Solver);
  ConstraintsTable := TnxTable.create(nil);
  try
    ConstraintsTable.TableName := 'Constraints';
    ConstraintsTable.database := CalcData.nxDatabase;
    ConstraintsTable.EmptyTable;
    ConstraintsTable.Open;
    NemoProfMark('Constraints table');

    PackageStat := HasJuliaPackage('NemoMod', MinPackageVerNEMO, MaxPackageVerNEMO, FoundVer);
    if PackageStat <> 0 then
      WarnJuliaPackage(AreaBranchID, EnergySystemOptimizationID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, PackageStat, 'NEMO', MinPackageVerNEMO, MaxPackageVerNEMO, FoundVer);

    NemoProfMark('Julia package check');
    DicFileName := gl.DictionaryPath + 'NEMO.SQLite';
    TextFileName := gl.CurrentAreaPath + 'NEMO_' + Inttostr(ScenarioID) + '.txt';
    NEMOFileName := gl.CurrentAreaPath + 'NEMO_' + Inttostr(ScenarioID) + '.sqlite';
    // Clears the long-name files AND the 8.3 alias family -- an orphaned WAL
    // that survives into the fresh database is what "database disk image is
    // malformed" means here. Masks and the measured naming rules live with the
    // implementation of PurgeNEMOScenarioFiles.
    PurgeNEMOScenarioFiles(gl.CurrentAreaPath, ScenarioID);
    Assert(fileExists(DicFileName), Format('Template NEMO file: "%s" not found.', [DicFileName]));
    SimpleCopyFile(DicFileName, NEMOFileName);
    Assert(fileExists(NEMOFileName), Format('NEMO file: "%s" not found.', [NEMOFileName]));
    NemoProfMark('Purge old files, copy empty database');
    try
      datamodule1.NEMOConnection.Connected := false;
      datamodule1.NEMOConnection.Params.Values['Database'] := NEMOFileName;
      datamodule1.NEMOConnection.Connected := true;
    Except
      On E: Exception do
        datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, EnergySystemOptimizationID, 0, Format(_('Could not open NEMO Database: "%s".'), [NEMOFileName]), E.Message, false, true);
    end;
    NEMODBVer := _GetNEMODBVersion;
    if NEMODBVer <> RequiredNEMODBVersion then
      datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, EnergySystemOptimizationID, 0, Format(_('Invalid NEMO Database: "%s".'), [NEMOFileName]), Format('Version required: %d. Version found:%d.', [RequiredNEMODBVersion, NEMODBVer]), false, true);
    MyDeleteFile(TextFileName);
    NemoProfMark('Open database, check version');
    SetupVariables;
    NemoProfMark('SetupVariables');
    SetUpSets;
    NemoProfMark('SetUpSets');
    AssignFile(f, TextFileName);
  Retry:
    try
      resp := crrIgnore;
      datamodule1.NEMOConnection.StartTransaction;
      BeginNEMOAggCache; // cache demand aggregate-query rows during the write (results are static here). CGH 2026-06-27
      try
        Rewrite(f);
        Writeln(f, '########################################################################################');
        Writeln(f, '# Scenario readme file for NEMO: the Next Energy Modeling system for Optimization');
        Writeln(f, '# NEMO developed by Jason Veysey (jason.veysey@sei.org)');
        Writeln(f, '# NEMO/LEAP interface developed by Charlie Heaps (leap@sei.org)');
        Writeln(f, '########################################################################################');
        Writeln(f);
        Writeln(f, '# Filename: ' + TextFileName);
        Writeln(f, '# This file was generated by LEAP: the Low Emissions Analysis Platform');
        Writeln(f, Format('# For help with LEAP, visit %s or email %s', [HTTPSLEAPWebSiteURL, LEAPSupportEmail]));
        Writeln(f, '# LEAP version: ' + GetSoftwareVersion);
        Writeln(f, '# LEAP area: "' + gl.CurrentArea + '"');
        Writeln(f, '# LEAP scenario: "' + GetScenario(ScenarioID).Name + '" (ID=' + Inttostr(ScenarioID) + ')');
        if OneModule then
          Writeln(f, '# LEAP module: "' + GetBranchName(TargetModuleID) + '" (ID=' + Inttostr(TargetModuleID) + ')')
        else
          Writeln(f, '# Energy System Optimization.');
        Writeln(f, '# NEMO version: ' + FloattostrF(FoundVer, ffFixed, 15, 3));
        Writeln(f, '# NEMO database: ' + NEMOFileName);
        Writeln(f, '# Installed Julia Packages: ' + GetJuliaPackagesSummary);
        Writeln(f, '# Solver: ' + SolverStr);
        Writeln(f);
        Writeln(f);
        NemoProfMark('Start transaction, header');
        SummarizeSet(oDimYearSet, 'x');
        SummarizeSet(oDimRegionSet, 'x');
        SummarizeSet(oDimModeOperationSet, 'x');
        SummarizeSet(oDimTimeSliceSet, 'x');
        SummarizeSet(oDimEmissionSet, 'x');
        SummarizeSet(oDimFuelSet, 'x');
        SummarizeSet(oDimStorageSet, 'x');
        SummarizeSet(oDimTechnologySet, 'x');
        NemoProfMark('SummarizeSet (8 sets)');
        WriteDataNoDim('DiscountRate', 'DiscountRate{t in TECHNOLOGY, r in REGION};', 'Discounts capital costs.', '', gl.Discountrate / 100, true);
        SaveNEMOTimeSliceGroups;
        NemoProfMark('Discount rate, time slice groups');
        if gl.NetworkFlows then
          begin
            CheckTransmissionConnections;
            SaveNEMOTransmissionNodes;
            SaveNEMOTransmissionLines;
            SaveNEMOTransmissionModelingEnabled;
            NemoProfMark('Transmission set-up');
          end;

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(YearSplit, 'YearSplit', 'YearSplit{l in TimeSlice, y in Year}  Units: Fraction of 8760 hours', 'The fraction of the year in each time slice.',
          'In LEAP the slices are the same in all years so year param is ignored.  Calculated as hours in slice/8760', 0, false, [oDimTimeSliceSet, oDimYearSet], false, 9);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(CapacityToActivityUnit, 'CapacityToActivityUnit', // ParamName
          'CapacityToActivityUnit{t in Technology, r in Region};  Units: PJ/GW-YR', // HelpStr1
          'All energy data written from LEAP are in PJ.  All power data are in GW', // HelpStr2
          'By default 31.536: level of energy production in PJ produced from 1 GW operating for 1 year (1GW * 8760)', // HelpStr3
          31.536, // The Default value
          true, // showDefault
          [oDimProcessSet, oDimRegionSet]);

        // #352: the calls below pass showDefault false. The two arguments do different jobs and only
        // one of them was ever wanted here. DefaultVal decides which ROWS are written - a value equal
        // to it is skipped, which is what keeps these tables small - and it is unchanged. showDefault
        // decides whether the value is also registered in NEMO's DefaultParams table, and NEMO already
        // supplies these defaults itself, so declaring them again is redundant work for the solver.
        // The list is from NEMO's developer (bug 352). CapitalCost is deliberately NOT in it: he asked
        // for its default of 0 to be kept, so its call still passes true. CGH 2026-08-19
        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(AccumulatedAnnualDemand, 'AccumulatedAnnualDemand', // ParamName
          'AccumulatedAnnualDemand{r in Region, f in Fuel, y in Year}  Units: PJ', // HelpStr1
          'The annual requirement for each fuel that is NOT time sliced.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimFuelSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(SpecifiedAnnualDemand, 'SpecifiedAnnualDemand', // ParamName
          'SpecifiedAnnualDemand{r in Region, f in Fuel, y in Year}  Units: PJ', // HelpStr1
          'The annual requirement for each fuel for demands that ARE time-sliced - used with SpecifiedDemandProfile.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimFuelSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(SpecifiedDemandProfile, 'SpecifiedDemandProfile', // ParamName
          'SpecifiedDemandProfile{r in Region, f in Fuel, l in Timeslice, y in Year} Units: Fraction', // HelpStr1
          'Indicates the proportion of energy demand required in each time slice. For each year the sum must be equal to 1.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          true, // showDefault
          [oDimRegionSet, oDimFuelSet, oDimTimeSliceSet, oDimYearSet], false, 8);

        if Model = optOSEMOSYS then
          WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TechWithCapacityNeededToMeetPeakTS, 'TechWithCapacityNeededToMeetPeakTS', // ParamName
            'TechWithCapacityNeededToMeetPeakTS{r in Region, t in Technology}  Units: 1=yes, 0=no', // HelpStr1
            'Flags the technologies that can be used to meet the peak demand for the fuel they produce.', // HelpStr2
            'Set to one only for processes - zero for supplies etc.', // HelpStr3
            0, // The Default value
            true, // showDefault
            [oDimRegionSet, oDimProcessSet]); // The Dimensions}

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(OutputActivityRatio, 'OutputActivityRatio', // ParamName
          'OutputActivityRatio{r in Region, t in Technology, f in Fuel, m in ModeOfOperation, y in Year}  Units: Ratio', // HelpStr1
          'Ratio of output to activity.', // HelpStr2
          'Should be 1 for power plants/matched to outputs, 1 for supply technologies and their respective fuels and zero for rest.', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimTechnologySet, oDimFuelSet, oDimModeOperationSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(DMDMinShareID, 'MinShareProduction', // ParamName
          'MinShareProduction{r in Region, t in Technology, f in Fuel, y in Year}  Units: Fraction (0..1)', // HelpStr1
          'Minimum fraction of production (excluding production from storage) that must be delivered by the indicated technology', // HelpStr2
          '.', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimProcessAndUnservedSet, oDimFuelSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(DMDMaxShareID, 'MaxShareProduction', // ParamName
          'MaxShareProduction{r in Region, t in Technology, f in Fuel, y in Year}  Units: Fraction (0..1)', // HelpStr1
          'Maximum fraction of production (excluding production from storage) that must be delivered by the indicated technology', // HelpStr2
          '.', // HelpStr3
          1, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimProcessAndUnservedSet, oDimFuelSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessCapitalCostID, 'CapitalCost', // ParamName
          'CapitalCost{r in Region, t in Technology, y in Year} Units: Million $/GW (ie $/KW) of Capacity', // HelpStr1
          'Total capital cost (including interest paid during construction) per unit of capacity for new capacity additions', // HelpStr3
          '', 0, // The Default value
          true, // showDefault ose
          [oDimRegionSet, oDimProcessAndUnservedSet, oDimYearSet], true);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessVariableOMCostID, 'VariableCost', // ParamName
          'VariableCost{r in Region, t in Technology, m in ModeOfOperation, y in Year} Units: Million $/PJ', // HelpStr1
          'Cost per unit of activity of the technology', // HelpStr2
          'This variable records both the nonfuel O&M costs of processes and fuel costs of each fuel supplied to those processes.', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimTechnologySet, oDimModeOperationSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessFixedOMCostID, 'FixedCost', // ParamName
          'FixedCost{r in Region, t in Technology, y in Year} Units: $/GW of Capacity', // HelpStr1
          'The annual cost per unit of capacity of a technology.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimProcessAndUnservedSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(InputActivityRatio, 'InputActivityRatio', // Efficiency - special constructed variable only for optimization
          'InputActivityRatio{r in Region, t in Technology, f in Fuel, m in ModeOfOperation, y in Year}  Units: Ratio', // HelpStr1
          'The input (use) of fuel per unit of activity for each technology.', // HelpStr2
          '100/efficiency term used in LEAP. 100% for supplies/fuels', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimProcessSet, oDimFuelSet, oDimModeOperationSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessMaxAvailabilityID, 'AvailabilityFactor', // ParamName  changed in nemo 2.0
          'AvailabilityFactor{r in Region, t in Technology, l in TIMESLICE, y in Year} Units: Fraction of Hours in Timeslice', // HelpStr1
          'Indicates the maximum time technology may run in a given time slice.', // HelpStr2
          'Default value is 1 (otherwise supply technologies are effectively not available).', // HelpStr3
          1, // The Default value
          true, // showDefault
          [oDimRegionSet, oDimProcessAndUnservedSet, oDimTimeSliceSet, oDimYearSet]);

        if gl.NEMOver > 1.599 then
          begin
            WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessMinUtilizationID, 'MinimumUtilization', 'MinimumUtilization{r in Region, t in Technology, l in TIMESLICE, y in Year} Units: Fraction of Available Capacity in the time slice',
              // HelpStr1
              'Indicates the minimum time technology is required to run in a given time slice.', // HelpStr2
              '', // HelpStr3
              0, // The Default value
              false, // showDefault - #352
              [oDimRegionSet, oDimProcessAndUnservedSet, oDimTimeSliceSet, oDimYearSet]);
            WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessInterestRateID, 'InterestRateTechnology', 'InterestRateTechnology{r in Region, t in Technology, y in Year} Units: Decimal', // HelpStr1
              'Process-specific interest rate paid on capital costs.', // HelpStr2
              '', // HelpStr3
              gl.Discountrate / 100, // The Default value
              true, // showDefault
              [oDimRegionSet, oDimProcessAndUnservedSet, oDimYearSet]);

            if gl.NetworkFlows then
              begin
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(NodalDistributonShareID, 'NodalDistributionDemand', 'NodalDistributionDemand{n in Node, f in Fuel, y in Year} Units: Fraction of overall demand (0 to 1)', // HelpStr1
                  '', // HelpStr2
                  '', // HelpStr3
                  0, // The Default value
                  false, // showDefault - #352
                  [oDimNodeSet, oDimFuelSet, oDimYearSet], false, 5, 0); // Tag=1=NodalDistributionDemand

                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(NodalDistributionStorageCapacity, 'NodalDistributionStorageCapacity', 'NodalDistributionStorageCapacity{n in Node, s in Storage, y in Year} Units: Fraction of overall demand (0 to 1)', // All zeros for now
                  '', // HelpStr2
                  '', // HelpStr3
                  0, // The Default value
                  false, // showDefault - #352
                  [oDimNodeSet, oDimStorageSet, oDimYearSet], false, 5, 0); // Tag=2=NodalDistributionStorageCapacity

                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(NodalDistributionTechnologyCapacity, 'NodalDistributionTechnologyCapacity', 'NodalDistributionTechnologyCapacity{n in Node, t in Technology, y in Year} Units: Fraction of overall demand (0 to 1)', // All zeros for now
                  '', // HelpStr2
                  '', // HelpStr3
                  0, // The Default value
                  false, // showDefault - #352
                  [oDimNodeSet, oDimProcessSet, oDimYearSet], false, 5, 0); // Tag=3=NodalDistributionTechnologyCapacity

                // #233: the WriteDataDims call above only nodalizes BTypeProcess technologies; add the
                // nodal distribution for supply/resource (domestic-production & import) technologies.
                // Must follow it so the NodalDistributionTechnologyCapacity id sequence continues cleanly.
                SaveNEMONodalSupplyDistribution;

                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TransmissionMaxAvailabilityID, 'TransmissionAvailabilityFactor', 'TransmissionAvailabilityFactor{tr in Transmission Line, l in TIMESLICE, y in Year} Units: Fraction (0 to 1)', // All zeros for now
                  '', // HelpStr2
                  '', // HelpStr3
                  1, // The Default value
                  true, // showDefault
                  [oDimLineSet, oDimTimeSliceSet, oDimYearSet], false, 5, 0);

                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TransmissionMaxCapAddedID, 'TransmissionAnnualMaxCapacityInvestment', 'TransmissionAnnualMaxCapacityInvestment{tr in Transmission Line, y in Year} Units: MW', // HelpStr1
                  'Maximum endogenous capacity added to a candidate transmission line in any year. Applies only to candidate lines (no exogenous construction year).', // HelpStr2
                  '', // HelpStr3
                  MassiveNum, // The Default value (unbounded - no default written to NEMO)
                  (Model <> optNEMO), // showDefault
                  [oDimLineSet, oDimYearSet]);

                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TransmissionMinCapAddedID, 'TransmissionAnnualMinCapacityInvestment', 'TransmissionAnnualMinCapacityInvestment{tr in Transmission Line, y in Year} Units: MW', // HelpStr1
                  'Minimum endogenous capacity added to a candidate transmission line in any year. Applies only to candidate lines (no exogenous construction year).', // HelpStr2
                  '', // HelpStr3
                  0, // The Default value
                  (Model <> optNEMO), // showDefault
                  [oDimLineSet, oDimYearSet]);

                WriteDataNoDim('TransmissionCapacityToActivityUnit', // ParamName
                  'Multiplier to convert 1 megawatt-year to region energy unit - always PJ when written from LEAP(1 MW-yr=0.031536 PJ)', '', // HelpStr2
                  '', // HelpStr3
                  0.031536, // The Default value
                  true); // ShowDefault
              end;

            if Length(SetArray[oDimStorageSet].Items) > 0 then
              begin
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TechnologyToStorage, 'TechnologyToStorage', 'TechnologyToStorage{r in REGION, t in TECHNOLOGY, s in STORAGE, m in MODE_OF_OPERATION}', 'Links technologies to storage technologies.', '', 0,
                  // The Default value
                  false, [oDimRegionSet, oDimStorageTechSet, oDimStorageSet, oDimModeOperationSet]); // #352
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TechnologyFromStorage, 'TechnologyFromStorage', 'TechnologyToStorage{r in REGION, t in TECHNOLOGY, s in STORAGE, m in MODE_OF_OPERATION}', 'Links technologies to storage technologies.', '', 0, // The Default value
                  false, [oDimRegionSet, oDimStorageTechSet, oDimStorageSet, oDimModeOperationSet]); // #352
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessMinChargeID, 'MinStorageCharge', 'MinStorageCharge{r in REGION, s in STORAGE, y in YEAR}', 'Minimum allowed charged as fraction of full charge (0..1).', '', 0,
                  // The Default value
                  false, [oDimRegionSet, oDimStorageSet, oDimYearSet]); // #352
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessStartingChargeID, 'StorageLevelStart', 'StorageLevelStart{r in REGION, s in STORAGE}', 'Starting charge at beginning of modeling period energy units.', '', 0, // The Default value
                  false, [oDimRegionSet, oDimStorageSet]); // #352
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(OperationalLifeStorage, 'OperationalLifeStorage', 'OperationalLifeStorage{r in REGION, s in STORAGE}', 'Operational life in years of storage technologies.', '', 30, // The Default value
                  true, [oDimRegionSet, oDimStorageSet]);
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessFullLoadHoursID, 'StorageFullLoadHours', 'StorageFullLoadHours{r in REGION, s in STORAGE, y in YEAR}', 'Storage at full load in hours.', '', 0,
                  // The Default value
                  false, [oDimRegionSet, oDimStorageSet, oDimYearSet]); // #352
                WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ResidualStorageCapacityEnergy, 'ResidualStorageCapacity', 'ResidualStorageCapacity{s in STORAGE, y in YEAR, r in REGION}', 'Storage of exogenously specified capacity (storage type plants only).', '', 0,
                  // The Default value
                  false, [oDimRegionSet, oDimStorageSet, oDimYearSet]); // #352
              end;
          end;

        WriteDataNoDim('AvailabilityFactor', // ParamName
          'AvailabilityFactor{r in Region, t in Technology, y in Year} Units: Fraction of Hours', // HelpStr1
          'Maximum time technology may run for the whole year. Often used to simulate planned outages. NEMO will choose when to run or not run.', // HelpStr2
          'Set to 1 by LEAP (not used yet)', // HelpStr3
          1, true);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessExogCapacityID, 'ResidualCapacity', // ParamName
          'ResidualCapacity{r in Region, t in Technology, y in Year} Units: GW', // HelpStr1
          'The capacity left over from periods prior to the modeling period.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimProcessSet, oDimYearSet]); // The Dimensions

        if (Length(SetArray[oDimEmissionSet].Items) > 0) then
          begin
            WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(AvgPollutionID, 'EmissionActivityRatio', // ParamName
              'EmissionActivityRatio{r in Region, t in Technology, e in Emission, m in ModeOfOperation, y in Year}  Units: Tonnes/PJ Output', // HelpStr1
              'Emissions factor per unit of activity.', // HelpStr2
              '', // HelpStr3
              0, // The Default value
              false, // showDefault - #352
              [oDimRegionSet, oDimProcessSet, oDimEmissionSet, oDimModeOperationSet, oDimYearSet]);

            WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(AnnualExogenousEmission, 'AnnualExogenousEmission', // ParamName
              'param AnnualExogenousEmission{r in Region, e in Emission, y in Year} Units: Tonnes of Pollutant', // HelpStr1
              'Specify all emissions here that WONT be optimized in OSeMOSYS', // HelpStr2
              'In other words demand, non energy sector and non generation emissions.', // HelpStr3
              0, // The Default value
              (Model <> optNEMO), // showDefault
              [oDimRegionSet, oDimEmissionSet, oDimYearSet]);

            WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(EmissionConstraintID, 'AnnualEmissionLimit', // ParamName
              'param AnnualEmissionLimit{r in Region, e in Emission, y in Year} Units: Tonnes of Pollutant', // HelpStr1
              'The annual maximum level for each pollutant', // HelpStr2
              '', // HelpStr3
              MassiveNum, // The Default value
              (Model <> optNEMO), // no default
              [oDimRegionSet, oDimConstraintSet, oDimYearSet]);

            WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(EmissionsPenalty, 'EmissionsPenalty', // ParamName
              'EmissionsPenalty{r in Region, e in Emission, y in Year} Units: Million $/Tonne of Pollutant', // HelpStr1
              'Externality cost per unit of emission', // HelpStr2
              '', // HelpStr3
              0, // The Default value
              false, // showDefault - #352
              [oDimRegionSet, oDimExternalitySet, oDimYearSet], false, 6);
          end;

        if Model = optOSEMOSYS then // no longer used in NEMO
          WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ReserveMarginTagFuel, 'ReserveMarginTagFuel', // ParamName
            'ReserveMarginTagFuel{r in Region, f in Fuel, y in Year} Units: 1=yes, 0=no', // HelpStr1
            'Indicates if the output fuel has a reserve margin associated with it', // HelpStr2
            'Set to 1 for main outputfuel of LEAP module..', // HelpStr3
            0, // The Default value
            true, // showDefault
            [oDimRegionSet, oDimOutputFuelSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(LShpPlanningReserveMarginID, 'ReserveMargin', // ParamName  //v10 adds fuel
          'ReserveMargin{r in Region, f in Fuel, y in Year} Units: Ratio (Installed/Peak)', // HelpStr1
          'The reserve (installed) capacity required relative to the peak demand for the specified fuel.', // HelpStr2
          '', // HelpStr3
          1, // The Default value  //cgh
          false, // showDefault
          [oDimRegionSet, oDimOutputFuelSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessCapacityCreditID, 'ReserveMarginTagTechnology', // ParamName
          'ReserveMarginTagTechnology{r in Region, t in Technology, f in fuel, y in Year} Units: fraction', // HelpStr1
          'Amount the technology contributes to the reserve margin 1=100%  0.2=20%. Unserved set to 1', // HelpStr2
          'This is equivalent to the CapacityCredit variable in LEAP.  A fossil plant is normally = 1.0', // HelpStr3
          0, // The Default value
          false, // showDefault
          [oDimRegionSet, oDimProcessAndUnservedSet, oDimOutputFuelSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessLifetimeID, 'OperationalLife', // ParamName
          'param OperationalLife{r in Region, t in Technology};  Units: years', // HelpStr1
          'Operational lifespan of a process in years.', // HelpStr2
          '', // HelpStr3
          1, // The Default value years
          true, // showDefault
          [oDimRegionSet, oDimProcessSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessMaxCapacityID, 'TotalAnnualMaxCapacity', 'TotalAnnualMaxCapacity{r in Region, t in Technology, y in Year} Units: GW', 'Maximum total (residual and new) capacity each year.', '', MassiveNum, (Model <> optNEMO),
          // no default in nemo, yes in osemosys
          [oDimRegionSet, oDimProcessSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessMaxAdditionID, 'TotalAnnualMaxCapacityInvestment', // ParamName
          'TotalAnnualMaxCapacityInvestment{r in Region, t in Technology, y in Year} Units: GW', // HelpStr1
          'Maximum new capacity in any particular year.  Use this to limit the amount that can be built in any particular year.', // HelpStr2
          '', // HelpStr3
          MassiveNum, // The Default value
          (Model <> optNEMO), // no default
          [oDimRegionSet, oDimProcessSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessMinCapacityID, 'TotalAnnualMinCapacity', 'TotalAnnualMinCapacity{r in Region, t in Technology, y in Year} Units: GW', 'Minimum total (residual and new) capacity each year.', '', 0, (Model <> optNEMO), // no default
          [oDimRegionSet, oDimProcessSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessMinAdditionID, 'TotalAnnualMinCapacityInvestment', // ParamName
          'TotalAnnualMinCapacityInvestment{r in Region, t in Technology, y in Year} Units: GW', // HelpStr1
          'Minimum new capacity in any particular year.  Use this to force some capacity to be built in a particular year.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          (Model <> optNEMO), [oDimRegionSet, oDimProcessSet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(ProcessAdditionSizeID, 'CapacityOfOneTechnologyUnit', // ParamName
          'CapacityOfOneTechnologyUnit{r in REGION, t in TECHNOLOGY, y in YEAR}; Unit: GW', // HelpStr1
          'Defines the minimum size of one capacity addition. If set to zero, no mixed integer linear programming (MILP) is used and computational time will decrease.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          false, [oDimRegionSet, oDimProcessSet, oDimYearSet]); // #352

        if OneModule then
          WriteDataNoDim('TotalTechnologyAnnualActivityLowerLimit', // ParamName
            'TotalTechnologyAnnualActivityLowerLimit{r in Region, t in Technology, y in Year} Units: PJ', // HelpStr1
            'Minimum activity that a technology can perform each year.', // HelpStr2
            '', // HelpStr3
            0, // The Default value
            (Model <> optNEMO)) // ShowDefault
        else
          WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TotalTechnologyAnnualActivityLowerLimit, 'TotalTechnologyAnnualActivityLowerLimit', // ParamName
            'TotalTechnologyAnnualActivityLowerLimit{r in Region, t in Technology, y in year} Units: PJ', // HelpStr1
            'Minimum production from a technology in a year.', // HelpStr2
            '', // HelpStr3
            0, // The Default value
            (Model <> optNEMO), [oDimRegionSet, oDimTechnologySet, oDimYearSet]);
        //
        if OneModule then
          WriteDataNoDim('TotalTechnologyModelPeriodActivityUpperLimit', 'TotalTechnologyModelPeriodActivityUpperLimit{r in Region, t in Technology} Units: PJ', 'Not used when doing single module optimization.', '', MassiveNum, (Model <> optNEMO))
        else
          WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(RscStockID, 'TotalTechnologyModelPeriodActivityUpperLimit', // ParamName
            'TotalTechnologyModelPeriodActivityUpperLimit{r in Region, t in Technology} Units: PJ', // HelpStr1
            'Maximum output of a technology over whole period  (base year reserves + additions of fossil resources).', // HelpStr2
            '', // HelpStr3
            MassiveNum, // The Default value
            (Model <> optNEMO), [oDimRegionSet, oDimTechnologySet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(TotalTechnologyAnnualActivityUpperLimit, 'TotalTechnologyAnnualActivityUpperLimit', 'TotalTechnologyAnnualActivityUpperLimit{r in Region, t in Technology, y in year} Units: PJ',
          'Maximum production from a technology in a year (and annual potential of renewable resources).', '', MassiveNum, // The Default value
          (Model <> optNEMO), [oDimRegionSet, oDimTechnologySet, oDimYearSet]);

        WriteDataNoDim('TotalTechnologyModelPeriodActivityLowerLimit', // ParamName
          'TotalTechnologyModelPeriodActivityLowerLimit{r in Region, t in Technology} Units: PJ', // HelpStr1
          'Minimum level of activity by a technology over the whole model period.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          (Model <> optNEMO)); // ShowDefault

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(RETagTechnology, 'RETagTechnology', // ParamName
          'RETagTechnology{r in Region,t in Technology, y in Year} Units: 1=yes, 0=no', // HelpStr1
          'Flags technologies that are allowed to contribute to the renewable capacity of the system.', // HelpStr2
          '', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimTechnologySet, oDimYearSet]);

        WriteDataDimsTime := WriteDataDimsTime + WriteDataDims(REMinProductionTarget, 'REMinProductionTarget', // ParamName
          'REMinProductionTarget{r in Region, f in Fuel, y in Year}  Units: Fraction', // HelpStr1
          'What fraction of fuels must come from renewable technologies', // HelpStr2
          'In LEAP use the Renewable Qualified variable to tag if processes are qualified as renewables', // HelpStr3
          0, // The Default value
          false, // showDefault - #352
          [oDimRegionSet, oDimOutputFuelSet, oDimYearSet]);
        // #352: TradeRoute default removed - NEMO supplies it. CGH 2026-08-19
        NemoProfMark('(after last parameter)');
        SaveNEMOTradeRoutes; // #21: enable optimized inter-region trade for "Trading Allowed" fuels
        NemoProfMark('Trade routes');
        if gl.AnnualizationMethod = AMStraightLine then
          SetTableDefault2('DepreciationMethod', 2)
        else
          SetTableDefault2('DepreciationMethod', 1)
      finally
        EndNEMOAggCache;
        CloseFile(f);
        NemoProfMark('Depreciation default, close text file');
        if datamodule1.NEMOConnection.Connected then
          datamodule1.NEMOConnection.Commit;
        NemoProfMark('Commit');
        datamodule1.NEMOConnection.Close;
        NemoProfMark('Close database');
      end;
    except
      On E: Exception do
        begin
          if E.ClassType <> EInOutError then
            raise
          else
            begin
              if (not Sametext(TextFileName, gl.LastWriteErrorFilename)) and (not Sametext(E.Message, gl.LastWriteErrorMsg)) then
                begin
                  // Transient disk error while writing NEMO input. Routed through ICalcUI
                  // so the headless worker gets crrClose (propagate) instead of blocking
                  // on a dialog nobody will answer.
                  resp := CalcConfirmRetry(Format(_('Error writing to file: "%s"'), [TextFileName]) + crlf + Format(_('Error: %s'), [E.Message]));
                  gl.LastWriteErrorFilename := TextFileName;
                  gl.LastWriteErrorMsg := E.Message;
                end
              else
                resp := crrIgnore;
            end;
        end;
    end;
    if resp = crrRetry then
      begin
        gl.LastWriteErrorFilename := '';
        gl.LastWriteErrorMsg := '';
        Goto Retry;
      end
    else if resp = crrClose then
      begin
        if not HardHalt(true) then
          begin
            gl.LastWriteErrorFilename := '';
            gl.LastWriteErrorMsg := '';
            Goto Retry;
          end;
      end;
    ConstraintsTable.Close;
    WriteDataDimsTimeTakenStr := FloattostrF(WriteDataDimsTime, ffNumber, 15, 3);
    WriteDataDimsTimeSum := Format(_('WriteDataDims time taken = %s seconds.'), [WriteDataDimsTimeTakenStr]);
    LogMsg(WriteDataDimsTimeSum);
    LogMsg(Format('  of which SQLite inserts: %d ms for %d rows', [GNemoSQLiteMs, GNemoSQLiteRows]));

    OverallSecondsTaken := (Now - OverallTimeStart) * 24 * 60 * 60;
    OverallTimeTakenStr := FloattostrF(OverallSecondsTaken, ffNumber, 15, 3);
    OverallTimeSum := Format(_('WriteOptimizationData time taken (includes WriteDataDims) = %s seconds.'), [OverallTimeTakenStr]);
    LogMsg(OverallTimeSum);
    if GNemoProfLines <> nil then
      GNemoProfLines.Add(Format('  total write %.1f ms; parameters scan %.1f ms over %d cells; rows %d; between parameters %.1f ms; database file %d KB, text file %d KB',
        [OverallSecondsTaken * 1000, NemoTicksToMs(GNemoProfScanTicks), GNemoProfScanned, GNemoSQLiteRows, NemoTicksToMs(GNemoProfBetween), NemoProfFileKB(NEMOFileName), NemoProfFileKB(TextFileName)]));
  finally
    ConstraintsTable.free;
    NemoProfFlush;
  end;
end;

var
  GNemoProfNever: boolean = false;

// Measures what one call of _GetDimVal costs before it does any work: setting up and clearing the
// strings, arrays and records it declares. Same managed locals, no body. Profile only.
function NemoProfEmptyDimVal: double;
var
  fComment, Exp, DontCare, TrnAxName: string;
  OutBranchArray, OutNEMOFuelArray, EffArray, TranNodeArray: TIntegerArray;
  LoadShape, LoadShape2: TFuelLoadShape;
  FuelRec, FuelRec2: TFuelRecord;
  RegionRecord, RegionRecord2: TRegionRecord;
  EffectUnit, DenomUnitRecord: TUnitRecord;
  ResourceRecord, ResourceRecord2: ResourceFuelDataType;
  CatBranch, BranchRec, EffBranchRec, ModRec, SubBranchRec: TBranchData;
  OutNFRec, NemoFuel: TNEMOFuelRecord;
  Node, Node2: TNodeRecord;
  TranLine, TranLine2: TLineRecord;
begin
  result := 0;
  if GNemoProfNever then
    begin
      fComment := Exp; DontCare := TrnAxName; Exp := DontCare; TrnAxName := fComment;
      OutBranchArray := EffArray; OutNEMOFuelArray := TranNodeArray; EffArray := OutNEMOFuelArray; TranNodeArray := OutBranchArray;
      LoadShape := LoadShape2; LoadShape2 := LoadShape;
      FuelRec := FuelRec2; FuelRec2 := FuelRec;
      RegionRecord := RegionRecord2; RegionRecord2 := RegionRecord;
      EffectUnit := DenomUnitRecord; DenomUnitRecord := EffectUnit;
      ResourceRecord := ResourceRecord2; ResourceRecord2 := ResourceRecord;
      CatBranch := BranchRec; BranchRec := EffBranchRec; EffBranchRec := ModRec; ModRec := SubBranchRec; SubBranchRec := CatBranch;
      OutNFRec := NemoFuel; NemoFuel := OutNFRec;
      Node := Node2; Node2 := Node;
      TranLine := TranLine2; TranLine2 := TranLine;
    end;
end;

procedure NemoProfEmptyCallBenchmark;
const
  Calls = 100000;
var
  i: integer;
  T0: Int64;
  D: double;
begin
  T0 := TStopwatch.GetTimestamp;
  D := 0;
  for i := 1 to Calls do
    D := D + NemoProfEmptyDimVal;
  SafeAppendLogLine(gl.RoamingSettingsPath + 'LEAP_nemowrite.log',
    Format('--- %s pid %d empty call with the same locals: %.3f us per call (%.0f)', [ExtractFileName(ParamStr(0)), GetCurrentProcessId, NemoTicksToMs(TStopwatch.GetTimestamp - T0) * 1000 / Calls, D]));
end;

var
  // NEMO runs so far in this process, so the timing line can mark the first Julia launch of a
  // worker (or of LEAP itself), which is the one suspected of being slow. CGH 2026-10-19
  GNemoRunsInProcess: integer = 0;

procedure LogNemoTiming(const ScenarioID, ModuleID, LPLoop: integer; const WriteMs, JuliaMs, ReadMs: UInt64; const Succeeded: boolean);
// One line per NEMO run in LEAPParallel.log, from LEAP and from every parallel worker alike, so
// the time inside a calculation cell can be split into writing the input, running Julia and
// reading the results back. The process ID ties a worker's lines to the leader's per-cell lines.
var
  Outcome, Waited: string;
  RunMs: UInt64;
begin
  Inc(GNemoRunsInProcess);
  Outcome := '';
  if not Succeeded then
    Outcome := ' (failed)';
  Waited := '';
  RunMs := JuliaMs;
  if LastNEMOWaitMs > 0 then
    begin
      Waited := Format('waited %d ms for memory, ', [LastNEMOWaitMs]);
      if RunMs > LastNEMOWaitMs then
        RunMs := RunMs - LastNEMOWaitMs
      else
        RunMs := 0;
      LastNEMOWaitMs := 0;
    end;
  try
    SafeAppendLogLine(gl.RoamingSettingsPath + 'LEAPParallel.log',
      Format('%s  NEMO timing [%s pid %d, run %d in this process]: scenario %d, module %d, pass %d: write %d ms, %sJulia %d ms (peak memory %d MB), read back %d ms%s',
        [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), ExtractFileName(ParamStr(0)), GetCurrentProcessId, GNemoRunsInProcess,
         ScenarioID, ModuleID, LPLoop, WriteMs, Waited, RunMs, LastSpawnPeakMemoryBytes div (1024 * 1024), ReadMs, Outcome]));
  except
  end;
end;

procedure CalcOptimization(const ModuleID, ScenarioID, LPLoop: integer); // ModuleID = -1 if energy system opt

var
  Model, Solver: integer;
  ScenarioName, ModelName, DLLName, FullDLLName, SolverName, ErrMess, ExtraTxt, DebugFN, TimeTakenStr, TimeSum: string;
  ShowDebugTxt: boolean;
  StartTime: TDateTime;
  SecondsTaken1, SecondsTaken2: double;
  SourceBranchID, SourceLineID, ErrBranchID, ErrLineID: integer;
  Node: TNodeRecord;
  NemoOK: boolean;
  TickStart, TickJuliaStart, TickJuliaEnd, TickReadMs: UInt64; // for LogNemoTiming

begin
  NemoOK := false;
  if FileExists(gl.RoamingSettingsPath + '_LEAP_PROFILE_NEMOWRITE') then
    NemoProfEmptyCallBenchmark;
  TickStart := GetTickCount64;
  TickJuliaStart := 0;
  TickJuliaEnd := 0;
  if not CheckModelSolver(ModuleID, ScenarioID, Model, Solver) then
    datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, 'Incorrect model or solver setup', '', false, false, false, 0, 0, '', false, true); // Silent
  SolverName := GetSolverName(Solver);
  ModelName := GetModelName(Model);
  ScenarioName := GetScenario(ScenarioID).Name;
  if Assigned(NemoRunStartScreen) then // monitoring, by the LEAP program only
    NemoRunStartScreen(SolverName);
  try
    if (ModuleID = -1) and (gl.NumRegions > 1) then
      datamodule1.CheckTransformationHides(ScenarioID);
    StartTime := Now;
    WriteOptimizationData(Model, Solver, ScenarioID, (ModuleID <> -1), ModuleID);
    SecondsTaken1 := (Now - StartTime) * 24 * 60 * 60;
    TimeTakenStr := FloattostrF(SecondsTaken1, ffNumber, 15, 4);
    // TimeSum := Format('Time to write %s optimization data for %s/%s: %s', [ScenarioName, ModelName, SolverName, TimeTakenStr]);
    // LogMsg(TimeSum);
    StartTime := Now;
    DebugFN := OptimizationDebugFilename(ScenarioID);
    MyDeleteFile(DebugFN);
    if (Model <> optNEMO) then
      datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, _('OseMOSYS is no longer supported: Please use NEMO instead.'), '', false, false, false)
    else
      begin
        DLLName := GetSolverNemoDLLName(Solver);
        if DLLName <> '' then
          begin
            FullDLLName := 'C:\NemoMod\' + DLLName; // Has to be C due to peculiarities of compiling Julia
            if not fileExists(FullDLLName) then
              datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, Format(_('File: "%s" used by NEMO not found.'), [FullDLLName]), Format(_('This error can occur if NEMO was installed before %s. If you have already installed %s, then please reinstall NEMO.'),
                [SolverName, SolverName]), false, false, ShowDebugTxt);
          end;
      end;
    if ModuleID = -1 then
      begin
        CheckTransmission(ScenarioID);
        if not CheckFromToRegionsforTransmission(SourceBranchID, SourceLineID, ErrBranchID, ErrLineID) then
          begin
            Node := GetTransmissionNode(GetTransmissionLine(SourceLineID).FromNodeID);
            ErrMess := Format(_('The "From" and "To" nodes assigned to transmission line "%s" are reversed to those in line "%s".'), [GetTransmissionLine(ErrLineID).Name, GetTransmissionLine(SourceLineID).Name]);
            ExtraTxt := _('To avoid confusion in interpreting results, node order must be the same in all lines connecting the same regions.');
            datamodule1.RaiseLPError(SourceBranchID, Node.RegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, ErrMess, ExtraTxt, false, false, true);
          end;
      end;
    TickJuliaStart := GetTickCount64; // "write" also counts the checks above
    RunOptimization(Solver, ModuleID, ScenarioID, gl.OptimizationWindow, gl.UsePresolver, gl.UseHSD);
    TickJuliaEnd := GetTickCount64;
    if not DebugNEMO(Solver, ModuleID, ScenarioID, DebugFN, ErrMess, ShowDebugTxt) then
      begin
        if LastNEMOOutOfMemory then
          datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, Format(_('%s ran out of memory. Using fewer processors may help.'), [ModelName]), ErrMess, false, true, false)
        else
          datamodule1.RaiseLPError(AreaBranchID, FirstRegionID, ScenarioID, gl.FirstScenarioYear, 0, 0, Format(_('%s Optimization failed. Check the Optimization Monitor.'), [ModelName]), ErrMess, false, true, false);
      end;
    ReadNEMOResults(Solver, ModuleID, ScenarioID, LPLoop, ErrMess);
    SecondsTaken2 := (Now - StartTime) * 24 * 60 * 60;
    TimeTakenStr := FloattostrF(SecondsTaken2, ffNumber, 15, 4);
    TimeSum := Format('Time to solve %s with %s/%s: %s', [ScenarioName, ModelName, SolverName, TimeTakenStr]);
    LogMsg(TimeSum);
    TimeTakenStr := FloattostrF(SecondsTaken1 + SecondsTaken2, ffNumber, 15, 4);
    TimeSum := Format('Overall Time to solve %s with %s/%s: %s', [ScenarioName, ModelName, SolverName, TimeTakenStr]);
    LogMsg(TimeSum);
    NemoOK := true;
  finally
    // Also when the run failed: an infeasible model has still paid for the Julia launch.
    if TickJuliaEnd > 0 then
      begin
        TickReadMs := 0;
        if NemoOK then
          TickReadMs := GetTickCount64 - TickJuliaEnd;
        LogNemoTiming(ScenarioID, ModuleID, LPLoop, TickJuliaStart - TickStart, TickJuliaEnd - TickJuliaStart, TickReadMs, NemoOK);
      end;
    if Assigned(NemoRunEndScreen) then
      NemoRunEndScreen(NemoOK);
  end;
end;

end.
