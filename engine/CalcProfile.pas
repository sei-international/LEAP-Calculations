// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcProfile
//  Purpose:    Optional timing and counting of the steps of a calculation, to find where time is spent.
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

unit CalcProfile;

// TEMPORARY MEASUREMENT SCAFFOLDING -- Phase 0 of the expression-value-cache
// investigation. Not a feature. Delete once the numbers are in and the decision
// is made.
//
// The question it exists to answer: how much of a calculation is spent inside
// StExprLEAP.AnalyzeExpression?
//
// That one number bounds the entire idea. TStExpressionLEAP.Expression is a
// plain field -- assigning it parses nothing -- and AnalyzeExpression resets to
// position 1 and runs a full recursive-descent pass over the string on EVERY
// call. CalcVar calls it once per YEAR, so a 46-year model re-parses each
// non-constant expression 46 times. If all of that is 5% of a calculation then
// no amount of dependency tracking or persistent value caching is worth
// building; if it is 40% then the prize is real.
//
// Everything is behind ProfilingOn, which reads a marker file ONCE. When the
// marker is absent every hook below is a single boolean test.

interface

type
  // How CalcVar classified an expression, counted as it was actually used --
  // not re-derived afterwards, so this reflects what the calculation really
  // did. The caveat (2026-08-09) is that the kResultRef /
  // kNotConstantNotResultRef split may not be trustworthy, which is why
  // ProfNoteClassifyCheck exists to cross-examine it independently.
  TProfClass = (pcConstant, pcResultRef, pcOther);

// Read once from <LEAP Areas>\_LEAP_PROFILE_EXPR, the same marker convention
// CalcOrchestrator uses for _LEAP_FORCE_SERIAL.
function ProfilingOn: boolean;

// The classifier cross-check is a SEPARATE marker (_LEAP_PROFILE_CLASSCHECK)
// because it re-reads expressions and walks references, which inflates the
// calculation's wall clock and would therefore understate the very parse share
// the other run exists to measure. Two runs, one number each.
function ProfClassCheckOn: boolean;

procedure ProfReset;

// AnalyzeExpression: call count and total ticks.
// Not inlined: an inline routine in the interface cannot touch this unit's
// own variables. Two plain calls per parse is ~50 ns against a parse that
// costs microseconds -- worth noting when reading the share, not worth
// contorting the code for.
procedure ProfEnterParse(out T0: Int64);
procedure ProfLeaveParse(const T0: Int64);

// GetVarResultX is the funnel every variable reference and every value-reading
// function passes through, so timing it separates the two things
// AnalyzeExpression does:
//
//   READING THE EXPRESSION TEXT -- walking "Growth(Pop:Activity Level/100)"
//     character by character to work out what it says. LEAP redoes this from
//     scratch for every year. Storing the expression in a pre-digested form
//     would do it once instead.
//
//   FETCHING THE VALUES IT REFERS TO -- actually going and getting
//     Pop:Activity Level for that year. This happens once per year whatever
//     form the expression is stored in, so no amount of pre-digesting removes
//     it.
//
// Only the first is what "compiling" expressions would save. Both are measured
// exclusive of each other and of nested parses, so they sum to the engine
// total.
procedure ProfEnterCallback(out T0: Int64);
procedure ProfLeaveCallback(const T0: Int64);

// One CalcVar evaluation of a non-constant expression, covering NumYears years.
procedure ProfNoteEval(const NumYears: Integer);
procedure ProfNoteClass(const C: TProfClass);

// Spot-check support. The class counts are classification EVENTS -- the same
// expression is classified once per branch x variable x region x scenario, and
// Africa has 54 regions -- so they say nothing about how many distinct
// expressions actually reference results. ExprKey de-duplicates; Detail is kept
// for the first few so they can be looked up in the model by name.
procedure ProfSampleResultRef(const ExprKey, Detail: string);
// True while more samples are still wanted, so the caller can skip the cost of
// building Detail (which un-compiles the expression) once we have enough.
// The headline for the caching design: of the DISTINCT expressions in the
// model, how many genuinely end up reading a calculated result? Those are the
// only ones a value cache could never hold.
procedure ProfNoteExprSeen(const ExprKey: string; const ReachesResult: boolean;
  const Detail: string);

function ProfWantsResultRefSample: boolean;

// Independent second opinion on the classifier: Agreed=False means CalcVar's
// classification disagreed with a direct test of the same expression.
procedure ProfNoteClassifyCheck(const Agreed, DerivedHere: boolean; const Detail: string);

// Whole-calculation wall clock, so parse time can be expressed as a share.
procedure ProfCalcStart;
procedure ProfCalcEnd;

// Every ZapTempResults, with the parse work done since the previous one --
// which is what a scoped invalidation would have had the chance to save.
procedure ProfNoteZap;

