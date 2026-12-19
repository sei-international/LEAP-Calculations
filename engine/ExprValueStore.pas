// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       ExprValueStore
//  Purpose:    Keeps calculated expression values on disk between sessions.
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

unit ExprValueStore;

// Phase 2 of the expression-value cache: the values themselves, on disk, so the
// FIRST calculation after opening an area is the fast one rather than the second.
//
// Africa 3.0, 54 regions, serial: 154 s with no cache, 115 s on the first cached
// run, 43.75 s on a recalculation afterwards. Everything the cache learns dies
// with the session, so every session pays the 115 s before it can have the 43 s.
//
// WHERE. Not in the area. The values run to ~21 MB sparse for Africa (~170 MB if
// stored dense -- see CalcProfile.MemStoreReport), and putting them in the area
// would grow every zip backup and let a stale cache travel to another machine
// inside a shared area. They live in a side cache under LOCALAPPDATA, keyed by a
// hash of the area's full path so two areas of the same name cannot collide.
//
// The dependency map, which is small (Africa: ~36k edges) lives in the area, in
// ExpressionDependency.nx1. The two are paired by a GENERATION token written into
// the area and stamped into every file here. They are not symmetric: losing
// values costs time, losing the map costs correctness -- values that outlive the
// map that describes them cannot be invalidated and become wrong numbers with no
// warning. So any mismatch of generation or fingerprint discards the values and
// keeps the map. Recomputing is always the safe direction.
//
// FORMAT. One file per (scenario, region), matching how results bins are already
// organised. Deliberately modelled on CalcSparseBin's LSB1 rather than inventing
// anything: same atomic publish, same shared-read parse-from-RAM read (parallel
// workers will read these in Step 2), same refusal to repair a bad file.

interface

uses
  LEAPUtil;

const
  cExprValueMagic: array [0 .. 3] of AnsiChar = ('L', 'E', 'V', '1');
  cExprValueVersion = 1;
  cExprValueHeaderBytes = 64;
  cExprValueTrailerBytes = 32;   // SHA-256 over header+body
  cExprValueFingerprintBytes = 32;

type
  // IsCacheable / MarkDescribed live in ExprDependency. Passing them in keeps
  // this unit free of that dependency, and makes the trust rule explicit at the
  // call site rather than buried here.
  TExprValueFilter = function(const BranchID, VariableID, RegionID, ScenarioID: Integer): boolean;
  TExprValueNotify = procedure(const BranchID, VariableID, RegionID, ScenarioID: Integer);

// The side-cache folder for one area, created on demand. AreaFolder is the area's
// REAL folder (Gl.LEAPAreasFolder + name), never the work path -- the work path
// is wiped on every open and changes per instance, so keying on it would give a
// different cache every session. Returns '' if it cannot be established, and
// every routine below then does nothing.
function ExprValueCacheFolder(const AreaFolder: string): string;

// Write every value held for (ScenarioID, RegionID) that Filter accepts.
// Returns the number written, or -1 if nothing could be written.
function SaveExprValues(const CacheFolder: string;
  const ScenarioID, RegionID: Integer;
  const Fingerprint: string; const Generation: UInt64;
  const Filter: TExprValueFilter): Integer;

// The same, for a caller that has already picked out the values of this (ScenarioID, RegionID):
// Keys is written as given, with no pass over the store. For writing many cells at once, where
// one pass of the store per cell is what takes the time. CGH 2026-12-14
function SaveExprValueKeys(const CacheFolder: string;
  const ScenarioID, RegionID: Integer;
  const Fingerprint: string; const Generation: UInt64;
  const Keys: TArray<TRSBVKey>): Integer;

// Where the time of the saves since the last call went, in words for a log line; starts the
// count again.
function ExprValueSaveTimings: string;

// Load values for (ScenarioID, RegionID) into NewMemStoreDictionary, but ONLY if
// the file's fingerprint and generation both match. OnLoaded is called for each
// value restored, so the caller can mark it described -- nothing is trusted
// otherwise. Returns the number loaded; 0 covers "no file", "rejected" and
// "empty" alike, all of which mean the same thing to the caller: recompute.
function LoadExprValues(const CacheFolder: string;
  const ScenarioID, RegionID: Integer;
  const Fingerprint: string; const Generation: UInt64;
  const OnLoaded: TExprValueNotify): Integer;

