// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       ExprDependency
//  Purpose:    Tracks which expressions depend on which, so that saved expression values are reused only while still valid.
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

unit ExprDependency;

// Phase 1 of the expression-value cache: which expression depends on which, so
// that editing one expression invalidates only the values that actually derive
// from it instead of throwing away the whole store.
//
// WHY THIS EXISTS. 53% of a calculation of Africa 3.0 is expression evaluation
// (109 s of 206 s, measured 2026-08-09), and every calculation rebuilds all of
// it, because DictionaryModule.OpenAreaForCalc clears NewMemStoreDictionary
// before the calculation starts. Nothing computed by a previous calculation, or
// by browsing the Analysis view, survives to be reused. Since most edits change
// one branch, almost all of that 109 s is re-derivation of numbers that did not
// change.
//
// See _docs/leap-expression-value-cache.md for the full design.
//
// EDGES CARRY REGION AND SCENARIO ON BOTH SIDES. The dependant is a full BVSR.
// An earlier draft keyed both sides on branch/variable only, on the grounds
// that it was conservative and cheap -- but it would have made every edit
// invalidate all 54 of Africa's regions, throwing away ~54x more than necessary
// on exactly the models where this matters. An edit in Togo has no business
// dropping Kenya's values.
//
// The reference side carries region and scenario too, with -1 meaning "any".
// Normal expressions resolve their references in their own region and scenario;
// BaselineValue, ScenarioValueOf and RegionValueOf do not, and invalidation
// that assumed they did would miss them and serve a stale value. -1 is the
// honest answer wherever the target cannot be resolved statically.
//
// ON BY DEFAULT since 2026-08-11, having spent its first days behind a marker
// file. A stale cached value is not a crash, it is a different number with no
// warning attached, so it was switched off until a cached-versus-uncached
// comparison over real areas said otherwise. It now does: Africa 3.0 matches
// byte for byte in serial and in both parallel worker shapes, across four edit
// sites including one in the template region that changes every bin.
//
// The escape hatch is a file named ExprCache.no in the PROGRAM folder -- present
// means off. In the program folder rather than the areas folder because it
// disables a code path, so it belongs with the code: one file turns it off for
// every area a machine opens, which is what you want when a model is producing
// numbers you do not believe.

interface

const
  AnyRegionOrScenario = -1;

  // Present in the program folder = expression caching off, for every area this
  // machine opens. See the note at the top of this unit.
  cExprCacheOffFileName = 'ExprCache.no';

type
  // A cached value's identity: branch, variable, region, scenario.
  TBVSRKey = record
    BranchID, VariableID, RegionID, ScenarioID: Integer;
  end;

// Read once. On unless an ExprCache.no file sits in the program folder;
// everything below is inert when this is False.
function ExprCacheEnabled: boolean;

// Switch the cache on WITHOUT the marker, and say where the values live.
//
// For the LEAPCalc worker, which cannot answer either question for itself. Its
// Gl.LEAPAreasFolder is the scratch root holding its staged per-slot area copy,
// so the marker in the real LEAP Areas folder is invisible to it; and the side
// cache is keyed on a hash of the area path, so deriving the folder from that
// staged copy would give it a private, empty cache every run. The IDE resolves
// both and passes them down.
//
// Call before the area is opened. CacheFolder = '' leaves the cache off, which
// is what a worker gets when the IDE's marker is absent -- so the whole feature
// stays behind the one marker, with no second switch to disagree with it.
//
// Generation must be the one the IDE is working under, and it OVERRIDES the one
// in the worker's staged copy of the dependency table. The IDE publishes values
// before every dispatch under a fresh generation, so the staged table -- a
// snapshot of the last SAVE -- is out of date by design. Reading the generation
// from it would make a worker reject the very files it was sent to read.
procedure ExprCacheForceOn(const CacheFolder: string; const Generation: UInt64);

// The side-cache folder in force: whatever ExprCacheForceOn was given, else the
// one derived from this area's path. '' when there is none.
function ExprCacheFolderInUse(const AreaFolder: string): string;

// OBSERVED DEPENDENCIES.
//
// Bracket one CalcVar evaluation. Every value read through GetResultX while
// this is on the stack becomes a dependency of it -- so the map records what
// the calculation ACTUALLY read rather than what an expression appears to say.
//
// This replaces parsing the expression text, which could never have been
// complete. CalcVar derives a family of demand variables in Delphi rather than
// from any expression:
//
//   else if (VariableID = DMDEnergyIntensityID) and ... then
//     PutResult(..., GetResult(ParentID, DMDEnergyIntensityID, ...) * Scale);
//
// The dependency there is a read of a DIFFERENT branch, written in code. No
// reading of expression text can find it, and the Africa gate failed on exactly
// those variables twice. Observation finds them for free, along with the
// descendant sums, the branch-walking functions, and every other case that
// would otherwise have needed its own special handling -- and it knows the
// exact region and scenario read, so the -1 wildcard is no longer needed
// either.
procedure ExprCacheBeginCompute(const BranchID, VariableID, RegionID, ScenarioID: Integer);
procedure ExprCacheEndCompute;
procedure NoteRead(const RefBranchID, RefVariableID, RefRegionID, RefScenarioID: Integer);

// THE READ PATHS. There are exactly two ways a calculation reads a value that a
// previous evaluation stored, and both must call NoteRead or the edge is lost:
//
//   ExpressionUnit.GetResultX      -- the funnel. Variable references, the
//                                     descendant sums, the branch-walking
//                                     functions, and the demand family CalcVar
//                                     derives in Delphi all end up here.
//   ExpressionUnit.GetAllTSResultX -- the same thing for a time-sliced variable
//                                     read across every slice at once.
//
// Nothing else touches NewMemStoreDictionary to read it. PutResult reads the
// cell it is about to write, which is not a dependency.
//
// A read of a CALCULATED RESULT is a different animal and goes to
// NoteVolatileRead below.
//
// The value being computed just read a calculated result rather than another
// expression's value. Results change with every calculation and are never
// written through PutExpression, so no edit could ever invalidate what was
// derived from one: the honest answer is that it can never be served from the
// cache at all. ExprCachePurgeVolatile drops it at the start of each
// calculation.
//
// RecordExpressionDependencies already says this for the result references it
// can SEE in expression text. This is for the ones it cannot: CalcVar's Delphi
// derivations, which read no expression, and the result read
// _VarRefScaleUnit2 makes through CalcGetOneYearAggResult without passing
// through GetResultX.
procedure NoteVolatileRead;

// The expression at (BranchID, VariableID, RegionID, ScenarioID) reads
// (RefBranchID, RefVariableID) in (RefRegionID, RefScenarioID). Pass
// AnyRegionOrScenario for either of the last two when the target cannot be
// resolved statically -- that is the conservative direction and costs only
// extra invalidation.
procedure NoteDependency(const BranchID, VariableID, RegionID, ScenarioID,
  RefBranchID, RefVariableID, RefRegionID, RefScenarioID: Integer);

// This expression changed. Drop its cached value and those of everything that
// transitively depends on it, including through scenario and region
// inheritance.
procedure InvalidateExpression(const BranchID, VariableID, RegionID, ScenarioID: Integer);

// Many expressions are about to change at once (IBC writing its results into the Indicator
// branches of every scenario: thousands of writes). Between these two calls InvalidateExpression
// only collects what changed; the closure and the one pass over the value store are made at the
// end. Each write on its own was a pass over the whole store, and with the store holding every
// run of a stochastic calculation the passes took hours. The end is safe to call without the
// beginning, and in a finally. CGH 2026-10-29
procedure ExprCacheBeginInvalidateBatch;
procedure ExprCacheEndInvalidateBatch;
// A batch that stays open across many calls (a bulk update over the API) has to be settled
// before anything reads a value or a calculation starts: this drops what has been collected so
// far and leaves the batch open. Nothing happens when no batch is open. CGH 2026-12-08 (bug 601)
procedure ExprCacheFlushInvalidateBatch;

// Drop every cached value of these scenarios: the run scenarios of a stochastic calculation are
// removed when their batch is done, and their values would otherwise stay in the store (and be
// saved with the area), slowing every pass over it. CGH 2026-10-29
procedure ExprCacheDropScenarios(const ScenarioIDs: TArray<Integer>);

// This expression's dependencies cannot be described -- it uses CALL, or a
// function that walks to branches its parameters do not name, or something that
// would not parse. Its value must never be served from the cache, because there
// is no way to know when it goes stale.
procedure MarkNotCacheable(const BranchID, VariableID, RegionID, ScenarioID: Integer);

// The dependencies of this expression WERE fully described. Nothing is trusted
// unless this has been called for it.
//
// The default has to be "not trusted", not "trusted unless flagged". CalcVar
// computes a whole family of demand variables -- Fuel Share, Energy Intensity
// and the rest -- through special-case code paths that never look at an
// expression at all: their dependencies live in Delphi, not in any text this
// map can read. Under a trust-by-default rule those values were served stale
// and produced wrong numbers, which is exactly what the Africa gate caught.
// Anything that does not reach the point where its references have been walked
// is now simply never served from cache.
procedure MarkDescribed(const BranchID, VariableID, RegionID, ScenarioID: Integer);

