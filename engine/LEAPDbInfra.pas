// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       LEAPDbInfra
//  Purpose:    Sets up the database connections that LEAP and LEAPCalc share.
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

unit LEAPDbInfra;

// ---------------------------------------------------------------------------
// One-stop, code-built defaults for LEAP's NexusDB infrastructure.
//
// Both the IDE (Tdatamodule1 + TDictionary, created in Leap.dpr) and the
// headless worker (LEAPCalc.dpr) call ApplyInfraDefaults at the top of
// TDictionary.DataModuleCreate, BEFORE any session opens. The DFM's
// engine/session/database/sqlengine objects are still streamed in, but
// every property they care about is reapplied here in code, so the DFM
// is effectively advisory. This eliminates IDE-vs-worker drift caused by:
//   - DFM streaming silently dropping properties that don't exist on the
//     runtime class (e.g. UseFieldCache on TnxSqlEngine — declared in
//     DictionaryModule.dfm:152 but the runtime class has no such property)
//   - DFM streaming applying properties (seoCloseInactiveFolders,
//     seoCloseInactiveTables) that the worker explicitly should NOT have
//     because idle table-unload invalidates open blob handles in a
//     short-lived process.
//
// The IDE keeps DFM-streamed instances in DictionaryModule.dfm
// (nxServerEngine, nxSqlEngine, nxSession, DicDatabase). The worker
// reuses those same instances on its TDictionary instance — it does NOT
// create a parallel session. One session per process; both halves of the
// process (datamodule1 and Dictionary) use it.
// ---------------------------------------------------------------------------

interface

uses
  System.SysUtils, System.Classes, Data.DB,
  nxDB, nxllComponent, nxsdServerEngine, nxsrServerEngine,
  nxseAutoComponent, nxsqlEngine,
  nxsdTypes;                  // TnxTaskStatus (PackTable progress polling)

type
  /// `lirIDE` keeps `[seoCloseInactiveFolders, seoCloseInactiveTables]`
  /// (long-lived process; idle-unload reduces RAM use on big areas).
  ///
  /// `lirWorker` keeps `Options := []` (short-lived process; loaded blob
  /// handles must stay valid for the entire run, so no idle-unload).
  TLEAPInfraRole = (lirIDE, lirWorker);

procedure ApplyInfraDefaults(
  AEngine: TnxServerEngine;
  ASqlEngine: TnxSqlEngine;
  ASession: TnxSession;
  ARole: TLEAPInfraRole);

procedure ConnectDatabase(
  ADB: TnxDatabase;
  ASession: TnxSession;
  const AAliasPath: string;
  AOpenNow: Boolean);

/// For every TnxTable / TnxQuery component on `Owner`, set
/// `.Database := AreaDB` so calc paths that look up tables by component
/// name find them attached to a live session. Mirrors DictionaryModule.pas
/// :7388-7392 (the IDE's per-area-open component-walk).
procedure WireComponentDatabases(Owner: TComponent; AreaDB: TnxDatabase);

/// Open the named tables on `Owner`. Pass the bare component names
/// (e.g. 'StaticData', 'ScenarioData'). Skips silently if a name doesn't
/// resolve. Worker only opens calc-relevant tables; IDE editor/tree-view
/// tables remain closed.
procedure OpenNamedTables(Owner: TComponent; const Names: array of string);

/// Pack every table in AAliasPath whose string-index keys were built under
/// a DIFFERENT Windows NLS (sort-table) version than this machine's.
/// NexusDB stamps string indexes with the NLS version at build time and
/// refuses to open them under another one ("Current NLS version differs
/// from NLS version of stored keys", $2F08/12040) -- the situation every
/// cloud worker hits the first time a dictionary or area lands on an OS
/// image with different sort tables. GetTablesNeedingPack is NLS-aware and
/// returns ONLY stale tables, so the routine is idempotent: a second run
/// finds none and changes nothing.
///
/// Deliberately NOT TDictionary.PackFolder: that routine drops the
/// alphabetically-last table (loops to Count-2) and raises a VCL dialog on
/// failure -- both fatal in a headless worker. This one covers the full
/// list and lets failures RAISE (callers exit non-zero; no UI anywhere).
///
/// Must be called with `ASession` open, BEFORE any table in the folder is
/// opened. Returns the number of tables packed. `ALog` receives progress
/// lines (nil = silent).
function PackTablesNeedingPack(ASession: TnxSession; const AAliasPath: string;
  const ALog: TProc<string>): Integer;

implementation

procedure ApplyInfraDefaults(
  AEngine: TnxServerEngine;
  ASqlEngine: TnxSqlEngine;
  ASession: TnxSession;
  ARole: TLEAPInfraRole);
