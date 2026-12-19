// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcBVEEHash
//  Purpose:    Hash function that gives each result (branch, variable and two further dimensions) its place in a results file.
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

unit CalcBVEEHash;

// ---------------------------------------------------------------------------
// CalcBVEEHash — pure-function BVEE allocation via FNV-1a 64-bit.
//
// Single function: FNV1A64(B, V, E1, E2) -> UInt64
// Purpose: replace the order-dependent sequential allocator with a
//   deterministic hash slot. (Stage C5: the predecessor counter
//   `gl.MaxBVEEIndex` is no longer WRITTEN on this line; the LDS1
//   snapshot's 8-byte header slot is preserved for backward-compat byte
//   layout but written as 0.)
//
// CORRECTION 2026-07-28: the previous wording here claimed MaxBVEEIndex was
// "retired from the gl record itself". It is NOT -- the field is still
// declared at LEAPUtil.pas:560, and upstream still allocates with it
// (origin/main ExpressionUnit.pas:8194 does `Inc(gl.MaxBVEEIndex)` and
// returns -1 on a read miss). The same false claim is repeated at
// ExpressionUnit.pas:8120-8123, CalcDictSnapshot.pas (several), and
// Results.pas:206/:226. It matters because a merger reading "retired" may
// conclude upstream's allocator cannot be restored -- it compiles cleanly
// if restored, and then overflows a 31-bit token. See the WATCH block in
// engine/CalcResults.pas NewReadResult.
//
// Stage A1 empirical result on Africa post-full-calc keyset
// (143,800 distinct tuples):
//   * fnv1a 32-bit:  0 collisions
//   * fnv1a 40-bit+: 0 collisions, with astronomical safety margin
//
// 64-bit chosen for safety: birthday-paradox 50% collision at ~2^32
// keys; no conceivable LEAP area approaches that. Storage cost
// (8 bytes/slot vs 4 bytes/slot in sparse bins) is ~1% on a 60 MB bin.
//
// The hash takes the four signed 32-bit IDs, packs them little-endian
// into a 16-byte buffer, and runs standard FNV-1a over the bytes. The
// packing must be byte-stable across platforms (Win32, Win64) — the
// {$IFDEF}-free implementation here uses an explicit byte buffer.
// ---------------------------------------------------------------------------

interface

uses
  SysUtils, Generics.Collections, LEAPUtil;

// DiscoveredKeys retired 2026-07-28. It was the transitional C4 split registry;
// its producer was removed by e0985f9 and its only consumer
// (SaveResultDictionary) migrated to iterate ResultDictionary directly in
// dcf9f49. Verified zero references in the tree before removal.

function FNV1A64(const BranchID, VariableID, ExtraID1, ExtraID2: Integer): UInt64;

// Hot-path side-effect helper. Called by GetBVEEPos to record the
// (tuple, slot) pair in ResultDictionary -- the canonical discovery
// registry since the DiscoveredKeys retirement above. ~50 ns per call
// (TDictionary AddOrSetValue); only the first encounter per tuple does
// meaningful work (further calls hit the existing entry idempotently).
procedure RememberDiscoveredKey(const BranchID, VariableID, ExtraID1, ExtraID2: Integer; Slot: UInt64);

// Compatibility no-op (intentionally empty since 2026-07-28). Sparse via
// FNV-1a is the unconditional calc path, so there is no mode to switch
// into; kept only for its single caller, CalcHostBootstrap. See the
// implementation for why it must NOT clear ResultDictionary.
procedure EnsureHashBVEEMode;

implementation

const
  cFNV_OFFSET_BASIS_64 = UInt64($CBF29CE484222325);
  cFNV_PRIME_64        = UInt64($100000001B3);

function FNV1A64(const BranchID, VariableID, ExtraID1, ExtraID2: Integer): UInt64;
{$Q-} // FNV-1a's mul-by-prime is DEFINED to wrap mod 2^64; algorithm
      // depends on wraparound. Project-level {$Q+} (overflow check on,
      // default in Leap.dproj) would raise EIntOverflow on every
      // iteration. Worker LEAPCalc.dproj has Q- by default and has
      // always run this fine; IDE was hitting the overflow only when
      // overflow-checking was active. Localize the suppression here
      // so the algorithm is correct under any project setting.
{$R-} // same: mod-2^64 indexing/shifting is intentional.
var
  Buf: array[0..15] of Byte;
  i: Integer;
  h: UInt64;
