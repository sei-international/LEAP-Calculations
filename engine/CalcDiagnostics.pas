// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcDiagnostics
//  Purpose:    Raising calculation errors and collecting the diagnostic messages of a calculation.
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

unit CalcDiagnostics;

// ---------------------------------------------------------------------------
// Calc-engine diagnostics and UI abstraction.
//
// This unit serves two roles:
//
// 1. DIAGNOSTICS — RaiseLPError and AddDiagNosticMessage provide the calc
//    engine's error-raising and warning-logging facilities. These were
//    extracted from TDataModule1 and have zero DM state dependency.
//
// 2. UI ABSTRACTION — ICalcUI decouples the calc engine from VCL dialogs
//    and forms. ICalcUI lives here (rather than in a separate unit) to
//    avoid circular dependencies: TranCalc already uses CalcDiagnostics,
//    so adding ICalcUI here keeps the uses graph acyclic.
//
// Lifecycle:
//   1. Host calls InitCalcDiagnostics(table) — required before any calc.
//   2. Host calls InitCalcUI(impl) — optional; if omitted, CalcConfirm
//      returns DefaultYes and other UI dispatchers are no-ops (headless).
//   3. Calc engine calls RaiseLPError, AddDiagNosticMessage, CalcConfirm,
//      CalcAlert, CalcShowDiagnostics, CalcRunScript, CalcElabClear,
//      CalcElabAdd as needed.
// ---------------------------------------------------------------------------

interface

uses
  SysUtils, DB, Variants;

type
  /// Calc-engine message kind — VCL-free replacement for TMsgDlgType.
  /// For diagnostics, only the first three values are valid severities and
  /// their ordinals match DiagFrm sort order:
  ///   0 = warning, 1 = error, 2 = info.
  /// cmtConfirmation is reserved for yes/no dialog presentation and is not
  /// part of diagnostic severity ordering.
  TCalcMsgType = (cmtWarning, cmtError, cmtInformation, cmtConfirmation);

  /// Three-way result for retry-style prompts (Ignore/Retry/Close).
  /// Mirrors VCL's mrIgnore/mrRetry/mrClose but keeps the calc engine free
  /// of System.UITypes. Used only by ConfirmRetry / CalcConfirmRetry.
  TCalcRetryResult = (crrIgnore, crrRetry, crrClose);

  /// Abstraction for user-facing calc interactions.
  /// Implemented by CalcUIImpl (IDE/VCL) or a headless stub.
  ICalcUI = interface

    /// Present a yes/no confirmation dialog during calculation.
    /// DlgID: INI section key used by BetterMessageDlg for "don't ask again"
    ///   persistence. Pass '' for dialogs that should always be shown.
    /// DefaultYes: which button is pre-selected; also the fallback return
    ///   value when no UI is assigned (headless mode auto-answers).
    function Confirm(const Msg, DlgID: string; DefaultYes: boolean; DlgType: TCalcMsgType = cmtWarning): boolean;

    /// Present an Ignore/Retry/Close prompt (used for transient write errors).
    /// Headless fallback (no UI assigned): returns crrClose so the error
    /// propagates rather than looping on retries with no user intervention.
    function ConfirmRetry(const Msg: string): TCalcRetryResult;

    /// Open the diagnostic messages viewer so the user can inspect
    /// warnings/errors accumulated during calculation.
    procedure ShowDiagnostics;

    /// Execute a user-defined VBScript hook at a named calculation event
    /// (e.g., "Before Transformation"). ScriptPath is the .vbs file path
    /// from gl.BeforeTransformationCalc; may be empty (host handles no-op).
    procedure RunScript(const ScriptName, ScriptPath: string; ScenarioID: integer);

    /// Display an informational or warning message with an OK button only.
    /// DlgID: INI key for "don't show again" persistence (like Confirm).
    /// Headless: silent no-op (message is advisory, not blocking).
    procedure Alert(const Msg, DlgID: string; DlgType: TCalcMsgType = cmtWarning);

    /// Expression elaboration list — used by MakeExpressionReport to show
    /// the user a trace of how an expression was evaluated. Interactive only;
    /// headless: no-ops (the trace is a convenience display, not a side effect).
    procedure ElabClear;
    procedure ElabAdd(const Line: string);
  end;

  /// One captured diagnostic, handed to a headless sink. Mirrors the columns
  /// AddDiagNosticMessage writes to the IDE's TDataSet, plus the resolved
  /// severity (MsgType: 0=warning, 1=error, 2=info) and the dedup Order.
  TCalcDiagRecord = record
    BranchID, RegionID, ScenarioID, YearID: integer;
    MsgType: integer;
    Order: integer;
    Message: string;
  end;

  /// Headless diagnostic sink. When wired via InitCalcDiagSink, every
  /// diagnostic surviving the dedup filter (the same set the IDE adds to its
  /// table) is delivered here. The IDE never wires one (it uses the TDataSet);
  /// the LEAPCalc worker wires a collector. nil = capture disabled.
  TCalcDiagSink = reference to procedure(const Rec: TCalcDiagRecord);