// Every (scenario, region) file present in the cache folder, as (S,R) pairs, so
// a load can restore what exists without knowing in advance what was saved.
procedure EnumExprValueCells(const CacheFolder: string;
  var Cells: array of Integer; var Count: Integer); overload;
function ExprValueCellList(const CacheFolder: string): TIntegerArray;

// Throw the whole side cache for this area away.
procedure DiscardExprValues(const CacheFolder: string);

// Housekeeping: drop cache folders untouched for MaxAgeDays. The side cache is
// outside any area, so nothing else would ever clean it up.
procedure PruneExprValueCaches(const MaxAgeDays: Integer);

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Hash,
  System.Generics.Collections, System.Generics.Defaults,
  Winapi.Windows;

type
  TCellKey = record
    ScenarioID, RegionID: Integer;
  end;

function _CacheRoot: string;
// LOCALAPPDATA, not the roaming settings path: this is a rebuildable cache of
// tens of megabytes and has no business being synced to a profile server.
var
  Base: string;
begin
  Result := '';
  Base := GetEnvironmentVariable('LOCALAPPDATA');
  if Base = '' then Exit;
  Result := IncludeTrailingPathDelimiter(Base) +
            'Stockholm Environment Institute\LEAP\ExprCache\';
end;

{$Q-}{$R-}   // FNV-1a wraps by design; the build has overflow checking on
function _PathHash(const S: string): string;
// FNV-1a over the lowercased full path, so the folder name is stable for an area
// and different for two areas that merely share a name.
var
  H: UInt32;
  i: Integer;
  L: string;
begin
  H := 2166136261;
  L := LowerCase(S);
  for i := 1 to Length(L) do
    begin
      H := H xor UInt32(Ord(L[i]));
      H := H * 16777619;
    end;
  Result := IntToHex(H, 8);
end;
{$Q+}{$R+}

function _SanitizeName(const S: string): string;
var
  i: Integer;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if not CharInSet(Result[i], ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '-', '_', ' ']) then
      Result[i] := '_';
  Result := Trim(Result);
  if Length(Result) > 60 then
    Result := Copy(Result, 1, 60);
  if Result = '' then
    Result := 'area';
end;

function ExprValueCacheFolder(const AreaFolder: string): string;
var
  Root, Clean, Leaf: string;
begin
  Result := '';
  if Trim(AreaFolder) = '' then Exit;
  Root := _CacheRoot;
  if Root = '' then Exit;
  Clean := ExcludeTrailingPathDelimiter(AreaFolder);
  Leaf := _SanitizeName(ExtractFileName(Clean)) + '-' + _PathHash(Clean);
  Result := Root + Leaf + '\';
  try
    if not DirectoryExists(Result) then
      ForceDirectories(Result);
  except
    Result := '';
  end;
end;

const
  cCellPrefix = 'ExprCache-S';

function _CellFileName(const CacheFolder: string; const ScenarioID, RegionID: Integer): string;
begin
  Result := Format('%s%s%dR%d.bin', [CacheFolder, cCellPrefix, ScenarioID, RegionID]);
end;

procedure _WriteFingerprint(const MS: TMemoryStream; const Fingerprint: string);
var
  Buf: array [0 .. cExprValueFingerprintBytes - 1] of AnsiChar;
  A: AnsiString;
  n: Integer;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  A := AnsiString(Fingerprint);
  n := Length(A);
  if n > cExprValueFingerprintBytes then
    n := cExprValueFingerprintBytes;
  if n > 0 then
    Move(A[1], Buf[0], n);
  MS.WriteBuffer(Buf, SizeOf(Buf));
end;

function _ReadFingerprint(const P: PByte): string;
var
  Buf: array [0 .. cExprValueFingerprintBytes] of AnsiChar;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  Move(P^, Buf[0], cExprValueFingerprintBytes);
  Result := string(AnsiString(PAnsiChar(@Buf[0])));
end;

var
  // Performance-counter ticks spent in the three parts of a save since ExprValueSaveTimings
  // was last called.
  gSaveTicksBuild: Int64 = 0;
  gSaveTicksHash: Int64 = 0;
  gSaveTicksWrite: Int64 = 0;
  gSaveBytes: Int64 = 0;

