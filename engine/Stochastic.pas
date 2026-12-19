// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       Stochastic
//  Purpose:    The state of a stochastic calculation and the random samples used by the Vary function.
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

unit Stochastic;

// Run state for LEAP's stochastic (Monte Carlo) calculations, and the sample that
// the Vary expression function uses.
//
// A stochastic calculation runs each selected scenario several times. Each run
// is a temporary child scenario of the base scenario; the base scenario itself
// is run 0, the deterministic run. The calculation dispatcher sets
// StochasticRunIndex before a run is evaluated (in LEAPCalc, from the command
// line), and Vary reads it: run 0 returns the deterministic value, run k > 0
// returns a sample.
//
// Samples carry no random-generator state. A sample is a hash of
//   (seed, run, call site [, group] [, year])
// turned into a uniform U in (0,1), so the same Vary at the same place gives
// the same value in every year of a run, in any process, in any evaluation
// order. The call site is the expression text being evaluated plus the
// position of the Vary call inside it, which the parser hands over just before
// it calls a string function (see StExprLEAP.GetFunction). That identity does
// not include the scenario, because the run scenarios inherit the expression
// from the base scenario and only the run index should separate them.
//
// VaryGroup("Name", ...) replaces the call site with the group name, so every
// Vary inside it shares one U per run (rank correlation 1, or -1 with the
// inverse flag). Groups nest; the innermost wins.
//
// The seed is the scenario's "Random Seed" root-Area variable (RandomSeedID),
// read into TScenarioRecord.RandomSeed and set here, with the run index, by the
// scenario loop in MainForm.CalculateLEAP and by LEAPCalc for each cell. The run
// scenarios themselves are made by StochasticRuns.pas.
//
// CGH 2026-10-25

interface

uses
  SysUtils, Classes, Generics.Collections, Generics.Defaults, Distributions;

var
  StochasticRunIndex: integer = 0; // 0 = standard (deterministic) calculation
  StochasticSeed: Int64 = 0;
  // Latin Hypercube sampling: the number of runs the sample is spread over, or 0 for plain
  // Monte Carlo. Set with the run index (LEAPUtil.StochasticLatinRunCount); known only under
  // the fixed-runs rule. CGH 2026-10-26
  StochasticLatinRuns: integer = 0;

function StochasticActive: boolean; inline;

// Set by the expression parser right before it calls a string function, so the
// function can know where in which expression it was called from.
var
  CurrentStrFnExpression: string = '';
  CurrentStrFnPosition: integer = 0;

procedure PushVaryGroup(const Name: string; Inverse: boolean);
procedure PopVaryGroup;
function InVaryGroup: boolean;

// Every sample of a run is recorded (RecordVarySample), and written to a file when the run's
// scenario has been calculated (FlushVarySamples: one line per sample, '|'-separated:
// BranchID|VariableID|RegionID|YearID|Site|Group|U|Value|Label, YearID -1 unless Annual).
// StochasticStats keeps the file with the run's bins, and the Uncertainty Report reads it to
// rank the inputs by their effect on a result. CGH 2026-10-26
procedure RecordVarySample(BranchID, VariableID, RegionID, YearID: integer; Annual: boolean; const U, Value: Double; const DistLabel: string);
procedure FlushVarySamples(const FileName: string); // appends, then clears
procedure ClearVarySamples;

// The (branch, variable, region) places a Vary was sampled at in the run so far, each once
type
  TVarySite = record
    BranchID, VariableID, RegionID: integer;
  end;
function VarySampleSites: TArray<TVarySite>;

// The uniform sample for one Vary call in the current run. Annual adds the year, so
// the value changes from year to year instead of being held for the whole run.
//
// With StochasticLatinRuns = N > 0 (Latin Hypercube), the N runs of one call site take
// one value each from the N equal slices of (0,1), in an order that is a hash-made
// permutation of the site: run k gets (rank_k + fraction) / N. The ranks of a site are
// found once per process (a sort of N hashes) and cached.
function VarySampleU(BranchID, VariableID, RegionID, YearID: integer; Annual: boolean): Double;

implementation

type
  TVaryGroup = record
    Name: string; // lowercased
    Inverse: boolean;
  end;

var
  GroupStack: array of TVaryGroup;
  GroupDepth: integer = 0;

function StochasticActive: boolean;
begin
  Result := StochasticRunIndex > 0;
end;

procedure PushVaryGroup(const Name: string; Inverse: boolean);
begin
  if GroupDepth >= Length(GroupStack) then
    SetLength(GroupStack, GroupDepth + 4);
  GroupStack[GroupDepth].Name := LowerCase(Trim(Name));
  GroupStack[GroupDepth].Inverse := Inverse;
  Inc(GroupDepth);
end;

procedure PopVaryGroup;
begin
  if GroupDepth > 0 then
    Dec(GroupDepth);
end;

function InVaryGroup: boolean;
begin
  Result := GroupDepth > 0;
end;

type
  TRankArray = array of integer;
  THashRank = record
    H: UInt64;
    J: integer;
  end;

var
  RankCache: TDictionary<UInt64, TRankArray> = nil;
  RankCacheRuns: integer = 0;
  Samples: TDictionary<string, string> = nil; // key -> the line to write

procedure RecordVarySample(BranchID, VariableID, RegionID, YearID: integer; Annual: boolean; const U, Value: Double; const DistLabel: string);
var
  Key, Group, Lab: string;
  FS: TFormatSettings;
  Y: integer;
