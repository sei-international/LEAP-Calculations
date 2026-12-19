// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcSparseBin
//  Purpose:    The compressed (sparse) format of LEAP's binary results files.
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

unit CalcSparseBin;

// ---------------------------------------------------------------------------
// CalcSparseBin -- sparse bin format for hash-allocated BVEE slots.
//
// GetBVEEPos returns a 64-bit FNV-1a hash of the (B, V, E1, E2) tuple.
// The hash is order-independent by construction -- byte-MATCH across
// IDE serial and parallel workers is automatic.
//
// The trade-off: 64-bit slot identifiers cannot be used as dense array
// indices (the dense layout `array[BVP] = year + BVEE * BinFileRecSize`
// would need ~1.66 TB per region). This unit defines the sparse storage
// that replaces the dense path.
//
// Storage model:
//   in-memory: TSparseRegion (per region)
//     Index: TDictionary<UInt64, Integer>  -- slot -> rank in Payloads
//     Slots: array of UInt64                -- parallel to Payloads
//     Payloads: array of TDoubleArray       -- per-year value arrays
//   on-disk: LSB1 file format
//     Header (48 bytes -- cSparseBinHeaderBytes at :135; this comment said 32
//       until 2026-07-28 and was simply wrong): magic 'L','S','B','1' +
//       version + slot count + year count + year offset + reserved.
//       The layout byte a reader usually wants is at offset 25 (1 = sparse).
//     Body: SlotCount entries of (UInt64 slot, YearCount × Double payload),
//       SORTED ASCENDING by slot for canonical layout (byte-equality
//       across worker discovery orders).
//
// Hot-path contract: writes hit Index.TryGetValue + maybe append; reads
// hit Index.TryGetValue + array index. The Index dictionary is the only
// cost relative to dense; per-write overhead is ~50 ns vs ~5 ns dense.
// Acceptable for the pilot; revisit if Stage A4 measures >2x calc time.
//
// Phase 1 Stage A4 -- see _docs/parallel-phase1-stage-a-findings.md
// ---------------------------------------------------------------------------

interface

uses
  System.SysUtils, System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,    // TComparer<T>
  System.Hash,                 // THashSHA2 — v1 final trailer
  LEAPUtil;                    // BinNoResValue, TDoubleArray

type
  // TDoubleArray comes from LEAPUtil.

  TSparseRegion = class
  private
    FIndex: TDictionary<UInt64, Integer>;
    FSlots: array of UInt64;          // parallel to FPayloads
    FPayloads: array of TDoubleArray; // [SlotsRank, YearLocal]
    FWasRead: array of array of UInt64; // [rank][year-word-index]
                                        //   YearLocal mod 64 = bit position
                                        //   YearLocal div 64 = word index
                                        // Per-(slot, year) granularity to
                                        // match dense WasReadResults[RX, BVP]
                                        // semantics at NewWriteResult.
    FMissRead: TDictionary<UInt64, TArray<UInt64>>;
                                        // Reads of slots ABSENT from the
                                        // store (slot -> year-bit words).
                                        // The classic use-before-write shape
                                        // is a read BEFORE any write created
                                        // the slot -- FWasRead is rank-keyed
                                        // so it structurally cannot record
                                        // that read. WasRead consults this
                                        // set so NewWriteResult still fires.
    FWasReadWordsPerSlot: Integer;      // = (YearCount + 63) shr 6
    FYearCount: Integer;
    FYearOffset: Integer;
    function GetSlotCount: Integer;
    procedure EnsureWasReadCapacity(Rank: Integer);
    procedure EnsureWasReadRow(Rank: Integer);
  public
    constructor Create(YearCount, YearOffset: Integer);
    destructor Destroy; override;

    // Hot-path write: ensure slot exists, then store year-local value.
    procedure WriteValue(Slot: UInt64; YearLocal: Integer; Value: Double);

    // Hot-path read: return BinNoResValue if slot absent or year out of
    // range, the actual value otherwise.
    function ReadValue(Slot: UInt64; YearLocal: Integer): Double;

    // Use-before-write tracking. Per-(slot, year) granularity --
    // mirrors the dense `WasReadResults[RX, BVP]` semantic at
    // CalcResults.NewWriteResult. A per-slot (any-year) check
    // over-catches: it would fire on read-of-year-X / write-of-year-Y
    // same-slot, which dense correctly tolerates.
    procedure MarkRead(Slot: UInt64; YearLocal: Integer);
    function WasRead(Slot: UInt64; YearLocal: Integer): Boolean;
    procedure ZapAllRead;

    // Capacity / reset.
    procedure Clear;
    function HasSlot(Slot: UInt64): Boolean;

    // Persistence (LSB1 v1 final format — 48-byte header + body +
    // optional 32-byte SHA-256 trailer when flag bit 0 is set).
    // SaveToFile sorts slots ascending for canonical byte layout
    // and writes the SHA-256 trailer (flag bit 0 always set on save).
    // LoadFromFile rejects non-zero values in any reserved byte
    // (forward-compat gate) and verifies the trailer if present.
    procedure SaveToFile(const FileName: string);
    // SkipVerify=true: skip per-byte SHA-256 hashing and final trailer
    // comparison. Use on the IDE Results-view hot path where the bins
    // were just written by our own workers in this session -- the magic
    // and version checks at file head still catch genuinely-stale or
    // wrong-version files. Default keeps verify-on-load behaviour.
    procedure LoadFromFile(const FileName: string; SkipVerify: Boolean = False);

    // Approximate resident-byte cost of this region in process memory.
    // Used by CalcResults.pas to budget the LRU cache for cross-scen
    // bin loads (post-Calculate view-render path). Not exact -- doesn't
    // account for FIndex dictionary overhead or per-array headers --
    // but linear in the dominant terms (slot table + year payloads +
    // WasRead bit-set) so accurate enough for LRU budgeting.
    function EstimatedBytesResident: Int64;

    property SlotCount: Integer read GetSlotCount;
    property YearCount: Integer read FYearCount;
    property YearOffset: Integer read FYearOffset;
  end;

  TMemSparseBinResults = array of TSparseRegion;

