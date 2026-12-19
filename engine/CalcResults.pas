// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcResults
//  Purpose:    Reading and writing calculated results in LEAP's binary results files.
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

unit CalcResults;

// ---------------------------------------------------------------------------
// Calc-engine binary results I/O.
//
// This unit contains the standalone result read/write functions extracted
// from Results.pas. These functions operate on the binary results arrays
// defined in LEAPUtil.pas (BinaryResult, MemBinResults, WasReadResults)
// and have no dependency on TResultsModule, VCL, or any IDE data modules.
//
// The two "router" functions — WriteResult and ReadResult — handle both
// binary results (via NewWriteResult/NewReadResult) and non-binary results
// (via the ICalcResultsQuery interface in CalcResultsQuery.pas). This
// allows the calc engine to call WriteResult/ReadResult without depending
// on TResultsModule directly.
//
// Functions in this unit:
//   Binary core:  NewWriteResult, NewReadResult, GetBinFilePos
//   Lifecycle:    InitBinaryResults, OpenBinaryResults, CloseBinaryResults,
//                 DeleteBinaryResults, CleanUnusedBinaryResults
//   Persistence:  LoadResults, SaveResults
//   Utilities:    ZapWasReadResults, WriteResult, ReadResult, WriteResultZeros
//
// All binary result arrays (BinaryResult, MemBinResults, WasReadResults)
// are declared in LEAPUtil.pas, not here.
// ---------------------------------------------------------------------------

interface

// Relative path: this unit lives in engine\, the include sits at the repo
// root, and neither Leap.dproj nor LEAPCalc.dproj sets an include search path.
// Without this, LEAPGUI is undefined here in BOTH builds and the
// {$IFNDEF LEAPGUI} guard in CleanUnusedBinaryResults fires everywhere.
{$I ..\LEAPDEFINES.INC}

uses
  SysUtils, LEAPUtil,
  StochasticStats, // ResultStatisticID / ReadStatisticResult: the statistics of a stochastic calculation. CGH 2026-10-25
  CalcSparseBin;  // TSparseRegion + sparse bin format (Stage A4 pilot)

var
  // Phase 1 Stage A4 — sparse counterpart of MemBinResults, populated
  // (Phase 1 Stage C7: hash mode is the unconditional calc path.)
  // One TSparseRegion per used region. Initialized by InitBinaryResults
  // under hash mode; freed by CloseBinaryResults.
  MemSparseBin: TMemSparseBinResults;

procedure WriteResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double; const PseudoVariableID: integer = 0);
procedure WriteResultZeros(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double; const PseudoVariableID: integer = 0);
function ReadResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1: integer; ExtraID2: integer = -1): double;
Procedure NewWriteResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer; const TheValue: double);
function NewReadResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer): double;
function GetBinFilePos(const BVEEIndex, YearID: integer): integer; {$IFNDEF DEBUG} Inline; {$ENDIF}
procedure InitBinaryResults;
function OpenBinaryResults(const ReadOnly: boolean): boolean;
procedure CloseBinaryResults;
procedure DeleteBinaryResults(const ScenarioID, RegionID: integer);
Procedure LoadResults(const ScenarioID: integer);
Procedure SaveResults(const ScenarioID: integer);
Procedure ZapWasReadResults(const RegionID: integer);
procedure CleanUnusedBinaryResults(TheArea: string);

implementation

uses
  gnugettext,
  // Calc-engine abstractions (no IDE dependency)
  CalcDiagnostics, CalcResultsQuery,
  // Circular implementation-uses: GetBVEEPos lives in ExpressionUnit
  ExpressionUnit,
  Stochastic, // StochasticRunIndex: a run's sampled data variables go into its bins before they are saved
  // CalcBVEEHash removed 2026-07-28: this unit referenced none of its exports.
  // FNV1A64 is called from ExpressionUnit.GetBVEEPos, not from here; the only
  // mention left in this file is a comment naming the hash.
  Generics.Collections,
  Classes // TThread.GetTickCount64
  ;

// ---------------------------------------------------------------------------
// Cross-scenario bin cache LRU + budget.
//
// Post-Calculate result viewing (Energy Balance, Sankey, Charts, tooltips)
// calls NewReadResult for every cell × year × variable it displays. For
// any (S, R) that hasn't yet been touched, NewReadResult lazy-loads the
// whole result bin via TSparseRegion.LoadFromFile and parks it in
// BinaryResult[SX, RX].SparseBin. Until this commit those loads
// accumulated without bound -- on Africa (1,404 (S, R) pairs × ~25 MB
// per bin) the cache could grow past available RAM and OOM the IDE.
//
// Behaviour added:
//   * BinCacheTotalBytes tracks aggregate resident bytes across all
//     currently-loaded BinaryResult[*, *].SparseBin entries.
//   * BinCacheLRU is the (SX, RX) access order, MRU at index 0.
//   * On cache miss, EvictUntilUnderBudget pops tail entries (LRU)
//     until the total is under budget, then the new bin is loaded.
//   * On cache hit, the (SX, RX) is moved to the front of the list.
//   * On bulk free (CloseBinaryResults, ZapResults), the LRU is cleared.
//   * On targeted free (DeleteBinaryResults), the single entry is
//     removed from the LRU and its bytes deducted.
//
// UX consequence: same as legacy cs -- switching scenarios in a result
// view pays a per-scenario disk-load (5-10 s on Africa); same-scenario
// re-views are cache hits. Memory is bounded; OOM no longer possible
// regardless of how many scenarios the user cycles through.
//
// JIT migration point: a future pass replaces the whole-bin LoadFromFile
// in NewReadResult's cache-miss branch with a binary-search-on-disk
// per-value lookup (the LSB1 format's sorted-by-slot layout is built
// to support this). At that point the LRU may collapse to a much
// smaller hot-value cache or be dropped entirely.
// ---------------------------------------------------------------------------

var
  BinCacheLRU: TList<UInt64>;        // packed (SX shl 32) or RX, MRU at index 0
  BinCacheTotalBytes: Int64;

const
  // 2 GB budget. Sized to hold one active scenario's region set
  // comfortably on the largest area in the corpus (Africa: 54 regions
  // × ~25 MB = ~1.35 GB) with headroom for cross-scenario reads from
  // one parent during calc. Smaller models fit trivially.
  BinCacheBudgetBytes: Int64 = Int64(2) * 1024 * 1024 * 1024;

