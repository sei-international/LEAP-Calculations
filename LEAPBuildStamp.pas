// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       LEAPBuildStamp
//  Purpose:    The build stamp by which LEAP checks that LEAPCalc was built from the same source.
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

unit LEAPBuildStamp;

{ Single source of truth for the build stamp shared by LEAP.exe and LEAPCalc.exe.

  The const VALUES are not stored here or anywhere in the git repo. At build time the
  Delphi PreBuildEvent runs Build\Generate-LEAPBuildStamp.ps1, which hashes the source
  tree and writes LEAPBuildStamp.inc (git-ignored) - the const block included just below.

  BOTH projects run that PreBuildEvent, and the script rewrites the .inc ONLY when the
  hash changes. So two binaries built minutes apart from the same sources carry identical
  values, and a binary built after a source edit carries a different one. That is what
  lets LEAP.exe decide, at runtime, whether the LEAPCalc.exe next to it is a matching
  build (see LEAPCalcCheck.pas) - and refuse to hand it work when it is not.

  BuildStampHash is the only value compared. BuildStampUTC / BuildStampFiles exist so a
  log line or bug report can say WHEN and over how much source, for a human.

  An empty BuildStampHash means the generator failed; the runtime check treats that as
  unverifiable and falls back to serial calculation. It never passes as a match. }

interface

const
{$I LEAPBuildStamp.inc}

implementation

end.
