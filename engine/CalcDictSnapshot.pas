// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcDictSnapshot
//  Purpose:    Saves and loads a snapshot of the results dictionary so that every LEAPCalc process indexes results alike.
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

unit CalcDictSnapshot;

// ---------------------------------------------------------------------------
// Post-CSE ResultDictionary snapshot -- a small binary file that captures
// the (Branch, Variable, ExtraID1, ExtraID2) -> BVEE-index mapping after
// the IDE's CSE pre-calc finishes. Workers load this at startup instead
// of clearing their dictionary and walking BVEE keys from scratch.
//
// Why this exists:
//   The worker (LEAPCalc.exe) historically calls ResultDictionary.Clear
//   at calc start to mirror the IDE's ZapResultsStructure behaviour
//   (gate-mode requires byte-MATCH against a fresh-walked IDE). Every
//   key the worker's MainCalculation touches becomes a fresh AllocBVEE
//   call -> hash insert + MaxBVEEIndex++. Empirically that's ~770 ms
//   per cell on Africa, vs ~130 ms in IDE serial where the dictionary
//   is already populated from CSE pre-calc. The 6x gap is the dict
//   discovery cost, not the calc itself.
//
//   This snapshot lets workers load the IDE's post-CSE dict in <100 ms
//   and start MainCalculation with all CSE keys already mapped.
//   Subsequent lookups are hash hits instead of inserts.
//
// Cross-worker correctness:
//   With this snapshot, every worker starts from the SAME baseline
//   (B,V,E1,E2)->idx mapping. Lookups for keys present in the
//   snapshot are guaranteed identical across workers -- no drift, no
//   per-worker index variance, bins compatible with the IDE's
//   dictionary on read-back.
//
//   Caveat: keys NOT in the snapshot (truly novel to a non-CSE
//   scenario) get allocated lazily by the worker and may collide on
//   the same MaxBVEEIndex+1 slot across workers (different keys,
//   same index). This is the "90%" caveat -- pair with
//   ExpressionUnit.AssertNoBVEEAllocInWorker to detect cases where
//   it actually fires on real areas.
//
// File format (little-endian, magic-tagged, version-stable):
//
//   offset  size  field
//   ------  ----  ------------------------------------------------------
//   0       4     Magic 'L','D','S','1'  (LEAP Dict Snapshot v1)
//   4       4     Version (u32)          = 1
//   8       8     EntryCount (u64)
//   16      8     MaxBVEEIndex (i64)     -- vestigial after Stage C5;
//                                          writer fills with literal 0,
//                                          reader still consumes 8 bytes
//                                          but discards the value (gl
//                                          field retired, slot kept for
//                                          backward-compat byte layout)
//   24      4     Reserved               = 0
//   28      4     Reserved               = 0
//   32      *     EntryCount * 24 bytes:
//                   i32 BranchID
//                   i32 VariableID
//                   i32 ExtraID1
//                   i32 ExtraID2
//                   i64 Index
//   end-8   8     Trailer checksum (u64) -- xor of all Index values,
//                                         sanity check on read
//
// Forward-compat: readers verify Magic + Version + Checksum. Unknown
// versions or bad checksum -> caller falls back to ResultDictionary.Clear
// (the historical behaviour). The snapshot is an OPTIMISATION; never
// load-or-die.
//
// Caller contract:
//   * MainForm writes the snapshot at the end of CSE pre-calc, just
//     before TryDispatchParallelScenarios dispatches workers.
//   * Orchestrator passes the snapshot path to each worker via
//     --dictsnap=<path>.
//   * Worker reads the snapshot in place of ResultDictionary.Clear.
//   * If the file is missing/corrupt/version-mismatched, worker falls
//     back to clear -- same behaviour as before this unit existed.
// ---------------------------------------------------------------------------

interface

uses
  SysUtils, Classes, LeapUtil;

type
  ESnapshotError = class(Exception);

const
  cSnapshotMagic: array[0..3] of AnsiChar = ('L', 'D', 'S', '1');
  cSnapshotVersion: Cardinal = 1;
  cSnapshotEntrySize = 24; // bytes per entry: 4*i32 (B,V,E1,E2) + i64 (Index)
  cSnapshotHeaderSize = 32;
  cSnapshotTrailerSize = 8;

// Write the current ResultDictionary to Path. (Stage C5: gl.MaxBVEEIndex
// retired; the LDS1 header still has the 8-byte slot, written as 0.)
// Returns the number of entries written. Raises ESnapshotError on I/O
// failure (caller decides whether to log + continue or escalate).
function WriteSnapshot(const Path: string): Int64;