function PackSR(SX, RX: Integer): UInt64; inline;
begin
  Result := (UInt64(Cardinal(SX)) shl 32) or UInt64(Cardinal(RX));
end;

procedure UnpackSR(PackedVal: UInt64; out SX, RX: Integer); inline;
begin
  SX := Integer(PackedVal shr 32);
  RX := Integer(PackedVal and $FFFFFFFF);
end;

procedure TouchBinCacheLRU(SX, RX: Integer);
var
  P: UInt64;
  Idx: Integer;
begin
  if BinCacheLRU = nil then Exit;
  P := PackSR(SX, RX);
  Idx := BinCacheLRU.IndexOf(P);
  if Idx > 0 then
  begin
    BinCacheLRU.Delete(Idx);
    BinCacheLRU.Insert(0, P);
  end
  else if Idx < 0 then
    BinCacheLRU.Insert(0, P);
end;

procedure EvictBinCacheEntry(SX, RX: Integer);
var
  SR: TSparseRegion;
begin
  if (SX < 0) or (SX > High(BinaryResult)) then Exit;
  if (RX < 0) or (RX > High(BinaryResult[SX])) then Exit;
  if BinaryResult[SX, RX].SparseBin = nil then Exit;
  SR := TSparseRegion(BinaryResult[SX, RX].SparseBin);
  try
    Dec(BinCacheTotalBytes, SR.EstimatedBytesResident);
    if BinCacheTotalBytes < 0 then BinCacheTotalBytes := 0;
    SR.Free;
  finally
    BinaryResult[SX, RX].SparseBin := nil;
  end;
end;

procedure RemoveFromBinCacheLRU(SX, RX: Integer);
var
  Idx: Integer;
begin
  if BinCacheLRU = nil then Exit;
  Idx := BinCacheLRU.IndexOf(PackSR(SX, RX));
  if Idx >= 0 then BinCacheLRU.Delete(Idx);
end;

procedure EvictUntilUnderBudget;
var
  Tail: UInt64;
  SX, RX: Integer;
begin
  if BinCacheLRU = nil then Exit;
  // Pop tail until we're under budget or the list is empty. Never evict
  // index 0 (the entry we just touched / are about to read) -- that's
  // the working set we're explicitly protecting.
  while (BinCacheTotalBytes > BinCacheBudgetBytes) and (BinCacheLRU.Count > 1) do
  begin
    Tail := BinCacheLRU.Last;
    BinCacheLRU.Delete(BinCacheLRU.Count - 1);
    UnpackSR(Tail, SX, RX);
    EvictBinCacheEntry(SX, RX);
  end;
end;

procedure ClearBinCacheLRU;
begin
  if BinCacheLRU <> nil then BinCacheLRU.Clear;
  BinCacheTotalBytes := 0;
end;

// ---------------------------------------------------------------------------
// GetBinFilePos — compute the file offset for a given BVEE index and year.
// Pure arithmetic, inlined in release builds.
// ---------------------------------------------------------------------------

function GetBinFilePos(const BVEEIndex, YearID: integer): integer;
begin
  result := (YearID - gl.YearOffset) + (BVEEIndex * gl.BinFileRecSize);
end;

// ---------------------------------------------------------------------------
// CleanUnusedBinaryResults — delete .bin files for non-existent
// scenario/region combinations.
// ---------------------------------------------------------------------------

procedure CleanUnusedBinaryResults(TheArea: string);
// Delete bins in the AREA folder whose scenario or region no longer exists.
// Nothing can ever read such a file: the id in its name resolves to no
// scenario or no region.
//
// NOT CALLED FROM ANYWHERE, DELIBERATELY. It was wired into AskandSave on
// 2026-08-08 and taken back out the same day, because the problem it addresses
// could not be shown to exist. The premise was a comment in CalcOrchestrator
// (~:367) describing an Africa copy on Z: that had reached 18 GB / 1296 bins;
// the live Africa 3.0 turned out to be a complete 3 x 54 grid -- scenario ids
// 1, 2, 4 and region ids 2..55, 162 files, not one orphan. Note the absent
// id 3: a scenario had been deleted and its bins went with it, so something
// already cleans up on delete. Deleting user data to fix an unobserved problem
// is the wrong trade.
//
// Kept, and repaired, so it is correct if evidence ever turns up. To check for
// orphans first:
//   Get-ChildItem '<area>' -Filter 'Result*.bin' | ... match Results-S(\d+)R(\d+)
// and compare the distinct ids against the model's live scenarios and regions.
//
// The two faults repaired 2026-08-08 (CGH) -- either would have made calling
// the original useless or wrong:
//   * it probed ids 0..100 in a nested loop, so it could not see an orphan
//     whose scenario or region id exceeded 100 -- and ids climb as items are
//     added and deleted over a model's life, which is exactly when orphans
//     appear;
//   * it required BOTH the scenario AND the region to be missing (and, not
//     or). A bin for a deleted scenario in a region that still exists -- the
//     common case by far -- was never removed.
// Now it enumerates the files that are actually there and tests each one.
var
  SR: TSearchRec;
  ThePath, FN: string;
  ScenarioID, RegionID: integer;
  // Dynamic array rather than TStringList: this unit's uses clause is kept
  // lean so it links into LEAPCalc, and System.Classes is not in it.
  Orphans: TArray<string>;
  Total, Deleted: integer;