function IsCacheable(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;

// Is a value for this expression currently held?
function ExprCacheHasValue(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;

// Drop everything that cannot survive a calculation, plus everything derived
// from it. Two kinds: expressions that read a CALCULATED RESULT, which changes
// every calculation and is never written through PutExpression so no edit would
// ever invalidate them; and expressions whose dependencies could not be
// described at all. Call at the start of every calculation.
// CalculationStarts false: the same, in the middle of a calculation, whose counters go on.
procedure ExprCachePurgeVolatile(const CalculationStarts: boolean = true);

// Throw away the map and every cached value. The blunt instrument, for when
// something changed that the map cannot describe.
procedure ExprCacheClearAll(const Why: string);

// Erase the cache from DISK as well as memory: empty the dependency table in the
// area and delete the value files in the side cache. Cells returns how many
// value files went. Unlike everything else here it works whether or not the
// cache is switched on -- see the body.
procedure ExprCacheEraseAll(const AreaFolder: string; out Cells: Integer);

// Is there anything an erase would actually remove? For greying out the menu
// item, so it must be cheap enough to answer on every idle tick: it looks at
// memory first and remembers what it found on disk rather than reopening the
// table each time.
function ExprCacheHasStoredData(const AreaFolder: string): boolean;

// Recompute the validity fingerprint and clear everything if it moved. Covers
// every input the cached values depend on that is not an expression reference.
procedure ExprCacheCheckValidity;

// TRACE. Follows ONE branch/variable/region/scenario through its whole life --
// described, stored, read, invalidated, purged -- so a value that comes out
// wrong can be explained rather than reasoned about from the outside. Gated on
// _LEAP_EXPR_TRACE containing "branch,variable,region,scenario".
procedure ExprCacheTrace(const What: string;
  const BranchID, VariableID, RegionID, ScenarioID: Integer);

// One line for the log, so a run can be read afterwards.
procedure ExprCacheReport(const What: string);

// The same counts as text, for a caller with a log of its own: a calculation worker, where
// LogMsgDetail is silent. Values held, and since the last calculation began how many reads
// were served from the store and how many were computed. CGH 2026-12-14
function ExprCacheCounts: string;

// PERSISTENCE (Phase 2). The map goes to ExpressionDependency.nx1 inside the
// area; the values go to a side cache outside it (see ExprValueStore). Both are
// written in one save and paired by a generation token stored in the SAME table
// as the map, so values can never be loaded against a map they were not built
// with. They are not symmetric: losing values costs time, losing the map costs
// correctness -- so every mismatch discards values and keeps the map.
//
// AreaFolder is the area's REAL folder, not the work path.
procedure ExprCacheLoadPersisted(const AreaFolder: string);
procedure ExprCacheSavePersisted(const AreaFolder: string);

// PUBLISH the values held right now to the side cache, WITHOUT touching the area.
// Returns the new generation, which the caller must hand to any worker it then
// spawns; Cells is how many were written.
//
// Called before every parallel dispatch, and it settles two problems at once.
//
// The values a worker can see are otherwise only those from the last SAVE, so
// two calculations in a session shared nothing unless the user saved between
// them -- everything the first one learnt sat in this process's memory, which no
// worker can read.
//
// And invalidation only ever removed values from MEMORY. The published files
// kept the pre-edit value, so a worker spawned after an edit would load and
// serve it. Publishing from memory immediately before dispatch makes the files
// agree with what this process currently believes, invalidations included, which
// is what makes them safe to serve.
//
// A FRESH generation each time, deliberately. The area's table still holds the
// one from the last save, so if the user exits without saving, the next session
// reads that older token and rejects everything published here. Values can
// therefore never outlive the area state that produced them -- which is the same
// guarantee the save-time pairing gives, obtained without writing to the area.
function ExprCachePublishValues(const AreaFolder: string; out Cells: Integer): UInt64;
// How long the last publish took and where the time went, for a log line; '' if none.
function ExprCacheLastPublishTiming: string;

// HANDING A WORKER'S ADDITIONS BACK (Phase 2, step 2).
//
// In parallel mode the workers do nearly all the evaluating -- the IDE itself
// only computes Current Accounts, the CSE scenario and the indicators -- so what
// a worker learns has to reach the IDE or it dies with the process and those
// cells are never cached by anybody.
//
// A worker CANNOT write either store itself. The dependency map lives in the
// area database, and a worker's copy of it is a hardlink to the user's real
// area: writing it would edit the area from a subprocess, and N workers would
// race on one file. The side cache it could write, but the IDE clears that
// folder at save, so a worker writing straight into it would have its
// contribution erased by the next save.
//
// So the worker EXPORTS to a private staging folder and the IDE IMPORTS from it,
// leaving the IDE the only writer of both stores. The values need no new format
// -- they are ordinary cell files, written by the same SaveExprValues into a
// different folder, and read back by the same LoadExprValues. Only the edges
// need a file of their own, and only the edges the worker ADDED: the ones it
// loaded are already in the IDE's map.
//
// Generation: the worker stamps what the IDE gave it, so the IDE's import
// accepts it. The area save afterwards re-stamps everything with one new
// generation, exactly as before.
procedure ExprCacheExportAdditions(const Folder: string; const Generation: UInt64);
procedure ExprCacheImportAdditions(const Folder: string; const Generation: UInt64;
  out Edges, Values: Integer);

// WHICH CELLS THIS PROCESS ACTUALLY COMPUTED, and so which ones it has anything
// new to say about. A worker loads the whole store -- it needs Current Accounts
// and the scenarios it inherits from, not just its own cell -- but it must hand
// back only what it worked out. Without this every one of N workers wrote all 45
// of Africa's cells back and the IDE re-read ~6x the same values every
// calculation, which cost about what the cache saved. Call as each cell starts;
// an empty list means "everything", which is what the IDE itself wants.
procedure ExprCacheNoteCellComputed(const ScenarioID, RegionID: Integer);

// Was this read answered from the store, or did it have to be computed? The one
// measurement that says whether the cache is EARNING anything, as opposed to
// merely being loaded -- until this existed the two could not be told apart.
// Reported by ExprCacheReport.
procedure ExprCacheNoteServed(const FromStore: boolean);

// The generation this session is working under: whatever was loaded with the
// map, or a fresh one if there was nothing to load. Handed to workers so their
// exported cells carry a token the import will accept.
function ExprCacheGenerationInUse: UInt64;

// The load is DEFERRED, not done where it is asked for. The fingerprint moves
// during area open -- InitBranches and InitScenarios each recompute it as more of
// RegionArray and ScenarioArray is populated, and each clears the cache when it
// moves. Loading in the middle of that gets rejected against a half-built model,
// or worse, loads and is then cleared. This does the real work at the start of
// the next calculation, by which point the fingerprint has settled.
procedure ExprCacheLoadPendingIfDue;

// EVERY CACHED VALUE HAS JUST BEEN DISCARDED (ZapTempResults). If the values saved with the
// area are still waiting to be loaded, they must not be loaded afterwards: the discard was
// the caller's way of saying they are no longer good, and it only emptied a store that had
// nothing in it yet. Loaded at the next calculation, they were served as if nothing had
// happened. "Reset to inherited" in all regions or in all descendant scenarios deletes
// expressions without passing through PutExpression and relies on that discard alone, as do
// clearing a cell of the grid, importing branches, changing constants and refreshing Excel
// links. InvalidateExpression was given the same protection on 2026-08-10 by loading first;
// here there is nothing to keep, so the load is simply called off. What is on disk stays
// until the area is saved, when it is replaced by what this session worked out; if the area
// is not saved, the change that caused the discard is not saved either. CGH 2026-10-01
procedure ExprCacheDiscardPendingLoad(const Why: string);

// DIAGNOSTIC (2026-10-22). The expressions that seed the volatile purge (marked
// not describable) and the ones this calculation had to compute for a given
// reason (see gComputedRun), so a caller with access to expression text can say
// WHICH expressions a warm calculation keeps re-evaluating, grouped.
function ExprCacheOpaqueKeys: TArray<TBVSRKey>;
function ExprCacheComputedKeys(const Reason: Byte): TArray<TBVSRKey>;

// DIAGNOSTIC. Writes every value the store holds, one line per expression, so a
// cached calculation and an uncached one can be diffed against each other and
// the offending branch and variable NAMED rather than guessed at.
//
// Deliberately NOT gated on the cache being enabled -- it dumps
// NewMemStoreDictionary, which exists either way, and the whole point is to
// compare a run with the cache against a run without it. Its own marker,
// _LEAP_EXPR_DUMP, whose contents may be "<scenario>,<region>" to restrict the
// dump to one bin's worth.
procedure ExprCacheDumpStore(const Tag: string);

implementation

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  LEAPUtil, LEAPBuildStamp,
  // aScenarioSearch -- the inheritance closure the engine itself walks.
  // Mutual with ExpressionUnit, but both references are implementation-level,
  // which Delphi permits.
  ExpressionUnit,
  // Phase 2 persistence: the value files, and the area database the map lives in.
  ExprValueStore, nxdb, Data.DB, CalcDataAccess, Winapi.Windows;

type
  // What a dependant recorded about one thing it reads.
  TDependant = record
    Dep: TBVSRKey;                    // who depends
    RefRegionID, RefScenarioID: Integer;  // where it reads it (or -1 = any)
  end;

  TRefKey = record
    RefBranchID, RefVariableID: Integer;
  end;

  TDependantList = TList<TDependant>;

  TEdgeKey = record
    B, V, R, S, RB, RV, RR, RS: Integer;
  end;

var
  gChecked: boolean = False;
  gOn: boolean = False;

  // (RefBranch, RefVariable) -> everyone who reads it. The REVERSE direction,
  // because the question at edit time is always "who depends on me".
  gDependants: TDictionary<TRefKey, TDependantList> = nil;
  // Edge de-duplication: NoteDependency is called on every parse -- 1.2 M times
  // for Africa -- while the distinct edge count is far smaller.
  gEdges: TDictionary<TEdgeKey, Byte> = nil;

  // Expressions whose dependencies we could not work out. Never served from
  // cache, always recomputed.
  gOpaque: TDictionary<TBVSRKey, Byte> = nil;
  // Positively described: references walked, dependencies recorded. Nothing
  // outside this set is ever served from cache.
  gDescribed: TDictionary<TBVSRKey, Byte> = nil;
  gBatchSeeds: TList<TBVSRKey> = nil; // ExprCacheBeginInvalidateBatch .. End: the edits collected meanwhile

  // Who is being computed right now. CalcVar nests, so this is a stack: a read
  // belongs to the innermost evaluation in progress.
  gComputing: array of TBVSRKey;
  gComputeDepth: Integer = 0;

  // WHICH EXPRESSIONS THIS CALCULATION HAD TO COMPUTE, and why -- one entry per
  // branch/variable/region/scenario, however many times it was read. The served
  // counters below are per READ, so an uncacheable expression read a thousand
  // times counts a thousand, which says nothing about how many expressions a
  // warm calculation still evaluates. Reason, judged when the evaluation ends:
  //   1  not describable (CALL, a walking function, a result read): never served
  //   2  never described: derived in Delphi code, never reached the parser
  //   3  described but no value was held: cold, invalidated, or dropped
  // Reset with the served counters at the start of each calculation. CGH 2026-10-22
  gComputedRun: TDictionary<TBVSRKey, Byte> = nil;
  gComputedByReason: array [1 .. 3] of Int64 = (0, 0, 0);
  gComputeCalls: Int64 = 0;

  gTraceChecked: boolean = False;
  gTraceOn: boolean = False;
  gTraceKeys: array of TBVSRKey;   // one per line of the marker file

  gFingerprint: string = '';
  gInvalidations: Int64 = 0;
  // Per-edit logging is capped: PutExpression fires during a calculation too
  // (optimization write-back, indicators), and an uncapped line per call would
  // bury the log.
  gInvalidationsLogged: Integer = 0;
  gValuesDropped: Int64 = 0;
  gClears: Int64 = 0;
  gGenCounter: Integer = 0;   // see _NewGeneration
  gPendingLoad: boolean = False;
  gPendingFolder: string = '';
  // Non-empty only in a process told where the values are (a LEAPCalc worker).
  gForcedFolder: string = '';
  // ...and the generation it was told to expect, which beats the one in its
  // staged copy of the table. 0 = nobody told us; use the table's.
  gForcedGeneration: UInt64 = 0;
  // What a new edge is tagged with. Dropped to 0 while restoring a saved map, so
  // that "added since load" is answerable without keeping a second collection --
  // a worker exports only its own additions, not the map it was handed.
  gEdgeTag: Byte = 1;
  // The generation in force for this session, 0 until known.
  gGeneration: UInt64 = 0;
  // Is that generation the one recorded in the area's table -- i.e. does it come
  // from a load or a save? If so the next publish must mint a fresh one, so that
  // an exit without saving leaves files the table disowns.
  gGenerationIsInTable: boolean = False;
  // Does the DISK hold anything? -1 not looked yet, 0 no, 1 yes. Probed once
  // per area session so an idle menu does not reopen the table every tick.
  gStoredOnDisk: Integer = -1;
  // Cells this process computed. Empty = "all of them" (the IDE). See
  // ExprCacheNoteCellComputed.
  gComputedCells: TDictionary<TRSBVKey, Byte> = nil;
  // What a worker has evaluated since it last handed values back. Kept only in a
  // process told where the values are (a LEAPCalc worker), and emptied by each
  // export. See ExprCacheExportAdditions. CGH 2026-12-14
  gComputedSinceExport: TDictionary<TBVSRKey, Byte> = nil;
  // Reads answered from the store, and reads that had to be computed.
  gServedFromStore: Int64 = 0;
  gServedComputed: Int64 = 0;

procedure ExprCacheBeginCompute(const BranchID, VariableID, RegionID, ScenarioID: Integer);
begin
  ExprCacheTrace('CalcVar computing it', BranchID, VariableID, RegionID, ScenarioID);
  if not gOn then Exit;
  if gComputeDepth >= Length(gComputing) then
    SetLength(gComputing, gComputeDepth + 64);
  gComputing[gComputeDepth].BranchID := BranchID;
  gComputing[gComputeDepth].VariableID := VariableID;
  gComputing[gComputeDepth].RegionID := RegionID;
  gComputing[gComputeDepth].ScenarioID := ScenarioID;
  Inc(gComputeDepth);
end;

procedure ExprCacheEndCompute;
var
  K: TBVSRKey;
  Reason: Byte;
begin
  if not gOn then Exit;
  if gComputeDepth > 0 then
    begin
      Dec(gComputeDepth);
      Inc(gComputeCalls);
      K := gComputing[gComputeDepth];
      if gForcedFolder <> '' then
        begin
          if gComputedSinceExport = nil then
            gComputedSinceExport := TDictionary<TBVSRKey, Byte>.Create;
          gComputedSinceExport.AddOrSetValue(K, 1);
        end;
      if gComputedRun = nil then
        gComputedRun := TDictionary<TBVSRKey, Byte>.Create;
      if not gComputedRun.ContainsKey(K) then
        begin
          if (gOpaque <> nil) and gOpaque.ContainsKey(K) then
            Reason := 1
          else if (gDescribed <> nil) and gDescribed.ContainsKey(K) then
            Reason := 3
          else
            Reason := 2;
          gComputedRun.Add(K, Reason);
          Inc(gComputedByReason[Reason]);
        end;
    end;
end;

function _Ref(const B, V: Integer): TRefKey;
begin
  Result.RefBranchID := B;
  Result.RefVariableID := V;
end;

procedure _CreateStores;
begin
  if gDependants = nil then gDependants := TDictionary<TRefKey, TDependantList>.Create;
  if gEdges = nil then gEdges := TDictionary<TEdgeKey, Byte>.Create;
  if gOpaque = nil then gOpaque := TDictionary<TBVSRKey, Byte>.Create;
  if gDescribed = nil then gDescribed := TDictionary<TBVSRKey, Byte>.Create;
end;

function ExprCacheEnabled: boolean;
var
  OffFile: string;
begin
  if not gChecked then
    begin
      gChecked := True;
      OffFile := IncludeTrailingPathDelimiter(Gl.ProgramPath) + cExprCacheOffFileName;
      try
        gOn := not FileExists(OffFile);
      except
        // Cannot tell: stay on, which is now the default. The previous version
        // failed closed because the feature was unproven; it is the ordinary
        // path now, and silently switching every area to the slow one because a
        // directory could not be read would be its own surprise.
        gOn := True;
      end;
      if gOn then
        begin
          _CreateStores;
          LogMsgDetail('Expression value cache: enabled.');
        end
      else
        LogMsgDetail('Expression value cache: DISABLED -- ' + OffFile + ' is present.');
    end;
  Result := gOn;
end;

procedure ExprCacheForceOn(const CacheFolder: string; const Generation: UInt64);
begin
  gChecked := True;   // do not consult the marker afterwards: in a worker it
                      // would answer for the scratch folder, not the real one
  if Trim(CacheFolder) = '' then
    begin
      gOn := False;
      Exit;
    end;
  gForcedFolder := IncludeTrailingPathDelimiter(CacheFolder);
  gForcedGeneration := Generation;
  gOn := True;
  _CreateStores;
  LogMsgDetail(Format('Expression value cache: ENABLED by the calling process, values in %s (generation %.8x).',
                [gForcedFolder, Generation]));
end;

function ExprCacheFolderInUse(const AreaFolder: string): string;
begin
  if gForcedFolder <> '' then
    Result := gForcedFolder
  else
    Result := ExprValueCacheFolder(AreaFolder);
end;

procedure NoteDependency(const BranchID, VariableID, RegionID, ScenarioID,
  RefBranchID, RefVariableID, RefRegionID, RefScenarioID: Integer);
var
  E: TEdgeKey;
  K: TRefKey;
  L: TDependantList;
  D: TDependant;
begin
  if (not gOn) or (gEdges = nil) then Exit;
  // An expression referring to its own branch, variable, region and scenario is
  // a cycle for CalcVar to police, not a dependency -- recording it would make
  // every edit invalidate itself through a second path.
  if (BranchID = RefBranchID) and (VariableID = RefVariableID) and
     (RegionID = RefRegionID) and (ScenarioID = RefScenarioID) then Exit;
  E.B := BranchID;  E.V := VariableID;    E.R := RegionID;     E.S := ScenarioID;
  E.RB := RefBranchID; E.RV := RefVariableID; E.RR := RefRegionID; E.RS := RefScenarioID;
  if gEdges.ContainsKey(E) then Exit;
  gEdges.Add(E, gEdgeTag);
  K := _Ref(RefBranchID, RefVariableID);
  if not gDependants.TryGetValue(K, L) then
    begin
      L := TDependantList.Create;
      gDependants.Add(K, L);
    end;
  D.Dep.BranchID := BranchID;
  D.Dep.VariableID := VariableID;
  D.Dep.RegionID := RegionID;
  D.Dep.ScenarioID := ScenarioID;
  D.RefRegionID := RefRegionID;
  D.RefScenarioID := RefScenarioID;
  L.Add(D);
end;

procedure _EnsureTraceInit;
// Read the _LEAP_EXPR_TRACE marker once and build the list of keys to follow.
// Split out of ExprCacheTrace so the hot paths can ask "is anything being
// traced" without building the message they would pass it.
var
  Sl: TStringList;
  Spec: string;
  P, i, n: Integer;

  function _Next: Integer;
  begin
    P := Pos(',', Spec);
    if P > 0 then
      begin
        Result := StrToIntDef(Trim(Copy(Spec, 1, P - 1)), Low(Integer));
        Spec := Copy(Spec, P + 1, MaxInt);
      end
    else
      begin
        Result := StrToIntDef(Trim(Spec), Low(Integer));
        Spec := '';
      end;
  end;

begin
  if gTraceChecked then Exit;
  gTraceChecked := True;
  Sl := TStringList.Create;
  try
    try
      if FileExists(Gl.LEAPAreasFolder + '_LEAP_EXPR_TRACE') then
        begin
          Sl.LoadFromFile(Gl.LEAPAreasFolder + '_LEAP_EXPR_TRACE');
          n := 0;
          for i := 0 to Sl.Count - 1 do
            begin
              Spec := Trim(Sl[i]);
              if Spec = '' then Continue;
              SetLength(gTraceKeys, n + 1);
              gTraceKeys[n].BranchID := _Next;
              gTraceKeys[n].VariableID := _Next;
              gTraceKeys[n].RegionID := _Next;
              gTraceKeys[n].ScenarioID := _Next;
              if gTraceKeys[n].ScenarioID = Low(Integer) then
                SetLength(gTraceKeys, n)
              else
                Inc(n);
            end;
          gTraceOn := n > 0;
        end;
    except
      gTraceOn := False;
    end;
  finally
    Sl.Free;
  end;
end;

function _Tracing: boolean;
begin
  _EnsureTraceInit;
  Result := gTraceOn;
end;

procedure NoteRead(const RefBranchID, RefVariableID, RefRegionID, RefScenarioID: Integer);
// Attributed to the INNERMOST evaluation in progress. A read made while nothing
// is being computed -- the grid painting a cell, a script, the API -- belongs to
// nobody and is dropped.
var
  C: TBVSRKey;
begin
  if (not gOn) or (gComputeDepth = 0) then Exit;
  C := gComputing[gComputeDepth - 1];
  // Both directions. Keyed on what was READ, to answer "who reads this"; and
  // keyed on who is COMPUTING, to answer "what does this read" -- which is the
  // question when a value is recomputed correctly but from stale inputs.
  //
  // Guarded, unlike everywhere else this is called. GetResultX reaches here
  // millions of times in one calculation of Africa, and the two Format calls
  // would be paid on every one of them whether or not anything is being traced.
  if _Tracing then
    begin
      ExprCacheTrace(Format('read while computing %d/%d/%d/%d',
                            [C.BranchID, C.VariableID, C.RegionID, C.ScenarioID]),
                     RefBranchID, RefVariableID, RefRegionID, RefScenarioID);
      ExprCacheTrace(Format('READS %d/%d/%d/%d',
                            [RefBranchID, RefVariableID, RefRegionID, RefScenarioID]),
                     C.BranchID, C.VariableID, C.RegionID, C.ScenarioID);
    end;
  NoteDependency(C.BranchID, C.VariableID, C.RegionID, C.ScenarioID,
                 RefBranchID, RefVariableID, RefRegionID, RefScenarioID);
end;

procedure NoteVolatileRead;
// Same attribution rule as NoteRead: the innermost evaluation in progress owns
// it, and a read made outside one -- CalcAffordability and CalcDemandCosts both
// read results at the top of a calculation, not inside a CalcVar -- belongs to
// nobody.
var
  C: TBVSRKey;
begin
  if (not gOn) or (gComputeDepth = 0) then Exit;
  C := gComputing[gComputeDepth - 1];
  MarkNotCacheable(C.BranchID, C.VariableID, C.RegionID, C.ScenarioID);
end;

procedure ExprCacheTrace(const What: string;
  const BranchID, VariableID, RegionID, ScenarioID: Integer);
var
  i: Integer;
begin
  _EnsureTraceInit;
  if not gTraceOn then Exit;
  for i := 0 to High(gTraceKeys) do
    if (BranchID = gTraceKeys[i].BranchID) and (VariableID = gTraceKeys[i].VariableID) and
       (RegionID = gTraceKeys[i].RegionID) and (ScenarioID = gTraceKeys[i].ScenarioID) then
      begin
        LogMsg(Format('TRACE %d/%d/%d/%d: %s',
                      [BranchID, VariableID, RegionID, ScenarioID, What]));
        Exit;
      end;
end;

function _Key(const B, V, R, S: Integer): TBVSRKey;
begin
  Result.BranchID := B;
  Result.VariableID := V;
  Result.RegionID := R;
  Result.ScenarioID := S;
end;

procedure MarkNotCacheable(const BranchID, VariableID, RegionID, ScenarioID: Integer);
begin
  ExprCacheTrace('marked NOT cacheable', BranchID, VariableID, RegionID, ScenarioID);
  if (not gOn) or (gOpaque = nil) then Exit;
  gOpaque.AddOrSetValue(_Key(BranchID, VariableID, RegionID, ScenarioID), 1);
end;

procedure MarkDescribed(const BranchID, VariableID, RegionID, ScenarioID: Integer);
begin
  ExprCacheTrace('described', BranchID, VariableID, RegionID, ScenarioID);
  if (not gOn) or (gDescribed = nil) then Exit;
  gDescribed.AddOrSetValue(_Key(BranchID, VariableID, RegionID, ScenarioID), 1);
end;

function IsCacheable(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;
var
  K: TBVSRKey;
begin
  Result := False;
  if (not gOn) or (gOpaque = nil) or (gDescribed = nil) then Exit;
  K := _Key(BranchID, VariableID, RegionID, ScenarioID);
  Result := gDescribed.ContainsKey(K) and (not gOpaque.ContainsKey(K));
end;

function _ScenarioInheritsFrom(const Child, Ancestor: Integer): boolean;
// Does Child resolve expressions through Ancestor? aScenarioSearch is the list
// the engine itself walks -- the scenario, its "also inherits from" parents,
// then the ancestor chain -- so asking it is asking the same question the
// calculation will ask, rather than reimplementing the rule.
var
  j: Integer;
begin
  Result := (Child = Ancestor);
  if Result then Exit;
  if (Child < 0) or (Child > High(aScenarioSearch)) then Exit;
  for j := 0 to High(aScenarioSearch[Child]) do
    if aScenarioSearch[Child, j] = Ancestor then
      Exit(True);
end;

function _RegionInheritsFrom(const Child, Ancestor: Integer): boolean;
var
  R: TRegionRecord;
begin
  Result := (Child = Ancestor);
  if Result then Exit;
  R := GetRegion(Child);
  Result := (R.ID <> -1) and (R.InheritRegionID = Ancestor);
end;

function _Affected(const D: TDependant; const R, S: Integer): boolean;
// Would an edit at region R, scenario S change what this dependant read?
// The dependant recorded where it reads from; -1 means "anywhere", which is
// what cross-region and cross-scenario references record when their target
// cannot be pinned down.
begin
  Result := ((D.RefRegionID = AnyRegionOrScenario) or _RegionInheritsFrom(D.RefRegionID, R)) and
            ((D.RefScenarioID = AnyRegionOrScenario) or _ScenarioInheritsFrom(D.RefScenarioID, S));
end;

function ExprCacheHasValue(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;
var
  K: TRSBVKey;
  MS: TNewMemStore;
begin
  Result := False;
  if (not gOn) or (NewMemStoreDictionary = nil) then Exit;
  K := GetRSBVKey(RegionID, ScenarioID, BranchID, VariableID);
  Result := NewMemStoreDictionary.TryGetValue(K, MS);
end;

function _ClosureOf(const Seeds: TList<TBVSRKey>): TDictionary<TBVSRKey, Byte>;
// Breadth-first over the reverse map: everything that transitively depends on
// any seed, including the seeds. The caller owns the result.
var
  Queue: TQueue<TBVSRKey>;
  Cur: TBVSRKey;
  L: TDependantList;
  i: Integer;
begin
  Result := TDictionary<TBVSRKey, Byte>.Create;
  if (not gOn) or (gDependants = nil) then Exit;
  Queue := TQueue<TBVSRKey>.Create;
  try
    for i := 0 to Seeds.Count - 1 do
      if not Result.ContainsKey(Seeds[i]) then
        begin
          Result.Add(Seeds[i], 1);
          Queue.Enqueue(Seeds[i]);
        end;
    while Queue.Count > 0 do
      begin
        Cur := Queue.Dequeue;
        if gDependants.TryGetValue(_Ref(Cur.BranchID, Cur.VariableID), L) then
          for i := 0 to L.Count - 1 do
            if _Affected(L[i], Cur.RegionID, Cur.ScenarioID) and
               (not Result.ContainsKey(L[i].Dep)) then
              begin
                Result.Add(L[i].Dep, 1);
                Queue.Enqueue(L[i].Dep);
              end;
      end;
  finally
    Queue.Free;
  end;
end;

function _DropClosureOf(const Seeds: TList<TBVSRKey>; out Affected: Integer): Integer;
// The closure, THEN one pass over the value store. The other order -- walking
// the store once per affected expression -- would be a pass over half a million
// entries for every step of the closure.
var
  Closure: TDictionary<TBVSRKey, Byte>;
  Doomed: TList<TRSBVKey>;
  Pair: TPair<TRSBVKey, TNewMemStore>;
  RK: TRSBVKey;
  CK: TBVSRKey;
begin
  Result := 0;
  Affected := 0;
  if (not gOn) or (gDependants = nil) or (NewMemStoreDictionary = nil) then Exit;
  Closure := _ClosureOf(Seeds);
  Doomed := TList<TRSBVKey>.Create;
  try
    // Collect before removing: a dictionary must not be modified while it is
    // being enumerated.
    for Pair in NewMemStoreDictionary do
      begin
        CK.BranchID := Pair.Key.BranchID;
        CK.VariableID := Pair.Key.VariableID;
        CK.RegionID := Pair.Key.RegionID;
        CK.ScenarioID := Pair.Key.ScenarioID;
        if Closure.ContainsKey(CK) then
          Doomed.Add(Pair.Key);
      end;
    for RK in Doomed do
      begin
        ExprCacheTrace('value DROPPED', RK.BranchID, RK.VariableID, RK.RegionID, RK.ScenarioID);
        NewMemStoreDictionary.Remove(RK);
      end;
    Affected := Closure.Count;
    Result := Doomed.Count;
  finally
    Doomed.Free;
    Closure.Free;
  end;
end;

procedure InvalidateExpression(const BranchID, VariableID, RegionID, ScenarioID: Integer);
// The seed is not just the edited branch/variable/region/scenario. Editing an
// expression in one scenario changes the value of the SAME branch and variable
// in every scenario that inherits it, and the same for regions -- those
// inheritors hold their own cached entries, and none of them is a "reference"
// to the edited one, so following the dependency map alone would never reach
// them.
//
// This is what the first version got wrong. Inheritance was handled on the
// reference side (_Affected) and forgotten on the seed side, so editing a
// Current Accounts expression left every inheriting scenario holding the old
// value. The gate caught it on a two-bin model; on a real one it would have
// been a quiet wrong number.
var
  Seeds: TList<TBVSRKey>;
  Dropped, Affected, si, ri: Integer;
begin
  if not gOn then Exit;
  // Restore the persisted values FIRST if they are still pending. The load was
  // deferred out of area open because the fingerprint moves there, but an edit
  // can arrive before the first calculation -- and then invalidation ran against
  // an empty store, dropped nothing, and the stale value was loaded from disk
  // afterwards and served. Whichever comes first, an edit or a calculation, has
  // to see the loaded values. CGH 2026-08-10
  ExprCacheLoadPendingIfDue;
  Seeds := TList<TBVSRKey>.Create;
  try
    Seeds.Add(_Key(BranchID, VariableID, RegionID, ScenarioID));
    // Current Accounts is a special case and the reason the inheritance seeding
    // still missed. _ScenarioInheritsFrom asks aScenarioSearch, which lists a
    // scenario's ANCESTOR SCENARIOS -- Current Accounts is not among them,
    // because it is the base data every scenario resolves through rather than a
    // parent scenario. So an edit to Current Accounts seeded nothing at all, and
    // every scenario kept its own cached copy of the edited branch and variable.
    // Africa: editing Key\Calibration\Residential\Electricity left scenario 4
    // serving the pre-edit activity level, and twenty-two Final Energy Intensity
    // values downstream of it were ~3.6% wrong -- the ratio of the two values.
    // An edit to Current Accounts data reaches every scenario. CGH 2026-08-10
    for si := 0 to High(ScenarioArray) do
      if (ScenarioArray[si].ID <> ScenarioID) and
         (IsCA(ScenarioID) or
          _ScenarioInheritsFrom(ScenarioArray[si].ID, ScenarioID)) then
        begin
          Seeds.Add(_Key(BranchID, VariableID, RegionID, ScenarioArray[si].ID));
          for ri := 0 to High(RegionArray) do
            if (RegionArray[ri].ID <> RegionID) and
               _RegionInheritsFrom(RegionArray[ri].ID, RegionID) then
              Seeds.Add(_Key(BranchID, VariableID, RegionArray[ri].ID, ScenarioArray[si].ID));
        end;
    for ri := 0 to High(RegionArray) do
      if (RegionArray[ri].ID <> RegionID) and
         _RegionInheritsFrom(RegionArray[ri].ID, RegionID) then
        Seeds.Add(_Key(BranchID, VariableID, RegionArray[ri].ID, ScenarioID));
    if gBatchSeeds <> nil then
      begin // collected; ExprCacheEndInvalidateBatch drops them all at once
        gBatchSeeds.AddRange(Seeds);
        Exit;
      end;
    Dropped := _DropClosureOf(Seeds, Affected);
  finally
    Seeds.Free;
  end;
  Inc(gInvalidations);
  Inc(gValuesDropped, Dropped);
  if gInvalidationsLogged < 50 then
    begin
      Inc(gInvalidationsLogged);
      LogMsgDetail(Format('Expression value cache: edit at branch %d variable %d region %d scenario %d -> %d expressions affected, %d cached values dropped.',
                    [BranchID, VariableID, RegionID, ScenarioID, Affected, Dropped]));
    end;
end;

procedure ExprCacheBeginInvalidateBatch;
begin
  if gBatchSeeds = nil then
    gBatchSeeds := TList<TBVSRKey>.Create;
end;

procedure ExprCacheEndInvalidateBatch;
var
  Seeds: TList<TBVSRKey>;
  Dropped, Affected: Integer;
begin
  if gBatchSeeds = nil then
    Exit;
  Seeds := gBatchSeeds;
  gBatchSeeds := nil; // before the drop: nothing it does may be collected again
  try
    if (Seeds.Count = 0) or (not gOn) then
      Exit;
    Dropped := _DropClosureOf(Seeds, Affected);
    Inc(gInvalidations);
    Inc(gValuesDropped, Dropped);
    LogMsgDetail(Format('Expression value cache: %d edits invalidated together -> %d expressions affected, %d cached values dropped.', [Seeds.Count, Affected, Dropped]));
  finally
    Seeds.Free;
  end;
end;

procedure ExprCacheFlushInvalidateBatch;
begin
  if gBatchSeeds = nil then
    Exit;
  if gBatchSeeds.Count = 0 then
    Exit; // nothing collected: the batch simply stays open
  ExprCacheEndInvalidateBatch;
  ExprCacheBeginInvalidateBatch;
end;

procedure ExprCacheDropScenarios(const ScenarioIDs: TArray<Integer>);
var
  Doomed: TList<TRSBVKey>;
  Pair: TPair<TRSBVKey, TNewMemStore>;
  RK: TRSBVKey;
  i: Integer;
  Wanted: TDictionary<Integer, Byte>;
begin
  if (NewMemStoreDictionary = nil) or (Length(ScenarioIDs) = 0) then
    Exit;
  Wanted := TDictionary<Integer, Byte>.Create;
  Doomed := TList<TRSBVKey>.Create;
  try
    for i := 0 to High(ScenarioIDs) do
      Wanted.AddOrSetValue(ScenarioIDs[i], 1);
    for Pair in NewMemStoreDictionary do
      if Wanted.ContainsKey(Pair.Key.ScenarioID) then
        Doomed.Add(Pair.Key);
    for RK in Doomed do
      NewMemStoreDictionary.Remove(RK);
    Inc(gValuesDropped, Doomed.Count);
    LogMsgDetail(Format('Expression value cache: %d values of %d removed scenarios dropped, %d held.', [Doomed.Count, Length(ScenarioIDs), NewMemStoreDictionary.Count]));
  finally
    Doomed.Free;
    Wanted.Free;
  end;
end;

procedure _CollectVolatileSeeds(const Seeds: TList<TBVSRKey>);
// Everything that can never be served from the cache: the expressions whose
// dependencies could not be described, and everything never described at all --
// which is where the demand variables CalcVar computes in code rather than from
// an expression land.
//
// Split out of ExprCachePurgeVolatile so the definition of "volatile" lives in
// one place for anything else that needs to ask the same question.
var
  K, CK: TBVSRKey;
  Pair: TPair<TRSBVKey, TNewMemStore>;
begin
  if (gOpaque = nil) or (gDescribed = nil) then Exit;
  for K in gOpaque.Keys do
    Seeds.Add(K);
  if NewMemStoreDictionary <> nil then
    for Pair in NewMemStoreDictionary do
      begin
        CK := _Key(Pair.Key.BranchID, Pair.Key.VariableID,
                   Pair.Key.RegionID, Pair.Key.ScenarioID);
        if not gDescribed.ContainsKey(CK) then
          Seeds.Add(CK);
      end;
end;

procedure ExprCachePurgeVolatile(const CalculationStarts: boolean = true);
// GetResultX reads NewMemStoreDictionary directly -- it never consults
// IsCacheable -- so marking something untrusted is not enough on its own. Its
// value has to be physically removed from the store, or the calculation will go
// on serving it.
var
  Seeds: TList<TBVSRKey>;
  Dropped, Affected: Integer;
begin
  // A calculation starts here: the per-calculation counters begin again, so the
  // report after it describes this calculation and not the whole session.
  if CalculationStarts then
    begin
      gServedFromStore := 0;
      gServedComputed := 0;
      gComputeCalls := 0;
      gComputedByReason[1] := 0;
      gComputedByReason[2] := 0;
      gComputedByReason[3] := 0;
      if gComputedRun <> nil then
        gComputedRun.Clear;
    end;
  if (not gOn) or (gOpaque = nil) or (gDescribed = nil) then Exit;
  Seeds := TList<TBVSRKey>.Create;
  try
    _CollectVolatileSeeds(Seeds);
    if Seeds.Count = 0 then Exit;
    Dropped := _DropClosureOf(Seeds, Affected);
  finally
    Seeds.Free;
  end;
  Inc(gValuesDropped, Dropped);
  LogMsgDetail(Format('Expression value cache: purged %d volatile expressions and their dependants -- %d values dropped, %d held.',
                [Affected, Dropped,
                 iif(NewMemStoreDictionary <> nil, NewMemStoreDictionary.Count, 0)]));
end;

procedure _ClearMemory;
var
  L: TDependantList;
begin
  if NewMemStoreDictionary <> nil then
    NewMemStoreDictionary.Clear;
  if gDependants <> nil then
    begin
      for L in gDependants.Values do
        L.Free;
      gDependants.Clear;
    end;
  if gEdges <> nil then
    gEdges.Clear;
  if gOpaque <> nil then
    gOpaque.Clear;
  if gDescribed <> nil then
    gDescribed.Clear;
end;

procedure ExprCacheClearAll(const Why: string);
begin
  if not gOn then Exit;
  Inc(gClears);
  _ClearMemory;
  LogMsgDetail(Format('Expression value cache: cleared in full (%s).', [Why]));
end;


function _Hash32(const S: string): UInt32; forward;

function _Fingerprint: string;
// Everything the cached values depend on that is NOT an expression reference.
// A change here cannot be attributed to any particular expression, so the whole
// cache goes rather than guessing which parts survive.
//
// Includes the branch table, because adding, deleting, moving or retyping a
// branch changes what expressions resolve to with no expression edited and so
// no PutExpression to hang an invalidation off. Includes the build stamp,
// because the cached values are only as trustworthy as the code that produced
// them -- a lesson the parallel-blocker cache had to learn the hard way.
//
// DELIBERATELY EXCLUDES IncludeInResults, for regions and for scenarios. It is
// not a property of the model here, it is a property of the PROCESS: a LEAPCalc
// worker narrows both to the cell it was given (ApplyRegionOverrides, and
// SetActiveRegion on every region swap), so a worker mixing it in would compute
// a different fingerprint from the IDE, reject every value the IDE wrote, and
// clear its whole cache each time it moved to another region. Workers rejecting
// valid IDE values is exactly what this must not do.
//
// Safe to leave out because nothing CACHEABLE depends on which regions or
// scenarios are included:
//   - GetRegionalResult, which does sum over IncludeInResults regions, has no
//     callers at all.
//   - RegionIndicator and ScenarioIndicator do depend on it, and are never
//     cacheable: FunctionWalksLocally answers False for them by name, so
//     RecordExpressionDependencies marks them opaque (bug 548. CGH 2026-11-03).
//   - An all-regions read of a RESULT variable zeroes excluded regions, and a
//     result read marks the computing expression opaque via NoteVolatileRead.
//   - All-regions reads of DATA variables apply no inclusion test, and the
//     cross-region functions resolve to a region named in the expression.
// _SafeToSave is what keeps that true across a restart. CGH 2026-08-10
// THE THREE ARRAYS ARE FOLDED ORDER-INDEPENDENTLY. They used to be mixed
// positionally, which made the fingerprint sensitive to the ORDER of branches,
// regions and scenarios as well as to their content -- so Sort Alphabetically,
// a cosmetic edit that changes no value anywhere, moved the fingerprint and
// discarded the entire cache. Measured on Freedonia 2026-08-13: one sort emptied
// a 7,235-value store, the area was then saved with 0 edges and 0 value files,
// and the next open paid a full cold calculation (19,704 values recomputed
// against 218 when the cache survived).
//
// Every change that matters still moves it. A branch added, deleted, retyped or
// reparented alters the multiset of per-branch hashes, and the counts are mixed
// in separately as a second line of defence. Only the arrangement is ignored.
//
// WITH ONE EXCEPTION. Branch order changes no result anywhere EXCEPT for
// Transformation modules, whose order is their dispatch order
// (2026-08-13). So a module's BranchOrder goes into its own hash and reordering
// modules still moves the fingerprint, while sorting demand branches -- which is
// what a user actually does -- no longer does. Naming the one case that matters
// beats arguing that dispatch order only reaches values through results.
//
// Summed rather than XORed: two items with equal hashes would cancel out under
// XOR, and nothing here guarantees that two cannot collide.
var
  H, Acc, Hides: Int64;
  i: Integer;
  Q: TnxQuery;

  procedure Mix(const V: Int64);
  begin
    H := (H * 131 + V) mod 2147483647;   // modular: this unit builds with overflow checking on
  end;

  function ItemHash(const A, B, C: Int64): Int64;
  // One item's three fields, order-DEPENDENT within the item -- (1,2,3) and
  // (3,2,1) are different branches and must hash differently.
  begin
    Result := A mod 2147483647;
    Result := (Result * 131 + B) mod 2147483647;
    Result := (Result * 131 + C) mod 2147483647;
    // ParentID and InheritRegionID are -1 when absent, and Delphi's mod keeps
    // the sign. Normalise so the accumulator has one well-defined value.
    if Result < 0 then Result := Result + 2147483647;
  end;

  procedure Accum(const V: Int64);
  begin
    Acc := (Acc + V) mod 2147483647;
  end;

begin
  H := 2166136261;
  Mix(DictionaryVersion);
  for i := 1 to Length(BuildStampHash) do
    Mix(Ord(BuildStampHash[i]));
  Mix(Gl.BaseYear);
  Mix(Gl.EndYear);
  Mix(Gl.FirstScenarioYear);
  Mix(Gl.NumRegions);
  Mix(Length(TimeSliceArray));

  Mix(Length(RegionArray));
  Acc := 0;
  for i := 0 to High(RegionArray) do
    Accum(ItemHash(RegionArray[i].ID, RegionArray[i].InheritRegionID, 0));
  Mix(Acc);

  Mix(Length(ScenarioArray));
  Acc := 0;
  // HOW A SCENARIO INHERITS, not only from whom. Its parent was all that was mixed in; the
  // scenarios it ALSO inherits from, and whether it overrides Current Accounts, change which
  // expression every one of its values resolves to with no expression edited, so no
  // PutExpression and no invalidation. The extra parents are hashed as a string because
  // their order is their order of precedence. CGH 2026-10-01
  for i := 0 to High(ScenarioArray) do
    begin
      Accum(ItemHash(ScenarioArray[i].ID, ScenarioArray[i].ParentID, Ord(ScenarioArray[i].OverrideCurrentAccounts)));
      if ScenarioArray[i].InheritList <> '' then
        Accum(ItemHash(ScenarioArray[i].ID, _Hash32(ScenarioArray[i].InheritList) and $7FFFFFFF, 1));
    end;
  Mix(Acc);

  Mix(Length(BranchArray));
  Acc := 0;
  for i := 0 to High(BranchArray) do
    begin
      Accum(ItemHash(BranchArray[i].BranchID, BranchArray[i].BranchType,
                     BranchArray[i].ParentID));
      // Dispatch order -- see the note above. Modules only.
      if BranchArray[i].BranchType = BTypeModule then
        Accum(ItemHash(BranchArray[i].BranchID, BranchArray[i].BranchOrder, 0));
    end;
  Mix(Acc);

  // WHICH BRANCHES ARE HIDDEN IN WHICH REGIONS. Remainder, and the other functions that total
  // or compare a branch's neighbors, count only the neighbors visible in the region, so
  // hiding or showing a branch there changes their value with no expression edited. Read
  // from the table, not from RegionHidesDictionary, which follows the view on screen; and
  // summed, so that the set of hidden branches matters and the order of the rows does not
  // (as _ParallelBlockerScopeStamp does, for the same reasons). The table is the same in a
  // calculation worker's copy of the area, so a worker still arrives at the IDE's value.
  // Unreadable gives a value no real read can, and the cache is not trusted. CGH 2026-10-01
  Hides := 0;
  try
    Q := TnxQuery.Create(nil);
    try
      Q.Database := CalcData.nxDatabase;
      Q.SQL.Text := 'SELECT BranchID, RegionID From HiddenBranches';
      Q.Open;
      while not Q.Eof do
        begin
          Hides := (Hides + (Int64(Q.Fields[0].AsInteger) * 8191 + Q.Fields[1].AsInteger)) mod 2147483647;
          Q.Next;
        end;
      Q.Close;
    finally
      Q.Free;
    end;
  except
    Hides := -1;
  end;
  Mix(Hides);

  Result := IntToHex(H, 8);
end;

procedure ExprCacheCheckValidity;
var
  F: string;
begin
  if not gOn then Exit;
  try
    F := _Fingerprint;
  except
    ExprCacheClearAll('validity fingerprint could not be computed');
    Exit;
  end;
  if F = gFingerprint then Exit;
  if gFingerprint <> '' then
    ExprCacheClearAll('model settings or structure changed')
  else
    LogMsgDetail(Format('Expression value cache: validity fingerprint %s.', [F]));
  gFingerprint := F;
end;

procedure ExprCacheDumpStore(const Tag: string);
var
  Marker, Spec, FN, Line: string;
  L, Sl: TStringList;
  Pair: TPair<TRSBVKey, TNewMemStore>;
  WantS, WantR, y, ts, Cells, Nulls, Bogus: Integer;
  Sum, AbsSum, RealSum: double;
  Vis, VarVis: boolean;
begin
  Marker := Gl.LEAPAreasFolder + '_LEAP_EXPR_DUMP';
  if not FileExists(Marker) then Exit; // not asked for, so stay quiet
  // The remaining way out was silent too, so a dump that never ran looked exactly
  // like one that found nothing -- and a run had to be repeated to notice that the
  // cached half was simply absent. Say which it was. CGH 2026-08-10
  if NewMemStoreDictionary = nil then
    begin
      LogMsg(Format('Expression store dump (%s): no store to dump.', [Tag]));
      Exit;
    end;
  WantS := -1;
  WantR := -1;
  Bogus := 0;
  Sl := TStringList.Create;
  L := TStringList.Create;
  try
    try
      Sl.LoadFromFile(Marker);
      Spec := Trim(Sl.Text);
      if Pos(',', Spec) > 0 then
        begin
          WantS := StrToIntDef(Trim(Copy(Spec, 1, Pos(',', Spec) - 1)), -1);
          WantR := StrToIntDef(Trim(Copy(Spec, Pos(',', Spec) + 1, MaxInt)), -1);
        end;
    except
      // no spec, dump everything
    end;
    // An exception anywhere in this walk used to escape unlogged, leaving no dump
    // and no explanation. CGH 2026-08-10
    try
    for Pair in NewMemStoreDictionary do
      begin
        if (WantS >= 0) and (Pair.Key.ScenarioID <> WantS) then Continue;
        if (WantR >= 0) and (Pair.Key.RegionID <> WantR) then Continue;
        // A checksum rather than every cell: enough to detect any difference,
        // small enough to diff by eye.
        // Count the cells never written. NullMemResValue is -12345678, and a
        // series with a different number of those has been computed over a
        // different span of years -- which is a completely different failure
        // from one holding stale numbers, and indistinguishable in a raw
        // checksum. Working that out by dividing checksums is what this column
        // exists to stop.
        Sum := 0; AbsSum := 0; Cells := 0; Nulls := 0; RealSum := 0;
        if Length(Pair.Value.Results) > 0 then
          for y := 0 to High(Pair.Value.Results) do
            for ts := 0 to High(Pair.Value.Results[y]) do
              begin
                Sum := Sum + Pair.Value.Results[y, ts];
                AbsSum := AbsSum + Abs(Pair.Value.Results[y, ts]);
                if Pair.Value.Results[y, ts] = NullMemResValue then
                  Inc(Nulls)
                else
                  RealSum := RealSum + Pair.Value.Results[y, ts];
                Inc(Cells);
              end;
        // Name them here rather than resolving IDs afterwards. The COM Branches
        // collection takes a POSITION, not a BranchID, so looking names up through
        // it silently returns an unrelated branch -- which sent a reading of this
        // dump badly wrong. Also flag entries the model says should not exist: a
        // branch invisible in this region, or a variable not valid for this
        // branch/region/scenario, has no business holding a cached value.
        // CGH 2026-08-10
        Vis := FastIsBranchVisible(Pair.Key.BranchID, Pair.Key.RegionID);
        VarVis := IsBranchVariableVisible(Pair.Key.BranchID, Pair.Key.VariableID,
                                          Pair.Key.RegionID, Pair.Key.ScenarioID);
        if not (Vis and VarVis) then
          Inc(Bogus);
        Line := Format('%d,%d,%d,%d,%d,%d,cells=%d,unwritten=%d,realsum=%.10g,sum=%.10g,abs=%.10g,visible=%d,varvalid=%d,branch="%s",var="%s"',
                       [Pair.Key.BranchID, Pair.Key.VariableID,
                        Pair.Key.RegionID, Pair.Key.ScenarioID,
                        Ord(Pair.Value.IsConst), Ord(Pair.Value.IsTimeSliced),
                        Cells, Nulls, RealSum, Sum, AbsSum,
                        Ord(Vis), Ord(VarVis),
                        GetBranchName(Pair.Key.BranchID),
                        GetVariableName(Pair.Key.VariableID)]);
        L.Add(Line);
      end;
    except
      on E: Exception do
        LogMsg(Format('Expression store dump (%s) failed while walking the store after %d entries: %s',
                      [Tag, L.Count, E.Message]));
    end;
    L.Sort;
    FN := Gl.RoamingSettingsPath + Format('LEAP_exprstore_%s.csv', [Tag]);
    try
      L.SaveToFile(FN);
      LogMsg(Format('Expression store dump: %d entries written to %s -- %d of them for a branch not visible in the region or a variable not valid there.',
                    [L.Count, FN, Bogus]));
    except
      on E: Exception do
        LogMsg('Expression store dump failed: ' + E.Message);
    end;
  finally
    L.Free;
    Sl.Free;
  end;
end;

// ---------------------------------------------------------------------------
// PERSISTENCE
// ---------------------------------------------------------------------------

const
  cDepTableName = 'ExpressionDependency';
  // Two sentinel rows carry what the schema has no column for. BranchID is the
  // discriminator; the value rides in RefBranchID, the only 32-bit Ref column.
  cRowGeneration  = -1;   // pairs this map with the value files written beside it
  cRowFingerprint = -2;   // what the model looked like when the map was recorded

{$Q-}{$R-}
function _Hash32(const S: string): UInt32;
begin
  Result := 2166136261;
  for var i := 1 to Length(S) do
    begin
      Result := Result xor UInt32(Ord(S[i]));
      Result := Result * 16777619;
    end;
end;

function _NewGeneration: UInt32;
// Only has to differ from the last one. A counter alone would repeat across
// sessions; the tick alone could repeat within a millisecond.
//
// 31 bits, NOT 32. It has to survive a round trip through the table's signed
// Integer column, and masking on the way in while stamping the full 32 bits into
// the value file headers meant the two could never agree: saved 95F7CFAB, read
// back 15F7CFAB, every value file rejected as belonging to another map. Mask at
// the source so both sides carry the same number. CGH 2026-08-10
begin
  Inc(gGenCounter);
  Result := (UInt32(GetTickCount64) xor (UInt32(gGenCounter) * 2654435761)) and $7FFFFFFF;
end;
{$Q+}{$R+}

function _DepTable: TnxTable;
begin
  Result := TnxTable.Create(nil);
  Result.Database := CalcData.nxDatabase;
  Result.TableName := cDepTableName;
end;

procedure ExprCacheEraseAll(const AreaFolder: string; out Cells: Integer);
// Everything, everywhere: the map and values in memory, the saved map in the
// area, and the value files in the side cache.
//
// DELIBERATELY NOT GATED on the cache being enabled. The reason to erase is
// almost always to start a measurement from a known state, and at that moment
// the marker is as likely to be off as on -- a flush that silently did nothing
// because the feature was switched off would be worse than no flush at all.
var
  T: TnxTable;
  Folder: string;
begin
  Cells := 0;
  _ClearMemory;
  // Forget the generation and the fingerprint too, or the next save would pair
  // fresh values with a token this session had already handed to somebody.
  gGeneration := 0;
  gFingerprint := '';
  gPendingLoad := False;

  // The saved map. EmptyTable rather than a row-by-row delete: it is a bulk
  // truncate, and the table can hold tens of thousands of edges.
  try
    T := _DepTable;
    try
      if T.Exists then
        T.EmptyTable;
    finally
      T.Free;
    end;
  except
    on E: Exception do
      LogMsg('Expression value cache: could not empty the dependency table -- ' + E.Message);
  end;

  // The values, which live outside the area.
  Folder := ExprCacheFolderInUse(AreaFolder);
  if Folder <> '' then
    begin
      Cells := Length(ExprValueCellList(Folder)) div 2;
      DiscardExprValues(Folder);
    end;
  gStoredOnDisk := 0;   // nothing left, and we know it without looking again
  LogMsg(Format('Expression value cache: ERASED on request -- dependency table emptied, %d value files deleted from %s.',
                [Cells, Folder]));
end;

function ExprCacheHasStoredData(const AreaFolder: string): boolean;
var
  T: TnxTable;
  Folder: string;
begin
  // Memory first, and free: if this session has built anything there is
  // something to erase whatever the disk holds.
  if ((gEdges <> nil) and (gEdges.Count > 0)) or
     ((NewMemStoreDictionary <> nil) and (NewMemStoreDictionary.Count > 0)) then
    Exit(True);

  // Disk is probed ONCE per area session. This is called from an action's
  // OnUpdate, which fires on every idle tick -- opening the dependency table
  // that often would put a database round trip behind an idle menu.
  if gStoredOnDisk < 0 then
    begin
      gStoredOnDisk := 0;
      Folder := ExprCacheFolderInUse(AreaFolder);
      if (Folder <> '') and (Length(ExprValueCellList(Folder)) > 0) then
        gStoredOnDisk := 1
      else
        try
          T := _DepTable;
          try
            if T.Exists then
              begin
                T.Open;
                try
                  if not T.Eof then
                    gStoredOnDisk := 1;
                finally
                  T.Close;
                end;
              end;
          finally
            T.Free;
          end;
        except
          // Unreadable counts as nothing to erase: the erase itself would fail
          // the same way, and offering it would only produce a second error.
          on E: Exception do
            gStoredOnDisk := 0;
        end;
    end;
  Result := gStoredOnDisk = 1;
end;

var
  // Set only for the duration of one save. TExprValueFilter is a plain function
  // pointer, not an anonymous method, so the excluded set cannot be captured and
  // has to be reachable from a unit-level name.
  gSaveExclude: TDictionary<TBVSRKey, Byte> = nil;

function _SafeToSave(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;
// WHAT MAY GO TO DISK, which is a stricter question than IsCacheable.
//
// Opacity is not transitive at SERVE time: IsCacheable tests one cell's own
// flags, and the transitive drop happens in ExprCachePurgeVolatile from the
// in-memory edges. Within one session that is enough, because the purge runs
// before anything is served. Across sessions it is not: a describable A that
// reads an opaque B is written to disk while B is not, and B's opacity is not
// written anywhere -- so after a restart A is restored, marked described, and
// can be served before any purge has seen the edge.
//
// Nothing caught that until now only because the validity fingerprint happened
// to include the region and scenario inclusion sets, which stopped such a value
// crossing between a filtered worker and the IDE. That guard is being removed so
// workers stop rejecting the IDE's values, so the closure has to be honest here
// instead: refuse to save anything that transitively depends on something we
// would refuse to save. CGH 2026-08-10
begin
  Result := IsCacheable(BranchID, VariableID, RegionID, ScenarioID);
  if Result and (gSaveExclude <> nil) then
    Result := not gSaveExclude.ContainsKey(_Key(BranchID, VariableID, RegionID, ScenarioID));
end;

function _SafeAndNewlyComputed(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;
// What a worker hands back: a value that may be saved AND that this process evaluated since its
// last export. See ExprCacheExportAdditions. CGH 2026-12-14
begin
  Result := (gComputedSinceExport <> nil) and
            gComputedSinceExport.ContainsKey(_Key(BranchID, VariableID, RegionID, ScenarioID)) and
            _SafeToSave(BranchID, VariableID, RegionID, ScenarioID);
end;

function _BuildSaveExclusions: TDictionary<TBVSRKey, Byte>;
// The closure of everything untrustworthy: the cells explicitly marked opaque,
// and the cells never described at all -- the same two seed sets
// ExprCachePurgeVolatile uses, for the same reason.
var
  Seeds: TList<TBVSRKey>;
  K, CK: TBVSRKey;
  Pair: TPair<TRSBVKey, TNewMemStore>;
begin
  Seeds := TList<TBVSRKey>.Create;
  try
    if gOpaque <> nil then
      for K in gOpaque.Keys do
        Seeds.Add(K);
    if (gDescribed <> nil) and (NewMemStoreDictionary <> nil) then
      for Pair in NewMemStoreDictionary do
        begin
          CK := _Key(Pair.Key.BranchID, Pair.Key.VariableID,
                     Pair.Key.RegionID, Pair.Key.ScenarioID);
          if not gDescribed.ContainsKey(CK) then
            Seeds.Add(CK);
        end;
    Result := _ClosureOf(Seeds);
  finally
    Seeds.Free;
  end;
end;

function _SaveAllCells(const Folder, FP: string; const Gen: UInt64; out GroupMs: Cardinal): Integer;
// Writes a value file for every (scenario, region) the store holds anything for, and returns
// how many got at least one value. The caller has set gSaveExclude.
//
// ONE PASS over the store, sorting the values into their cells, and then each cell written
// from its own list. Handing SaveExprValues a cell at a time had it go through the whole
// store once per cell: Africa 3.0 holds about 500,000 values in 188 cells, and publishing
// them took 9 to 10 s before every calculation that followed an edit. A cell whose values
// may none of them be saved still gets its (empty) file, as before. CGH 2026-12-14
var
  ByCell: TObjectDictionary<TRSBVKey, TList<TRSBVKey>>;
  CellPair: TPair<TRSBVKey, TList<TRSBVKey>>;
  MPair: TPair<TRSBVKey, TNewMemStore>;
  L: TList<TRSBVKey>;
  CK: TRSBVKey;
  T0: Cardinal;
begin
  Result := 0;
  GroupMs := 0;
  if NewMemStoreDictionary = nil then Exit;
  T0 := GetTickCount;
  ByCell := TObjectDictionary<TRSBVKey, TList<TRSBVKey>>.Create([doOwnsValues]);
  try
    for MPair in NewMemStoreDictionary do
      begin
        CK.RegionID := MPair.Key.RegionID;
        CK.ScenarioID := MPair.Key.ScenarioID;
        CK.BranchID := 0; CK.VariableID := 0;
        if not ByCell.TryGetValue(CK, L) then
          begin
            L := TList<TRSBVKey>.Create;
            ByCell.Add(CK, L);
          end;
        if _SafeToSave(MPair.Key.BranchID, MPair.Key.VariableID,
                       MPair.Key.RegionID, MPair.Key.ScenarioID) then
          L.Add(MPair.Key);
      end;
    GroupMs := GetTickCount - T0;
    for CellPair in ByCell do
      if SaveExprValueKeys(Folder, CellPair.Key.ScenarioID, CellPair.Key.RegionID, FP, Gen,
                           CellPair.Value.ToArray) > 0 then
        Inc(Result);
  finally
    ByCell.Free;
  end;
end;

procedure ExprCacheSavePersisted(const AreaFolder: string);
var
  T: TnxTable;
  Pair: TPair<TEdgeKey, Byte>;
  fB, fV, fR, fS, fRB, fRV, fRR, fRS: TField;
  Gen: UInt32;
  Folder, FP: string;
  Edges, Files, Excluded: Integer;
  GroupMs: Cardinal;
begin
  // ExprCacheEnabled, not gOn: this runs at area save/open, which can be before
  // anything else has caused the marker to be read.
  if (not ExprCacheEnabled) or (gEdges = nil) then Exit;
  FP := _Fingerprint;
  Gen := _NewGeneration;
  gGeneration := Gen;   // whatever is asked for after this save must match it
  gGenerationIsInTable := True;   // it is about to be written into the table below
  Edges := 0;
  Files := 0;
  Excluded := 0;

  // --- the map, into the area ---
  T := _DepTable;
  try
    try
      T.EmptyTable;   // bulk truncate; a row-by-row delete at this scale is the
      T.Open;         // cost SaveResultDictionary measured and removed
      fB := T.FieldByName('BranchID');       fV := T.FieldByName('VariableID');
      fR := T.FieldByName('RegionID');       fS := T.FieldByName('ScenarioID');
      fRB := T.FieldByName('RefBranchID');   fRV := T.FieldByName('RefVariableID');
      fRR := T.FieldByName('RefRegionID');   fRS := T.FieldByName('RefScenarioID');

      CalcData.StartTransaction;
      try
        T.Append;
        fB.AsInteger := cRowGeneration; fV.AsInteger := 0; fR.AsInteger := 0; fS.AsInteger := 0;
        fRB.AsInteger := Integer(Gen and $7FFFFFFF);
        fRV.AsInteger := 0; fRR.AsInteger := 0; fRS.AsInteger := 0;
        T.Post;

        T.Append;
        fB.AsInteger := cRowFingerprint; fV.AsInteger := 0; fR.AsInteger := 0; fS.AsInteger := 0;
        fRB.AsInteger := Integer(_Hash32(FP) and $7FFFFFFF);
        fRV.AsInteger := 0; fRR.AsInteger := 0; fRS.AsInteger := 0;
        T.Post;

        for Pair in gEdges do
          begin
            T.Append;
            fB.AsInteger := Pair.Key.B;   fV.AsInteger := Pair.Key.V;
            fR.AsInteger := Pair.Key.R;   fS.AsInteger := Pair.Key.S;
            fRB.AsInteger := Pair.Key.RB; fRV.AsInteger := Pair.Key.RV;
            fRR.AsInteger := Pair.Key.RR; fRS.AsInteger := Pair.Key.RS;
            T.Post;
            Inc(Edges);
          end;
        CalcData.Commit;
      except
        on E: Exception do
          begin
            LogMsg('Expression value cache: could not write the dependency map -- ' + E.Message);
            Exit;
          end;
      end;
      T.Close;
    except
      on E: Exception do
        begin
          LogMsg('Expression value cache: could not open the dependency map -- ' + E.Message);
          Exit;
        end;
    end;
  finally
    T.Free;
  end;

  // --- the values, into the side cache ---
  Folder := ExprCacheFolderInUse(AreaFolder);
  if Folder = '' then
    begin
      LogMsg('Expression value cache: no side cache folder; the map was saved but the values were not.');
      Exit;
    end;
  // Clear first: a cell no longer present must not linger. It would be rejected
  // on its generation anyway, but leaving it would grow the folder forever.
  DiscardExprValues(Folder);

  gStoredOnDisk := 1;   // this save is what puts it there
  gSaveExclude := _BuildSaveExclusions;
  Excluded := gSaveExclude.Count;
  try
    Files := _SaveAllCells(Folder, FP, Gen, GroupMs);
  finally
    FreeAndNil(gSaveExclude);
  end;

  LogMsgDetail(Format('Expression value cache: saved %d dependency edges and %d value files (generation %.8x), holding back %d expressions that depend on something not describable.',
                [Edges, Files, Gen, Excluded]));
end;


var
  // How long the last ExprCachePublishValues took and where the time went. CGH 2026-12-14
  gLastPublishTiming: string = '';

function ExprCacheLastPublishTiming: string;
begin
  Result := gLastPublishTiming;
end;

function ExprCachePublishValues(const AreaFolder: string; out Cells: Integer): UInt64;
var
  Folder, FP: string;
  T0, TDiscard, TExclude, GroupMs: cardinal;
begin
  Cells := 0;
  Result := 0;
  gLastPublishTiming := '';
  if (not gOn) or (NewMemStoreDictionary = nil) then Exit;
  Folder := ExprCacheFolderInUse(AreaFolder);
  if Folder = '' then Exit;

  T0 := GetTickCount;
  FP := _Fingerprint;
  // A NEW generation only when the current one is the area's -- that is what
  // makes an unsaved exit safe, because the table still holds the old token and
  // rejects these files. Once we are already on a published token, KEEP it.
  //
  // Minting one per publish looked harmless and was not: the generation is part
  // of the worker pool's reuse key, so a fresh one every calculation threw away
  // the warm pool and respawned six workers each time -- about ten seconds,
  // comfortably more than the cache was saving. The publish itself costs under
  // 200 ms. CGH 2026-08-11
  if (gGeneration = 0) or gGenerationIsInTable then
    gGeneration := _NewGeneration;
  gGenerationIsInTable := False;
  Result := gGeneration;

  // Clear first. A cell this process no longer holds must not survive as a file:
  // it would be stamped with an older generation and rejected, but it would also
  // sit in the folder for ever.
  DiscardExprValues(Folder);
  TDiscard := GetTickCount;

  gSaveExclude := _BuildSaveExclusions;
  TExclude := GetTickCount;
  ExprValueSaveTimings;   // start its count here
  try
    Cells := _SaveAllCells(Folder, FP, Result, GroupMs);
  finally
    FreeAndNil(gSaveExclude);
  end;
  gStoredOnDisk := 1;
  gLastPublishTiming := Format('%d ms: emptying the folder %d, what may not be saved %d, sorting into cells %d, %s',
                          [GetTickCount - T0, TDiscard - T0, TExclude - TDiscard, GroupMs,
                           ExprValueSaveTimings]);
  LogMsgDetail(Format('Expression value cache: published %d value files for this dispatch in %d ms (generation %.8x); the area is untouched until it is saved.',
                [Cells, GetTickCount - T0, Result]));
end;

procedure ExprCacheLoadPersisted(const AreaFolder: string);
// Record it; the work happens in ExprCacheLoadPendingIfDue once the fingerprint
// has stopped moving. See the note on that routine.
begin
  if not ExprCacheEnabled then Exit;
  gPendingFolder := AreaFolder;
  gPendingLoad := True;
  gStoredOnDisk := -1;   // different area, look again
end;

procedure _DoLoadPersisted(const AreaFolder: string);
var
  T: TnxTable;
  fB, fV, fR, fS, fRB, fRV, fRR, fRS: TField;
  Gen, WantFP: UInt32;
  HaveGen, HaveFP: boolean;
  Folder, FP: string;
  Cells: TIntegerArray;
  i, Edges, Values, Files: Integer;
  ValuesStandAlone: boolean;
begin
  if not ExprCacheEnabled then Exit;
  FP := _Fingerprint;
  Gen := 0; WantFP := 0;
  HaveGen := False; HaveFP := False;
  Edges := 0; Values := 0; Files := 0;

  // A PROCESS TOLD WHERE THE VALUES ARE (a calculation worker) does not need the saved map to
  // take them. The map in its staged copy of the area is the one from the last SAVE; the
  // values were published by the IDE for this dispatch, and every value file carries the
  // fingerprint and the generation itself, which LoadExprValues checks. Insisting on the
  // saved map as well meant that after a branch was added or deleted, or under a new build,
  // or in an area never saved with a map, the workers took nothing until the area was next
  // saved, and evaluated everything again in each calculation meanwhile. A worker edits
  // nothing, so it has no invalidation to do with the map; what it evaluates it records
  // afresh and hands back. CGH 2026-12-14
  ValuesStandAlone := gForcedGeneration <> 0;

  T := _DepTable;
  try
    try
      if not T.Exists then
        begin
          if not ValuesStandAlone then Exit;
        end
      else
        T.Open;
    except
      on E: Exception do
        begin
          LogMsg('Expression value cache: no dependency map to load -- ' + E.Message);
          if not ValuesStandAlone then Exit;
        end;
    end;
    if T.Active then
    try
      fB := T.FieldByName('BranchID');       fV := T.FieldByName('VariableID');
      fR := T.FieldByName('RegionID');       fS := T.FieldByName('ScenarioID');
      fRB := T.FieldByName('RefBranchID');   fRV := T.FieldByName('RefVariableID');
      fRR := T.FieldByName('RefRegionID');   fRS := T.FieldByName('RefScenarioID');
      T.First;
      while not T.Eof do
        begin
          case fB.AsInteger of
            cRowGeneration:  begin Gen := UInt32(fRB.AsInteger); HaveGen := True; end;
            cRowFingerprint: begin WantFP := UInt32(fRB.AsInteger); HaveFP := True; end;
          else
            NoteDependency(fB.AsInteger, fV.AsInteger, fR.AsInteger, fS.AsInteger,
                           fRB.AsInteger, fRV.AsInteger, fRR.AsInteger, fRS.AsInteger);
            Inc(Edges);
          end;
          T.Next;
        end;
    finally
      T.Close;
    end;
  finally
    T.Free;
  end;

  // The map describes a model that no longer exists -- a branch added, moved or
  // retyped, or a different build. Nothing recorded against it can be trusted,
  // and there is no way to tell which parts survived, so all of it goes.
  if (not HaveFP) or (WantFP <> (_Hash32(FP) and $7FFFFFFF)) then
    begin
      ExprCacheClearAll('the saved dependency map describes a different model');
      Edges := 0;
      if not ValuesStandAlone then Exit;
    end;

  if (not HaveGen) and (not ValuesStandAlone) then
    begin
      LogMsg(Format('Expression value cache: loaded %d dependency edges, but no generation -- no values restored.', [Edges]));
      Exit;
    end;
  // A process that was TOLD the generation uses that, not the one in the table.
  // In a worker the table is a snapshot of the last save, while the values it is
  // being sent to read were published for this dispatch -- see ExprCacheForceOn.
  if gForcedGeneration <> 0 then
    Gen := UInt32(gForcedGeneration and $7FFFFFFF);
  // Adopt it for the rest of the session, so a worker's exported cells are
  // stamped with the same token the import will expect.
  gGeneration := Gen;
  gGenerationIsInTable := gForcedGeneration = 0;   // in a worker it came from the IDE, not the table

  Folder := ExprCacheFolderInUse(AreaFolder);
  if Folder = '' then Exit;
  Cells := ExprValueCellList(Folder);
  i := 0;
  while i + 1 < Length(Cells) do
    begin
      // MarkDescribed for each value restored: nothing is served from the cache
      // unless it has been positively described, and that fact lives in memory.
      Inc(Values, LoadExprValues(Folder, Cells[i], Cells[i + 1], FP, Gen, MarkDescribed));
      Inc(Files);
      Inc(i, 2);
    end;

  LogMsgDetail(Format('Expression value cache: loaded %d dependency edges and %d values from %d files (generation %.8x).',
                [Edges, Values, Files, Gen]));
end;

procedure ExprCacheLoadPendingIfDue;
begin
  if (not gPendingLoad) or (not ExprCacheEnabled) then Exit;
  gPendingLoad := False;   // once per area session, whatever the outcome
  // Everything restored counts as "already known", so a worker's export carries
  // only what IT worked out.
  gEdgeTag := 0;
  try
    _DoLoadPersisted(gPendingFolder);
  finally
    gEdgeTag := 1;
  end;
end;

procedure ExprCacheDiscardPendingLoad(const Why: string);
begin
  if not gPendingLoad then Exit;
  gPendingLoad := False;
  LogMsgDetail(Format('Expression value cache: the values saved with the area will not be loaded in this session -- every cached value was discarded (%s) before they had been read.', [Why]));
end;

function ExprCacheGenerationInUse: UInt64;
begin
  if gGeneration = 0 then
    gGeneration := _NewGeneration;
  Result := gGeneration;
end;

function ExprCacheOpaqueKeys: TArray<TBVSRKey>;
begin
  if gOpaque = nil then
    SetLength(Result, 0)
  else
    Result := gOpaque.Keys.ToArray;
end;

function ExprCacheComputedKeys(const Reason: Byte): TArray<TBVSRKey>;
var
  Pair: TPair<TBVSRKey, Byte>;
  N: Integer;
begin
  SetLength(Result, 0);
  if gComputedRun = nil then Exit;
  SetLength(Result, gComputedRun.Count);
  N := 0;
  for Pair in gComputedRun do
    if Pair.Value = Reason then
      begin
        Result[N] := Pair.Key;
        Inc(N);
      end;
  SetLength(Result, N);
end;

procedure ExprCacheNoteServed(const FromStore: boolean);
begin
  if not gOn then Exit;
  if FromStore then
    Inc(gServedFromStore)
  else
    Inc(gServedComputed);
end;

procedure ExprCacheNoteCellComputed(const ScenarioID, RegionID: Integer);
var
  K: TRSBVKey;
begin
  if not gOn then Exit;
  if gComputedCells = nil then
    gComputedCells := TDictionary<TRSBVKey, Byte>.Create;
  K.ScenarioID := ScenarioID;
  K.RegionID := RegionID;
  K.BranchID := 0; K.VariableID := 0;
  gComputedCells.AddOrSetValue(K, 1);
  // ...AND THE CURRENT ACCOUNTS CELL OF THE SAME REGION. A scenario cell
  // evaluates Current Accounts values for its region as it goes -- the base-year
  // data every scenario starts from -- and stores them under the Current
  // Accounts key. Claiming only the scenario cell left them behind: after a
  // parallel calculation of Africa 3.0 the IDE held 301,430 values against
  // 455,391 after a serial one, the 143,777 missing were all (Current Accounts,
  // region), and the next serial calculation re-evaluated every one of them
  // (77 s instead of 45). Two scenarios of one region now both hand the cell
  // back; the import merges them, which costs far less than computing them
  // again. CGH 2026-10-22
  if ScenarioID <> CurrentAccountsID then
    begin
      K.ScenarioID := CurrentAccountsID;
      gComputedCells.AddOrSetValue(K, 1);
    end;
end;

const
  cEdgeMagic: array [0 .. 3] of AnsiChar = ('L', 'E', 'X', '1');
  cEdgeVersion = 1;
  // magic(4) + version(4) + generation(8) + count(4). Named, because writing the
  // offset out by hand a second time is exactly how the first version of the
  // importer replayed every edge eight bytes into itself -- the checksum pass
  // walked from the right place and passed, and the pass that actually recorded
  // them walked from the wrong one. Silent, and it poisons the map rather than
  // failing. CGH 2026-08-10
  cEdgeHeaderBytes = 20;
  cEdgeTrailerBytes = 8;
  cEdgeRecBytes = 32;

procedure ExprCacheExportAdditions(const Folder: string; const Generation: UInt64);
// Worker side. Writes the edges this process added, plus a cell file for every
// (scenario, region) it has values for, into Folder.
var
  MS: TMemoryStream;
  Pair: TPair<TEdgeKey, Byte>;
  NK: TBVSRKey;
  Cells: TDictionary<TRSBVKey, Byte>;
  CK, Seen: TRSBVKey;
  U32, Added, Files: UInt32;
  I32: Integer;
  Chk: UInt64;
  FP, FN, TmpFN: string;
begin
  if (not gOn) or (gEdges = nil) or (Trim(Folder) = '') then Exit;
  ForceDirectories(Folder);
  FP := _Fingerprint;
  Added := 0;
  Files := 0;

  // --- edges ---
  MS := TMemoryStream.Create;
  try
    MS.WriteBuffer(cEdgeMagic, 4);
    U32 := cEdgeVersion;      MS.WriteBuffer(U32, 4);
    MS.WriteBuffer(Generation, 8);
    U32 := 0;                 MS.WriteBuffer(U32, 4);   // count, patched below
    Assert(MS.Size = cEdgeHeaderBytes, 'ExprDependency edge header size');
    Chk := 0;
    for Pair in gEdges do
      if Pair.Value <> 0 then
        begin
          I32 := Pair.Key.B;  MS.WriteBuffer(I32, 4);  Chk := Chk xor UInt64(UInt32(I32));
          I32 := Pair.Key.V;  MS.WriteBuffer(I32, 4);  Chk := Chk xor (UInt64(UInt32(I32)) shl 8);
          I32 := Pair.Key.R;  MS.WriteBuffer(I32, 4);  Chk := Chk xor (UInt64(UInt32(I32)) shl 16);
          I32 := Pair.Key.S;  MS.WriteBuffer(I32, 4);  Chk := Chk xor (UInt64(UInt32(I32)) shl 24);
          I32 := Pair.Key.RB; MS.WriteBuffer(I32, 4);  Chk := Chk xor (UInt64(UInt32(I32)) shl 32);
          I32 := Pair.Key.RV; MS.WriteBuffer(I32, 4);  Chk := Chk xor (UInt64(UInt32(I32)) shl 40);
          I32 := Pair.Key.RR; MS.WriteBuffer(I32, 4);  Chk := Chk xor (UInt64(UInt32(I32)) shl 48);
          I32 := Pair.Key.RS; MS.WriteBuffer(I32, 4);  Chk := Chk xor (UInt64(UInt32(I32)) shl 56);
          Inc(Added);
        end;
    MS.Position := cEdgeHeaderBytes - 4;   // the count slot
    MS.WriteBuffer(Added, 4);
    MS.Position := MS.Size;
    MS.WriteBuffer(Chk, 8);
    // Same atomic publish as the value files: the IDE globs this folder while
    // other workers are still writing to their own.
    FN := IncludeTrailingPathDelimiter(Folder) + 'edges.bin';
    TmpFN := FN + '.tmp';
    try
      MS.SaveToFile(TmpFN);
      if not MoveFileExW(PWideChar(TmpFN), PWideChar(FN), MOVEFILE_REPLACE_EXISTING) then
        DeleteFile(PWideChar(TmpFN));
    except
      DeleteFile(PWideChar(TmpFN));
    end;
  finally
    MS.Free;
  end;

  // --- values, as ordinary cell files in a folder of our own ---
  //
  // ONLY THE CELLS THIS PROCESS COMPUTED. The store also holds everything the
  // worker loaded -- Current Accounts, the scenarios it inherits through -- and
  // writing those back would have each of N workers republish the whole model
  // for the IDE to re-read N times over. Africa: 6 workers x 45 cells x ~58,000
  // values per calculation, to say nothing new.
  // START FROM WHAT WAS EVALUATED, not from the store. With the IDE's values loaded the store
  // holds the whole model (Africa 3.0: 460,000 values) while the worker evaluated a handful,
  // and going through the store -- once to find the cells, once to work out what may not be
  // saved, once more for every cell file -- took 3 to 4 s to write 69 values. Nothing
  // evaluated means nothing to hand back, and none of that work. CGH 2026-12-14
  if (gComputedSinceExport = nil) or (gComputedSinceExport.Count = 0) or
     (NewMemStoreDictionary = nil) then
    begin
      LogMsgDetail(Format('Expression value cache: exported %d new dependency edges and no value files to %s.',
                    [Added, Folder]));
      Exit;
    end;
  gSaveExclude := _BuildSaveExclusions;
  Cells := TDictionary<TRSBVKey, Byte>.Create;
  try
    for NK in gComputedSinceExport.Keys do
      begin
        CK.RegionID := NK.RegionID;
        CK.ScenarioID := NK.ScenarioID;
        CK.BranchID := 0; CK.VariableID := 0;
        if (gComputedCells = nil) or (gComputedCells.Count = 0) or
           gComputedCells.ContainsKey(CK) then
          Cells.AddOrSetValue(CK, 1);
      end;
    // ...AND ONLY THE VALUES IT EVALUATED, not the ones it loaded for those cells. The IDE
    // published every value it still believes before the dispatch, so a worker that loaded
    // them and wrote them out again told the IDE nothing: Africa 3.0, after one edit, handed
    // back 1.4 to 1.6 million values where about 480,000 are evaluated from cold, and the
    // FLUSH took 6 to 7 s instead of under 1 s -- as much as the loaded values had saved in
    // calculating. A worker that loaded nothing evaluates everything, and so still hands
    // everything back. CGH 2026-12-14
    for Seen in Cells.Keys do
      if SaveExprValues(IncludeTrailingPathDelimiter(Folder),
                        Seen.ScenarioID, Seen.RegionID, FP, Generation, _SafeAndNewlyComputed) > 0 then
        Inc(Files);
  finally
    Cells.Free;
    FreeAndNil(gSaveExclude);
    // The next export starts from here.
    if gComputedSinceExport <> nil then
      gComputedSinceExport.Clear;
  end;

  LogMsgDetail(Format('Expression value cache: exported %d new dependency edges and %d value files to %s.',
                [Added, Files, Folder]));
end;

procedure ExprCacheImportAdditions(const Folder: string; const Generation: UInt64;
  out Edges, Values: Integer);
// IDE side. The mirror of the above. Anything malformed is ignored rather than
// treated as an error -- like the dictionary snapshot, this payload is an
// optimisation, and the worst a bad one may cost is recomputation.
var
  FS: TFileStream;
  Buf: TBytes;
  Size, i: Integer;
  P: PByte;
  Ver, Count: UInt32;
  Gen, Chk, WantChk: UInt64;
  E: array [0 .. 7] of Integer;
  j: Integer;
  FP, FN: string;
  CellList: TIntegerArray;
begin
  Edges := 0;
  Values := 0;
  if (not gOn) or (Trim(Folder) = '') or (not DirectoryExists(Folder)) then Exit;
  FP := _Fingerprint;

  // --- edges ---
  FN := IncludeTrailingPathDelimiter(Folder) + 'edges.bin';
  if FileExists(FN) then
    begin
      Buf := nil;
      try
        FS := TFileStream.Create(FN, fmOpenRead or fmShareDenyNone);
        try
          Size := FS.Size;
          if Size >= 28 then
            begin
              SetLength(Buf, Size);
              FS.ReadBuffer(Buf[0], Size);
            end;
        finally
          FS.Free;
        end;
      except
        Buf := nil;
      end;
      if Length(Buf) >= cEdgeHeaderBytes + cEdgeTrailerBytes then
        begin
          P := @Buf[0];
          if CompareMem(P, @cEdgeMagic, 4) then
            begin
              Inc(P, 4);
              Move(P^, Ver, 4);   Inc(P, 4);
              Move(P^, Gen, 8);   Inc(P, 8);
              Move(P^, Count, 4); Inc(P, 4);
              // Size is what proves Count trustworthy, so test it before Count is
              // used for anything -- including as a loop bound.
              if (Ver = cEdgeVersion) and (Gen = Generation) and
                 (Count <= UInt32((Length(Buf) - cEdgeHeaderBytes - cEdgeTrailerBytes) div cEdgeRecBytes)) and
                 (Length(Buf) = cEdgeHeaderBytes + Integer(Count) * cEdgeRecBytes + cEdgeTrailerBytes) then
                begin
                  Chk := 0;
                  Move(Buf[Length(Buf) - cEdgeTrailerBytes], WantChk, 8);
                  for i := 0 to Integer(Count) - 1 do
                    for j := 0 to 7 do
                      begin
                        Move(P^, E[j], 4);
                        Inc(P, 4);
                        Chk := Chk xor (UInt64(UInt32(E[j])) shl (j * 8));
                      end;
                  if Chk <> WantChk then
                    LogMsg('Expression value cache: ignoring a worker edge file whose checksum does not match.')
                  // Count = 0 is the ordinary case once the map is complete: the
                  // worker learnt nothing new. Indexing Buf at the header size
                  // would then be one past the end of the array, which is a range
                  // error rather than an empty loop.
                  else if Count > 0 then
                    begin
                      P := @Buf[cEdgeHeaderBytes];
                      for i := 0 to Integer(Count) - 1 do
                        begin
                          for j := 0 to 7 do
                            begin
                              Move(P^, E[j], 4);
                              Inc(P, 4);
                            end;
                          NoteDependency(E[0], E[1], E[2], E[3], E[4], E[5], E[6], E[7]);
                          Inc(Edges);
                        end;
                    end;
                end
              else
                LogMsg('Expression value cache: ignoring a worker edge file from a different generation or version.');
            end;
        end;
    end;

  // --- values ---
  CellList := ExprValueCellList(IncludeTrailingPathDelimiter(Folder));
  i := 0;
  while i + 1 < Length(CellList) do
    begin
      Inc(Values, LoadExprValues(IncludeTrailingPathDelimiter(Folder),
                                 CellList[i], CellList[i + 1], FP, Generation, MarkDescribed));
      Inc(i, 2);
    end;
end;

procedure ExprCacheReport(const What: string);
var
  Pct: Double;
  nEdges, nDescribed, nOpaque, nHeld, nComputed: Integer;
begin
  if not gOn then Exit;
  // Plain ifs: IIF is a function, so iif(L <> nil, L.Count, 0) read the Count of a nil list, an
  // access violation at FLUSH in a worker that found every value in the cache and so never made
  // gComputedRun. Bug 549. CGH 2026-11-03
  nEdges := 0;
  if gEdges <> nil then
    nEdges := gEdges.Count;
  nDescribed := 0;
  if gDescribed <> nil then
    nDescribed := gDescribed.Count;
  nOpaque := 0;
  if gOpaque <> nil then
    nOpaque := gOpaque.Count;
  nHeld := 0;
  if NewMemStoreDictionary <> nil then
    nHeld := NewMemStoreDictionary.Count;
  nComputed := 0;
  if gComputedRun <> nil then
    nComputed := gComputedRun.Count;
  LogMsgDetail(Format('Expression value cache after %s: %d edges, %d described, %d not describable, %d invalidations dropping %d values, %d full clears, %d values held.',
                [What, nEdges, nDescribed, nOpaque, gInvalidations, gValuesDropped, gClears, nHeld]));
  if gServedFromStore + gServedComputed > 0 then
    Pct := 100.0 * gServedFromStore / (gServedFromStore + gServedComputed)
  else
    Pct := 0;
  LogMsgDetail(Format('Expression value cache reads: %d served from the store, %d computed (%.1f%% served).',
                [gServedFromStore, gServedComputed, Pct]));
  LogMsgDetail(Format('Expression value cache: this calculation evaluated %d distinct expressions (%d evaluations): %d not describable, %d never described (derived in code), %d described but with no value held.',
                [nComputed, gComputeCalls,
                 gComputedByReason[1], gComputedByReason[2], gComputedByReason[3]]));
end;

function ExprCacheCounts: string;
var
  nHeld: Integer;
begin
  if not gOn then
    Exit('off');
  nHeld := 0;
  if NewMemStoreDictionary <> nil then
    nHeld := NewMemStoreDictionary.Count;
  Result := Format('%d values held, %d reads served from the store, %d computed',
              [nHeld, gServedFromStore, gServedComputed]);
end;

end.