// Stream-based equivalent: writes the SAME bytes as WriteSnapshot would
// (full magic + header + entries + trailer) to any TStream at its
// current position. Returns the number of entries written. Caller
// positions the stream and tracks bytes written if needed.
// (Originally added so CalcStateSnapshot could embed the dict as one
// section of its larger LSS1 file; CalcStateSnapshot has since been
// retired, but the stream form is still used internally by
// WriteSnapshot to build a buffered MemoryStream before flushing.)
function WriteSnapshotToStream(Stream: TStream): Int64;

// Read Path and populate ResultDictionary. Returns the number of entries
// loaded. Returns -1 if the file is missing, corrupt, or version-mismatched
// -- caller should fall back to ResultDictionary.Clear in that case
// (logging the reason via the OnLoadFallback hook).
//
// Side effects on success:
//   * ResultDictionary cleared then populated with snapshot entries
//   * (Stage C5: gl.MaxBVEEIndex no longer set; the field is retired.
//     The LDS1 MaxIdx slot is still consumed for byte layout but its
//     value is discarded.)
function ReadSnapshot(const Path: string): Int64;

// Stream-based equivalent: reads exactly PayloadSize bytes starting at
// the stream's current position and treats them as a complete dict
// snapshot file (magic+header+entries+trailer). Returns entry count
// or -1 on any error (bad magic, version, size, or checksum). Caller
// is responsible for ensuring the stream window holds a complete
// snapshot. Side effects on success match ReadSnapshot's.
function ReadSnapshotFromStream(Stream: TStream; PayloadSize: Int64): Int64;

// Merge a snapshot into the existing ResultDictionary without clearing.
//
// Used by the IDE-side parallel-merge path (MainForm.TryDispatchParallel-
// Scenarios) to absorb each worker's post-CALC ResultDictionary back into
// the IDE's own dict. Avoids the NexusDB lock conflict that the old
// MergeWorkerResultsStructure path hit when a warm-pool worker still
// held its area_slot/resultsstructure.nx1 open.
//
// Per-key disposition:
//   * key absent in IDE dict             -> add with snapshot's index
//   * key present, same index            -> KeysSkipped++
//   * key present, DIFFERENT index       -> Conflicts++, KEEP IDE's index
//                                            (EXPECTED, not divergence
//                                            evidence: worker snapshots
//                                            carry the full 64-bit FNV-1a
//                                            slot, while a dict entry that
//                                            came back through the NexusDB
//                                            ResultsStructure Index column
//                                            holds only its low 31 bits --
//                                            Index and $7FFFFFFF -- so the
//                                            same tuple can legitimately
//                                            wear two token widths)
//
// (Stage C5: gl.MaxBVEEIndex retired. The snapshot's MaxIdx slot is
// still parsed for byte-layout compatibility but its value is no longer
// merged into a gl field.)
//
// Returns the number of entries processed from the snapshot, or -1 on
// file/format error (caller logs and continues with whatever it had).
function ReadSnapshotInto(const Path: string;
                          out KeysAdded, KeysSkipped, Conflicts: Int64): Int64;

// Optional: callers can hook a logger to capture fallback reasons.
type
  TSnapshotLog = reference to procedure(const Msg: string);
var
  OnLoadFallback: TSnapshotLog = nil;

implementation

uses
  ExpressionUnit;

function WriteSnapshotToStream(Stream: TStream): Int64;
var
  Pair: TResultDicPair;
  Version, Reserved: Cardinal;
  EntryCount: Int64;
  MaxIdx: Int64;
  Branch, Variable, E1, E2: Int32;
  IdxVal: Int64;
  Checksum: UInt64;