// One CalcVar-per-row refresh of a displayed cell (GridForm calls UpdateResult
// for every row it paints).
procedure ProfNoteUpdateResult;

// Call at the END of a screen refresh. Appends ONE line giving the parse work
// that refresh cost, then starts a new window. This is the Analysis-view
// number: UpdateResult never consults the memory store, so every visible row is
// recomputed on every refresh and this counts what that costs.
procedure ProfNoteRefresh(const What: string);

// Writes the report beside LEAP.log. Safe to call when profiling is off (does
// nothing).
procedure ProfDump(const Reason: string);

// BLOCK TIMING -- Phase 0 of the sector-aware recalculation investigation
// (_scratch/sector-aware-recalc-plan.md, 2026-10-22). Also temporary.
//
// The question: how does a calculation's wall clock split between the Demand
// pass, the Supply pass (Transformation + Resources), Non-Energy, IBC and
// Indicators? If a Transformation-only edit could skip Demand, this says what
// it would save. Separate marker (_LEAP_PROFILE_BLOCKS) from the expression
// profile above, because that one inflates the wall clock it measures and this
// one must not. A handful of QueryPerformanceCounter calls per region-year is
// nothing beside the work they bracket.
//
// Time is EXCLUSIVE: a block nested inside another (the optimization path runs
// Demand inside its LP loop) is charged to itself, not to its parent. Whatever
// is left of the wall clock is "other": setup, saving results, scripts.
type
  TProfBlock = (pbDemand, pbSupply, pbNonEnergy, pbIBC, pbIndicators, pbSaveResults, pbLoadResults, pbSaveStruc);

function ProfBlocksOn: boolean;
procedure ProfBlockEnter(const B: TProfBlock);
procedure ProfBlockLeave;
// Call at the start of each scenario so the report can show the split per
// scenario as well as in total.
procedure ProfBlockScenario(const ScenarioID: Integer; const ScenarioName: string);
// Writes LEAP_blockprofile.log beside LEAP.log and one summary line to LEAP.log.
procedure ProfBlockDump(const Reason: string);

// NAMED SUB-TIMERS, for the pieces inside or between the blocks: per-scenario
// setup steps, the IBC stages, anything that needs a number without an enum
// entry. Exclusive time like the blocks, on their own stack, so they neither
// disturb the block totals nor need to nest tidily with them. Same marker.
procedure ProfSubEnter(const Name: string);
procedure ProfSubLeave;

implementation

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.Generics.Defaults, System.Math, Winapi.Windows, LEAPUtil;

var
  gChecked: boolean = False;
  gOn: boolean = False;
  gClassChecked: boolean = False;
  gClassOn: boolean = False;
  gFreq: Int64 = 0;

  gParseCalls: Int64 = 0;
  gParseTicks: Int64 = 0;        // EXCLUSIVE (self) time: lexing + dispatch
  gCbCalls: Int64 = 0;
  gCbTicks: Int64 = 0;           // EXCLUSIVE (self) time: model lookups
  gParseTopTicks: Int64 = 0;     // INCLUSIVE time of outermost calls only
  gDepth: Integer = 0;
  gMaxDepth: Integer = 0;
  gChildTicks: array [0 .. 255] of Int64;
  gEvalCount: Int64 = 0;      // CalcVar non-constant evaluations
  gEvalYears: Int64 = 0;      // years covered by those evaluations
  gClass: array [TProfClass] of Int64;
  gCheckAgree: Int64 = 0;
  gCheckDisagree: Int64 = 0;
  // Split by WHERE the classification came from. A kNotAnalyzed expression is
  // classified here from PrepExpression, whose '@F'/'@V' tokens PrepExprForEval
  // has already rewritten -- so MyAnalyzeExpr's Pos(fnPrefix) and
  // Pos(VarRefPrefix) tests can both fail on an expression that really does
  // reference results. If the disagreements cluster in this bucket, that is a
  // real classifier bug and not a quirk of the check.
  gCheckDerivedHere: Int64 = 0;
  gCheckDerivedDisagree: Int64 = 0;
  gCheckSamples: TStringList = nil;
  gRRSamples: TStringList = nil;      // readable examples, first few only
  gRRDistinct: TStringList = nil;     // distinct expression texts, for the count
  gAllDistinct: TStringList = nil;    // every distinct expression text seen
  gTrueRRDistinct: TStringList = nil; // ...that genuinely reach a result variable
  gTrueRRSamples: TStringList = nil;

  gCalcTicks: Int64 = 0;
  gCalcT0: Int64 = 0;

  gUpdateResults: Int64 = 0;
  gRefreshes: Int64 = 0;
  gParseCallsAtLastRefresh: Int64 = 0;
  gParseTicksAtLastRefresh: Int64 = 0;
  gUpdResAtLastRefresh: Int64 = 0;

  gZaps: Int64 = 0;
  gParseCallsAtLastZap: Int64 = 0;
  gParseTicksAtLastZap: Int64 = 0;
  gZapLostCalls: Int64 = 0;
  gZapLostTicks: Int64 = 0;

