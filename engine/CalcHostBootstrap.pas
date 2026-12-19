// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcHostBootstrap
//  Purpose:    The start-up steps before a calculation that LEAP and LEAPCalc must carry out identically.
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

unit CalcHostBootstrap;

// CalcHostBootstrap -- canonical pre-scenario init sequence shared by
// the IDE (MainForm.CalculateLEAP) and the LEAPCalc worker (LEAPCalc.dpr).
//
// Why this exists:
//   2026-04-28's bug parade was 5 init-drift bugs in 5 hours, every one
//   of the form "IDE inits X, worker doesn't, shared core assumes X".
//   See plan_after_parity_modularization.md ("Refined CalcHostBootstrap
//   design") for the full narrative.
//
// What it does:
//   Centralizes the pre-scenario-loop init that BOTH calc hosts must run
//   before entering the per-scenario calc walk. Engine-specific bits
//   (IDE UI, IBC scripts, BeforeCalc scripts, worker prestaged-bin
//   marking) come in via hooks so the bootstrap stays UI-neutral.
//
// What it does NOT do:
//   * Touch ResultDictionary state. Post-2026-04-28 (commit 18523fa) the
//     worker starts with an EMPTY ResultDictionary; the IDE accumulates
//     it across calc runs. That semantic difference is preserved -- the
//     bootstrap calls neither LoadResultDictionary nor any reset of
//     dict state.
//   * Decide gl.DoPrimaryCalc. Each engine evaluates its own and passes
//     it via the Hooks.DoPrimaryCalcInitial field, because that gate
//     calls GetIsWritten(...) which depends on dict state and therefore
//     differs legitimately between engines (per 18523fa rationale).
//   * Open binary results. The bootstrap stops at MarkDemandFuels; each
//     host runs its own pre-binary scaffolding (worker: InitBinaryResults
//     + PreMarkPrestagedBins; IDE: per-scenario OptModuleID + maps/taskbar)
//     and then calls OpenBinaryResults itself. Pulling those into the
//     bootstrap would require reordering at least one host, which risks
//     the byte-MATCH parity established 2026-04-28.
//   * Run any per-scenario or per-region calc work.
//
// Usage:
//   IDE  -- pass all hooks populated; SetUpUI does the VCL-side rituals
//           (DiagnosticTable, InitCalcUI, ActionTimer disable); DoIBC
//           runs the IBC Before Calc script when gl.UseIBC; DoBeforeCalc
//           runs the user's gl.BeforeCalc script.
//   Worker -- pass DoPrimaryCalcInitial computed against worker's empty
//             ResultDictionary; all hooks nil (headless: no UI, no IBC,
//             no BeforeCalc script).
//
// Byte-parity contract:
//   Migration must be byte-neutral. The verification gauntlet
//   (bench_3mode across 8 cells of Freedonia) runs after each migration
//   commit; any DIFF must REVERT the commit, not patch around it.

interface

type
  // Hook signature -- an anonymous method each host may supply. We use
  // `reference to procedure` (rather than a plain `procedure` pointer
  // or `procedure of object` method pointer) so the IDE can pass closures
  // that capture VCL fields like DiagnosticTable / CreateCalcUI without
  // exposing those types here. The LEAPCalc worker passes either nil
  // or a plain proc bound via `procedure(Self) ... end`.
  // Use `nil` for any hook a host doesn't need.
  TBootstrapHook = reference to procedure;

  TBootstrapHooks = record
    // Computed by each host before the bootstrap call. The bootstrap
    // assigns it directly to gl.DoPrimaryCalc -- it does not invoke
    // GetIsWritten() itself, because the IDE and worker have different
    // ResultDictionary semantics on entry (see 18523fa).
    DoPrimaryCalcInitial: Boolean;

    // IDE: DiagnosticTable / InitCalcDiagnostics / InitCalcUI rituals
    // (and ActionTimer.Enabled := false -- a VCL timer disable lumped in
    // with UI setup since both touch UI state).
    // Worker: nil (headless).
    SetUpUI:          TBootstrapHook;

    // IDE-only: gl.UseIBC -> InstallCoreData + run IBC Before Calc script.
    // Worker: nil.
    DoIBC:             TBootstrapHook;

    // IDE-only: run user's gl.BeforeCalc script.
    // Worker: nil.
    DoBeforeCalc:      TBootstrapHook;
  end;

