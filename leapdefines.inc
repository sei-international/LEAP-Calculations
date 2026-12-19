// LEAP: Low Emissions Analysis Platform. Calculation engine (LEAPCalc).
// https://leap.sei.org
// Author: Charles Heaps (leap@sei.org)
// Copyright (c) Stockholm Environment Institute
//
// Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in
// compliance with the License. You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software distributed under the License is
// distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and limitations under the License.

// ---------------------------------------------------------------------------
// LEAP compile-gate conventions (LEAP.exe vs LEAPCalc.exe)
// ---------------------------------------------------------------------------
//
// Symbol aliasing:
//   LEAPHEADLESS  defined in LEAPCalc.dproj only
//   LEAPGUI       defined here when NOT LEAPHEADLESS (IDE build)
//
// Gate family A — shared calc units (include this file):
//   {$IFDEF LEAPGUI} ... {$ENDIF}     IDE-only imports / code
//   {$IFDEF LEAPGUI} Tee {$ELSE} LEAPViewTypes {$ENDIF}  type swap (worker stubs)
//
// Gate family B — COM API units (API/Auto_*.pas):
//   {$IFNDEF LEAPHEADLESS} TAutoObjectFactory.Create ... {$ENDIF}
//   (or {$IFDEF LEAPGUI} after adding {$I LEAPDEFINES.INC} to the unit)
//
// uses-clause layout (interface and implementation separately):
//   1. Shared units (both hosts)
//   2. View/chart type swap block (if any)
//   3. Single IDE-only {$IFDEF LEAPGUI} block — merge peppered gates into one
//   Never trail a comma before {$ENDIF} (worker would see "Unit, ;").
//
// Body-level gates: prefer block form when 3+ consecutive GUI-only lines;
// keep single-line gates for one-off calls (Mainfrm.foo).
// ---------------------------------------------------------------------------

{$IFNDEF LEAPHEADLESS}{$DEFINE LEAPGUI}{$ENDIF}

//Uncomment this to use ExcMagic
//Leave off if using AQTime?

//Not using ExcMagic any more - moving to MadExcept which supports 32/64 and FogBugz
//{$IFNDEF WIN64}
//  {$DEFINE USEEXMAGIC}
//{$ENDIF}