type
  TBlockTicks = array [TProfBlock] of Int64;
  TBlockFrame = record
    Block: TProfBlock;
    T0: Int64;
    ChildTicks: Int64; // time spent in nested blocks, taken off this one
  end;
  TBlockScenario = record
    ScenarioID: Integer;
    Name: string;
    Ticks: TBlockTicks;
    T0: Int64;   // when the scenario started
    T1: Int64;   // when the next scenario started, or the dump
  end;

var
  gBlockChecked: boolean = False;
  gBlockOn: boolean = False;
  gBlockFreq: Int64 = 0;
  gBlockCalcT0: Int64 = 0;
  gBlockTotal: TBlockTicks;
  gBlockStack: array [0 .. 15] of TBlockFrame;
  gBlockDepth: Integer = 0;
  gBlockScen: array of TBlockScenario;

type
  TSubFrame = record
    Name: string;
    T0: Int64;
    ChildTicks: Int64;
  end;
  TSubTotal = record
    Ticks: Int64;
    Calls: Int64;
  end;

var
  gSubStack: array [0 .. 31] of TSubFrame;
  gSubDepth: Integer = 0;
  gSubTotals: TDictionary<string, TSubTotal> = nil;

function ProfilingOn: boolean;
begin
  if not gChecked then
    begin
      gChecked := True;
      try
        gOn := FileExists(Gl.LEAPAreasFolder + '_LEAP_PROFILE_EXPR');
      except
        gOn := False;
      end;
      if gOn then
        begin
          QueryPerformanceFrequency(gFreq);
          if gCheckSamples = nil then
            gCheckSamples := TStringList.Create;
          if gRRSamples = nil then
            gRRSamples := TStringList.Create;
          if gRRDistinct = nil then
            begin
              gRRDistinct := TStringList.Create;
              gRRDistinct.Sorted := True;
              gRRDistinct.Duplicates := dupIgnore;
            end;
          if gAllDistinct = nil then
            begin
              gAllDistinct := TStringList.Create;
              gAllDistinct.Sorted := True;
              gAllDistinct.Duplicates := dupIgnore;
            end;
          if gTrueRRDistinct = nil then
            begin
              gTrueRRDistinct := TStringList.Create;
              gTrueRRDistinct.Sorted := True;
              gTrueRRDistinct.Duplicates := dupIgnore;
            end;
          if gTrueRRSamples = nil then
            gTrueRRSamples := TStringList.Create;
        end;
    end;
  Result := gOn;
end;

function ProfClassCheckOn: boolean;
begin
  if not gClassChecked then
    begin
      gClassChecked := True;
      try
        gClassOn := ProfilingOn and
                    FileExists(Gl.LEAPAreasFolder + '_LEAP_PROFILE_CLASSCHECK');
      except
        gClassOn := False;
      end;
    end;
  Result := gClassOn;
end;

// One shared frame stack for both kinds. A frame records what its children
// consumed and subtracts it on the way out, so parse frames and callback frames
// never absorb each other's time however deeply they interleave -- and they do
// interleave: a callback can start a whole new parse beneath it.
procedure _EnterFrame(out T0: Int64);
begin
  T0 := 0;
  if not gOn then Exit;
  if gDepth <= High(gChildTicks) then
    gChildTicks[gDepth] := 0;
  Inc(gDepth);
  if gDepth > gMaxDepth then
    gMaxDepth := gDepth;
  QueryPerformanceCounter(T0);
end;

function _LeaveFrame(const T0: Int64; out Elapsed: Int64): Int64;
// Returns this frame's SELF ticks and, via Elapsed, its inclusive ticks.
begin
  Result := 0;
  Elapsed := 0;
  if not gOn then Exit;
  QueryPerformanceCounter(Elapsed);
  Elapsed := Elapsed - T0;
  Dec(gDepth);
  if gDepth < 0 then gDepth := 0;      // an exception unwound past an Enter
  Result := Elapsed;
  if gDepth <= High(gChildTicks) then
    Dec(Result, gChildTicks[gDepth]);
  if Result < 0 then Result := 0;
  if gDepth = 0 then
    Inc(gParseTopTicks, Elapsed)
  else if (gDepth - 1) <= High(gChildTicks) then
    Inc(gChildTicks[gDepth - 1], Elapsed);
end;

procedure ProfEnterCallback(out T0: Int64);
begin
  _EnterFrame(T0);
end;

procedure ProfLeaveCallback(const T0: Int64);
var
  Elapsed: Int64;
begin
  if not gOn then Exit;
  Inc(gCbCalls);
  Inc(gCbTicks, _LeaveFrame(T0, Elapsed));
end;