begin
  if Samples = nil then
    Samples := TDictionary<string, string>.Create;
  FS := TFormatSettings.Create('en-US');
  Group := '';
  if GroupDepth > 0 then
    Group := GroupStack[GroupDepth - 1].Name;
  if Annual then
    Y := YearID
  else
    Y := -1;
  Key := Format('%d|%d|%d|%d|%d|%s', [BranchID, VariableID, RegionID, Y, CurrentStrFnPosition, Group]);
  Lab := StringReplace(DistLabel, '|', '/', [rfReplaceAll]);
  Samples.AddOrSetValue(Key, Format('%d|%d|%d|%d|%d|%s|%s|%s|%s', [BranchID, VariableID, RegionID, Y, CurrentStrFnPosition, Group, FloatToStr(U, FS), FloatToStr(Value, FS), Lab]));
end;

procedure FlushVarySamples(const FileName: string);
var
  L: TStringList;
  Line: string;
begin
  if (Samples = nil) or (Samples.Count = 0) then
    exit;
  L := TStringList.Create;
  try
    if FileExists(FileName) then
      L.LoadFromFile(FileName);
    for Line in Samples.Values do
      L.Add(Line);
    L.SaveToFile(FileName);
  finally
    L.Free;
    Samples.Clear;
  end;
end;

procedure ClearVarySamples;
begin
  if Samples <> nil then
    Samples.Clear;
end;

function VarySampleSites: TArray<TVarySite>;
var
  Key, Site: string;
  Parts: TArray<string>;
  Seen: TDictionary<string, integer>;
  n: integer;
begin
  SetLength(Result, 0);
  if Samples = nil then
    exit;
  Seen := TDictionary<string, integer>.Create;
  try
    for Key in Samples.Keys do
      begin
        Parts := Key.Split(['|']);
        if Length(Parts) < 3 then
          continue;
        Site := Parts[0] + '|' + Parts[1] + '|' + Parts[2];
        if Seen.ContainsKey(Site) then
          continue;
        Seen.Add(Site, 0);
        n := Length(Result);
        SetLength(Result, n + 1);
        Result[n].BranchID := StrToIntDef(Parts[0], -1);
        Result[n].VariableID := StrToIntDef(Parts[1], -1);
        Result[n].RegionID := StrToIntDef(Parts[2], -1);
      end;
  finally
    Seen.Free;
  end;
end;

function LatinRank(const Site: UInt64; const N, Run: integer): integer;
// The slice (0..N-1) that run Run (1..N) takes at this site
var
  Ranks: TRankArray;
  Keys: array of THashRank;
  j: integer;
begin
  if (RankCache = nil) or (RankCacheRuns <> N) then
    begin
      RankCache.Free;
      RankCache := TDictionary<UInt64, TRankArray>.Create;
      RankCacheRuns := N;
    end;
  if not RankCache.TryGetValue(Site, Ranks) then
    begin
      SetLength(Keys, N);
      for j := 1 to N do
        begin
          Keys[j - 1].H := Hash64Combine(Hash64Combine(Site, 7), UInt64(j));
          Keys[j - 1].J := j;
        end;
      TArray.Sort<THashRank>(Keys, TComparer<THashRank>.Construct(
        function(const A, B: THashRank): integer
        begin
          if A.H < B.H then
            Result := -1
          else if A.H > B.H then
            Result := 1
          else
            Result := A.J - B.J;
        end));
      SetLength(Ranks, N);
      for j := 0 to N - 1 do
        Ranks[Keys[j].J - 1] := j;
      RankCache.Add(Site, Ranks);
    end;
  if (Run >= 1) and (Run <= N) then
    Result := Ranks[Run - 1]
  else
    Result := (Run - 1) mod N;
end;

function VarySampleU(BranchID, VariableID, RegionID, YearID: integer; Annual: boolean): Double;
var
  H: UInt64;
begin
  // the call site first, without the run, so the Latin Hypercube ranks can be keyed by it
  H := Hash64Offset;
  H := Hash64Combine(H, UInt64(StochasticSeed));
  if GroupDepth > 0 then
    begin
      // one sample for the whole group, whatever branch, variable or region asks
      H := Hash64Combine(H, 1);
      H := Hash64Str(H, GroupStack[GroupDepth - 1].Name);
    end
  else
    begin
      H := Hash64Combine(H, 2);
      H := Hash64Combine(H, UInt64(BranchID));
      H := Hash64Combine(H, UInt64(VariableID));
      H := Hash64Combine(H, UInt64(RegionID));
      H := Hash64Str(H, CurrentStrFnExpression);
      H := Hash64Combine(H, UInt64(CurrentStrFnPosition));
    end;
  if Annual then
    H := Hash64Combine(H, UInt64(YearID));
  if StochasticLatinRuns > 1 then
    Result := (LatinRank(H, StochasticLatinRuns, StochasticRunIndex) + Hash64ToUnit(Hash64Combine(H, UInt64(StochasticRunIndex)))) / StochasticLatinRuns
  else
    Result := Hash64ToUnit(Hash64Combine(H, UInt64(StochasticRunIndex)));
  if (GroupDepth > 0) and GroupStack[GroupDepth - 1].Inverse then
    Result := 1 - Result;
end;

initialization

finalization
  RankCache.Free;
  Samples.Free;

end.