function ExprValueSaveTimings: string;
var
  Freq: Int64;
begin
  if (not QueryPerformanceFrequency(Freq)) or (Freq <= 0) then
    Freq := 1;
  Result := Format('building the files %d ms, check sums %d ms, writing %d ms, %d KB',
              [gSaveTicksBuild * 1000 div Freq, gSaveTicksHash * 1000 div Freq,
               gSaveTicksWrite * 1000 div Freq, gSaveBytes div 1024]);
  gSaveTicksBuild := 0;
  gSaveTicksHash := 0;
  gSaveTicksWrite := 0;
  gSaveBytes := 0;
end;

function _SaveExprValues(const CacheFolder: string;
  const ScenarioID, RegionID: Integer;
  const Fingerprint: string; const Generation: UInt64;
  const Filter: TExprValueFilter;
  const GivenKeys: TArray<TRSBVKey>; const UseGivenKeys: boolean): Integer;
var
  T0, T1, T2, T3: Int64;
  Keys: TList<TRSBVKey>;
  Pair: TPair<TRSBVKey, TNewMemStore>;
  MS: TMemoryStream;
  K: TRSBVKey;
  MSt: TNewMemStore;
  i, y, ts, YearCount, TSCount, CellCount, BitBytes: Integer;
  Flags: Byte;
  U32: UInt32;
  I32: Integer;
  U16: Word;
  Bits: TBytes;
  Vals: TList<double>;
  Hash: TBytes;
  Hasher: THashSHA2;
  FN, TmpFN: string;
  Present: boolean;