const
  BlockNames: array [TProfBlock] of string = ('Demand', 'Supply', 'Non-Energy', 'IBC', 'Indicators', 'SaveResults', 'LoadResults', 'SaveStruc');

function ProfBlocksOn: boolean;
begin
  if not gBlockChecked then
    begin
      gBlockChecked := True;
      try
        gBlockOn := FileExists(Gl.LEAPAreasFolder + '_LEAP_PROFILE_BLOCKS');
      except
        gBlockOn := False;
      end;
      if gBlockOn then
        QueryPerformanceFrequency(gBlockFreq);
    end;
  Result := gBlockOn;
end;

procedure ProfBlockReset;
var
  B: TProfBlock;
begin
  if not ProfBlocksOn then Exit;
  for B := Low(TProfBlock) to High(TProfBlock) do
    gBlockTotal[B] := 0;
  gBlockDepth := 0;
  SetLength(gBlockScen, 0);
  gSubDepth := 0;
  if gSubTotals = nil then
    gSubTotals := TDictionary<string, TSubTotal>.Create
  else
    gSubTotals.Clear;
  QueryPerformanceCounter(gBlockCalcT0);
end;

procedure ProfSubEnter(const Name: string);
begin
  if (not gBlockOn) or (gSubDepth > High(gSubStack)) then Exit;
  gSubStack[gSubDepth].Name := Name;
  gSubStack[gSubDepth].ChildTicks := 0;
  QueryPerformanceCounter(gSubStack[gSubDepth].T0);
  Inc(gSubDepth);
end;

procedure ProfSubLeave;
var
  T1, Whole, Own: Int64;
  F: TSubFrame;
  Tot: TSubTotal;
begin
  if (not gBlockOn) or (gSubDepth = 0) or (gSubTotals = nil) then Exit;
  QueryPerformanceCounter(T1);
  Dec(gSubDepth);
  F := gSubStack[gSubDepth];
  Whole := T1 - F.T0;
  Own := Whole - F.ChildTicks;
  if not gSubTotals.TryGetValue(F.Name, Tot) then
    begin
      Tot.Ticks := 0;
      Tot.Calls := 0;
    end;
  Inc(Tot.Ticks, Own);
  Inc(Tot.Calls);
  gSubTotals.AddOrSetValue(F.Name, Tot);
  if gSubDepth > 0 then
    Inc(gSubStack[gSubDepth - 1].ChildTicks, Whole);
end;

procedure ProfBlockEnter(const B: TProfBlock);
begin
  if (not gBlockOn) or (gBlockDepth > High(gBlockStack)) then Exit;
  gBlockStack[gBlockDepth].Block := B;
  gBlockStack[gBlockDepth].ChildTicks := 0;
  QueryPerformanceCounter(gBlockStack[gBlockDepth].T0);
  Inc(gBlockDepth);
end;

procedure ProfBlockLeave;
var
  T1, Own, Whole: Int64;
  F: TBlockFrame;
begin
  if (not gBlockOn) or (gBlockDepth = 0) then Exit;
  QueryPerformanceCounter(T1);
  Dec(gBlockDepth);
  F := gBlockStack[gBlockDepth];
  Whole := T1 - F.T0;
  Own := Whole - F.ChildTicks;
  Inc(gBlockTotal[F.Block], Own);
  if Length(gBlockScen) > 0 then
    Inc(gBlockScen[High(gBlockScen)].Ticks[F.Block], Own);
  if gBlockDepth > 0 then
    Inc(gBlockStack[gBlockDepth - 1].ChildTicks, Whole);
end;

procedure ProfBlockScenario(const ScenarioID: Integer; const ScenarioName: string);
var
  B: TProfBlock;
  N: Integer;
  Now0: Int64;
begin
  if not gBlockOn then Exit;
  QueryPerformanceCounter(Now0);
  if Length(gBlockScen) > 0 then
    gBlockScen[High(gBlockScen)].T1 := Now0;
  N := Length(gBlockScen);
  SetLength(gBlockScen, N + 1);
  gBlockScen[N].ScenarioID := ScenarioID;
  gBlockScen[N].Name := ScenarioName;
  gBlockScen[N].T0 := Now0;
  gBlockScen[N].T1 := Now0;
  for B := Low(TProfBlock) to High(TProfBlock) do
    gBlockScen[N].Ticks[B] := 0;
end;