begin
  {$IFNDEF LEAPGUI}
  // The worker's folder holds only what it just calculated, and it does not
  // own the user's area. Never prune from here.
  Exit;
  {$ENDIF}
  ThePath := IncludeTrailingPathDelimiter(gl.LEAPAreasFolder + trim(TheArea));
  if (trim(TheArea) = '') or (not SysUtils.DirectoryExists(ThePath)) then
    Exit;
  // Refuse to run against unloaded model state. GetScenario / GetRegion answer
  // "no such id" for EVERYTHING when their index dictionaries are nil or the
  // arrays are empty -- mid-rebuild, or before an area is open. Every bin
  // would then look like an orphan and this would delete the lot.
  if (ScenarioIXDictionary = nil) or (RegionIXDictionary = nil) or
     (Length(ScenarioArray) = 0) or (Length(RegionArray) = 0) then
    Exit;

  Total := 0;
  SetLength(Orphans, 0);
  if FindFirst(ThePath + 'Results-S*R*.bin', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) <> 0 then
          Continue;
        if not ParseBinFileName(SR.Name, ScenarioID, RegionID) then
          Continue;
        Inc(Total);
        if (GetScenario(ScenarioID).ID = -1) or (GetRegion(RegionID).ID = -1) then
          begin
            SetLength(Orphans, Length(Orphans) + 1);
            Orphans[High(Orphans)] := SR.Name;
          end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;

  if Length(Orphans) = 0 then
    Exit;
  // Second guard, and the one that actually earns its keep: if EVERY bin looks
  // orphaned, believe the model state is wrong rather than the files. A real
  // area always has at least one live scenario/region pair on disk.
  if Length(Orphans) = Total then
    begin
      LogMsg(Format('Skipped pruning results in "%s": all %d bins looked ' +
                    'orphaned, which means the scenario/region lists were ' +
                    'not loaded', [TheArea, Total]));
      Exit;
    end;

  Deleted := 0;
  for FN in Orphans do
    try
      if MyDeleteFile(ThePath + FN) then
        Inc(Deleted);
    except
      // A bin still held open is simply left for the next save.
    end;
  if Deleted > 0 then
    LogMsg(Format('Pruned %d orphaned result bin(s) of %d from "%s"',
                  [Deleted, Total, TheArea]));
end;

// ---------------------------------------------------------------------------
// CloseBinaryResults — close all open binary result file handles.
// ---------------------------------------------------------------------------

procedure CloseBinaryResults;
var
  r, s: integer;
begin
  // Stage B3 (one truth) + 2026-05-10 fix: dense file-of-double BinFile
  // handles are never opened under sparse-only path. The pre-B3
  // safety-close was: if IsOpen then CloseFile(BinFile) -- but
  // post-B3 OpenBinaryResults sets IsOpen := True WITHOUT actually
  // doing Reset/Rewrite on BinFile. So CloseFile would raise
  // Pascal I/O error 103 "File not open"; the surrounding try/except
  // swallowed it at runtime, but the debugger's "Notify on language
  // exceptions" breaks on it first, blocking IDE-driven Calculate
  // (which traverses InitBinaryResults -> CloseBinaryResults during
  // AnalysisViewExecute on FormStartup). Localized via RAD Studio
  // attach 2026-05-10. Removing the dead-code CloseFile is the
  // first-principles fix; the BinFile field itself is retained in
  // TBinaryResults for binary compatibility but is unused.
  for s := 0 to High(BinaryResult) do
    for r := 0 to High(BinaryResult[s]) do
      begin
        BinaryResult[s, r].IsOpen := false;
        // Phase 1 Stage B1 — free the cross-scen SparseBin cache if
        // present. (Owner of this field is the (SX, RX) entry in
        // BinaryResult; freed both here and in DeleteBinaryResults.)
        if BinaryResult[s, r].SparseBin <> nil then
        begin
          BinaryResult[s, r].SparseBin.Free;
          BinaryResult[s, r].SparseBin := nil;
        end;
      end;
  // LRU bookkeeping resets in lockstep with the bulk free above.
  ClearBinCacheLRU;
  ClearStatisticBinCache; // the loaded statistic bins go with the scenario bins. CGH 2026-10-25
  // Phase 1 Stage A4 — DO NOT free MemSparseBin instances here.
  // Two callers: (1) InitBinaryResults at the start, which then
  // re-allocates; (2) OpenBinaryResults at the start, which would
  // leave them dangling. The (2) caller is gated off under hash
  // mode now (see OpenBinaryResults). MemSparseBin lifecycle is
  // owned by InitBinaryResults; that function explicitly frees+
  // re-allocates inside its hash-mode block.
end;

// ---------------------------------------------------------------------------
// OpenBinaryResults — open (or create) binary result files for all
// scenario/region combinations. Returns true if all files were newly
// created (AllZap), indicating the results structure needs saving.
// ---------------------------------------------------------------------------

function OpenBinaryResults(const ReadOnly: boolean): boolean;
var
  r, s: integer;
begin
  // Stage B3 (one truth) -- sparse path only. Dense file-of-double
  // handles are unused; sparse bins flow through TSparseRegion in
  // SaveResults / LoadResults. We set IsOpen=true on every included
  // (s, r) so the engine treats each cell as a fresh-calc target.
  // CloseBinaryResults is NOT called here -- InitBinaryResults's
  // sparse alloc block owns MemSparseBin lifecycle (calling
  // CloseBinaryResults here would free the just-allocated stores
  // without re-allocation, AV at first NewWriteResult).
  // Result: AllZap=True (every cell needs calc; sparse files are
  // overwritten in SaveResults).
  // The array is sized by InitBinaryResults from ScenarioArray x UsedRegionArray. Several paths
  // rebuild those arrays without re-sizing this one (e.g. a region made unused, a scenario removed),
  // and the loop below then indexes ScenarioArray past its end: crash report "Range check error"
  // in OpenBinaryResults from Save. Re-size here when the shapes disagree; the stale contents were
  // keyed by the old scenario/region indexes and could not be trusted anyway. CGH 2026-09-03
  if (Length(BinaryResult) <> Length(ScenarioArray)) or
     ((Length(BinaryResult) > 0) and (Length(BinaryResult[0]) <> Length(UsedRegionArray))) then
    begin
      LogMsg(Format('OpenBinaryResults: results array is %d x %d but there are now %d scenarios and %d used regions; re-initializing.',
        [Length(BinaryResult), iif(Length(BinaryResult) > 0, Length(BinaryResult[0]), 0), Length(ScenarioArray), Length(UsedRegionArray)]));
      InitBinaryResults;
    end;
  for s := 0 to High(BinaryResult) do
    for r := 0 to High(BinaryResult[s]) do
      // 2026.7 calculate-CA-once: Current Accounts is the canonical CA-year
      // store -- its cells must be fresh-calc targets too even though CA is
      // not IncludeInResults, so the forced CA calc can save them and the
      // CA-year read redirect (NewReadResult) can read them. CGH 2026-06-27
      if ScenarioArray[s].IncludeInResults or IsCA(ScenarioArray[s].ID) then
      begin
        BinaryResult[s, r].IsOpen := True;
        BinaryResult[s, r].FSize := 0;
      end;
  Result := True;
