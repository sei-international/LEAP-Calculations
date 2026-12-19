// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcProgress
//  Purpose:    The interface through which the calculations report progress and check for a request to stop.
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

unit CalcProgress;

// ---------------------------------------------------------------------------
// Calc-engine progress abstraction.
//
// This unit is the seam between the calculation engine (TranCalc, DemandCalc,
// ExpressionUnit) and whatever host drives it. The IDE injects TCalcProgressUI
// which shows a VCL dialog, taskbar badge, and stop button. The headless
// worker (LEAPCalc.exe) leaves the dispatcher unwired; calls silently no-op.
//
// Lifecycle:
//   1. Host calls InitCalcProgress(impl) once before calculations start.
//   2. Calc engine calls the module-level dispatchers (TestForStopBtn, etc.).
//   3. Dispatchers delegate to the injected impl, or silently no-op if nil.
//
// The nil-safe no-op behaviour is intentional: it allows calc code to run
// without a UI (unit tests, batch mode) with zero conditional checks at
// every call site.
//
// Threading: all methods assume main-thread execution. The calc engine is
// single-threaded today; this will need revisiting for parallel/MC runs.
// ---------------------------------------------------------------------------

interface

type
  /// Abstraction for calculation progress feedback.
  /// Implemented by the host (IDE or headless runner).
  ICalcProgress = interface
    ['{C7D8E9F0-A1B2-4C3D-8E5F-617283940A5B}']

    /// Check whether the user pressed Stop. If so, raise StopCalcException
    /// to unwind the calc stack. Called frequently from inner loops.
    procedure TestForStopBtn(ScenarioID, RegionID: Integer);

    /// Update the progress dialog with current calc position.
    /// The implementation throttles repaints internally (time + percentage
    /// thresholds). Set ForceView = true to bypass the throttle (used at
    /// calc start/end).
    procedure RefreshCalcDialog(const ExtraText: string;
      const BranchID, YearID, RegionID, ScenarioID: Integer;
      const IsOpCalc: boolean; ForceView: boolean);

    /// Repaint only the parallel "x/N engines running" header line from the
    /// current ParallelHeader. Cheap (one panel, no reposition/ProcessMessages)
    /// so the host can call it on every worker start/finish for a live count.
    /// Called repeatedly while an external solver (NEMO/Julia) is being waited
    /// on. The IDE uses it to keep the Optimization Monitor tailing its logs:
    /// the wait blocks the main thread, so the monitor's own timer cannot fire
    /// and its panes would otherwise fill in one jump when the solve returns.
    /// Headless: nothing to pump.
    procedure SolverWaitTick;
    procedure RefreshParallelHeaderLine;

    /// Load translatable format strings for the progress dialog.
    /// Must be called once before the first RefreshCalcDialog.
    procedure InitCalcDialogStrings;

    /// Set status-bar text on the main form and force a repaint.
    /// Called once per scenario x year at the top of the transformation loop.
    procedure UpdateMainStatus(const StatusText: string);

    /// Show a sub-progress bar for long-running secondary tasks (e.g., Excel
    /// caching when >200 expressions reference the same sheet). The host
    /// creates and displays the dialog; EndSubProgress destroys it.
    /// Headless: all three are no-ops — sub-progress is purely cosmetic.
    procedure BeginSubProgress(const Caption, SubCaption: string; Total: integer);
    procedure UpdateSubProgress(Current: integer);
    procedure EndSubProgress;
  end;

/// Inject the progress implementation. Call once before calculations start.
procedure InitCalcProgress(AProgress: ICalcProgress);

// ---------------------------------------------------------------------------
// Module-level dispatchers.
// Called by the calc engine; delegated to the injected implementation.
// All are nil-safe no-ops when no implementation is assigned.
// ---------------------------------------------------------------------------

procedure TestForStopBtn(ScenarioID, RegionID: Integer);
procedure RefreshCalcDialog(const ExtraText: string;
  const BranchID, YearID, RegionID, ScenarioID: Integer;
  const IsOpCalc: boolean; ForceView: boolean);