procedure ProfBlockDump(const Reason: string);
var
  L: TStringList;
  FN: string;
  B: TProfBlock;
  i: Integer;
  T1, Sum, ScenWall: Int64;
  Wall: double;

  function _S(const T: Int64): double;
  begin
    if gBlockFreq = 0 then Result := 0 else Result := T / gBlockFreq;
  end;

  function _P(const T: Int64; const Of_: double): double;
  begin
    if Of_ <= 0 then Result := 0 else Result := 100 * _S(T) / Of_;
  end;

  function _Line(const Ticks: TBlockTicks; const W: double): string;
  var
    B: TProfBlock;
    Other: double;
  begin
    Result := '';
    Other := W;
    for B := Low(TProfBlock) to High(TProfBlock) do
      begin
        Result := Result + Format('  %s %.1fs (%.0f%%)', [BlockNames[B], _S(Ticks[B]), _P(Ticks[B], W)]);
        Other := Other - _S(Ticks[B]);
      end;
    if W > 0 then
      Result := Result + Format('  other %.1fs (%.0f%%)', [Other, 100 * Other / W])
    else
      Result := Result + Format('  other %.1fs', [Other]);
  end;

begin
  if not gBlockOn then Exit;
  QueryPerformanceCounter(T1);
  if Length(gBlockScen) > 0 then
    gBlockScen[High(gBlockScen)].T1 := T1;
  Wall := _S(T1 - gBlockCalcT0);
  Sum := 0;
  for B := Low(TProfBlock) to High(TProfBlock) do
    Inc(Sum, gBlockTotal[B]);
  L := TStringList.Create;
  try
    L.Add('=== calculation block profile: ' + Reason + ' ===');
    L.Add(Format('when        %s   area %s', [DateTimeToStr(Now), Gl.CurrentArea]));
    L.Add(Format('wall clock  %.2f s   (blocks %.2f s, other %.2f s)', [Wall, _S(Sum), Wall - _S(Sum)]));
    for B := Low(TProfBlock) to High(TProfBlock) do
      L.Add(Format('  %-12s %8.2f s   %5.1f%% of wall', [BlockNames[B], _S(gBlockTotal[B]), _P(gBlockTotal[B], Wall)]));
    L.Add('  (exclusive time; Supply = Transformation + Resources; other = setup, saving, scripts)');
    L.Add('per scenario (share of that scenario''s own time):');
    for i := 0 to High(gBlockScen) do
      begin
        ScenWall := gBlockScen[i].T1 - gBlockScen[i].T0;
        L.Add(Format('  %-28s %7.2f s %s', [gBlockScen[i].Name, _S(ScenWall), _Line(gBlockScen[i].Ticks, _S(ScenWall))]));
      end;
    if (gSubTotals <> nil) and (gSubTotals.Count > 0) then
      begin
        L.Add('sub-timers (exclusive; a step inside a block is also counted in that block):');
        var Names := gSubTotals.Keys.ToArray;
        TArray.Sort<string>(Names, TComparer<string>.Construct(
          function(const A, B: string): Integer
          begin
            Result := Sign(gSubTotals[B].Ticks - gSubTotals[A].Ticks);
          end));
        for var Nm in Names do
          L.Add(Format('  %-40s %8.2f s   %5.1f%% of wall   %d calls',
            [Nm, _S(gSubTotals[Nm].Ticks), _P(gSubTotals[Nm].Ticks, Wall), gSubTotals[Nm].Calls]));
      end;
    L.Add('');
    LogMsg(Format('Block profile: wall %.1fs:%s', [Wall, _Line(gBlockTotal, Wall)]));
    try
      FN := Gl.RoamingSettingsPath + 'LEAP_blockprofile.log';
      if FileExists(FN) then
        with TStringList.Create do
          try
            LoadFromFile(FN);
            AddStrings(L);
            SaveToFile(FN);
          finally
            Free;
          end
      else
        L.SaveToFile(FN);
    except
      // a profiling run must never take the calculation down with it
    end;
  finally
    L.Free;
  end;
end;

procedure ProfReset;
var
  C: TProfClass;
begin
  // Force the marker check HERE. Every other hook tests gOn directly for speed,
  // and gOn is only set by ProfilingOn -- so without this the first thing to
  // call ProfilingOn would be CalcVar, well after ProfCalcStart had already
  // silently done nothing and left the wall clock reading from zero. The
  // headline share would then be nonsense rather than obviously absent.
  ProfilingOn;
  ProfBlockReset;
  gParseCalls := 0;
  gParseTicks := 0;
  gCbCalls := 0;
  gCbTicks := 0;
  gParseTopTicks := 0;
  gDepth := 0;
  gMaxDepth := 0;
  gEvalCount := 0;
  gEvalYears := 0;
  for C := Low(TProfClass) to High(TProfClass) do
    gClass[C] := 0;
  gCheckAgree := 0;
  gCheckDisagree := 0;
  gCheckDerivedHere := 0;
  gCheckDerivedDisagree := 0;
  if gCheckSamples <> nil then
    gCheckSamples.Clear;
  gCalcTicks := 0;
  gUpdateResults := 0;
  gRefreshes := 0;
  gParseCallsAtLastRefresh := 0;
  gParseTicksAtLastRefresh := 0;
  gUpdResAtLastRefresh := 0;
  gZaps := 0;
  gParseCallsAtLastZap := 0;
  gParseTicksAtLastZap := 0;
  gZapLostCalls := 0;
  gZapLostTicks := 0;