procedure RunCalcHostBootstrap(const Hooks: TBootstrapHooks);

implementation

uses
  System.SysUtils,                           // IncludeTrailingPathDelimiter, FileExists
  LEAPUtil,                                  // gl, MySetCurrentDir, GetCSEScenarioID, InitTimeSlicesAndYearlyShapes
  TranCalc,                                  // SetUpStaticTransformationData, InitializeFuelResults, ScanKeyAssumptions
  DemandCalc,                                // MarkDemandFuels
  CalcBVEEHash;                              // EnsureHashBVEEMode -- pure-function BVEE allocation pilot (Phase 1 Stage A4)

var
  // CSE branch ID is filled by GetCSEScenarioID via var-param. Stored at
  // module scope so the IDE-host (which referenced this in MainForm
  // before consolidation) can still read it after the bootstrap call.
  // Workers don't read it; assignments are write-only side effects of
  // GetCSEScenarioID for them.
  ResolvedCSEBranchID: Integer = 0;

procedure RunCalcHostBootstrap(const Hooks: TBootstrapHooks);
begin
  // Canonical order mirrors MainForm.CalculateLEAP:3494..3526 (the
  // reference engine). Worker migration moves its existing init into
  // this same order; if that breaks byte-parity, the migration commit
  // gets reverted and we investigate from first principles, not patch.
  //
  // Scope decision: the bootstrap stops at MarkDemandFuels and does NOT
  // include the per-scenario OptModuleID loop or OpenBinaryResults.
  // Those two steps live in different "neighbourhoods" in each host
  // (the IDE has maps/taskbar UI rituals interleaved between
  // MarkDemandFuels and OptModuleID; the worker has InitBinaryResults +
  // PreMarkPrestagedBins between them). Forcing them into a shared
  // bootstrap would require reordering one host's code, which risks the
  // byte-MATCH parity. Each host calls OpenBinaryResults inline after
  // its own pre-binary scaffolding. The bootstrap covers the
  // global-state init that's safe to share verbatim.

  // 1. Working directory -- expression engine uses relative paths into
  //    the active area for binary results, dict files, etc.
  MySetCurrentDir(IncludeTrailingPathDelimiter(gl.LEAPAreasFolder + gl.CurrentArea));

  // 2. Primary-calc gate. The host computed this before calling us
  //    because GetIsWritten() reads ResultDictionary state, which has
  //    legitimate engine-specific semantics post-18523fa.
  gl.DoPrimaryCalc := Hooks.DoPrimaryCalcInitial;

  // 3. Calc-tracking globals reset to sentinels. Some calc paths use
  //    these as "no current calc context" markers when they're 0.
  gl.CalcRegionID   := 0;
  gl.CalcYear       := 0;
  gl.CalcScenarioID := 0;

  // 4. Engine-specific UI ritual (DiagnosticTable, InitCalcUI, etc.).
  //    Worker: nil. IDE: assigned.
  if Assigned(Hooks.SetUpUI) then
    Hooks.SetUpUI();

  // 5. Static transformation data + per-fuel result-tracker init.
  //    Both must run before any module-iterating calc/validation.
  //
  //    HISTORY-INDEPENDENCE FIX: SetUpStaticTransformationData populates
  //    StaticModuleData and gl.NumModules based on
  //    ModuleVisibleInAnyRegion(M), which iterates
  //    RegionArray[*].IncludeInResults. With a `--regions=R` filter
  //    applied, only modules visible in R get registered. Subsequent
  //    SetActiveRegion(R') flips IncludeInResults but does NOT rebuild
  //    StaticModuleData -- modules visible in R' but hidden in R are
  //    permanently missing from the calc loop, producing silently
  //    diverged bytes vs cs (which spawns fresh with --regions=R').
  //
  //    Empirical verification (Africa, 2026-05-12):
  //      - Algeria-spawn worker: NumModules=8 (CoalLiq+GasLiq hidden in R=2)
  //      - SA-spawn worker:      NumModules=10 (all visible)
  //      - The 74 cs<->wp DIFF cells on Africa are EXACTLY the cells in
  //        the 3 regions (Nigeria, SA, Mauritius) where CoalLiq or
  //        GasLiq is visible. Prediction 54/54 accurate.
  //
  //    Fix: temporarily set IncludeInResults=true for ALL regions
  //    around the SetUpStaticTransformationData call so the union of
  //    all area regions' transformation modules ends up in
  //    StaticModuleData. SetUpModOrders (per-CALC, called inside
  //    MainCalculation) then handles per-region visibility via
  //    RegionHiddenIndex; calc consumers gate on
  //    FastIsBranchVisible(ModuleID, RegionID). gl.NumModules is not
  //    serialised; no observable side effect besides byte-correct
  //    behaviour across SetActiveRegion swaps.
  var SaveIIR: array of boolean;
  SetLength(SaveIIR, Length(RegionArray));
  for var rIdx := 0 to High(RegionArray) do
  begin
    SaveIIR[rIdx] := RegionArray[rIdx].IncludeInResults;
    RegionArray[rIdx].IncludeInResults := True;
  end;
  try
    SetUpStaticTransformationData;
  finally
    for var rIdx := 0 to High(RegionArray) do
      RegionArray[rIdx].IncludeInResults := SaveIIR[rIdx];
  end;
  InitializeFuelResults;

  // 6. Result-tracking flags the calc engine assumes are true on entry:
  //    - ResultsChanged makes _SaveStruc actually write
  //    - HasAnyResultRefs gates expression paths that test for
  //      cross-references' existence
  gl.ResultsChanged   := True;
  gl.HasAnyResultRefs := True;

  // 7. IDE-only rituals (IBC pre-calc script, user BeforeCalc script).
  //    Worker: both nil.
  if Assigned(Hooks.DoIBC) then
    Hooks.DoIBC();
  if Assigned(Hooks.DoBeforeCalc) then
    Hooks.DoBeforeCalc();

  // 8. Mark calc as active. Some long-running paths check this to
  //    decide whether to log/raise vs silently fall through.
  gl.CalculatingLEAP := True;

  // 8b. Per-calc BVEE setup hook. Sparse + FNV-1a hash is the
  //     unconditional calc path; this call is a no-op kept for
  //     symmetry with future per-calc setup needs.
  EnsureHashBVEEMode;

  // 9. The CRITICAL THREE -- these affect BVEE first-touch ordering.
  //    See plan_after_parity_modularization.md "Today's smoking gun"
  //    section: order between MarkDemandFuels and ScanKeyAssumptions
  //    differs between IDE and worker today; canonical order picks
  //    IDE's because IDE is the byte-MATCH reference.
  ScanKeyAssumptions;
  InitTimeSlicesAndYearlyShapes;
  MarkDemandFuels;

  // NOTE 2026-05-07: A "step 9b" CSEScenarioID resolution was briefly
  // added here to consolidate the duplicate set in MainForm.pas:4414 +
  // LEAPCalc.dpr:1372. Reverted because the IDE's own line 4415-4417
  // re-set fires immediately after this bootstrap returns (with
  // ReportError=True), and having the bootstrap pre-resolve introduced
  // ordering subtleties around InitBranches side effects that
  // co-evolved with the prepush baseline. The duplication stays; full
  // unification comes via the post-CSE state snapshot path.

end;

end.