procedure InitCalcDialogStrings;
procedure CalcSolverWaitTick;
procedure CalcUpdateMainStatus(const StatusText: string);
procedure CalcBeginSubProgress(const Caption, SubCaption: string; Total: integer);
procedure CalcUpdateSubProgress(Current: integer);
procedure CalcEndSubProgress;

// ---------------------------------------------------------------------------
// Parallel-mode header overlay.
//
// When the IDE runs the parallel-calc orchestrator, the dialog still shows a
// single focal cell (latest worker heartbeat wins for the Scenario/Year/
// Region/Branch panels). The ZerothPanel shows "ActiveWorkers / ReadyWorkers
// engines running" -- live calculating engines out of the selected pool size.
// The dialog reads ParallelHeader on every RefreshCalcDialog call; if Total
// > 0 it shows the live engine count, otherwise (serial) it shows "1 / 1".
// Done drives the aggregate ProgBar percentage (Done / Total cells).
//
// The orchestrator sets Total + ReadyWorkers before dispatch and refreshes
// ActiveWorkers + Done as cells start/finish. ClearParallelHeader at end.
// ---------------------------------------------------------------------------

type
  TParallelHeader = record
    Total, Done, ActiveWorkers: integer;
    // Pool size = engines ready per the user's worker-count selection.
    // The dialog shows "ActiveWorkers / ReadyWorkers engines running".
    ReadyWorkers: integer;
    // Progress-bar continuity: the % the bar had reached at the end of the
    // serial parent (Current-Accounts) run. The parallel-phase % is mapped
    // onto [BasePercent .. 100] so the bar climbs once, with no reset.
    BasePercent: integer;
    // What the workers are calculating right now, already formatted as
    // comma-separated abbreviations by the orchestrator.
    //
    // In parallel the per-branch / per-year / single-scenario panels are
    // meaningless: N workers interleave, so whichever heartbeat arrived last
    // wins and the dialog flickers between unrelated cells. These two lines
    // replace that with the honest answer -- everything in flight at once.
    ActiveScenarios: string;
    ActiveRegions: string;
  end;

const
  // The parallel progress bar fills to this % during cell dispatch; the
  // reserved band [cParallelDispatchCeiling .. 100] is filled by the
  // post-dispatch result consolidation (worker-dict merge), keeping the bar a
  // single continuous climb from click to finish instead of hitting 100% and
  // then freezing through the merge.
  cParallelDispatchCeiling = 90;

procedure SetParallelHeader(Total, Done, ActiveWorkers, ReadyWorkers: integer);
/// The scenarios and regions being calculated right now, as comma-separated
/// abbreviations. Formatted by the caller (the orchestrator has the name
/// lookups; this unit is engine-side and has none).
procedure SetParallelActiveCells(const ScenarioAbbrevs, RegionAbbrevs: string);
procedure SetParallelBasePercent(P: integer);
procedure ClearParallelHeader;
function  GetParallelHeader: TParallelHeader;

// ---------------------------------------------------------------------------
// Where the calculation is.
//
// The last position the engine reported through RefreshCalcDialog, kept as
// figures. For anyone who needs to know how far a calculation is without
// reading the text of the progress window, which is translated, is laid out
// for people, and in a parallel run shows leftovers in its year and branch
// lines. LEAP's MCP server reports it to AI assistants (LEAPMCP.pas).
//
// In a parallel run these are one worker's figures, whichever reported last:
// use GetParallelHeader there. They describe the run while
// GetParallelHeader.Total = 0.
// ---------------------------------------------------------------------------

type
  TCalcPosition = record
    Known: boolean;          // the engine has reported a position in this run
    ExtraText: string;
    BranchID, YearID, RegionID, ScenarioID: integer;
    IsOpCalc: boolean;       // an optimization is being solved
    WaitingForSolver: boolean; // an outside solver is running and LEAP waits for it
  end;