end;

// ---------------------------------------------------------------------------
// InitBinaryResults — allocate the BinaryResult array for all
// scenario/region combinations and reset state.
// ---------------------------------------------------------------------------

procedure InitBinaryResults;
var
  r, s: integer;
  LongFileName: string;
  RegRec: TRegionRecord;
begin
  CloseBinaryResults;
  SetLength(MemBinResults, 0);
  SetLength(WasReadResults, 0);
  SetLength(BinaryResult, 0);
  SetLength(BinaryResult, Length(ScenarioArray), Length(UsedRegionArray));
  for s := 0 to High(ScenarioArray) do
    for r := 0 to High(UsedRegionArray) do
      begin
        RegRec := GetRegion(UsedRegionArray[r]);
        with BinaryResult[s, r] do
          begin
            BinaryResult[s, r].ScenarioID := ScenarioArray[s].ID;
            BinaryResult[s, r].RegionID := UsedRegionArray[r];
            LongFileName := GetBinFileName(gl.WorkPath, ScenarioArray[s].ID, UsedRegionArray[r]);
            BinaryResult[s, r].IsOpen := false;
            FSize := 0;
            SetLength(BinResults, 0);
          end;
      end;
  // Stage B3 (one truth) -- allocate per-region sparse stores. Each
  // TSparseRegion owns its own TDictionary + Slots/Payloads + WasRead
  // bit-set. InitBinaryResults is the sole owner of MemSparseBin's
  // lifecycle: it frees existing instances and creates fresh ones.
  for r := 0 to High(MemSparseBin) do
    if Assigned(MemSparseBin[r]) then
      FreeAndNil(MemSparseBin[r]);
  SetLength(MemSparseBin, Length(UsedRegionArray));
  for r := 0 to High(UsedRegionArray) do
    MemSparseBin[r] := TSparseRegion.Create(gl.BinFileRecSize, gl.YearOffset);
end;

// ---------------------------------------------------------------------------
// DeleteBinaryResults — delete binary result files and reset in-memory
// arrays for a specific scenario/region.
// ---------------------------------------------------------------------------

procedure DeleteBinaryResults(const ScenarioID, RegionID: integer);
var
  SX, RX: integer;
  TheFileName: string;
begin
  SX := GetScenarioIndex(ScenarioID);
  RX := GetRegionUsedIndex(RegionID);
  // Stage B3 (one truth) -- clear the in-calc sparse region + delete the
  // on-disk LSB1 file + free the cross-scen SparseBin cache for (SX, RX).
  if (RX >= 0) and (RX <= High(MemSparseBin)) and Assigned(MemSparseBin[RX]) then
    MemSparseBin[RX].Clear;
  TheFileName := BinWritePath(ScenarioID, RegionID);
  // CGH 2026-08-10: expression-value-cache investigation -- a region's bins go
  // missing after a cached recalculation and this is one of the two paths that
  // can remove one.
  if FileExists(TheFileName) then
    LogMsg(Format('DeleteBinaryResults: scenario %d region %d -> deleting "%s"',
                  [ScenarioID, RegionID, TheFileName]));
  if FileExists(TheFileName) then MyDeleteFile(TheFileName);
  // Under read-in-place, deleting the work-folder copy would merely un-hide
  // the area folder's -- so this cell would go on serving the results it was
  // just told to discard. Shadow it instead of deleting it: the area folder
  // holds the user's SAVED results and must not be touched until they save.
  ShadowAreaBin(ScenarioID, RegionID);
  if Between(SX, 0, High(BinaryResult)) and Between(RX, 0, High(BinaryResult[SX])) then
  begin
    BinaryResult[SX, RX].IsOpen := false;
    BinaryResult[SX, RX].FSize := 0;
    if BinaryResult[SX, RX].SparseBin <> nil then
    begin
      // Keep the LRU bookkeeping consistent with the targeted free.
      RemoveFromBinCacheLRU(SX, RX);
      Dec(BinCacheTotalBytes,
        TSparseRegion(BinaryResult[SX, RX].SparseBin).EstimatedBytesResident);
      if BinCacheTotalBytes < 0 then BinCacheTotalBytes := 0;
      BinaryResult[SX, RX].SparseBin.Free;
      BinaryResult[SX, RX].SparseBin := nil;
    end;
  end;
end;

// ---------------------------------------------------------------------------
// LoadResults — load binary results into MemBinResults for a scenario.
// Called at the start of calculating each scenario to make previously
// calculated region results available for cross-scenario reads.
// ---------------------------------------------------------------------------

Procedure LoadResults(const ScenarioID: integer);
var
  SX, i, r: integer;
  TheFileName: string;
begin
  // Stage B3 (one truth) -- sparse load path. Each region's
  // MemSparseBin slot is reset and (if its bin file exists under the
  // LSB1 sparse format) populated from disk. RegIsCalculated[r] = True
  // means "this region was already calculated in a previous scenario
  // in this run" -- load it for cross-scenario reads.
  SX := GetScenarioIndex(ScenarioID);
  if Length(MemSparseBin) <> Length(UsedRegionArray) then
  begin
    // Defensive: if InitBinaryResults wasn't called for the current
    // UsedRegionArray (e.g., region was switched mid-calc), allocate now.
    for i := 0 to High(MemSparseBin) do
      if Assigned(MemSparseBin[i]) then FreeAndNil(MemSparseBin[i]);
    SetLength(MemSparseBin, Length(UsedRegionArray));
    for r := 0 to High(UsedRegionArray) do
      MemSparseBin[r] := TSparseRegion.Create(gl.BinFileRecSize, gl.YearOffset);
  end;
  for r := 0 to High(UsedRegionArray) do
  begin
    MemSparseBin[r].Clear;
    if ScenarioArray[SX].RegIsCalculated[r] then
    begin
      // READ: resolve across both folders. Under read-in-place a region
      // calculated in an earlier session has its bin in the area folder.
      TheFileName := ResolveBinFileName(ScenarioID, UsedRegionArray[r]);
      if FileExists(TheFileName) then
        MemSparseBin[r].LoadFromFile(TheFileName);
    end;
  end;