begin
  // Pack 4 × signed-32 little-endian into 16 bytes.
  // Treat the bit pattern as unsigned for hashing — sign doesn't matter.
  Buf[0]  := Byte( BranchID         and $FF);
  Buf[1]  := Byte((BranchID shr  8) and $FF);
  Buf[2]  := Byte((BranchID shr 16) and $FF);
  Buf[3]  := Byte((BranchID shr 24) and $FF);

  Buf[4]  := Byte( VariableID         and $FF);
  Buf[5]  := Byte((VariableID shr  8) and $FF);
  Buf[6]  := Byte((VariableID shr 16) and $FF);
  Buf[7]  := Byte((VariableID shr 24) and $FF);

  Buf[8]  := Byte( ExtraID1         and $FF);
  Buf[9]  := Byte((ExtraID1 shr  8) and $FF);
  Buf[10] := Byte((ExtraID1 shr 16) and $FF);
  Buf[11] := Byte((ExtraID1 shr 24) and $FF);

  Buf[12] := Byte( ExtraID2         and $FF);
  Buf[13] := Byte((ExtraID2 shr  8) and $FF);
  Buf[14] := Byte((ExtraID2 shr 16) and $FF);
  Buf[15] := Byte((ExtraID2 shr 24) and $FF);

  // FNV-1a 64-bit.
  h := cFNV_OFFSET_BASIS_64;
  for i := 0 to 15 do
  begin
    h := h xor Buf[i];
    h := h * cFNV_PRIME_64;
  end;
  Result := h;
end;

procedure RememberDiscoveredKey(const BranchID, VariableID, ExtraID1, ExtraID2: Integer; Slot: UInt64);
var
  Key: TResultKey;
begin
  // First-principles unification (2026-05-10 evening) -- under hash mode,
  // ResultDictionary IS the canonical "tuples seen by this process"
  // registry. The transitional DiscoveredKeys split (introduced in C4)
  // was redundant and caused the parallel-mode recalc loop: workers'
  // calc populated DiscoveredKeys but their snapshot writer iterated
  // ResultDictionary, so the IDE merge step received empty snapshots,
  // SaveResultDictionary persisted nothing, HasSomeResults('') stayed
  // false, and every view-click triggered a redundant Calculate.
  //
  // Now: GetBVEEPos's discovery side-effect populates ResultDictionary
  // directly. The snapshot writer (already iterating ResultDictionary)
  // and SaveResultDictionary (now iterating ResultDictionary, see
  // ExpressionUnit.SaveResultDictionary) both see the full discovery
  // set across all CALCs in a worker session.
  Key.Branch   := BranchID;
  Key.Variable := VariableID;
  Key.E1ID     := ExtraID1;
  Key.E2ID     := ExtraID2;
  // ResultDictionary value type is Int64; the FNV-1a hash is UInt64.
  // Bit-pattern preserved via Int64() cast. In-memory consumers
  // (snapshot writer, sparse-bin reader) round-trip the full 64 bits;
  // the NexusDB ResultsStructure path does NOT -- SaveResultDictionary
  // masks the Index column to 31 bits (`and $7FFFFFFF`, ExpressionUnit),
  // so full-64-bit worker snapshots legitimately mismatch DB-loaded
  // indices. Comparisons across that boundary must expect the mask.
  //
  // Perf revert 2026-05-11 overnight: the previously-dual-write
  // (also-update DiscoveredKeys) doubled the AddOrSetValue cost in
  // the GetBVEEPos hot path -- ~2-5x overall worker slowdown on
  // calc-bound benchmarks. DiscoveredKeys has no remaining consumers
  // in the source tree (the only one, SaveResultDictionary, was
  // migrated to iterate ResultDictionary directly in the same
  // commit that introduced the dual-write). Single dict update is
  // sufficient.
  if Assigned(ResultDictionary) then
    ResultDictionary.AddOrSetValue(Key, Int64(Slot));
end;

procedure EnsureHashBVEEMode;
begin
  // INTENTIONALLY EMPTY as of 2026-07-28. Kept because CalcHostBootstrap.pas:206
  // calls it, and because an explicit "nothing to do here, and here is why"
  // is worth more to the next reader than a deleted symbol.
  //
  // Sparse via FNV-1a is the unconditional calc path -- there is no mode to
  // switch into, which is what this routine once did.
  //
  // Do NOT reintroduce a per-calc clear of ResultDictionary here. Under hash
  // mode the dict is MEANT to accumulate across all CALCs in a process session
  // (a worker handles many cells; the IDE handles many recalcs), and clearing
  // it would discard exactly the cross-calc state the snapshot+merge sequence
  // transmits. ResultDictionary is initialised by LoadResultDictionary at area
  // open, or by snapshot load at worker startup -- not here.
  //
  // The last statement in this body was a lazy-create of DiscoveredKeys, which
  // had no consumers left; both are gone.
end;

end.