function GetCalcPosition: TCalcPosition;
// Call at the start of every calculation.
procedure ClearCalcPosition;
// Repaint just the "x/N engines running" line (cheap, single panel). Driven by
// the leader's per-cell start/finish events for an immediate live count.
procedure RefreshParallelHeaderLine;

implementation

var
  // Module-level reference — not a global singleton. Nil means headless/test
  // mode where all dispatchers silently no-op. Can be swapped for testing.
  FProgress: ICalcProgress;
  FParallelHeader: TParallelHeader;
  FPosition: TCalcPosition;

procedure InitCalcProgress(AProgress: ICalcProgress);
begin
  FProgress := AProgress;
end;

procedure SetParallelHeader(Total, Done, ActiveWorkers, ReadyWorkers: integer);
begin
  FParallelHeader.Total := Total;
  FParallelHeader.Done := Done;
  FParallelHeader.ActiveWorkers := ActiveWorkers;
  FParallelHeader.ReadyWorkers := ReadyWorkers;
end;

procedure SetParallelActiveCells(const ScenarioAbbrevs, RegionAbbrevs: string);
begin
  FParallelHeader.ActiveScenarios := ScenarioAbbrevs;
  FParallelHeader.ActiveRegions := RegionAbbrevs;
end;

procedure SetParallelBasePercent(P: integer);
begin
  FParallelHeader.BasePercent := P;
end;

procedure ClearParallelHeader;
begin
  FParallelHeader := Default(TParallelHeader);
end;

function GetParallelHeader: TParallelHeader;
begin
  Result := FParallelHeader;
end;

function GetCalcPosition: TCalcPosition;
begin
  Result := FPosition;
end;

procedure ClearCalcPosition;
begin
  FPosition := Default(TCalcPosition);
end;

procedure TestForStopBtn(ScenarioID, RegionID: Integer);
begin
  if Assigned(FProgress) then
    FProgress.TestForStopBtn(ScenarioID, RegionID);
end;

procedure RefreshCalcDialog(const ExtraText: string;
  const BranchID, YearID, RegionID, ScenarioID: Integer;
  const IsOpCalc: boolean; ForceView: boolean);
begin
  // The leader's once-a-second call in a parallel run carries no position (all zero):
  // it must not wipe the last real one.
  if (ScenarioID <> 0) or (RegionID <> 0) or (BranchID <> 0) or (YearID <> 0) or (ExtraText <> '') then
    begin
      FPosition.Known := True;
      FPosition.ExtraText := ExtraText;
      FPosition.BranchID := BranchID;
      FPosition.YearID := YearID;
      FPosition.RegionID := RegionID;
      FPosition.ScenarioID := ScenarioID;
      FPosition.IsOpCalc := IsOpCalc;
    end;
  FPosition.WaitingForSolver := False;
  if Assigned(FProgress) then
    FProgress.RefreshCalcDialog(ExtraText, BranchID, YearID, RegionID,
      ScenarioID, IsOpCalc, ForceView);
end;

procedure RefreshParallelHeaderLine;
begin
  if Assigned(FProgress) then
    FProgress.RefreshParallelHeaderLine;
end;

procedure InitCalcDialogStrings;
begin
  if Assigned(FProgress) then
    FProgress.InitCalcDialogStrings;
end;

procedure CalcSolverWaitTick;
begin
  FPosition.WaitingForSolver := True;
  if Assigned(FProgress) then
    FProgress.SolverWaitTick;
end;

procedure CalcUpdateMainStatus(const StatusText: string);
begin
  if Assigned(FProgress) then
    FProgress.UpdateMainStatus(StatusText);
end;

procedure CalcBeginSubProgress(const Caption, SubCaption: string; Total: integer);
begin
  if Assigned(FProgress) then
    FProgress.BeginSubProgress(Caption, SubCaption, Total);
end;

procedure CalcUpdateSubProgress(Current: integer);
begin
  if Assigned(FProgress) then
    FProgress.UpdateSubProgress(Current);
end;

procedure CalcEndSubProgress;
begin
  if Assigned(FProgress) then
    FProgress.EndSubProgress;
end;

end.