/// Wire the diagnostic table. Must be called before any calc starts.
/// Invariant: ADiagnosticTable must be open and empty (rows cleared by caller).
procedure InitCalcDiagnostics(ADiagnosticTable: TDataSet);

/// Wire the UI implementation. Optional — if never called, dispatchers
/// degrade gracefully: CalcConfirm returns DefaultYes, others are no-ops.
procedure InitCalcUI(ACalcUI: ICalcUI);

/// Raise an ELEAPError with full context for post-calc error navigation.
/// Always raises — control does not return. Populates gl.LastError so the
/// IDE can navigate to the offending branch/variable after calc aborts.
/// GotoSupportingScreen: 0 = no navigation; other values open a
/// specific editor pane.
procedure RaiseLPError(BranchID, RegionID, ScenarioID, YearID, VariableID, ErrorCode: integer; Headline, Messagestring: string; ReportExpression: boolean = true; ReportYearScenario: boolean = true; ShowDebugTxt: boolean = false; GotoSupportingScreen: integer = 0; ErrorPage: integer = 0;
  ExtraFN: string = ''; IsCirc: boolean = false; HandleSilently: boolean = false; ForceReportVariable: boolean = false);

/// Log a diagnostic message (warning, error, or info) to the diagnostic table.
/// Guard: exits immediately if gl.CalculatingLEAP is false — messages outside
/// calculation are handled by interactive dialogs, not this table.
/// Dedup: by default, only one message per (branch, scenario, region, type)
/// is kept, unless YearID falls on a decade boundary (mod 10 = 0) or
/// AddSimilar is explicitly true.
/// MType mapping: 0 = warning, 1 = error, 2 = info (matches DiagFrm sort order).
procedure AddDiagNosticMessage(const BranchID, VariableID, RegionID, ScenarioID, YearID: integer; const MsgType: TCalcMsgType; const TheMessage: string; AddSimilar: boolean = false);

/// Wire a headless diagnostic sink (used by the LEAPCalc worker). Additive:
/// when a sink is set AND no TDataSet is wired, AddDiagNosticMessage delivers
/// each deduped diagnostic to the sink instead of discarding it. The IDE
/// TDataSet path is unaffected (the IDE never sets a sink). nil clears it.
procedure InitCalcDiagSink(ASink: TCalcDiagSink);

/// Clear the headless dedup state. The worker calls this at the start of each
/// calc cell (mirrors the IDE clearing its diagnostic table + resetting
/// gl.DiagOrder). No-op when the sink path isn't used.
procedure ResetCalcDiagnostics;

// ---------------------------------------------------------------------------
// UI dispatchers.
// Called by the calc engine; delegated to the injected ICalcUI implementation.
// All are nil-safe: when FCalcUI is nil (headless/test), CalcConfirm returns
// DefaultYes and the others are silent no-ops.
// ---------------------------------------------------------------------------

function CalcConfirm(const Msg, DlgID: string; DefaultYes: boolean; DlgType: TCalcMsgType = cmtWarning): boolean;
function CalcConfirmRetry(const Msg: string): TCalcRetryResult;
procedure CalcAlert(const Msg, DlgID: string; DlgType: TCalcMsgType = cmtWarning);
procedure CalcShowDiagnostics;
procedure CalcRunScript(const ScriptName, ScriptPath: string; ScenarioID: integer);
procedure CalcElabClear;
procedure CalcElabAdd(const Line: string);

/// SHARES THAT MUST ADD UP. One rule for every set of values that has to make a known total
/// (activity, fuel, device, stock and sales shares; output, feedstock and process shares;
/// land area shares; in-area export fractions; nodal distribution shares; load shapes).
/// Until 2026-10-01 each check had its own tolerance (0.01% to 0.2%), its own choice of
/// years, and its own answer to the "do not check that share values sum to 100%" setting:
/// some stopped the calculation whatever the setting said, one said nothing at all when it
/// was ticked, and the land area check let through anything under 100%. CGH 2026-10-01
const
  ShareSumTolerance = 0.002; // within 0.2% of the total the values should make