end;

// ---------------------------------------------------------------------------
// SaveResults — flush MemBinResults to binary files for regions that
// were just calculated in this scenario.
// ---------------------------------------------------------------------------

Procedure SaveResults(const ScenarioID: integer);
var
  SX, r: integer;
  TheFileName: string;
begin
  if not gl.AnyResultsWritten then Exit;
  // Stochastic: in a run, the value of every data variable a Vary was sampled at goes into the
  // bins now, while they are still in memory, so the kept run bins and the statistic bins carry
  // it (StochasticStats.WriteRunDataResults). CGH 2026-10-26
  if StochasticRunIndex > 0 then
    WriteRunDataResults(ScenarioID, -1);
  SX := GetScenarioIndex(ScenarioID);
  // Stage B3 (one truth) -- sparse bins flow through
  // TSparseRegion.SaveToFile (LSB1 magic, sorted slots ascending,
  // 32-byte SHA-256 trailer). Dense BinFile handles are unused.
  // Every calculated region writes its own bin -- including a
  // self-inheriting template region (InheritRegionID = ID). A template
  // is a real region with real results; being an inheritance source for
  // other regions does NOT make its own bin redundant. (Skipping it
  // dropped the template's results to 0 in "All Regions" views --
  // regression from 1adf154, reverted.)
  for r := 0 to High(UsedRegionArray) do
    if (not ScenarioArray[SX].RegIsCalculated[r])
       and (r <= High(MemSparseBin))
       and Assigned(MemSparseBin[r]) then
    begin
      // WRITE: always the work folder. The area folder is only ever written
      // by the save path, which copies whole files.
      TheFileName := BinWritePath(ScenarioID, UsedRegionArray[r]);
      MemSparseBin[r].SaveToFile(TheFileName);
      BinaryResult[SX, r].FSize := MemSparseBin[r].SlotCount;  // info only; not byte size
    end;
end;

// ---------------------------------------------------------------------------
// ZapWasReadResults — clear the WasRead flags for a region (or all regions
// if RegionID = -1). Used to detect use-before-write errors.
// ---------------------------------------------------------------------------

Procedure ZapWasReadResults(const RegionID: integer);
var
  i: integer;
begin
  // Stage B3 (one truth) -- delegate to TSparseRegion.ZapAllRead for
  // the per-region use-before-write bit-set.
  if RegionID = -1 then
  begin
    for i := 0 to High(MemSparseBin) do
      if Assigned(MemSparseBin[i]) then
        MemSparseBin[i].ZapAllRead;
  end
  else
  begin
    i := GetRegionUsedIndex(RegionID);
    if (i >= 0) and (i <= High(MemSparseBin)) and Assigned(MemSparseBin[i]) then
      MemSparseBin[i].ZapAllRead;
  end;
end;

// ---------------------------------------------------------------------------
// NewWriteResult — write a binary result value.
//
// This is the hot-path write function used for all result variables during
// calculation. It writes to the in-memory MemBinResults array, which is
// later flushed to disk by SaveResults.
//
// Error detection: if the position was already read (WasReadResults[RX,BVP]
// is true), this indicates a use-before-write ordering error — the variable
// was consumed before being calculated. In non-optimization mode, this
// raises an error via RaiseLPError.
// ---------------------------------------------------------------------------

Procedure NewWriteResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer; const TheValue: double);
var
  SX, RX: integer;
  BVEE: int64;
begin
  Assert(gl.CalculatingLEAP, 'Call to NewWriteResult when not calculating LEAP');
  gl.AnyResultsWritten := true;
  SX := GetScenarioIndex(ScenarioID);
  RX := GetRegionUsedIndex(RegionID);
  if (RX < 0) or (RX > High(MemSparseBin)) then Exit;
  BVEE := GetBVEEPos(BranchID, VariableID, ExtraID1, ExtraID2, false);
  // Stage B3 (one truth) -- sparse path only. Slot is the FNV-1a hash
  // (cast back to UInt64 from the int64 BVEE return). Year-local
  // index = YearID - YearOffset.
  // Use-before-write detection (per-slot, any-year): if the slot has
  // been READ before being WRITTEN under a non-optimization scenario,
  // raise the same circular-dependency error the legacy dense path
  // raised. Optimization scenarios bypass it -- reading a value in one
  // pass and writing it in a later one is what optimization DOES.
  //
  // Both kinds of optimization have to be recognised, and OptModuleID alone
  // does not do it. GetOptimizationModuleID, which is what fills
  // ScenarioArray[].OptModuleID, only ever looks at Transformation modules, so
  // it answers 0 for a whole-energy-system optimization -- the root branch's
  // "Yes". MainCalculation works around that with a LOCAL OptModuleID of -1
  // (TranCalc, "if not AllTransformationOptimized"), which never reaches the
  // scenario array. So a system-optimized scenario looked unoptimized here, and
  // its perfectly normal iteration was reported as a circular reference: the
  // "used before it had been calculated" error on Social Costs in bug 388,
  // which appeared only once two devices had capital costs to trade off.
  //
  // Testing EnergySystemOptimized alongside it uses the same two inputs
  // MainCalculation uses, so the two cannot disagree. Do not "tidy" this by
  // making the scenario array hold -1: MainForm reads that field and treats
  // any non-zero value as a module id. CGH 2026-08-30
  if (SX >= 0) and (SX <= High(ScenarioArray))
     and MemSparseBin[RX].WasRead(UInt64(BVEE), YearID - gl.YearOffset)
     and (ScenarioArray[SX].OptModuleID = 0)
     and (not ScenarioArray[SX].EnergySystemOptimized) then
    RaiseLPError(BranchID, RegionID, ScenarioID, YearID, VariableID, 0, '',
      Format(_('Branch/Variable: "%s:%s (%d:%d)" was used before it had been calculated.'),
        [GetBranchName(BranchID), GetVariableName(VariableID), BranchID, VariableID]));
  MemSparseBin[RX].WriteValue(UInt64(BVEE), YearID - gl.YearOffset, TheValue);
end;