begin
  EntryCount := ResultDictionary.Count;
  // Stage C5: gl.MaxBVEEIndex retired. LDS1 header slot at offset 16
  // preserved (8 bytes) for backward-compat byte layout; writer fills
  // with literal 0; reader reads the slot but discards the value.
  MaxIdx := 0;
  Version := cSnapshotVersion;
  Reserved := 0;
  Checksum := 0;

  // Header
  Stream.WriteBuffer(cSnapshotMagic, 4);
  // Reuse: 4-byte version next.
  Stream.WriteBuffer(Version, 4);
  Stream.WriteBuffer(EntryCount, 8);
  Stream.WriteBuffer(MaxIdx, 8);
  Stream.WriteBuffer(Reserved, 4);
  Stream.WriteBuffer(Reserved, 4);

  // Entries -- write each pair, accumulate XOR checksum on the index.
  // Iterating ResultDictionary directly (TDictionary enumerator) is
  // ~O(n); allocating an array first via .ToArray would double the
  // memory footprint for ~zero benefit since we only stream once.
  for Pair in ResultDictionary do
  begin
    Branch := Pair.Key.Branch;
    Variable := Pair.Key.Variable;
    E1 := Pair.Key.E1ID;
    E2 := Pair.Key.E2ID;
    IdxVal := Pair.Value;
    Stream.WriteBuffer(Branch, 4);
    Stream.WriteBuffer(Variable, 4);
    Stream.WriteBuffer(E1, 4);
    Stream.WriteBuffer(E2, 4);
    Stream.WriteBuffer(IdxVal, 8);
    Checksum := Checksum xor UInt64(IdxVal);
  end;

  // Trailer
  Stream.WriteBuffer(Checksum, 8);
  Result := EntryCount;
end;

function WriteSnapshot(const Path: string): Int64;
var
  Mem: TMemoryStream;
begin
  // Build the whole snapshot in memory, then write it to disk in one pass.
  // WriteSnapshotToStream issues 5 small WriteBuffer calls per entry; against
  // an unbuffered TFileStream each is a separate OS write (millions for a
  // large dict). A TMemoryStream keeps them in RAM; SaveToFile is one write.
  Mem := TMemoryStream.Create;
  try
    Result := WriteSnapshotToStream(Mem);
    Mem.SaveToFile(Path);
  finally
    Mem.Free;
  end;
end;

function ReadSnapshotFromStream(Stream: TStream; PayloadSize: Int64): Int64;
var
  Magic: array[0..3] of AnsiChar;
  Version, Reserved1, Reserved2: Cardinal;
  EntryCount, MaxIdx, ExpectedSize, StartPos: Int64;
  Branch, Variable, E1, E2: Int32;
  IdxVal: Int64;
  Checksum, ComputedChecksum: UInt64;
  Key: TResultKey;
  i: Int64;

  procedure Fallback(const Reason: string);
  begin
    if Assigned(OnLoadFallback) then
      try OnLoadFallback('CalcDictSnapshot.ReadSnapshotFromStream: ' + Reason); except end;
    Result := -1;
  end;

begin
  Result := -1;
  StartPos := Stream.Position;

  if PayloadSize < (cSnapshotHeaderSize + cSnapshotTrailerSize) then
  begin
    Fallback(Format('payload too small: %d bytes', [PayloadSize]));
    Exit;
  end;

  Stream.ReadBuffer(Magic, 4);
  if (Magic[0] <> cSnapshotMagic[0]) or (Magic[1] <> cSnapshotMagic[1]) or
     (Magic[2] <> cSnapshotMagic[2]) or (Magic[3] <> cSnapshotMagic[3]) then
  begin
    Fallback('bad magic');
    Exit;
  end;

  Stream.ReadBuffer(Version, 4);
  if Version <> cSnapshotVersion then
  begin
    Fallback(Format('version mismatch: file=%d expected=%d',
                    [Version, cSnapshotVersion]));
    Exit;
  end;

  Stream.ReadBuffer(EntryCount, 8);
  Stream.ReadBuffer(MaxIdx, 8);
  Stream.ReadBuffer(Reserved1, 4);
  Stream.ReadBuffer(Reserved2, 4);

  if EntryCount < 0 then
  begin
    Fallback(Format('negative entry count: %d', [EntryCount]));
    Exit;
  end;

  ExpectedSize := cSnapshotHeaderSize +
                  EntryCount * cSnapshotEntrySize +
                  cSnapshotTrailerSize;
  if PayloadSize <> ExpectedSize then
  begin
    Fallback(Format('size mismatch: payload=%d expected=%d (entries=%d)',
                    [PayloadSize, ExpectedSize, EntryCount]));
    Exit;
  end;

  // Mutate state only after header + size pass. If we abort partway
  // through the entry loop, ResultDictionary is left empty (caller's
  // fallback will handle that just like a fresh start would).
  // Stage C5: gl.MaxBVEEIndex retired; no longer initialised here.
  ResultDictionary.Clear;
  ComputedChecksum := 0;

  for i := 0 to EntryCount - 1 do
  begin
    Stream.ReadBuffer(Branch, 4);
    Stream.ReadBuffer(Variable, 4);
    Stream.ReadBuffer(E1, 4);
    Stream.ReadBuffer(E2, 4);
    Stream.ReadBuffer(IdxVal, 8);
    Key.Branch := Branch;
    Key.Variable := Variable;
    Key.E1ID := E1;
    Key.E2ID := E2;
    ResultDictionary.AddOrSetValue(Key, IdxVal);
    ComputedChecksum := ComputedChecksum xor UInt64(IdxVal);
  end;

  Stream.ReadBuffer(Checksum, 8);
  if Checksum <> ComputedChecksum then
  begin
    // Roll back partial state to keep callers' fallback-to-Clear
    // semantics meaningful (they'll see "no snapshot" rather than
    // "partially populated dict").
    // Stage C5: gl.MaxBVEEIndex retired; no rollback needed.
    ResultDictionary.Clear;
    Fallback(Format('checksum mismatch: file=%x computed=%x',
                    [Checksum, ComputedChecksum]));
    Exit;
  end;

  // Confirm we consumed exactly PayloadSize bytes (defensive against
  // future format extensions where the trailer expands).
  if (Stream.Position - StartPos) <> PayloadSize then
  begin
    // Stage C5: gl.MaxBVEEIndex retired; no rollback needed.
    ResultDictionary.Clear;
    Fallback(Format('bytes consumed mismatch: %d vs payload %d',
                    [Stream.Position - StartPos, PayloadSize]));
    Exit;
  end;

  // Stage C5: gl.MaxBVEEIndex retired. MaxIdx local still receives the
  // value read from the LDS1 header above for byte-layout compatibility,
  // but is no longer propagated to a gl field (the sequential allocator
  // it served has been replaced by FNV1A64 pure-function allocation).
  Result := EntryCount;