end;

procedure ProfEnterParse(out T0: Int64);
// AnalyzeExpression NESTS: evaluating a reference calls GetResult -> CalcVar ->
// AnalyzeExpression again. Summing raw elapsed times therefore counts inner
// calls once for every enclosing call, which is how the first run reported
// 102.6% of the calculation -- a number that is not merely inaccurate but
// impossible, and the giveaway that this was being measured wrong.
//
// So: accumulate EXCLUSIVE time. Each frame records the time its children
// consumed, and subtracts that from its own elapsed on the way out.
begin
  _EnterFrame(T0);
end;

procedure ProfLeaveParse(const T0: Int64);
var
  Elapsed: Int64;
begin
  if not gOn then Exit;
  Inc(gParseCalls);
  Inc(gParseTicks, _LeaveFrame(T0, Elapsed));
end;

procedure ProfNoteEval(const NumYears: Integer);
begin
  if not gOn then Exit;
  Inc(gEvalCount);
  if NumYears > 0 then
    Inc(gEvalYears, NumYears);
end;

procedure ProfNoteClass(const C: TProfClass);
begin
  if not gOn then Exit;
  Inc(gClass[C]);
end;

procedure ProfNoteClassifyCheck(const Agreed, DerivedHere: boolean; const Detail: string);
begin
  if not gOn then Exit;
  if DerivedHere then
    Inc(gCheckDerivedHere);
  if Agreed then
    Inc(gCheckAgree)
  else
    begin
      Inc(gCheckDisagree);
      if DerivedHere then
        Inc(gCheckDerivedDisagree);
      if (gCheckSamples <> nil) and (gCheckSamples.Count < 40) then
        gCheckSamples.Add(Detail);
    end;
end;

procedure ProfCalcStart;
begin
  if not gOn then Exit;
  QueryPerformanceCounter(gCalcT0);
end;

procedure ProfCalcEnd;
var
  T1: Int64;
begin
  if not gOn then Exit;
  QueryPerformanceCounter(T1);
  Inc(gCalcTicks, T1 - gCalcT0);
end;

procedure ProfNoteZap;
begin
  if not gOn then Exit;
  Inc(gZaps);
  // Dump BEFORE resetting the window, so "parses since last zap" reports the
  // work done between the previous zap and this one. In an editing session that
  // window is exactly one redraw: the same cells re-read because one expression
  // changed. Dumping here rather than at shutdown also avoids depending on
  // which teardown path a COM Quit() happens to take.
  ProfDump(Format('zap #%d', [gZaps]));
  // What the blanket zap threw away: everything parsed since the last one.
  Inc(gZapLostCalls, gParseCalls - gParseCallsAtLastZap);
  Inc(gZapLostTicks, gParseTicks - gParseTicksAtLastZap);
  gParseCallsAtLastZap := gParseCalls;
  gParseTicksAtLastZap := gParseTicks;
end;

procedure ProfNoteExprSeen(const ExprKey: string; const ReachesResult: boolean;
  const Detail: string);
var
  n: Integer;
begin
  if not gOn then Exit;
  if gAllDistinct = nil then Exit;
  gAllDistinct.Add(ExprKey);
  if not ReachesResult then Exit;
  n := gTrueRRDistinct.Count;
  gTrueRRDistinct.Add(ExprKey);
  if (gTrueRRDistinct.Count > n) and (gTrueRRSamples <> nil) and
     (gTrueRRSamples.Count < 15) then
    gTrueRRSamples.Add(Detail);
end;

function ProfWantsResultRefSample: boolean;
begin
  Result := gOn and (gRRSamples <> nil) and (gRRSamples.Count < 15);
end;

procedure ProfSampleResultRef(const ExprKey, Detail: string);
var
  ix: Integer;
begin
  if not gOn then Exit;
  if gRRDistinct <> nil then
    begin
      ix := gRRDistinct.Count;
      gRRDistinct.Add(ExprKey);
      // Only worth showing if this expression text is one we have not seen.
      if (gRRDistinct.Count > ix) and (gRRSamples <> nil) and (gRRSamples.Count < 15) then
        gRRSamples.Add(Detail);
    end;
end;

procedure ProfNoteUpdateResult;
begin
  if not gOn then Exit;
  Inc(gUpdateResults);
end;

function _Pct(const Part, Whole: double): double;
begin
  if Whole <= 0 then Result := 0 else Result := 100 * Part / Whole;
end;

function _Div(const A: double; const B: Int64): double;
begin
  if B = 0 then Result := 0 else Result := A / B;
end;