const
  cSparseBinMagic: array[0..3] of AnsiChar = ('L', 'S', 'B', '1');
  cSparseBinVersion: UInt32 = 1;
  // v1 FINAL header is 48 bytes (was 32 in the pilot):
  //   [0..3]   magic 'LSB1'
  //   [4..7]   u32 version
  //   [8..15]  u64 slot count
  //   [16..19] u32 year count
  //   [20..23] u32 year offset
  //   [24]     u8  payload_format  (0 = float64; reserved 1=float32, 2=mixed)
  //   [25]     u8  layout          (0 = dense slot-major fixed-stride;
  //                                 1 = per-(slot,year) sparse: presence
  //                                 bitmap + present-year payload)
  //   [26]     u8  compression     (0 = none; reserved 1=zstd, 2=lz4)
  //   [27]     u8  flags           (bit0 = has_sha256_trailer)
  //   [28..31] u32 reserved must-be-zero
  //   [32..47] 16 bytes reserved must-be-zero
  // Optional 32-byte SHA-256 trailer when flags bit 0 is set, computed
  // over header[0..47] || body. Loaders MUST reject non-zero values in
  // any reserved byte (forward-compat gate).
  cSparseBinHeaderBytes = 48;
  cSparseBinTrailerBytes = 32;
  cSparseBinFlagHasTrailer = $01;

implementation

uses
  Winapi.Windows;   // MoveFileExW -- atomic publish in SaveToFile

procedure SparseBinNote(const Msg: string);
// Every diagnostic in this unit runs in BOTH binaries. In LEAPCalc.exe stderr is
// a real handle and the worker log captures it; Leap.exe is a GUI app with no
// console, so ErrOutput's handle is invalid and WriteLn fails its {$I+} check.
// That EInOutError came out of the stale-bin branch below BEFORE the recovery
// ran: the unreadable bin was never shadowed, no recalc was ever scheduled, and
// opening the area raised the same I/O error on every startup. Report on both
// channels -- LEAP.log is the one a user can actually read -- and let neither of
// them raise. CGH 2026-08-18
begin
  try
    WriteLn(ErrOutput, Msg);
    Flush(ErrOutput);
  except
  end;
  try
    LogMsg(Msg);
  except
  end;
end;

procedure DiscardUnusableBin(const FileName: string);
// A bin that read back as stale-format, unsupported-version or truncated has
// to become ABSENT, not merely unreadable. UsableBinFile (DM.pas) probes only
// the 8-byte header, so a valid header over a short body passes the flags
// gate: the cell counts as calculated, this loader hands back an empty region,
// and the view shows silent zeros with nothing ever scheduling a recalc.
// Making the file absent closes that loop.
//
// Deleting is right for a work-folder bin -- scratch, always re-derivable.
// It is NOT right for one in the area folder: that is the user's saved
// results, and nothing may destroy those outside of an explicit save.
// Shadowing gives the identical "absent" reading without touching the file;
// SetCalculatedFlags then schedules the recalc, the fresh bin lands in the
// work folder, and the save overwrites the bad one. CGH 2026-08-07
begin
  // CGH 2026-08-10: expression-value-cache investigation -- the other path that
  // can remove a results bin. A bin discarded here failed its header check.
  LogMsg(Format('DiscardUnusableBin: "%s" (in area folder: %s)',
                [FileName, BoolToStr(BinIsInAreaFolder(FileName), True)]));
  if BinIsInAreaFolder(FileName) then
    ShadowAreaBinName(FileName)
  else
    System.SysUtils.DeleteFile(FileName);
end;

// BIT-EXACT test for "this value must be stored". A numeric `V <> 0.0`
// also matched NEGATIVE zero (-0.0 = 0.0 numerically), so -0.0 was elided
// and read back as +0.0 -- the sign silently lost (visible to 1/x,
// Sign(), and any byte-level comparator). The bit test admits only the
// +0.0 pattern as zero; -0.0 is stored. NaN payloads compare unequal
// numerically and were always stored -- unchanged. The sentinel compare
// stays numeric: BinNoResValue is one exact constant.
function SparseValueIsReal(const V: Double): Boolean; inline;
begin
  Result := (PUInt64(@V)^ <> 0) and (V <> BinNoResValue);
end;

{ TSparseRegion }

constructor TSparseRegion.Create(YearCount, YearOffset: Integer);
begin
  inherited Create;
  FYearCount := YearCount;
  FYearOffset := YearOffset;
  FWasReadWordsPerSlot := (YearCount + 63) shr 6;
  FIndex := TDictionary<UInt64, Integer>.Create;
  FMissRead := TDictionary<UInt64, TArray<UInt64>>.Create;