/// The years in which sums are checked: every Current Accounts year (these are likely to be
/// historical data), the first scenario year, the end year, and every year divisible by 5.
function IsShareCheckYear(const YearID: integer): boolean;
/// True when Total is within ShareSumTolerance of Target (1 for fractions, 100 for percent).
function ShareSumOK(const Total: double; const Target: double = 1): boolean;
/// Reports a sum that is out of tolerance: an error that stops the calculation, or, when the
/// user has ticked "do not check that share values sum to 100%", a warning in the diagnostics.
procedure ReportShareSum(const BranchID, VariableID, RegionID, ScenarioID, YearID: integer; const Headline: string; const ExtraTxt: string = ''; const GotoSupportingScreen: integer = 0;
  const ErrorPage: integer = 0);
/// A Julia package LEAP could not confirm: a warning in the diagnostics, and the calculation carries on.
procedure WarnJuliaPackage(const BranchID, VariableID, RegionID, ScenarioID, YearID, PackageStat: integer; const PackageName: string; const MinVer, MaxVer, FoundVer: double);

implementation

uses
  LEAPUtil, gnugettext, System.Generics.Collections;

function IsShareCheckYear(const YearID: integer): boolean;
begin
  result := (YearID <= gl.FirstScenarioYear) or (YearID = gl.EndYear) or (YearID mod 5 = 0);
end;

function ShareSumOK(const Total: double; const Target: double = 1): boolean;
begin
  result := Abs(Total - Target) <= ShareSumTolerance * Abs(Target);
end;

procedure ReportShareSum(const BranchID, VariableID, RegionID, ScenarioID, YearID: integer; const Headline: string; const ExtraTxt: string = ''; const GotoSupportingScreen: integer = 0;
  const ErrorPage: integer = 0);
begin
  if gl.DontCheckShares then
    AddDiagNosticMessage(BranchID, VariableID, RegionID, ScenarioID, YearID, cmtWarning, Headline)
  else
    RaiseLPError(BranchID, RegionID, ScenarioID, YearID, VariableID, 0, Headline, ExtraTxt, true, true, false, GotoSupportingScreen, ErrorPage);
end;

var
  FDiagnosticTable: TDataSet;
  FCalcUI: ICalcUI;
  FDiagSink: TCalcDiagSink;
  // Headless dedup mirror: keys = '<branch>;<scenario>;<region>;<msgtype>'.
  // Stands in for the IDE table's Locate(...) so the sink delivers the same
  // deduped set the table would. Lazily created; cleared by ResetCalcDiagnostics.
  FDiagSeen: TDictionary<string, Boolean>;
  FJuliaWarningsLogged: string;

procedure InitCalcDiagnostics(ADiagnosticTable: TDataSet);
begin
  FDiagnosticTable := ADiagnosticTable;
end;

procedure InitCalcUI(ACalcUI: ICalcUI);
begin
  FCalcUI := ACalcUI;
end;

procedure InitCalcDiagSink(ASink: TCalcDiagSink);
begin
  FDiagSink := ASink;
end;

procedure ResetCalcDiagnostics;
begin
  if FDiagSeen <> nil then
    FDiagSeen.Clear;
end;

function DiagKey(const ABranch, AScenario, ARegion, AMsgType: integer): string;
begin
  Result := IntToStr(ABranch) + ';' + IntToStr(AScenario) + ';' +
            IntToStr(ARegion) + ';' + IntToStr(AMsgType);
end;

function DiagSeen(const ABranch, AScenario, ARegion, AMsgType: integer): boolean;
begin
  Result := (FDiagSeen <> nil) and
            FDiagSeen.ContainsKey(DiagKey(ABranch, AScenario, ARegion, AMsgType));
end;

procedure DiagMarkSeen(const ABranch, AScenario, ARegion, AMsgType: integer);
begin
  if FDiagSeen = nil then
    FDiagSeen := TDictionary<string, Boolean>.Create;
  FDiagSeen.AddOrSetValue(DiagKey(ABranch, AScenario, ARegion, AMsgType), True);
end;

procedure EmitDiagSink(const ABranch, ARegion, AScenario, AYear, AMsgType, AOrder: integer; const AMessage: string);
var
  Rec: TCalcDiagRecord;
