// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcScripting
//  Purpose:    The interface through which the calculations reach the script engine that runs a model's scripts.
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

unit CalcScripting;

// ---------------------------------------------------------------------------
// Calc-engine COM scripting abstraction.
//
// ExpressionUnit's CALL() function requires two host-owned resources to
// initialise TScriptControl instances:
//   1. A THandle (SitehWnd) for the script engine's message loop
//   2. An IDispatch (LEAPAuto) to expose the LEAP automation object
//
// ICalcScripting decouples ExpressionUnit from MainForm by surfacing these
// two values through an injectable interface. The IDE injects
// TCalcScriptingImpl (which delegates to Mainfrm.Handle / Mainfrm.LEAPAuto).
// The headless worker (LEAPCalc.exe) leaves the dispatcher unwired;
// CALL()-containing expressions return 0 / nil and callers must handle
// gracefully.
//
// Lifecycle: Host calls InitCalcScripting(impl) once at startup, before any
// expression containing CALL() is evaluated.
// ---------------------------------------------------------------------------

interface

type
  ICalcScripting = interface
    ['{A1B2C3D4-E5F6-4A7B-8C9D-0E1F2A3B4C5D}']

    /// Host window handle for TScriptControl.SitehWnd.
    /// Returns 0 when running headless (no window available).
    function GetHostHandle: THandle;

    /// LEAP automation object exposed to scripts as "LEAP".
    /// Returns nil when running headless.
    function GetLEAPAuto: IDispatch;
  end;

/// Inject the scripting implementation. Called once at startup.
procedure InitCalcScripting(AScripting: ICalcScripting);

// ---------------------------------------------------------------------------
// Module-level dispatchers.
// Nil-safe: return 0 / nil when no implementation is wired (headless).
// ---------------------------------------------------------------------------

function CalcGetHostHandle: THandle;
function CalcGetLEAPAuto: IDispatch;

implementation

var
  FScripting: ICalcScripting;

procedure InitCalcScripting(AScripting: ICalcScripting);
begin
  FScripting := AScripting;
end;

function CalcGetHostHandle: THandle;
begin
  if Assigned(FScripting) then
    result := FScripting.GetHostHandle
  else
    result := 0;
end;

function CalcGetLEAPAuto: IDispatch;
begin
  if Assigned(FScripting) then
    result := FScripting.GetLEAPAuto
  else
    result := nil;
end;

end.