end;

destructor TSparseRegion.Destroy;
begin
  FIndex.Free;
  FMissRead.Free;
  SetLength(FSlots, 0);
  SetLength(FPayloads, 0);
  SetLength(FWasRead, 0);
  inherited;
end;

function TSparseRegion.GetSlotCount: Integer;
begin
  Result := Length(FSlots);
end;

function TSparseRegion.HasSlot(Slot: UInt64): Boolean;
var
  Dummy: Integer;
begin
  Result := FIndex.TryGetValue(Slot, Dummy);
end;

procedure TSparseRegion.Clear;
begin
  FIndex.Clear;
  FMissRead.Clear;
  SetLength(FSlots, 0);
  SetLength(FPayloads, 0);
  SetLength(FWasRead, 0);
end;

procedure TSparseRegion.EnsureWasReadCapacity(Rank: Integer);
begin
  // Per-slot row of FWasReadWordsPerSlot UInt64 words.
  // Outer array grows in lockstep with FSlots; inner rows are
  // allocated lazily on first MarkRead per rank.
  if Rank >= Length(FWasRead) then
    SetLength(FWasRead, Rank + 1);
end;

procedure TSparseRegion.EnsureWasReadRow(Rank: Integer);
begin
  // Lazy inner-row allocation; nil rows mean "no reads yet on this slot".
  if FWasRead[Rank] = nil then
    SetLength(FWasRead[Rank], FWasReadWordsPerSlot);
end;

procedure TSparseRegion.WriteValue(Slot: UInt64; YearLocal: Integer; Value: Double);
var
  Rank, y: Integer;
begin
  if not FIndex.TryGetValue(Slot, Rank) then
  begin
    Rank := Length(FSlots);
    SetLength(FSlots, Rank + 1);
    SetLength(FPayloads, Rank + 1);
    FSlots[Rank] := Slot;
    SetLength(FPayloads[Rank], FYearCount);
    for y := 0 to FYearCount - 1 do
      FPayloads[Rank, y] := BinNoResValue;
    FIndex.Add(Slot, Rank);
    EnsureWasReadCapacity(Rank);
  end;
  if (YearLocal >= 0) and (YearLocal < FYearCount) then
    FPayloads[Rank, YearLocal] := Value;
end;

function TSparseRegion.ReadValue(Slot: UInt64; YearLocal: Integer): Double;
var
  Rank: Integer;
begin
  if not FIndex.TryGetValue(Slot, Rank) then
    Exit(BinNoResValue);
  if (YearLocal < 0) or (YearLocal >= FYearCount) then
    Exit(BinNoResValue);
  Result := FPayloads[Rank, YearLocal];
end;

procedure TSparseRegion.MarkRead(Slot: UInt64; YearLocal: Integer);
var
  Rank, Word: Integer;
  Words: TArray<UInt64>;
begin
  if (YearLocal < 0) or (YearLocal >= FYearCount) then
    Exit;
  if not FIndex.TryGetValue(Slot, Rank) then
  begin
    // Read of an ABSENT slot -- the CLASSIC use-before-write shape
    // (nothing has written the slot yet, the read legitimately maps to
    // 0). The rank-keyed FWasRead cannot record it, so until 2026-07-30
    // the detector was blind to exactly the first-read-then-write case
    // it exists for. Record the read in the miss set; WasRead consults
    // it below when NewWriteResult later creates the slot.
    if not FMissRead.TryGetValue(Slot, Words) then
      SetLength(Words, FWasReadWordsPerSlot);   // zero-initialised
    Words[YearLocal shr 6] :=
      Words[YearLocal shr 6] or (UInt64(1) shl (YearLocal and 63));
    FMissRead.AddOrSetValue(Slot, Words);
    Exit;
  end;
  EnsureWasReadCapacity(Rank);
  EnsureWasReadRow(Rank);
  Word := YearLocal shr 6;
  FWasRead[Rank][Word] := FWasRead[Rank][Word] or (UInt64(1) shl (YearLocal and 63));
end;

function TSparseRegion.WasRead(Slot: UInt64; YearLocal: Integer): Boolean;
var
  Rank, Word: Integer;
  Words: TArray<UInt64>;
begin
  Result := False;
  if (YearLocal < 0) or (YearLocal >= FYearCount) then Exit;
  Word := YearLocal shr 6;
  // Pre-existence reads live in the miss set (see MarkRead). Checked for
  // BOTH absent and present slots: NewWriteResult probes BEFORE creating
  // the slot (absent path), and dense semantics keep the read sticky for
  // any later write of the same (slot, year) as well.
  if FMissRead.TryGetValue(Slot, Words) and (Word < Length(Words)) and
     ((Words[Word] and (UInt64(1) shl (YearLocal and 63))) <> 0) then
    Exit(True);
  if not FIndex.TryGetValue(Slot, Rank) then Exit;
  if Rank >= Length(FWasRead) then Exit;
  if FWasRead[Rank] = nil then Exit;
  if Word >= Length(FWasRead[Rank]) then Exit;
  Result := (FWasRead[Rank][Word] and (UInt64(1) shl (YearLocal and 63))) <> 0;
end;

procedure TSparseRegion.ZapAllRead;
var
  i, j: Integer;