function MemStoreReport: string;
// Size of what a persistent store would have to hold. TNewMemStore is DENSE --
// Results[year][timeslice] doubles -- so this is the uncompressed cost; the
// results bins are only ~21 MB for Africa because they are sparse-encoded.
var
  Pair: TPair<TRSBVKey, TNewMemStore>;
  N, NConst, NTS: Int64;
  Cells: Int64;
begin
  N := 0; NConst := 0; NTS := 0; Cells := 0;
  try
    if NewMemStoreDictionary <> nil then
      for Pair in NewMemStoreDictionary do
        begin
          Inc(N);
          if Pair.Value.IsConst then Inc(NConst);
          if Pair.Value.IsTimeSliced then Inc(NTS);
          if Length(Pair.Value.Results) > 0 then
            Inc(Cells, Int64(Length(Pair.Value.Results)) * Length(Pair.Value.Results[0]));
        end;
  except
    Exit('-- memory store: could not be walked --');
  end;
  Result := Format('-- what a persistent value store would have to hold --'#13#10 +
                   'NewMemStore entries  %d   (const %d, time-sliced %d)'#13#10 +
                   'value cells          %d'#13#10 +
                   'dense size           %.1f MB   (8 bytes/cell; sparse encoding would cut this)',
                   [N, NConst, NTS, Cells, (Cells * 8) / (1024 * 1024)]);
end;

function _Secs(const Ticks: Int64): double;
begin
  if gFreq = 0 then
    Result := 0
  else
    Result := Ticks / gFreq;
end;

procedure ProfNoteRefresh(const What: string);
// Deliberately one line per refresh, not a full report: an interactive session
// produces hundreds of these and the point is to see the shape of the sequence
// -- which refreshes are expensive and which are free -- not to read the same
// twenty headings over and over.
var
  FN, Line: string;
  Calls, UpdRes: Int64;
  Secs: double;
begin
  if not gOn then Exit;
  Calls := gParseCalls - gParseCallsAtLastRefresh;
  UpdRes := gUpdateResults - gUpdResAtLastRefresh;
  Secs := _Secs(gParseTicks - gParseTicksAtLastRefresh);
  gParseCallsAtLastRefresh := gParseCalls;
  gParseTicksAtLastRefresh := gParseTicks;
  gUpdResAtLastRefresh := gUpdateResults;
  Inc(gRefreshes);
  // A refresh that touched nothing is noise; only report ones that did work.
  if (Calls = 0) and (UpdRes = 0) then Exit;
  Line := Format('%s  refresh #%d (%s): %d rows recomputed, %d parses, %.1f ms in the expression engine',
                 [FormatDateTime('hh:nn:ss', Now), gRefreshes, What, UpdRes, Calls, Secs * 1000]);
  try
    FN := Gl.RoamingSettingsPath + 'LEAP_exprrefresh.log';
    LogToFile(FN, Line);
  except
    // never take the UI down for a measurement
  end;
end;

procedure ProfDump(const Reason: string);
var
  L: TStringList;
  FN, S: string;
  CalcS, ParseS: double;