begin
  if not Assigned(FDiagSink) then
    Exit;
  Rec.BranchID := ABranch;
  Rec.RegionID := ARegion;
  Rec.ScenarioID := AScenario;
  Rec.YearID := AYear;
  Rec.MsgType := AMsgType;
  Rec.Order := AOrder;
  Rec.Message := AMessage;
  FDiagSink(Rec);
end;

procedure RaiseLPError(BranchID, RegionID, ScenarioID, YearID, VariableID, ErrorCode: integer; Headline, Messagestring: string; ReportExpression: boolean = true; ReportYearScenario: boolean = true; ShowDebugTxt: boolean = false; GotoSupportingScreen: integer = 0; ErrorPage: integer = 0;
  ExtraFN: string = ''; IsCirc: boolean = false; HandleSilently: boolean = false; ForceReportVariable: boolean = false);
var
  E: ELEAPError;
begin
  E := ELEAPError.Create(Messagestring);
  E.Headline := Headline;
  E.ErrorCode := ErrorCode;
  E.BranchID := BranchID;
  E.ScenarioID := ScenarioID;
  E.YearID := YearID;
  E.VariableID := VariableID;
  E.RegionID := RegionID;
  E.ReportExpression := ReportExpression;
  E.ReportYearScenario := ReportYearScenario;
  E.ShowDebugTxt := ShowDebugTxt;
  E.ForceReportVariable := ForceReportVariable;
  E.ExtraFileName := Trim(ExtraFN);
  E.GotoSupportingScreen := GotoSupportingScreen;
  E.ErrorPage := ErrorPage;
  E.IsCircular := IsCirc;
  E.HandleSilently := HandleSilently;
  // Snapshot error context for post-calc navigation in the IDE
  gl.LastErrorMessage := Messagestring;
  gl.LastError.IsError := true;
  gl.LastError.Messagestring := Messagestring;
  gl.LastError.BranchID := BranchID;
  gl.LastError.VariableID := VariableID;
  gl.LastError.ScenarioID := ScenarioID;
  gl.LastError.RegionID := RegionID;
  gl.LastError.YearID := YearID;
  raise E;
end;

procedure AddDiagNosticMessage(const BranchID, VariableID, RegionID, ScenarioID, YearID: integer; const MsgType: TCalcMsgType; const TheMessage: string; AddSimilar: boolean = false);
var
  MType: integer;
begin
  // Only record messages during an active calculation run.
  // Interactive-mode messages (expression testing, Excel errors) are
  // handled by their own dialogs and should not pollute the diag table.
  if not gl.CalculatingLEAP then
    Exit;
  // Map TCalcMsgType to integer for storage. The numeric values match
  // DiagFrm's sort order: 0=warning, 1=error, 2=info. (Computed once; used by
  // both the IDE-table path and the headless-sink path.)
  case MsgType of
    cmtInformation:
      MType := 2;
    cmtError:
      MType := 1;
  else // cmtWarning
    MType := 0;
  end;
  if FDiagnosticTable <> nil then
    begin
      // ===== IDE path — behavior UNCHANGED (byte-identical to pre-sink). =====
      FDiagnosticTable.Active := true;
      FDiagnosticTable.Filtered := false;
      if TheMessage <> '' then
        with FDiagnosticTable do
          // Dedup: suppress repeated messages for the same branch/scenario/region/type,
          // except on decade boundaries (mod 10 = 0) which are always logged to give
          // the user periodic visibility, or when AddSimilar is explicitly requested.
          if (not AddSimilar) and Locate('BranchID;VariableID;ScenarioID;RegionID;MessageType', VarArrayOf([BranchID, VariableID, ScenarioID, RegionID, MType]), []) and ((YearID mod 10) <> 0) then
            begin
              // already warned about something similar
            end
          else
            begin
              Append;
              FieldByName('Order').AsInteger := gl.DiagOrder;
              FieldByName(BranchIDString).AsInteger := BranchID;
              FieldByName(VariableIDString).AsInteger := VariableID;
              FieldByName(ScenarioIDString).AsInteger := ScenarioID;
              FieldByName(RegionIDString).AsInteger := RegionID;
              FieldByName(YearIDString).AsInteger := YearID;
              FieldByName('MessageType').AsInteger := MType;
              FieldByName('Message').AsString := TheMessage;
              // Additive mirror to a sink if one is wired (no-op in the IDE,
              // which never wires a sink). Order = pre-increment value, as stored.
              EmitDiagSink(BranchID, RegionID, ScenarioID, YearID, MType, gl.DiagOrder, TheMessage);
              Inc(gl.DiagOrder);
              Post;
            end;
    end
  else if Assigned(FDiagSink) and (TheMessage <> '') then
    begin
      // ===== Headless path — no TDataSet; deliver to the sink instead of
      // discarding. The dedup decision replicates the IDE table's Locate(...)
      // + decade-boundary rule (via FDiagSeen) so the sink receives the same
      // deduped set the table would.
      if (not AddSimilar) and DiagSeen(BranchID, ScenarioID, RegionID, MType) and ((YearID mod 10) <> 0) then
        Exit;
      DiagMarkSeen(BranchID, ScenarioID, RegionID, MType);
      EmitDiagSink(BranchID, RegionID, ScenarioID, YearID, MType, gl.DiagOrder, TheMessage);
      Inc(gl.DiagOrder);
    end;