begin
  Result := -1;
  if (CacheFolder = '') or (NewMemStoreDictionary = nil) then Exit;

  Keys := TList<TRSBVKey>.Create;
  Vals := TList<double>.Create;
  MS := TMemoryStream.Create;
  try
    QueryPerformanceCounter(T0);
    if UseGivenKeys then
      Keys.AddRange(GivenKeys)
    else
      for Pair in NewMemStoreDictionary do
        begin
          if (Pair.Key.ScenarioID <> ScenarioID) or (Pair.Key.RegionID <> RegionID) then
            Continue;
          if Assigned(Filter) and
             (not Filter(Pair.Key.BranchID, Pair.Key.VariableID,
                         Pair.Key.RegionID, Pair.Key.ScenarioID)) then
            Continue;
          Keys.Add(Pair.Key);
        end;

    // Sorted so a file is reproducible between runs -- two saves of the same
    // state produce identical bytes, which is what makes a diff meaningful.
    Keys.Sort(TComparer<TRSBVKey>.Construct(
      function(const A, B: TRSBVKey): Integer
      begin
        Result := A.BranchID - B.BranchID;
        if Result = 0 then
          Result := A.VariableID - B.VariableID;
      end));

    // ---- header ----
    MS.WriteBuffer(cExprValueMagic, 4);
    U32 := cExprValueVersion;              MS.WriteBuffer(U32, 4);
    _WriteFingerprint(MS, Fingerprint);    // 32 bytes -> offset 40
    MS.WriteBuffer(Generation, 8);         // -> 48
    I32 := ScenarioID;                     MS.WriteBuffer(I32, 4);
    I32 := RegionID;                       MS.WriteBuffer(I32, 4);
    U32 := UInt32(Keys.Count);             MS.WriteBuffer(U32, 4);
    U32 := 0;                              MS.WriteBuffer(U32, 4);   // reserved, must be zero
    Assert(MS.Size = cExprValueHeaderBytes, 'ExprValueStore header size');

    // ---- body ----
    for i := 0 to Keys.Count - 1 do
      begin
        K := Keys[i];
        if not NewMemStoreDictionary.TryGetValue(K, MSt) then Continue;

        YearCount := Length(MSt.Results);
        if YearCount > 0 then
          TSCount := Length(MSt.Results[0])
        else
          TSCount := 0;

        Flags := 0;
        if MSt.IsConst then Flags := Flags or $01;
        if MSt.IsTimeSliced then Flags := Flags or $02;

        I32 := K.BranchID;    MS.WriteBuffer(I32, 4);
        I32 := K.VariableID;  MS.WriteBuffer(I32, 4);
        MS.WriteBuffer(Flags, 1);
        U16 := Word(YearCount);  MS.WriteBuffer(U16, 2);
        U16 := Word(TSCount);    MS.WriteBuffer(U16, 2);

        CellCount := YearCount * TSCount;
        BitBytes := (CellCount + 7) div 8;
        SetLength(Bits, BitBytes);
        if BitBytes > 0 then
          FillChar(Bits[0], BitBytes, 0);
        Vals.Clear;

        // A cell holding NullMemResValue was never written. Eliding those is
        // where the 170 MB dense figure becomes ~21 MB.
        for y := 0 to YearCount - 1 do
          for ts := 0 to TSCount - 1 do
            begin
              Present := MSt.Results[y, ts] <> NullMemResValue;
              if Present then
                begin
                  CellCount := y * TSCount + ts;
                  Bits[CellCount shr 3] := Bits[CellCount shr 3] or (1 shl (CellCount and 7));
                  Vals.Add(MSt.Results[y, ts]);
                end;
            end;

        if BitBytes > 0 then
          MS.WriteBuffer(Bits[0], BitBytes);
        if Vals.Count > 0 then
          MS.WriteBuffer(Vals.List[0], Vals.Count * SizeOf(double));
      end;

    // ---- trailer ----
    QueryPerformanceCounter(T1);
    Hasher := THashSHA2.Create(SHA256);
    Hasher.Update(MS.Memory^, MS.Size);
    Hash := Hasher.HashAsBytes;
    MS.WriteBuffer(Hash[0], cExprValueTrailerBytes);
    QueryPerformanceCounter(T2);

    // Atomic publish, exactly as CalcSparseBin does: a reader must never see a
    // half-written file, and in Step 2 several workers read this folder.
    FN := _CellFileName(CacheFolder, ScenarioID, RegionID);
    TmpFN := FN + '.tmp';
    try
      MS.SaveToFile(TmpFN);
      if not MoveFileExW(PWideChar(TmpFN), PWideChar(FN), MOVEFILE_REPLACE_EXISTING) then
        begin
          DeleteFile(PWideChar(TmpFN));
          Exit;
        end;
    except
      DeleteFile(PWideChar(TmpFN));
      Exit;
    end;
    QueryPerformanceCounter(T3);
    Inc(gSaveTicksBuild, T1 - T0);
    Inc(gSaveTicksHash, T2 - T1);
    Inc(gSaveTicksWrite, T3 - T2);
    Inc(gSaveBytes, MS.Size);
    Result := Keys.Count;
  finally
    MS.Free;
    Vals.Free;
    Keys.Free;
  end;
end;

function SaveExprValues(const CacheFolder: string;
  const ScenarioID, RegionID: Integer;
  const Fingerprint: string; const Generation: UInt64;
  const Filter: TExprValueFilter): Integer;
begin
  Result := _SaveExprValues(CacheFolder, ScenarioID, RegionID, Fingerprint, Generation, Filter, nil, False);
end;

function SaveExprValueKeys(const CacheFolder: string;
  const ScenarioID, RegionID: Integer;
  const Fingerprint: string; const Generation: UInt64;
  const Keys: TArray<TRSBVKey>): Integer;
begin
  Result := _SaveExprValues(CacheFolder, ScenarioID, RegionID, Fingerprint, Generation, nil, Keys, True);
end;

function LoadExprValues(const CacheFolder: string;
  const ScenarioID, RegionID: Integer;
  const Fingerprint: string; const Generation: UInt64;
  const OnLoaded: TExprValueNotify): Integer;
var
  FN: string;
  FS: TFileStream;
  Buf: TBytes;
  Size, Pos, i, y, ts, YearCount, TSCount, CellCount, BitBytes, EntryCount: Integer;
  P: PByte;
  U32, Ver: UInt32;
  Gen: UInt64;
  I32: Integer;
  U16: Word;
  Flags: Byte;
  K: TRSBVKey;
  MSt: TNewMemStore;
  Hash, Want: TBytes;
  Hasher: THashSHA2;
  ValIx, ValCount: Integer;
  Bad: boolean;

  procedure Reject(const Why: string);
  begin
    Bad := True;
    LogMsgDetail(Format('Expression value cache: discarding %s -- %s.', [ExtractFileName(FN), Why]));
  end;