begin
  for i := 0 to High(FWasRead) do
    for j := 0 to High(FWasRead[i]) do
      FWasRead[i][j] := 0;
  FMissRead.Clear;
end;

// --- Persistence -----------------------------------------------------------

type
  TSlotRank = record
    Slot: UInt64;
    Rank: Integer;
  end;

procedure TSparseRegion.SaveToFile(const FileName: string);
var
  Stream: TMemoryStream;
  FS: TFileStream;
  Pairs: array of TSlotRank;
  i, n: Integer;
  TmpU32: UInt32;
  TmpU64: UInt64;
  TmpU8: Byte;
  YearBuf: TDoubleArray;
  Hash: THashSHA2;
  Digest: TBytes;
  Elide, Sparse: Boolean;
  Bitmap: TBytes;
  BitmapBytes, y: Integer;
  v: Double;

  // Win 1 (zero-slot elision): a slot whose every year reads as 0 (each value
  // is 0.0 or the BinNoResValue sentinel) is read-identical whether stored or
  // absent -- NewReadResult and the cross-scenario read path both map an
  // absent/sentinel slot -> 0 with no recompute. When LEAP_ELIDE_ZERO_SLOTS=1
  // such slots are dropped from the on-disk bin (typically ~80% of a heavily
  // time-sliced area's slots). Default OFF => byte-identical to the pre-win-1
  // format, so every existing byte-parity gate is unaffected.
  function _SlotReadsAllZero(Rank: Integer): Boolean;
  var y: Integer;
  begin
    // SparseValueIsReal is BIT-exact: -0.0 counts as real (stored), only
    // the +0.0 bit pattern and the sentinel elide. See its declaration.
    Result := True;
    for y := 0 to FYearCount - 1 do
      if SparseValueIsReal(FPayloads[Rank][y]) then
        Exit(False);
  end;

  // LEAP_SPARSE_VERIFY self-check: reload the just-written bin and assert every
  // original (slot, year) reads back identically (mapping sentinel/absent -> 0).
  // Proves Save<->Load symmetry on real data without cross-scenario setup.
  procedure _SparseRoundTripCheck(const Fn: string);
  var V: TSparseRegion; r, yy: Integer; ov, rv: Double; bad: Int64;
  begin
    bad := 0;
    V := TSparseRegion.Create(FYearCount, FYearOffset);
    try
      V.LoadFromFile(Fn, True);
      for r := 0 to High(FSlots) do
        for yy := 0 to FYearCount - 1 do
        begin
          ov := FPayloads[r][yy]; if ov = BinNoResValue then ov := 0.0;
          rv := V.ReadValue(FSlots[r], yy); if rv = BinNoResValue then rv := 0.0;
          if ov <> rv then Inc(bad);
        end;
      SparseBinNote(Format('[sparse-verify] %s: %d mismatch(es) over %d slots x %d years',
        [Fn, bad, Length(FSlots), FYearCount]));
    finally
      V.Free;
    end;
  end;