// ---------------------------------------------------------------------------
// NewReadResult — read a binary result value.
//
// This is the hot-path read function. During calculation of the current
// scenario, it reads from the in-memory MemBinResults array. For other
// scenarios (cross-scenario references), it reads from the binary file
// or from the in-memory BinResults cache depending on gl.AllResultsInMemory.
// ---------------------------------------------------------------------------

function BinRegionIDFor(const RX, RegionID: integer): integer;
// The region id to build a bin FILE NAME from.
//
// A caller may ask for a result by a region id that names no region on disk.
// "All Regions" (0) is the one that matters: the regression save reads every
// detailed result that way (CompareUtil.pas). The in-memory path never notices
// -- it indexes by the used-region index -- so such a read is right for as long
// as the scenario's bin happens to be loaded, and silently zero the moment it
// has to come off disk, because Results-S<n>R0.bin does not exist.
//
// That is how a regression test saved from a freshly opened area came to record
// zero for every result of a scenario it had not recalculated, while the same
// numbers were on screen: the Results view asks by a real region.
//
// So resolve the name from the region RX actually denotes, which is what
// LoadResults already does above. CGH 2026-09-02
begin
  if (RX >= 0) and (RX <= High(UsedRegionArray)) then
    result := UsedRegionArray[RX]
  else
    result := RegionID;
end;

type
  TCABinProbe = record
    Gen: integer; // ResultsStructureGeneration the answer was taken under
    Tick: UInt64;
    FileName: string;
    OnDisk: boolean;
  end;

var
  CABinProbes: array of TCABinProbe;

function CurrentAccountsBinOnDisk(const RX, RegionID: integer): boolean;
// Is there a Current Accounts bin file for this region?
//
// NewReadResult asks on EVERY read of a base year, and since the base years moved
// into each scenario's own bin (2026-09-01) the answer is nearly always no -- so
// each such read cost up to three file-system checks to learn nothing. Saving a
// regression set for a 54-region area made some eight million of them per
// scenario, which was most of the four to six minutes each scenario took.
//
// Outside a calculation the answer is kept per region. It is dropped whenever
// the results change (ResultsStructureGeneration: every scenario calculated,
// every zap, every area opened), when the file name it was taken for changes
// (another area or work folder), and after a second in any case, so a file
// removed behind LEAP's back is noticed. During a calculation nothing is kept:
// bins come and go, and the cost there is not the problem. CGH 2026-11-13
const
  KeepForMS = 1000;
var
  FN: string;
  NowTick: UInt64;
begin
  if gl.CalculatingLEAP or (RX < 0) then
    Exit(FileExists(ResolveBinFileName(CurrentAccountsID, BinRegionIDFor(RX, RegionID))));
  if RX > High(CABinProbes) then
    SetLength(CABinProbes, RX + 1);
  NowTick := TThread.GetTickCount64;
  // The work-folder name is cheap to build and changes with the area and the
  // instance; ResolveBinFileName itself is where the file checks are.
  FN := BinWritePath(CurrentAccountsID, BinRegionIDFor(RX, RegionID));
  with CABinProbes[RX] do
    begin
      if (Gen <> ResultsStructureGeneration) or (NowTick - Tick > KeepForMS) or (NowTick < Tick) or (FileName <> FN) then
        begin
          OnDisk := FileExists(ResolveBinFileName(CurrentAccountsID, BinRegionIDFor(RX, RegionID)));
          Gen := ResultsStructureGeneration;
          Tick := NowTick;
          FileName := FN;
        end;
      result := OnDisk;
    end;
end;

function CurrentAccountsSourceScenarioID(const RX, RegionID: integer): integer;
// The scenario a Current Accounts read is served from when there is no Current Accounts store:
// the first scenario marked for calculation that does not override Current Accounts and whose
// results are available (loaded, on disk, or being calculated right now). Base years are the
// same in every such scenario. Current Accounts itself when there is none. CGH 2026-09-04
var
  S, SX, ScID: integer;
begin
  result := CurrentAccountsID;
  for S := 0 to High(ScenarioArray) do
    begin
      ScID := ScenarioArray[S].ID;
      if IsCA(ScID) or (not ScenarioArray[S].IncludeInResults) or ScenarioArray[S].OverrideCurrentAccounts then
        continue;
      SX := GetScenarioIndex(ScID);
      if (SX >= 0) and (SX <= High(BinaryResult)) and (RX >= 0) and (RX <= High(BinaryResult[SX])) and
         ((BinaryResult[SX, RX].SparseBin <> nil) or
          (gl.CalculatingLEAP and (gl.CalcScenarioID = ScID)) or
          FileExists(ResolveBinFileName(ScID, BinRegionIDFor(RX, RegionID)))) then
        begin
          result := ScID;
          exit;
        end;
    end;
end;

function NewReadResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer): double;
var
  SX, RX, RScenarioID, caSX: integer;
  BVEE: int64;
  V: Double;
  TheFileName: string;
  SR: TSparseRegion;
  StatFound: boolean;