begin
  Result := 0;
  Bad := False;
  if (CacheFolder = '') or (NewMemStoreDictionary = nil) then Exit;
  FN := _CellFileName(CacheFolder, ScenarioID, RegionID);
  if not FileExists(FN) then Exit;

  // Read the whole file and parse from RAM. Same reasoning as CalcSparseBin:
  // shared-read, no handle held while parsing, no partial reads to reason about.
  try
    FS := TFileStream.Create(FN, fmOpenRead or fmShareDenyNone);
  except
    Exit;
  end;
  try
    Size := FS.Size;
    if Size < cExprValueHeaderBytes + cExprValueTrailerBytes then
      begin
        Reject('truncated');
        Exit;
      end;
    SetLength(Buf, Size);
    FS.ReadBuffer(Buf[0], Size);
  finally
    FS.Free;
  end;

  try
    P := @Buf[0];

    if (Buf[0] <> Ord('L')) or (Buf[1] <> Ord('E')) or
       (Buf[2] <> Ord('V')) or (Buf[3] <> Ord('1')) then
      begin
        Reject('not an expression value file');
        Exit;
      end;
    Move(Buf[4], Ver, 4);
    if Ver <> cExprValueVersion then
      begin
        Reject(Format('version %d, expected %d', [Ver, cExprValueVersion]));
        Exit;
      end;
    if _ReadFingerprint(P + 8) <> Fingerprint then
      begin
        Reject('model structure or build changed since it was written');
        Exit;
      end;
    Move(Buf[40], Gen, 8);
    if Gen <> Generation then
      begin
        // The dependency map in the area and these values were not written by
        // the same save, so the map cannot be trusted to describe them.
        Reject('does not belong to the dependency map in this area');
        Exit;
      end;

    Hasher := THashSHA2.Create(SHA256);
    Hasher.Update(Buf[0], Size - cExprValueTrailerBytes);
    Want := Hasher.HashAsBytes;
    Hash := Copy(Buf, Size - cExprValueTrailerBytes, cExprValueTrailerBytes);
    for i := 0 to cExprValueTrailerBytes - 1 do
      if Hash[i] <> Want[i] then
        begin
          Reject('checksum mismatch');
          Exit;
        end;

    Move(Buf[56], U32, 4);
    EntryCount := Integer(U32);

    Pos := cExprValueHeaderBytes;
    K.RegionID := RegionID;
    K.ScenarioID := ScenarioID;

    for i := 0 to EntryCount - 1 do
      begin
        if Pos + 13 > Size - cExprValueTrailerBytes then
          begin
            Reject('body ended early');
            Exit;
          end;
        Move(Buf[Pos], I32, 4); K.BranchID := I32;   Inc(Pos, 4);
        Move(Buf[Pos], I32, 4); K.VariableID := I32; Inc(Pos, 4);
        Flags := Buf[Pos];                           Inc(Pos, 1);
        Move(Buf[Pos], U16, 2); YearCount := U16;    Inc(Pos, 2);
        Move(Buf[Pos], U16, 2); TSCount := U16;      Inc(Pos, 2);

        CellCount := YearCount * TSCount;
        BitBytes := (CellCount + 7) div 8;
        if Pos + BitBytes > Size - cExprValueTrailerBytes then
          begin
            Reject('body ended early');
            Exit;
          end;

        ValCount := 0;
        for y := 0 to CellCount - 1 do
          if (Buf[Pos + (y shr 3)] and (1 shl (y and 7))) <> 0 then
            Inc(ValCount);

        if Pos + BitBytes + ValCount * SizeOf(double) > Size - cExprValueTrailerBytes then
          begin
            Reject('body ended early');
            Exit;
          end;

        MSt.IsConst := (Flags and $01) <> 0;
        MSt.IsTimeSliced := (Flags and $02) <> 0;
        SetLength(MSt.Results, YearCount);
        for y := 0 to YearCount - 1 do
          begin
            SetLength(MSt.Results[y], TSCount);
            for ts := 0 to TSCount - 1 do
              MSt.Results[y, ts] := NullMemResValue;
          end;

        ValIx := 0;
        for y := 0 to YearCount - 1 do
          for ts := 0 to TSCount - 1 do
            begin
              CellCount := y * TSCount + ts;
              if (Buf[Pos + (CellCount shr 3)] and (1 shl (CellCount and 7))) <> 0 then
                begin
                  Move(Buf[Pos + BitBytes + ValIx * SizeOf(double)], MSt.Results[y, ts], SizeOf(double));
                  Inc(ValIx);
                end;
            end;

        Inc(Pos, BitBytes + ValCount * SizeOf(double));

        NewMemStoreDictionary.AddOrSetValue(K, MSt);
        if Assigned(OnLoaded) then
          OnLoaded(K.BranchID, K.VariableID, K.RegionID, K.ScenarioID);
        Inc(Result);
      end;
  finally
    if Bad then
      begin
        Result := 0;
        DeleteFile(PWideChar(FN));
      end;
  end;