begin
  // --- TnxSqlEngine (replaces DictionaryModule.dfm:148-155) -----------------
  // ActiveDesigntime: design-time only, do NOT set in code.
  // StmtLogging: default already False, set explicitly anyway.
  // UseFieldCache (DFM line 152): does NOT exist on runtime TnxSqlEngine;
  //   silently dropped by the DFM streamer. Documented and intentionally
  //   NOT set here.
  ASqlEngine.StmtLogging      := False;
  ASqlEngine.StmtLogTableName := 'QueryLog';

  // --- TnxServerEngine (replaces DictionaryModule.dfm:129-136) --------------
  AEngine.SqlEngine      := ASqlEngine;
  AEngine.ServerName     := 'LEAP2020';
  AEngine.TableExtension := 'nx1';
  case ARole of
    lirIDE:
      AEngine.Options := [seoCloseInactiveFolders, seoCloseInactiveTables];
    lirWorker:
      // Short-lived; idle-unload would invalidate blob handles
      // (TnxWideMemoField.AsString AVs after reopen).
      AEngine.Options := [];
  end;

  // --- TnxSession (replaces DictionaryModule.dfm:141-147) -------------------
  ASession.ServerEngine     := AEngine;
  ASession.BeepOnLoginError := False;
  ASession.Timeout          := 500000;
end;

procedure ConnectDatabase(ADB: TnxDatabase; ASession: TnxSession;
  const AAliasPath: string; AOpenNow: Boolean);
begin
  if ADB.Connected then ADB.Close;
  ADB.Session   := ASession;
  ADB.AliasPath := AAliasPath;
  if AOpenNow then
    ADB.Open;
end;

procedure WireComponentDatabases(Owner: TComponent; AreaDB: TnxDatabase);
var
  I: Integer;
begin
  if Owner = nil then Exit;
  for I := 0 to Owner.ComponentCount - 1 do
    if Owner.Components[I] is TnxTable then
      TnxTable(Owner.Components[I]).Database := AreaDB
    else if Owner.Components[I] is TnxQuery then
      TnxQuery(Owner.Components[I]).Database := AreaDB;
end;

procedure OpenNamedTables(Owner: TComponent; const Names: array of string);
var
  I: Integer;
  C: TComponent;
begin
  if Owner = nil then Exit;
  for I := Low(Names) to High(Names) do
    begin
      C := Owner.FindComponent(Names[I]);
      if (C <> nil) and (C is TnxTable) and (not TnxTable(C).Active) then
        try
          TnxTable(C).Open;
        except
          on E: Exception do
            raise Exception.CreateFmt(
              'LEAPDbInfra.OpenNamedTables: failed on "%s": %s',
              [Names[I], E.Message]);
        end;
    end;
end;

function PackTablesNeedingPack(ASession: TnxSession; const AAliasPath: string;
  const ALog: TProc<string>): Integer;
var
  DB: TnxDatabase;
  T: TnxTable;
  TI: TnxAbstractTaskInfo;
  Names: TStringList;
  i: Integer;
  Completed: Boolean;
  Status: TnxTaskStatus;

  procedure Say(const S: string);
  begin
    if Assigned(ALog) then ALog(S);
  end;

var
  Attempt: Integer;
  Why: string;

begin
  Result := 0;
  DB := TnxDatabase.Create(nil);
  Names := TStringList.Create;
  try
    DB.Session := ASession;
    DB.AliasPath := ExcludeTrailingPathDelimiter(AAliasPath);
    DB.Open;
    try
      // NLS-aware selection: only tables whose stored key NLS version
      // differs from the live one. Includes $SQL$* system tables -- they
      // carry string indexes too and fail the same way if skipped.
      DB.GetTablesNeedingPack(Names);
      Say(Format('%d table(s) need packing in %s', [Names.Count, AAliasPath]));
      // FULL range. TDictionary.PackFolder loops `for i := 0 to TC - 1`
      // AFTER `TC := Count - 1` and silently never packs the last table;
      // do not inherit that.
      for i := 0 to Names.Count - 1 do
      begin
        T := TnxTable.Create(nil);
        try
          T.Database := DB;
          T.TableName := Names[i];
          if T.Exists then
          begin
            Say('packing ' + Names[i]);
            // The task's outcome is read: a pack that ended with an error is no pack (the engine
            // puts the original table back) and GetStatus only records the error. On a PC with an
            // on-access scanner the failure is transient (the new table file is held while the
            // engine renames it), so it is tried again a few times before it is raised. 2026-10-08
            Attempt := 0;
            repeat
              Inc(Attempt);
              Why := '';
              try
                TI := T.PackTable;
                try
                  repeat
                    Sleep(20);
                    TI.GetStatus(Completed, Status);
                  until Completed;
                finally
                  TI.Free;
                end;
                if Status.tsErrorCode <> 0 then // DBIERR_NONE
                  Why := Format('%s [%d]', [Status.tsErrorMessage, Status.tsErrorCode]);
              except
                on E: Exception do
                  Why := E.Message;
              end;
              if Why <> '' then
              begin
                Say(Format('packing %s failed (attempt %d of 5): %s', [Names[i], Attempt, Why]));
                if Attempt < 5 then
                  Sleep(500 * Attempt);
              end;
            until (Why = '') or (Attempt >= 5);
            if Why <> '' then
              raise Exception.CreateFmt('Packing "%s" failed after %d attempts: %s', [Names[i], Attempt, Why]);
            T.Close;
            Inc(Result);
          end;
        finally
          T.Free;
        end;
      end;
    finally
      DB.Close;
    end;
  finally
    Names.Free;
    DB.Free;
  end;
end;

end.