end;

function ReadSnapshot(const Path: string): Int64;
var
  Stream: TMemoryStream;
begin
  Result := -1;
  if Path = '' then
  begin
    if Assigned(OnLoadFallback) then
      try OnLoadFallback('CalcDictSnapshot.ReadSnapshot: empty path'); except end;
    Exit;
  end;
  if not FileExists(Path) then
  begin
    if Assigned(OnLoadFallback) then
      try OnLoadFallback('CalcDictSnapshot.ReadSnapshot: file not found: ' + Path); except end;
    Exit;
  end;

  // Read the whole file into memory once, then parse. ReadSnapshotFromStream
  // does 5 small ReadBuffer calls per entry; on an unbuffered TFileStream each
  // is an OS read (millions for a large dict). From a TMemoryStream they are
  // in-memory copies.
  Stream := TMemoryStream.Create;
  try
    Stream.LoadFromFile(Path);
  except
    on E: Exception do
    begin
      Stream.Free;
      if Assigned(OnLoadFallback) then
        try OnLoadFallback(Format('CalcDictSnapshot.ReadSnapshot: load failed: %s: %s',
          [E.ClassName, E.Message])); except end;
      Exit;
    end;
  end;

  try
    Result := ReadSnapshotFromStream(Stream, Stream.Size);
  finally
    Stream.Free;
  end;
end;

function ReadSnapshotInto(const Path: string;
                          out KeysAdded, KeysSkipped, Conflicts: Int64): Int64;
var
  Stream: TMemoryStream;
  Magic: array[0..3] of AnsiChar;
  Version, Reserved1, Reserved2: Cardinal;
  EntryCount, MaxIdx, ExpectedSize: Int64;
  Branch, Variable, E1, E2: Int32;
  IdxVal, ExistingIdx: Int64;
  Checksum, ComputedChecksum: UInt64;
  Key: TResultKey;
  i: Int64;

  procedure Fallback(const Reason: string);
  begin
    if Assigned(OnLoadFallback) then
      try OnLoadFallback('CalcDictSnapshot.ReadSnapshotInto: ' + Reason); except end;
    Result := -1;
  end;