end;

function CalcConfirm(const Msg, DlgID: string; DefaultYes: boolean; DlgType: TCalcMsgType = cmtWarning): boolean;
begin
  if Assigned(FCalcUI) then
    result := FCalcUI.Confirm(Msg, DlgID, DefaultYes, DlgType)
  else
    result := DefaultYes; // headless fallback
end;

function CalcConfirmRetry(const Msg: string): TCalcRetryResult;
begin
  if Assigned(FCalcUI) then
    result := FCalcUI.ConfirmRetry(Msg)
  else
    result := crrClose; // headless: propagate the error, don't loop on blind retries
end;

// LEAP's list of Julia packages can be wrong when Julia itself is fine (for example when the
// package list was read without NEMO's depot), so this no longer stops the calculation. If the
// package really is missing, NEMO reports that itself when it runs. The list LEAP saw goes in
// LEAP.log once per package, to show what the check was looking at. CGH 2026-11-05
procedure WarnJuliaPackage(const BranchID, VariableID, RegionID, ScenarioID, YearID, PackageStat: integer; const PackageName: string; const MinVer, MaxVer, FoundVer: double);
var
  Msg: string;
begin
  if PackageStat = SolverPluginMissing then
    Msg := Format(_('The Julia plugin for %s may not be installed.'), [PackageName])
  else
    Msg := SolverStatMessage(PackageStat, PackageName, MinVer, MaxVer, FoundVer);
  Msg := Msg + ' ' + _('LEAP will try to calculate anyway.');
  AddDiagNosticMessage(BranchID, VariableID, RegionID, ScenarioID, YearID, cmtWarning, Msg);
  if Pos('|' + PackageName + '|', FJuliaWarningsLogged) = 0 then
    begin
      FJuliaWarningsLogged := FJuliaWarningsLogged + '|' + PackageName + '|';
      LogMsg(Msg + ' Julia packages found: ' + GetJuliaPackagesSummary + '. JULIA_DEPOT_PATH=' + GetEnvironmentVariable('JULIA_DEPOT_PATH'));
      // Once per package per session, and never when automated. A worker has no CalcUI, so
      // CalcAlert does nothing there; LEAP itself still shows it when it checks. CGH 2026-11-05
      if not gl.IsAutomated then
        CalcAlert(Msg, 'JuliaPluginMayBeMissing', cmtWarning);
    end;
end;

procedure CalcAlert(const Msg, DlgID: string; DlgType: TCalcMsgType = cmtWarning);
begin
  if Assigned(FCalcUI) then
    FCalcUI.Alert(Msg, DlgID, DlgType);
end;

procedure CalcShowDiagnostics;
begin
  if Assigned(FCalcUI) then
    FCalcUI.ShowDiagnostics;
end;

procedure CalcRunScript(const ScriptName, ScriptPath: string; ScenarioID: integer);
begin
  if Assigned(FCalcUI) then
    FCalcUI.RunScript(ScriptName, ScriptPath, ScenarioID);
end;

procedure CalcElabClear;
begin
  if Assigned(FCalcUI) then
    FCalcUI.ElabClear;
end;

procedure CalcElabAdd(const Line: string);
begin
  if Assigned(FCalcUI) then
    FCalcUI.ElabAdd(Line);
end;

initialization

finalization
  FreeAndNil(FDiagSeen);   // nil in the IDE (table path); frees the worker's mirror

end.