begin
  Result := 0;
  RX := GetRegionUsedIndex(RegionID);
  // Stochastic statistics (StochasticStats.pas): a view asking for the mean, a percentile or
  // another statistic of a stochastic calculation reads the scenario's statistic bin instead of
  // its own. Only outside a calculation, and only when that bin exists; otherwise the
  // deterministic value below. The base years too: every run calculates its own base years
  // with its samples drawn (calculate-CA-once is off), so a Vary in Current Accounts spreads
  // there as in any other year. CGH 2026-10-25, base years 2026-10-31
  if (ResultStatisticID <> rsDeterministic) and (not gl.CalculatingLEAP) and (ScenarioID <> CurrentAccountsID) then
    begin
      V := ReadStatisticResult(ScenarioID, RegionID, ResultStatisticID, UInt64(GetBVEEPos(BranchID, VariableID, ExtraID1, ExtraID2, true)), YearID - gl.YearOffset, StatFound);
      if StatFound then
        Exit(V);
    end;
  // 2026.7 calculate-CA-once: read a Current Accounts year for a non-overriding
  // scenario from the canonical Current Accounts store instead of the scenario's
  // own bin. This applies:
  //   - on display / post-calc reads (Phase 1, not gl.CalculatingLEAP); and
  //   - during calculation of a scenario that SKIPPED its CA years (Phase 2,
  //     ScenarioSkipsCAYears), since that scenario never wrote those years.
  // Only redirect when the canonical store is actually available (already-loaded
  // SparseBin, its bin file on disk, or CA being the in-calc scenario); otherwise
  // fall back to the scenario's own bin. Sparse-engine port of the IDE-side
  // redirect in the 2026.7 CalcResults.pas (CGH 2026-06-27).
  RScenarioID := ScenarioID;
  if (YearID < gl.FirstScenarioYear) and (ScenarioID <> CurrentAccountsID) and
     ((not gl.AnyScenarioOverridesCurrentAccounts) or (not GetScenario(ScenarioID).OverrideCurrentAccounts)) and
     ((not gl.CalculatingLEAP) or ScenarioSkipsCAYears(ScenarioID)) then
    begin
      caSX := GetScenarioIndex(CurrentAccountsID);
      if (caSX >= 0) and (caSX <= High(BinaryResult)) and (RX >= 0) and (RX <= High(BinaryResult[caSX])) and
         ((BinaryResult[caSX, RX].SparseBin <> nil) or
          (gl.CalculatingLEAP and (gl.CalcScenarioID = CurrentAccountsID)) or
          CurrentAccountsBinOnDisk(RX, RegionID)) then
        RScenarioID := CurrentAccountsID;
    end;
  // The reverse case: a read addressed to Current Accounts when there is no Current Accounts
  // store. Since the base years were moved into each scenario's bin (2026-09-01) the separate
  // Current Accounts pass only runs when nothing else is calculated, so such a read - the API's
  // ValueRS, a Current Accounts column in Results view - found nothing and answered 0. Serve it
  // from a calculated scenario instead; base years are the same in every scenario that does not
  // override Current Accounts. CGH 2026-09-04
  if (ScenarioID = CurrentAccountsID) and (YearID < gl.FirstScenarioYear) then
    begin
      caSX := GetScenarioIndex(CurrentAccountsID);
      if not ((caSX >= 0) and (caSX <= High(BinaryResult)) and (RX >= 0) and (RX <= High(BinaryResult[caSX])) and
              ((BinaryResult[caSX, RX].SparseBin <> nil) or
               (gl.CalculatingLEAP and (gl.CalcScenarioID = CurrentAccountsID)) or
               CurrentAccountsBinOnDisk(RX, RegionID))) then
        RScenarioID := CurrentAccountsSourceScenarioID(RX, RegionID);
    end;
  SX := GetScenarioIndex(RScenarioID);
  BVEE := GetBVEEPos(BranchID, VariableID, ExtraID1, ExtraID2, true);
  // Stage B3 (one truth) -- sparse path only.
  // In-calc reads hit MemSparseBin[RX] (current scenario, in-memory).
  // Cross-scenario reads hit BinaryResult[SX, RX].SparseBin (lazy-
  // loaded once per (SX, RX) pair from the on-disk LSB1 bin).
  // MarkRead is called on every read so NewWriteResult's use-before-
  // write check can fire on circular-dependency expressions.
  //
  // WATCH: do NOT add a sign/range test on BVEE here. Under hash-mode
  // allocation GetBVEEPos returns Int64(FNV1A64(B,V,E1,E2)) -- an opaque
  // 64-bit pattern, negative for ~50% of tuples. Upstream returns -1 as a
  // "no such slot" sentinel; we never do. A `< 0` guard lived here until
  // 2026-07-28 and silently returned 0 for half of all reads (written fine
  // by NewWriteResult, which has no such guard -- write/read asymmetry).
  // Compare slots as UInt64 only. See also ExpressionUnit.pas GetBVEEPos.
  // Use RScenarioID (post-redirect): when a CA-year read was redirected to the
  // canonical store, take the cross-scenario path (its bin), not the current
  // scenario's in-memory MemSparseBin. CGH 2026-06-27
  if gl.CalculatingLEAP and (gl.CalcScenarioID = RScenarioID) then
  begin
    // In-calc read.
    if (RX < 0) or (RX > High(MemSparseBin)) then Exit(0);
    MemSparseBin[RX].MarkRead(UInt64(BVEE), YearID - gl.YearOffset);
    V := MemSparseBin[RX].ReadValue(UInt64(BVEE), YearID - gl.YearOffset);
    if V = BinNoResValue then Exit(0);
    Exit(V);
  end;
  // Cross-scenario read: lazy-load the source scenario's bin into
  // BinaryResult[SX, RX].SparseBin on first access for this pair.
  // Cache is bounded by BinCacheBudgetBytes via LRU eviction; see the
  // module-level cache-management block at the top of this unit.
  if (SX < 0) or (SX > High(BinaryResult)) then Exit(0);
  if (RX < 0) or (RX > High(BinaryResult[SX])) then Exit(0);
  if BinaryResult[SX, RX].SparseBin = nil then
  begin
    TheFileName := ResolveBinFileName(RScenarioID, BinRegionIDFor(RX, RegionID));
    if not FileExists(TheFileName) then Exit(0);
    // Make room in the LRU cache BEFORE allocating + loading the new
    // region. EvictUntilUnderBudget never evicts the MRU entry, so a
    // read on the same (SX, RX) we just touched is safe.
    EvictUntilUnderBudget;
    SR := TSparseRegion.Create(gl.BinFileRecSize, gl.YearOffset);
    // Retry-with-backoff on transient sharing violations. In warm-parallel
    // mode multiple worker processes may try to open the same parent bin
    // microseconds after the writer closes its handle; Windows can keep
    // the handle in a closing/flushing state briefly, returning
    // ERROR_SHARING_VIOLATION. fmShareDenyNone on both writer and reader
    // (see CalcSparseBin.pas) is the primary fix; this retry is defence-
    // in-depth for the OS-flush window. Total wait <= ~1.5s.
    //
    // { TODO: JIT migration point } -- the SR.LoadFromFile call below
    // reads the entire bin (slot table + payloads + WasRead bit-set)
    // into process memory. A future pass replaces this with a binary-
    // search-on-disk per-value lookup that touches only the bytes for
    // the (slot, year) being read. The LSB1 format's sorted-by-slot
    // layout already supports this; the reader implementation is the
    // remaining work. When that lands, the LRU machinery here may
    // collapse to a much smaller hot-value cache or be dropped entirely.
    var LoadOk: Boolean := False;
    var LoadAttempt: Integer := 0;
    var LastErrMsg: string := '';
    while (not LoadOk) and (LoadAttempt < 30) do
    begin
      try
        // SkipVerify := True on this hot read path. It loads whatever
        // bin is on disk -- not only ones written this session -- so
        // the guarantee is exactly: magic/version checks at file head
        // still run; the SHA-256 trailer comparison is skipped on the
        // VIEW path only (the calc path keeps full verification).
        // Trailer verify costs ~80 ms per 24 MB bin on a single core;
        // the IDE Results-view aggregator hits this path 100+ times
        // per chart, so skipping drops total bin-load time from
        // seconds to tens of milliseconds.
        SR.LoadFromFile(TheFileName, True);
        LoadOk := True;
      except
        on E: Exception do
        begin
          LastErrMsg := E.Message;
          Inc(LoadAttempt);
          if LoadAttempt < 30 then
            Sleep(50);  // 50 ms backoff; 30 retries = 1.5s budget
        end;
      end;
    end;
    if not LoadOk then
    begin
      SR.Free;
      // LOUD failure on both channels. ErrOutput reaches a worker's
      // stderr log but is INVISIBLE inside the IDE (no console), so a
      // reader that kept failing here silently served zeros to the
      // Results view with no trace a user could find. The file log is
      // the channel users actually grep (LEAPParallel.log).
      try
        WriteLn(ErrOutput, Format(
          '[hashbvee] cross-scen LoadFromFile failed after %d retries: %s -- %s',
          [LoadAttempt, TheFileName, LastErrMsg]));
        Flush(ErrOutput);
      except end;
      try
        SafeAppendLogLine(Gl.RoamingSettingsPath + 'LEAPParallel.log',
          FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + Format(
          '  READ-FAIL cross-scen bin after %d retries (serving zeros): %s -- %s',
          [LoadAttempt, TheFileName, LastErrMsg]));
      except end;
      Exit(0);
    end;
    BinaryResult[SX, RX].SparseBin := SR;
    Inc(BinCacheTotalBytes, SR.EstimatedBytesResident);
    // LRU touch fires only on LOAD (cache miss), not on every read.
    // Strictly this is least-recently-LOADED order, not least-recently-
    // USED, but for the OOM-bounding use case it's identical: the goal
    // is to evict old bin loads when budget is exceeded, and "load
    // recency" is what determines that. Touching on every read would
    // add an O(N) TList scan + shift to the hot read path -- with
    // tens of millions of post-calc reads on large areas (Energy
    // Balance walking all cells), the bookkeeping cost dominates.
    TouchBinCacheLRU(SX, RX);
  end;
  V := TSparseRegion(BinaryResult[SX, RX].SparseBin).ReadValue(
    UInt64(BVEE), YearID - gl.YearOffset);
  if V = BinNoResValue then Exit(0);
  Result := V;