begin
  // Trigger via env var OR an areas-folder marker file (mirrors the
  // _LEAP_FORCE_SERIAL convention). The marker is the robust path for the IDE,
  // whose COM-launched process does not inherit a caller's env var.
  Elide := (System.SysUtils.GetEnvironmentVariable('LEAP_ELIDE_ZERO_SLOTS') = '1') or
           FileExists(Gl.LEAPAreasFolder + '_LEAP_ELIDE_ZERO_SLOTS') or
           FileExists(IncludeTrailingPathDelimiter(gl.WorkPath) + '_LEAP_ELIDE_ZERO_SLOTS');
  // Win-1+ (per-(slot,year) sparsity): sparse writes only the real
  // (non-0, non-sentinel) year values of each kept slot, preceded by an N-bit
  // presence bitmap. It SUBSUMES slot elision (all-zero slots have 0 present
  // bits, dropped by the kept set) and additionally drops the ~95% zero YEARS
  // inside kept slots (a Rhodes kept slot averages ~4 real years of 84). Read-
  // identical: an absent (slot,year) reads as 0 exactly like a stored 0/sentinel.
  // Header layout byte = 1. Default OFF => dense, byte-identical to pre-win-1.
  //
  // Gl.SparseResultBins is THE product switch (false by default). No UI
  // binds it yet -- a future Settings panel would persist and assign this
  // one boolean, mirroring how parallel binds CalcOrchestrator.ParallelCalcN
  // (see the handover note). The env var and marker files remain as
  // dev/field overrides only: they can force sparse ON without a rebuild, and
  // the COM-launched IDE would not inherit a caller's env var, hence the
  // marker flavor. None of them can force it OFF once the setting is true.
  Sparse := Gl.SparseResultBins or
            (System.SysUtils.GetEnvironmentVariable('LEAP_SPARSE_YEARS') = '1') or
            FileExists(Gl.LEAPAreasFolder + '_LEAP_SPARSE_YEARS') or
            FileExists(IncludeTrailingPathDelimiter(gl.WorkPath) + '_LEAP_SPARSE_YEARS');
  if Sparse then Elide := True;  // sparse always drops all-zero slots
  BitmapBytes := (FYearCount + 7) div 8;
  // Build sortable (slot, rank) pairs -- kept slots only when eliding -- then
  // sort by slot ascending for the canonical byte layout.
  SetLength(Pairs, Length(FSlots));
  n := 0;
  for i := 0 to High(FSlots) do
    if (not Elide) or (not _SlotReadsAllZero(i)) then
    begin
      Pairs[n].Slot := FSlots[i];
      Pairs[n].Rank := i;
      Inc(n);
    end;
  SetLength(Pairs, n);
  // For canonical byte-MATCH, the sort must be STABLE and TOTAL on slot.
  // Since slots are unique (no duplicate keys), any total sort is fine.
  TArray.Sort<TSlotRank>(
    Pairs,
    TComparer<TSlotRank>.Construct(
      function(const A, B: TSlotRank): Integer
      begin
        if A.Slot < B.Slot then Result := -1
        else if A.Slot > B.Slot then Result := 1
        else Result := 0;
      end));

  Hash := THashSHA2.Create(SHA256);

  // Build the whole bin image in memory, then write it to disk in ONE pass.
  // The body loop below issues 2 WriteBuffer calls per slot; against an
  // unbuffered TFileStream each was a separate OS write (millions for a large
  // region). A TMemoryStream keeps them in RAM; we flush once at the end --
  // to a .tmp sibling that is atomically renamed over the target (see the
  // publish block below), so concurrent readers never observe a partial
  // write of the real bin name at all.
  Stream := TMemoryStream.Create;
  try
    // --- Header (48 bytes) ---
    // [0..3] magic
    Stream.WriteBuffer(cSparseBinMagic, 4);
    Hash.Update(cSparseBinMagic[0], 4);
    // [4..7] version
    TmpU32 := cSparseBinVersion;
    Stream.WriteBuffer(TmpU32, 4);
    Hash.Update(TmpU32, 4);
    // [8..15] slot count (kept slots = Length(Pairs); == Length(FSlots) when
    // not eliding, so the default path stays byte-identical)
    TmpU64 := UInt64(Length(Pairs));
    Stream.WriteBuffer(TmpU64, 8);
    Hash.Update(TmpU64, 8);
    // [16..19] year count
    TmpU32 := UInt32(FYearCount);
    Stream.WriteBuffer(TmpU32, 4);
    Hash.Update(TmpU32, 4);
    // [20..23] year offset
    TmpU32 := UInt32(FYearOffset);
    Stream.WriteBuffer(TmpU32, 4);
    Hash.Update(TmpU32, 4);
    // [24] payload_format = 0 (float64)
    TmpU8 := 0; Stream.WriteBuffer(TmpU8, 1); Hash.Update(TmpU8, 1);
    // [25] layout: 0 = dense slot-major fixed-stride; 1 = per-(slot,year) sparse
    if Sparse then TmpU8 := 1 else TmpU8 := 0;
    Stream.WriteBuffer(TmpU8, 1); Hash.Update(TmpU8, 1);
    // [26] compression = 0 (none)
    TmpU8 := 0; Stream.WriteBuffer(TmpU8, 1); Hash.Update(TmpU8, 1);
    // [27] flags = bit0 set (has SHA-256 trailer)
    TmpU8 := cSparseBinFlagHasTrailer;
    Stream.WriteBuffer(TmpU8, 1); Hash.Update(TmpU8, 1);
    // [28..31] reserved u32 = 0
    TmpU32 := 0; Stream.WriteBuffer(TmpU32, 4); Hash.Update(TmpU32, 4);
    // [32..47] reserved 16 bytes = 0
    TmpU64 := 0; Stream.WriteBuffer(TmpU64, 8); Hash.Update(TmpU64, 8);
    Stream.WriteBuffer(TmpU64, 8); Hash.Update(TmpU64, 8);

    // --- Body, ascending by slot ---
    if Sparse then
    begin
      // Per slot: u64 slot, presence bitmap (BitmapBytes; bit y set = real value
      // at year y), then the present values as float64 in ascending year order.
      SetLength(Bitmap, BitmapBytes);
      for i := 0 to High(Pairs) do
      begin
        TmpU64 := Pairs[i].Slot;
        Stream.WriteBuffer(TmpU64, 8); Hash.Update(TmpU64, 8);
        YearBuf := FPayloads[Pairs[i].Rank];
        FillChar(Bitmap[0], BitmapBytes, 0);
        for y := 0 to FYearCount - 1 do
          if SparseValueIsReal(YearBuf[y]) then
            Bitmap[y shr 3] := Bitmap[y shr 3] or (Byte(1) shl (y and 7));
        Stream.WriteBuffer(Bitmap[0], BitmapBytes); Hash.Update(Bitmap[0], BitmapBytes);
        for y := 0 to FYearCount - 1 do
          if SparseValueIsReal(YearBuf[y]) then
          begin
            v := YearBuf[y];
            Stream.WriteBuffer(v, 8); Hash.Update(v, 8);
          end;
      end;
    end
    else
    // dense: (slot u64, payload Y×Double)
    for i := 0 to High(Pairs) do
    begin
      TmpU64 := Pairs[i].Slot;
      Stream.WriteBuffer(TmpU64, 8);
      Hash.Update(TmpU64, 8);
      YearBuf := FPayloads[Pairs[i].Rank];
      Stream.WriteBuffer(YearBuf[0], FYearCount * SizeOf(Double));
      Hash.Update(YearBuf[0], FYearCount * SizeOf(Double));
    end;

    // --- Trailer: SHA-256 of (header || body), 32 bytes ---
    Digest := Hash.HashAsBytes;
    if Length(Digest) <> cSparseBinTrailerBytes then
      raise Exception.CreateFmt(
        'CalcSparseBin: SHA-256 digest length %d, expected %d',
        [Length(Digest), cSparseBinTrailerBytes]);
    Stream.WriteBuffer(Digest[0], cSparseBinTrailerBytes);

    // ATOMIC PUBLISH: flush the image to <name>.tmp, then rename over the
    // target. A writer killed mid-write (worker crash, hard-stop
    // TerminateProcess) used to leave a TRUNCATED bin under the real name
    // -- valid header, short body -- which the flags gate counted as
    // calculated while the reader deleted it and served zeros.
    // MoveFileExW(REPLACE_EXISTING) is atomic on one volume: readers see
    // either the previous complete file or the new one, never a torn
    // middle. Concurrent readers holding the OLD file open keep reading
    // it (the handle pins the file object); nobody opens the tmp name.
    // The process id is part of the name, so two workers writing the same
    // results can never meet on the same temporary file. Bug 613. CGH 2026-12-17
    var TmpName: string := Format('%s.%d.tmp', [FileName, GetCurrentProcessId]);
    FS := TFileStream.Create(TmpName, fmCreate or fmShareDenyWrite);
    try
      if Stream.Size > 0 then
        FS.WriteBuffer(Stream.Memory^, Stream.Size);
    finally
      FS.Free;
    end;
    var MoveErr: DWORD := 0;
    for var MoveTry: Integer := 1 to 20 do
    begin
      if MoveFileExW(PWideChar(TmpName), PWideChar(FileName), MOVEFILE_REPLACE_EXISTING) then
      begin
        MoveErr := 0;
        Break;
      end;
      MoveErr := GetLastError;
      // Another process is reading or replacing the same file at this moment: try again, for
      // at most a second. Any other error is final. Bug 613. CGH 2026-12-17
      if (MoveErr <> ERROR_SHARING_VIOLATION) and (MoveErr <> ERROR_ACCESS_DENIED) then
        Break;
      Sleep(50);
    end;
    if MoveErr <> 0 then
    begin
      // Loud + clean: no half-published state may survive this failure.
      System.SysUtils.DeleteFile(TmpName);
      raise Exception.CreateFmt(
        'CalcSparseBin: atomic publish failed (%d) renaming %s -> %s',
        [MoveErr, TmpName, FileName]);
    end;
  finally
    Stream.Free;
  end;
  if Sparse and (System.SysUtils.GetEnvironmentVariable('LEAP_SPARSE_VERIFY') = '1') then
    _SparseRoundTripCheck(FileName);