begin
  if not gOn then Exit;
  L := TStringList.Create;
  try
    CalcS := _Secs(gCalcTicks);
    ParseS := _Secs(gParseTicks);
    L.Add('=== expression profile: ' + Reason + ' ===');
    L.Add(Format('when                 %s', [DateTimeToStr(Now)]));
    L.Add('');
    L.Add('-- the number that decides it --');
    L.Add(Format('calculation wall     %.2f s', [CalcS]));
    L.Add(Format('expression engine    %.2f s   (%.1f%% of the calculation)',
                 [_Secs(gParseTopTicks), _Pct(_Secs(gParseTopTicks), CalcS)]));
    L.Add('    ^ everything reachable from expression evaluation, with the');
    L.Add('      double-counting of nested calls removed, so it is a true share');
    L.Add('      of the wall clock. Split into its two halves below.');
    L.Add(Format('    (identity check: %.2f s reading + %.2f s fetching = %.2f s,',
                 [ParseS, _Secs(gCbTicks), ParseS + _Secs(gCbTicks)]));
    L.Add(Format('     which must equal the engine total %.2f s -- same ticks, partitioned)',
                 [_Secs(gParseTopTicks)]));
    L.Add('');
    L.Add('-- THE SPLIT THAT DECIDES WHETHER PRE-DIGESTING EXPRESSIONS PAYS --');
    L.Add(Format('reading expression text  %.2f s  (%.1f%% of the calculation)',
                 [ParseS, _Pct(ParseS, CalcS)]));
    L.Add('    ^ walking the expression characters to work out what it says.');
    L.Add('      Redone from scratch every year -- 6.3 times per evaluation on');
    L.Add('      Africa. Storing a pre-digested form would do it once, so most');
    L.Add('      of this is the recoverable part.');
    L.Add(Format('fetching the values      %.2f s  (%.1f%% of the calculation)',
                 [_Secs(gCbTicks), _Pct(_Secs(gCbTicks), CalcS)]));
    L.Add(Format('    ^ %d lookups of referenced variables. Happens once per year', [gCbCalls]));
    L.Add('      whatever form the expression is kept in, so NOT recoverable.');
    L.Add('');
    L.Add(Format('  calls              %d   (max nesting depth %d)', [gParseCalls, gMaxDepth]));
    L.Add(Format('  us per call        %.2f',
                 [_Div(ParseS * 1000000, gParseCalls)]));
    L.Add('');
    L.Add('-- redundancy: how much of that parsing is repeat work --');
    L.Add(Format('non-constant evals   %d   (CalcVar, one per branch/variable/region/scenario)', [gEvalCount]));
    L.Add(Format('years covered        %d', [gEvalYears]));
    L.Add(Format('parses per eval      %.1f   <- an AST built once per eval would remove this factor',
                 [_Div(gParseCalls, gEvalCount)]));
    L.Add('');
    L.Add('-- how CalcVar classified expressions (as actually used) --');
    L.Add(Format('kConstant                  %d', [gClass[pcConstant]]));
    L.Add(Format('kResultRef                 %d   <- can NEVER be cached across a calculation', [gClass[pcResultRef]]));
    L.Add(Format('kNotConstantNotResultRef   %d   <- the only ones a persistent store could hold', [gClass[pcOther]]));
    L.Add('    ^ these are classification EVENTS, not distinct expressions: the');
    L.Add('      same expression is classified once per branch x variable x');
    L.Add('      region x scenario. Africa has 54 regions, so divide accordingly.');
    if gRRDistinct <> nil then
      L.Add(Format('  DISTINCT result-referencing expression texts: %d', [gRRDistinct.Count]));
    L.Add('');
    L.Add('-- examples of expressions classified kResultRef --');
    if (gRRSamples <> nil) and (gRRSamples.Count > 0) then
      for S in gRRSamples do
        L.Add('    ' + S)
    else
      L.Add('    (none captured)');
    L.Add('');
    if (gAllDistinct <> nil) and (gAllDistinct.Count > 0) then
      begin
        L.Add('');
        L.Add('-- DISTINCT expressions that GENUINELY read a calculated result --');
        L.Add(Format('distinct expressions seen        %d', [gAllDistinct.Count]));
        L.Add(Format('...that reach a result variable   %d  (%.1f%%)',
                     [gTrueRRDistinct.Count,
                      _Pct(gTrueRRDistinct.Count, gAllDistinct.Count)]));
        L.Add('    ^ THIS is the ceiling on a value cache: only these can never');
        L.Add('      be stored. Everything else is cacheable given dependency');
        L.Add('      tracking. Contrast kResultRef above, which counts any');
        L.Add('      expression reaching another variable at all.');
        for S in gTrueRRSamples do
          L.Add('    ' + S);
      end;
    L.Add('');
    L.Add('-- is the classifier trustworthy? (independent re-test) --');
    L.Add(Format('agreed               %d', [gCheckAgree]));
    L.Add(Format('DISAGREED            %d', [gCheckDisagree]));
    L.Add(Format('  of which classified here from PrepExpression   %d of %d',
                 [gCheckDerivedDisagree, gCheckDerivedHere]));
    L.Add('    ^ if the disagreements pile up here, MyAnalyzeExpr is being asked');
    L.Add('      to classify a string whose @F / @V tokens are already gone.');
    for S in gCheckSamples do
      L.Add('    ' + S);
    L.Add('');
    L.Add('-- what blanket ZapTempResults throws away --');
    L.Add(Format('screen refreshes     %d   (%d UpdateResult calls -- one per displayed row)',
                 [gRefreshes, gUpdateResults]));
    L.Add(Format('zaps                 %d', [gZaps]));
    L.Add(Format('parses discarded     %d  (%.2f s of parsing that had to be redone)',
                 [gZapLostCalls, _Secs(gZapLostTicks)]));
    // The edit-loop number. Everything parsed AFTER the last zap is work a
    // scoped invalidation could have avoided: the same cells, re-read, with
    // only one expression actually changed.
    L.Add(Format('parses since last zap %d  (%.2f s)',
                 [gParseCalls - gParseCallsAtLastZap,
                  _Secs(gParseTicks - gParseTicksAtLastZap)]));
    L.Add('');
    L.Add(MemStoreReport);
    L.Add('');
    try
      FN := Gl.RoamingSettingsPath + 'LEAP_exprprofile.log';
      if FileExists(FN) then
        begin
          with TStringList.Create do
            try
              LoadFromFile(FN);
              AddStrings(L);
              SaveToFile(FN);
            finally
              Free;
            end;
        end
      else
        L.SaveToFile(FN);
    except
      // a profiling run must never take the calculation down with it
    end;
  finally
    L.Free;
  end;
end;

end.