begin
  Result := -1;
  KeysAdded := 0;
  KeysSkipped := 0;
  Conflicts := 0;
  if Path = '' then begin Fallback('empty path'); Exit; end;
  if not FileExists(Path) then begin Fallback('file not found: ' + Path); Exit; end;

  // Read the whole file into memory once, then parse. The per-entry loop does
  // 5 small ReadBuffer calls each; on an unbuffered TFileStream that is one OS
  // read apiece (~12M for a 2.4M-entry merge -- the bulk of the parallel tail).
  // From a TMemoryStream they are in-memory copies.
  Stream := TMemoryStream.Create;
  try
    Stream.LoadFromFile(Path);
  except
    on E: Exception do
    begin
      Stream.Free;
      Fallback(Format('load failed: %s: %s', [E.ClassName, E.Message]));
      Exit;
    end;
  end;

  try
    if Stream.Size < (cSnapshotHeaderSize + cSnapshotTrailerSize) then
    begin
      Fallback(Format('file too small: %d bytes', [Stream.Size]));
      Exit;
    end;

    Stream.ReadBuffer(Magic, 4);
    if (Magic[0] <> cSnapshotMagic[0]) or (Magic[1] <> cSnapshotMagic[1]) or
       (Magic[2] <> cSnapshotMagic[2]) or (Magic[3] <> cSnapshotMagic[3]) then
    begin Fallback('bad magic'); Exit; end;

    Stream.ReadBuffer(Version, 4);
    if Version <> cSnapshotVersion then
    begin
      Fallback(Format('version mismatch: file=%d expected=%d',
                      [Version, cSnapshotVersion]));
      Exit;
    end;

    Stream.ReadBuffer(EntryCount, 8);
    Stream.ReadBuffer(MaxIdx, 8);
    Stream.ReadBuffer(Reserved1, 4);
    Stream.ReadBuffer(Reserved2, 4);

    if EntryCount < 0 then
    begin Fallback(Format('negative entry count: %d', [EntryCount])); Exit; end;

    ExpectedSize := cSnapshotHeaderSize +
                    EntryCount * cSnapshotEntrySize +
                    cSnapshotTrailerSize;
    if Stream.Size <> ExpectedSize then
    begin
      Fallback(Format('size mismatch: file=%d expected=%d (entries=%d)',
                      [Stream.Size, ExpectedSize, EntryCount]));
      Exit;
    end;

    // Checksum is BEST-EFFORT POST-VALIDATION, not a pre-mutation gate:
    // the trailer is read here, but the entry walk below merges into
    // ResultDictionary as it computes the running checksum, and the
    // comparison happens only after the loop. Only the size check above
    // runs before mutation; a corrupt tail therefore leaves the keys
    // merged before the corruption in place (accepted deliberately --
    // see the mismatch branch below). Trailer is the last 8 bytes;
    // seek there, read, then seek back to header-end for the walk.
    Stream.Position := Stream.Size - cSnapshotTrailerSize;
    Stream.ReadBuffer(Checksum, 8);
    Stream.Position := cSnapshotHeaderSize;

    ComputedChecksum := 0;
    for i := 0 to EntryCount - 1 do
    begin
      Stream.ReadBuffer(Branch, 4);
      Stream.ReadBuffer(Variable, 4);
      Stream.ReadBuffer(E1, 4);
      Stream.ReadBuffer(E2, 4);
      Stream.ReadBuffer(IdxVal, 8);
      ComputedChecksum := ComputedChecksum xor UInt64(IdxVal);

      Key.Branch := Branch;
      Key.Variable := Variable;
      Key.E1ID := E1;
      Key.E2ID := E2;
      if ResultDictionary.TryGetValue(Key, ExistingIdx) then
      begin
        if ExistingIdx = IdxVal then
          Inc(KeysSkipped)
        else
          Inc(Conflicts);  // keep IDE's existing index; bin files reference it
      end
      else
      begin
        ResultDictionary.AddOrSetValue(Key, IdxVal);
        Inc(KeysAdded);
      end;
    end;

    if Checksum <> ComputedChecksum then
    begin
      Fallback(Format('checksum mismatch: file=%x computed=%x',
                      [Checksum, ComputedChecksum]));
      // We've already mutated. Rather than rolling back (and losing
      // legitimate keys we added before the corrupt entry), we accept
      // what we have -- caller will see ReadSnapshotInto returned -1
      // and treat the merge as best-effort. Bins generated after the
      // corrupt entry would be untrustworthy regardless.
      Exit;
    end;

    // Stage C5: gl.MaxBVEEIndex retired. The MaxIdx local still receives
    // the LDS1 header value above for byte-layout compatibility; it is
    // no longer max-merged into a gl field (the sequential allocator
    // is now replaced by FNV1A64 pure-function allocation).
    Result := EntryCount;
  finally
    Stream.Free;
  end;
end;

end.