end;

procedure TSparseRegion.LoadFromFile(const FileName: string; SkipVerify: Boolean = False);
var
  Stream: TMemoryStream;
  FS: TFileStream;
  MagicBuf: array[0..3] of AnsiChar;
  Ver, YearCt, YearOfs, ReservedU32: UInt32;
  SlotCt: UInt64;
  Reserved64a, Reserved64b: UInt64;
  PayloadFormat, Layout, Compression, Flags: Byte;
  i, y, BitmapBytes: Integer;
  Slot: UInt64;
  Bitmap: TBytes;
  dv: Double;
  Hash: THashSHA2;
  ComputedDigest, FileDigest: TBytes;
begin
  Clear;
  // Read the whole bin into memory in one pass, then parse from RAM. The
  // per-slot body loop below did 2 ReadBuffer syscalls per slot against an
  // unbuffered TFileStream; from a TMemoryStream they are in-memory copies.
  //
  // The brief disk read keeps fmOpenRead or fmShareDenyNone: multiple worker
  // processes in a warm-parallel pool routinely read the same parent-scenario
  // bin concurrently for inheritance lookups. fmShareDenyWrite is supposed to
  // permit concurrent readers, but in practice Windows returns
  // ERROR_SHARING_VIOLATION when the writer's handle is still flushing or
  // another reader has the file mapped. fmShareDenyNone permits both concurrent
  // reads and writes; we never re-open a bin for write after the first write
  // (each cell writes its own bin once), so the only concurrent access we
  // actually see is reader-reader, which fmShareDenyNone resolves cleanly.
  Stream := TMemoryStream.Create;
  try
    FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      Stream.CopyFrom(FS, FS.Size);
    finally
      FS.Free;
    end;
    Stream.Position := 0;
    // TRUNCATION GUARD -- deliberate minimal-diff wrap: the try below
    // protects the ENTIRE parse without re-indenting it. Every ReadBuffer
    // raises EReadError when the image ends early (writer killed mid-write
    // in the pre-atomic-publish era, torn copy); the handler at the bottom
    // gives truncation the same disposition as bad magic: delete + treat
    // as absent, so the flags gate schedules a recalc instead of the old
    // behaviour (exception -> retry loop -> silent zeros).
    try
    // We compute SHA-256 over the header+body as we read it, so we
    // can verify the trailer (when flag bit 0 is set) at the end.
    // When SkipVerify=true we never allocate or update the hasher --
    // for a 24 MB bin this saves ~80 ms (SHA-256 throughput limit on
    // single core).  Magic/version/reserved-byte checks still run.
    if not SkipVerify then
      Hash := THashSHA2.Create(SHA256);

    // [0..3] magic
    Stream.ReadBuffer(MagicBuf, 4);
    if not SkipVerify then Hash.Update(MagicBuf[0], 4);
    if (MagicBuf[0] <> 'L') or (MagicBuf[1] <> 'S')
       or (MagicBuf[2] <> 'B') or (MagicBuf[3] <> '1') then
    begin
      // Stale-format bin (e.g. dense from a pre-LEAPCalc session, or a
      // future variant we don't recognise). Under hash mode the calc
      // can always recreate this file from pure-function derivation,
      // so a stale on-disk artifact is equivalent to no file at all.
      // Free stream, delete stale file, leave TSparseRegion empty
      // (Clear was called at proc entry). Caller treats as absent.
      SparseBinNote(Format(
        '[CalcSparseBin] stale magic in %s -- deleting stale bin (LSB1 expected)',
        [FileName]));
      // File handle already closed (whole bin read into memory above); the
      // outer finally frees the memory stream. (SysUtils flavour: the
      // Winapi.Windows implementation-uses would otherwise capture the
      // unqualified name with a PWideChar signature.)
      DiscardUnusableBin(FileName);
      Exit;
    end;

    // [4..7] version
    Stream.ReadBuffer(Ver, 4);
    if not SkipVerify then Hash.Update(Ver, 4);
    if Ver <> cSparseBinVersion then
    begin
      // LSB1 magic but unrecognised version (post-v1 future). Same
      // disposition as bad magic: delete + treat as absent.
      SparseBinNote(Format(
        '[CalcSparseBin] unsupported LSB version %d in %s -- deleting stale bin (v%d expected)',
        [Ver, FileName, cSparseBinVersion]));
      DiscardUnusableBin(FileName);
      Exit;
    end;

    // [8..15] slot count
    Stream.ReadBuffer(SlotCt, 8);
    if not SkipVerify then Hash.Update(SlotCt, 8);

    // [16..19] year count
    Stream.ReadBuffer(YearCt, 4);
    if not SkipVerify then Hash.Update(YearCt, 4);

    // [20..23] year offset
    Stream.ReadBuffer(YearOfs, 4);
    if not SkipVerify then Hash.Update(YearOfs, 4);

    // [24..27] payload_format / layout / compression / flags
    Stream.ReadBuffer(PayloadFormat, 1); if not SkipVerify then Hash.Update(PayloadFormat, 1);
    Stream.ReadBuffer(Layout, 1);        if not SkipVerify then Hash.Update(Layout, 1);
    Stream.ReadBuffer(Compression, 1);   if not SkipVerify then Hash.Update(Compression, 1);
    Stream.ReadBuffer(Flags, 1);         if not SkipVerify then Hash.Update(Flags, 1);

    // Forward-compat gate: refuse non-zero values in any feature byte
    // we don't recognise. v1 readers fail loud against future variants.
    // layout 0 = dense, 1 = per-(slot,year) sparse (both supported); reject the rest.
    if (PayloadFormat <> 0) or (Layout > 1) or (Compression <> 0) then
      raise Exception.CreateFmt(
        'CalcSparseBin: unsupported v1 variant in %s (payload_format=%d ' +
        'layout=%d compression=%d) -- this reader expects v1 final',
        [FileName, PayloadFormat, Layout, Compression]);
    // Flags: bit0 (SHA-256 trailer) is the only defined bit. Unknown set
    // bits mean a future variant whose body this reader would mis-parse
    // (a flag can change layout semantics) -- fail loud like the feature
    // bytes above rather than decode garbage.
    if (Flags and not cSparseBinFlagHasTrailer) <> 0 then
      raise Exception.CreateFmt(
        'CalcSparseBin: unknown flag bits $%x in %s -- this v1 reader ' +
        'knows only bit0 (SHA-256 trailer)',
        [Flags, FileName]);

    // [28..31] reserved u32 must be zero
    Stream.ReadBuffer(ReservedU32, 4);
    if not SkipVerify then Hash.Update(ReservedU32, 4);
    if ReservedU32 <> 0 then
      raise Exception.CreateFmt(
        'CalcSparseBin: reserved u32 nonzero (%d) in %s',
        [ReservedU32, FileName]);

    // [32..47] reserved 16 bytes must be zero
    Stream.ReadBuffer(Reserved64a, 8); if not SkipVerify then Hash.Update(Reserved64a, 8);
    Stream.ReadBuffer(Reserved64b, 8); if not SkipVerify then Hash.Update(Reserved64b, 8);
    if (Reserved64a <> 0) or (Reserved64b <> 0) then
      raise Exception.CreateFmt(
        'CalcSparseBin: reserved 16 bytes nonzero in %s', [FileName]);

    FYearCount := Integer(YearCt);
    FWasReadWordsPerSlot := (FYearCount + 63) shr 6;
    FYearOffset := Integer(YearOfs);
    SetLength(FSlots, Integer(SlotCt));
    SetLength(FPayloads, Integer(SlotCt));

    // --- Body ---
    BitmapBytes := (FYearCount + 7) div 8;
    if Layout = 1 then
    begin
      // Sparse: u64 slot, presence bitmap (BitmapBytes), then popcount(bitmap)
      // present float64 values in ascending year order. Absent years are
      // reconstructed to BinNoResValue, which reads as 0 -- identical to a
      // dense-stored 0/sentinel.
      SetLength(Bitmap, BitmapBytes);
      for i := 0 to Integer(SlotCt) - 1 do
      begin
        Stream.ReadBuffer(Slot, 8);
        if not SkipVerify then Hash.Update(Slot, 8);
        FSlots[i] := Slot;
        Stream.ReadBuffer(Bitmap[0], BitmapBytes);
        if not SkipVerify then Hash.Update(Bitmap[0], BitmapBytes);
        SetLength(FPayloads[i], FYearCount);
        for y := 0 to FYearCount - 1 do
          FPayloads[i, y] := BinNoResValue;
        for y := 0 to FYearCount - 1 do
          if (Bitmap[y shr 3] and (Byte(1) shl (y and 7))) <> 0 then
          begin
            Stream.ReadBuffer(dv, 8);
            if not SkipVerify then Hash.Update(dv, 8);
            FPayloads[i, y] := dv;
          end;
        FIndex.Add(Slot, i);
      end;
    end
    else
    // Dense. Hoist SkipVerify check out of the per-slot loop to keep the hot
    // path branch-free.  Two near-duplicate loops; verify path is the
    // existing semantics, skip path is read-only (no SHA work).
    if SkipVerify then
      for i := 0 to Integer(SlotCt) - 1 do
      begin
        Stream.ReadBuffer(Slot, 8);
        FSlots[i] := Slot;
        SetLength(FPayloads[i], FYearCount);
        Stream.ReadBuffer(FPayloads[i, 0], FYearCount * SizeOf(Double));
        FIndex.Add(Slot, i);
      end
    else
      for i := 0 to Integer(SlotCt) - 1 do
      begin
        Stream.ReadBuffer(Slot, 8);
        Hash.Update(Slot, 8);
        FSlots[i] := Slot;
        SetLength(FPayloads[i], FYearCount);
        Stream.ReadBuffer(FPayloads[i, 0], FYearCount * SizeOf(Double));
        Hash.Update(FPayloads[i, 0], FYearCount * SizeOf(Double));
        FIndex.Add(Slot, i);
      end;

    // FWasRead bit-set sized to fit current slot count (all bits zero).
    if Integer(SlotCt) > 0 then
      EnsureWasReadCapacity(Integer(SlotCt) - 1);

    // --- Trailer: verify SHA-256 if flag set ---
    if (Flags and cSparseBinFlagHasTrailer) <> 0 then
    begin
      if SkipVerify then
        // Just consume the trailer bytes from the stream so the file
        // pointer is positioned correctly (in case the caller does
        // more reads via the same stream).  No hash comparison.
        Stream.Seek(cSparseBinTrailerBytes, soFromCurrent)
      else
        begin
          SetLength(FileDigest, cSparseBinTrailerBytes);
          Stream.ReadBuffer(FileDigest[0], cSparseBinTrailerBytes);
          ComputedDigest := Hash.HashAsBytes;
          if Length(ComputedDigest) <> cSparseBinTrailerBytes then
            raise Exception.CreateFmt(
              'CalcSparseBin: SHA-256 digest length mismatch in %s', [FileName]);
          for i := 0 to cSparseBinTrailerBytes - 1 do
            if FileDigest[i] <> ComputedDigest[i] then
              raise Exception.CreateFmt(
                'CalcSparseBin: SHA-256 trailer mismatch in %s ' +
                '(file is corrupt or tampered)', [FileName]);
        end;
    end;
    except
      on E: EReadError do
      begin
        // Truncated bin: same disposition as bad magic. The calc can
        // always recreate the file (hash-mode pure-function derivation),
        // so delete it and leave this region EMPTY -- the caller treats
        // that as absent, and SetCalculatedFlags' header probe schedules
        // the recalc. SHA/format mismatches are NOT caught here: they
        // raise plain Exception and keep their loud path.
        SparseBinNote(Format(
          '[CalcSparseBin] truncated bin %s (%s) -- deleting, treating as absent',
          [FileName, E.Message]));
        Clear;
        DiscardUnusableBin(FileName);
        Exit;
      end;
    end;
  finally
    Stream.Free;
  end;
end;

function TSparseRegion.EstimatedBytesResident: Int64;
var
  i: Integer;
  WasReadRows: Int64;
begin
  // Dominant terms:
  //   FSlots: SlotCount * 8                       (UInt64 per slot)
  //   FPayloads: SlotCount * FYearCount * 8       (Double per slot-year)
  //   FWasRead: per-row UInt64 array sized to FWasReadWordsPerSlot,
  //             only allocated for rows that had a MarkRead call
  //   FIndex: TDictionary<UInt64, Integer> hash overhead -- approximate
  //           as 24 bytes per entry (key + value + bucket pointer)
  // Constant overhead of the class itself is rounding error vs payload.
  Result := Int64(Length(FSlots)) * 8;
  Result := Result + Int64(Length(FSlots)) * Int64(FYearCount) * 8;
  Result := Result + Int64(Length(FSlots)) * 24;   // dictionary overhead
  WasReadRows := 0;
  for i := 0 to High(FWasRead) do
    if FWasRead[i] <> nil then
      Inc(WasReadRows);
  Result := Result + WasReadRows * Int64(FWasReadWordsPerSlot) * 8;
end;

end.
