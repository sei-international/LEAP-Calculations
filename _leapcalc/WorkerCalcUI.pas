// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       WorkerCalcUI
//  Purpose:    LEAPCalc's stand-in for the screens of the LEAP program: messages go to its log instead.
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

unit WorkerCalcUI;

// ---------------------------------------------------------------------------
// Headless ICalcUI for LEAPCalc.exe.
//
// WHY THIS EXISTS -- it closes a silent hole, it does not add a feature.
//
//   CalcDiagnostics dispatches ICalcUI calls only when an implementation is
//   wired, and returns quietly when one is not. That is right for the
//   presentation members (Alert, ElabAdd, ShowDiagnostics): a worker has no
//   screen, and nothing about the RESULT changes if they do nothing.
//
//   RunScript is not like that. It runs a user's "Before Transformation"
//   script, dispatched from inside the calculation (TranCalc.MainCalculation).
//   With no implementation wired, a worker skipped that script and carried on,
//   so the same model calculated serially and in parallel could produce
//   DIFFERENT NUMBERS with nothing reported. Silence there is a wrong answer,
//   not a missing convenience.
//
//   MainForm now gates such areas to serial before any worker is spawned, so
//   in normal use this never fires. It exists for the case where that gate is
//   wrong or is bypassed: better a calculation that stops and says why than one
//   that quietly returns different results.
//
// The rest of the interface keeps the headless behavior the engine already
// documents: Confirm takes the default, ConfirmRetry closes so the error
// propagates rather than looping with nobody to answer, and the display
// members do nothing.
// ---------------------------------------------------------------------------

interface

uses
  CalcDiagnostics;

/// Factory for the worker's ICalcUI. Wire with InitCalcUI(CreateWorkerCalcUI)
/// during worker startup.
function CreateWorkerCalcUI: ICalcUI;

implementation

uses
  System.SysUtils;

type
  TWorkerCalcUI = class(TInterfacedObject, ICalcUI)
    function Confirm(const Msg, DlgID: string; DefaultYes: boolean;
      DlgType: TCalcMsgType = cmtWarning): boolean;
    function ConfirmRetry(const Msg: string): TCalcRetryResult;
    procedure ShowDiagnostics;
    procedure RunScript(const ScriptName, ScriptPath: string; ScenarioID: integer);
    procedure Alert(const Msg, DlgID: string; DlgType: TCalcMsgType = cmtWarning);
    procedure ElabClear;
    procedure ElabAdd(const Line: string);
  end;

function CreateWorkerCalcUI: ICalcUI;
begin
  Result := TWorkerCalcUI.Create;
end;

function TWorkerCalcUI.Confirm(const Msg, DlgID: string; DefaultYes: boolean;
  DlgType: TCalcMsgType = cmtWarning): boolean;
begin
  // Nobody to ask: take the default the caller nominated.
  Result := DefaultYes;
end;

function TWorkerCalcUI.ConfirmRetry(const Msg: string): TCalcRetryResult;
begin
  // Close, so the error propagates to the leader. Retrying forever with no
  // user to break the loop would hang the whole calculation.
  Result := crrClose;
end;

procedure TWorkerCalcUI.ShowDiagnostics;
begin
  // No viewer in a worker.
end;

procedure TWorkerCalcUI.RunScript(const ScriptName, ScriptPath: string;
  ScenarioID: integer);
// The one member that must NOT be a no-op. See the unit header.
begin
  if trim(ScriptPath) = '' then
    Exit;   // nothing configured -- the same no-op the host performs
  raise Exception.CreateFmt(
    'The "%s" script cannot run during a parallel calculation. ' +
    'Calculate this area with parallel calculations turned off.',
    [ScriptName]);
end;

procedure TWorkerCalcUI.Alert(const Msg, DlgID: string; DlgType: TCalcMsgType = cmtWarning);
begin
  // Advisory only, and there is no screen. Deliberately silent.
end;

procedure TWorkerCalcUI.ElabClear;
begin
  // Expression elaboration is an interactive trace; nothing to show here.
end;

procedure TWorkerCalcUI.ElabAdd(const Line: string);
begin
end;

end.