end;

function ExprValueCellList(const CacheFolder: string): TIntegerArray;
// Flat list of scenario, region, scenario, region... for every file present.
var
  SR: TSearchRec;
  Name: string;
  n, sid, rid, pR, pDot: Integer;
begin
  SetLength(Result, 0);
  n := 0;
  if CacheFolder = '' then Exit;
  if FindFirst(CacheFolder + cCellPrefix + '*.bin', faAnyFile, SR) <> 0 then Exit;
  try
    repeat
      // 'ExprCache-S<sid>R<rid>.bin'. Parse off the known prefix rather than a
      // magic offset -- a hardcoded 15 here found nothing at all, because the
      // scenario digits start at 12, and the whole persisted cache read as empty
      // while 42 files sat in the folder. CGH 2026-08-10
      Name := SR.Name;
      pR := Pos('R', Name);
      pDot := Pos('.', Name);
      if (pR > Length(cCellPrefix)) and (pDot > pR) then
        begin
          sid := StrToIntDef(Copy(Name, Length(cCellPrefix) + 1, pR - Length(cCellPrefix) - 1), -1);
          rid := StrToIntDef(Copy(Name, pR + 1, pDot - pR - 1), -1);
          if (sid >= 0) and (rid >= 0) then
            begin
              SetLength(Result, n + 2);
              Result[n] := sid;
              Result[n + 1] := rid;
              Inc(n, 2);
            end;
        end;
    until FindNext(SR) <> 0;
  finally
    System.SysUtils.FindClose(SR);   // not the Winapi.Windows one
  end;
end;

procedure EnumExprValueCells(const CacheFolder: string;
  var Cells: array of Integer; var Count: Integer);
var
  L: TIntegerArray;
  i: Integer;
begin
  L := ExprValueCellList(CacheFolder);
  Count := Length(L);
  if Count > Length(Cells) then
    Count := Length(Cells);
  for i := 0 to Count - 1 do
    Cells[i] := L[i];
end;

procedure DiscardExprValues(const CacheFolder: string);
var
  SR: TSearchRec;
begin
  if CacheFolder = '' then Exit;
  if FindFirst(CacheFolder + 'ExprCache-*.bin*', faAnyFile, SR) <> 0 then Exit;
  try
    repeat
      DeleteFile(PWideChar(CacheFolder + SR.Name));
    until FindNext(SR) <> 0;
  finally
    System.SysUtils.FindClose(SR);   // not the Winapi.Windows one
  end;
end;

procedure PruneExprValueCaches(const MaxAgeDays: Integer);
var
  Root: string;
  SR: TSearchRec;
  Age: TDateTime;
begin
  Root := _CacheRoot;
  if (Root = '') or (not DirectoryExists(Root)) then Exit;
  if FindFirst(Root + '*', faDirectory, SR) <> 0 then Exit;
  try
    repeat
      if ((SR.Attr and faDirectory) = 0) or (SR.Name = '.') or (SR.Name = '..') then
        Continue;
      Age := Now - SR.TimeStamp;
      if Age > MaxAgeDays then
        try
          TDirectory.Delete(Root + SR.Name, True);
        except
          // A cache folder we cannot remove is not worth failing a startup over.
        end;
    until FindNext(SR) <> 0;
  finally
    System.SysUtils.FindClose(SR);   // not the Winapi.Windows one
  end;
end;

end.