end;

// ---------------------------------------------------------------------------
// WriteResultZeros — conditional wrapper around WriteResult.
// Only writes if gl.WriteZeros is true (user preference to store zero
// values explicitly in results).
// ---------------------------------------------------------------------------

procedure WriteResultZeros(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double; const PseudoVariableID: integer = 0);
begin
  if gl.WriteZeros then
    WriteResult(BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2, TheValue, PseudoVariableID);
end;

// ---------------------------------------------------------------------------
// WriteResult — router function for result writes.
//
// Binary path (IsResultVariableID = true AND IsWritten = true):
//   Delegates to NewWriteResult — zero IDE dependency.
//
// Table path (IsResultVariableID = false):
//   Delegates to CalcWriteNonBinaryResult (ICalcResultsQuery dispatcher)
//   which routes through to ResultsModule's NexusDB tables in the IDE.
//   In headless mode, this path is a no-op (non-binary results are not
//   relevant for headless calculation).
// ---------------------------------------------------------------------------

procedure WriteResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2: integer; TheValue: double; const PseudoVariableID: integer = 0);
var
  IsRes, IsWrite: boolean;
begin
  gl.AnyResultsWritten := true;
  IsRes := IsResultVariableID(VariableID);
  IsWrite := GetIsWritten(VariableID, PseudoVariableID);
  if IsRes and IsWrite then
    NewWriteResult(BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2, TheValue)
  else if (not IsRes) then
    CalcWriteNonBinaryResult(BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2, TheValue);
end;

// ---------------------------------------------------------------------------
// ReadResult — router function for result reads.
//
// Binary path (IsResultVariableID = true):
//   Delegates to NewReadResult — zero IDE dependency.
//
// Table path (IsResultVariableID = false):
//   Delegates to CalcReadNonBinaryResult (ICalcResultsQuery dispatcher).
// ---------------------------------------------------------------------------

function ReadResult(const BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1: integer; ExtraID2: integer = -1): double;
var
  V: double;
  StatFound: boolean;
begin
  result := 0;
  if IsResultVariableID(VariableID) then
    result := NewReadResult(BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2)
  else
    begin
      // A data variable shown as a result (negative ID): a statistic of a stochastic calculation
      // comes from the run bins, where StochasticStats.WriteRunDataResults put the variable's
      // value in every run; otherwise the table the Results view writes. CGH 2026-10-26
      if (VariableID < 0) and (ResultStatisticID <> rsDeterministic) and (not gl.CalculatingLEAP) and (ScenarioID <> CurrentAccountsID) then
        begin
          V := ReadStatisticResult(ScenarioID, RegionID, ResultStatisticID, UInt64(GetBVEEPos(BranchID, DataAsResultID, -VariableID, -1, true)), YearID - gl.YearOffset, StatFound);
          if StatFound then
            Exit(V);
        end;
      result := CalcReadNonBinaryResult(BranchID, RegionID, ScenarioID, YearID, VariableID, ExtraID1, ExtraID2);
    end;
end;

initialization
  BinCacheLRU := TList<UInt64>.Create;
  BinCacheTotalBytes := 0;

finalization
  FreeAndNil(BinCacheLRU);
  BinCacheTotalBytes := 0;

end.
