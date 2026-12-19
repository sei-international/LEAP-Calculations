// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcWorkerProtocol
//  Purpose:    The messages exchanged between LEAP and the LEAPCalc processes it starts.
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

unit CalcWorkerProtocol;

// ---------------------------------------------------------------------------
// Persistent worker protocol -- leaf unit shared by LEAPCalc (worker) and
// CalcLeader (manager / orchestrator). No dependencies on other LEAP units
// so both sides can `uses` it without circular interface chains.
//
// Naming + state machine vocabulary inherited from WEAP's parallel-calc
// subsystem (Source\ParallelCalculationForm.pas, TWorker / TLeader). One
// engineering identity across SEI's two flagship apps.
//
// ## Protocol (text, line-delimited over stdin/stdout)
//
// Manager -> Worker (worker reads stdin):
//   CALC:<scenarioID>            request a single scenario calc, all
//                                regions in the worker's current selection
//   CALC:<id1>;<id2>;...         request a batch of scenarios in order
//   CALC:<scenarioID>:<regionID> request a single (scenario,region) cell.
//                                If regionID differs from worker's current
//                                region, worker calls SetActiveRegion(R)
//                                to swap UsedRegionArray = [R] before calc.
//                                Per-worker RAM bounded to ~100 MB (1R)
//                                vs ~5.5 GB on Africa (all-regions). Swap
//                                cost ~10-50 ms (in-memory array reshuffle
//                                + Pascal file-handle reopen via
//                                InitBinaryResults; no NexusDB reopen).
//   RELEASE                      close the area and release its files, so the
//                                manager can copy changed tables into the
//                                worker's own folder. Worker replies RELEASED.
//   REOPEN                       re-open the area and re-run the startup tail
//                                (region selection, result dictionary, calc
//                                preparation). Worker replies READY.
//                                RELEASE + copy + REOPEN is how a live worker
//                                picks up an edited model WITHOUT being killed
//                                and respawned: the process, its loaded image
//                                and its open DICTIONARY all survive, and only
//                                the area is re-read. The dictionary changes
//                                with a LEAP version, not with a model edit,
//                                so it is never restaged.
//   QUIT                         shutdown cleanly when current calc done
//   SHUTDOWN                     alias for QUIT (WEAP-compat)
//
// Worker -> Manager (worker writes stdout, flushes after each line):
//   READY                        emitted once after OpenAreaForCalc + dict
//                                snapshot load complete; manager must wait
//                                for this before sending CALC
//   STATUS:CalculationDone:<id>:<elapsed_ms>   one scenario finished OK
//   STATUS:CalculationYearTS:<id>:<year>:<ts>  heartbeat during long calcs
//   ERROR:<id>:<message>         scenario failed; worker is still alive,
//                                ready for next CALC (manager decides
//                                whether to retry or skip)
//   STRERR:<base64-blob>         structured ELEAPError payload, carries
//                                ALL fields (BranchID, VariableID, RegionID,
//                                ScenarioID, YearID, ErrorCode, Headline,
//                                ExtraFileName, ReportExpression, etc.)
//                                so leader can re-raise on IDE thread and
//                                HandleLPException + JumpTo run natively.
//                                When STRERR: is received, leader treats
//                                the error as FATAL: signals abort, stops
//                                dispatching new cells, returns the
//                                structured record up to the orchestrator.
//   CRASHREPORT:<filename>       a crash report for the failure just reported
//                                has been written to <workpath>\<filename>
//                                (plus a .json sidecar beside it). ADVISORY
//                                ONLY: the report itself never travels this
//                                pipe -- a symbolised call stack is many lines
//                                and this parser is line-at-a-time. The IDE
//                                collects the files from the shared work path
//                                after dispatch, exactly as it collects
//                                post_calc_pid<PID>.dictsnap. See
//                                CalcWorkerCrash.pas. This line does NOT
//                                change the worker's state; the ERROR: or
//                                STRERR: line that follows does that.
//   RELEASED                     ack to RELEASE: every file under the worker's
//                                area folder is closed and may be overwritten.
//                                The worker is idle until REOPEN arrives.
//   GOODBYE                      worker is about to exit cleanly
//
// All messages are ASCII, line-terminated by LF. Worker forces flush on
// every outbound line (via Win32 WriteFile + FlushFileBuffers, NOT Pascal
// WriteLn, because Pascal's text I/O over redirected pipes can buffer
// across line boundaries in non-deterministic ways on Windows).
//
// ## Failure / cancellation
//
// * Worker dies mid-calc: manager observes process handle signaled with
//   non-zero exit code; in-flight scenario is requeued (CalcTries++).
// * Manager dies: worker's stdin reads return EOF, worker exits cleanly.
// * Stuck worker: manager polls last-message-received timestamp; if past
//   threshold, terminates worker process (ungraceful) and respawns.
//
// ## Why stdin/stdout (not file channel a la WEAP local)
//
// One consumer per pipe, no polling latency, OS handles cleanup on
// process exit. For local single-machine parallel this is the right
// transport. WEAP's TChannel abstraction is the right answer for cloud
// scale-out (Phase 5); when that lands we'll lift TChannel and add a
// pipe-channel implementation alongside the existing folder/cloud ones.
// ---------------------------------------------------------------------------

interface

uses
  SysUtils, Classes, System.NetEncoding;

const
  // Manager -> Worker
  cMsgCalculate     = 'CALC:';
  cMsgQuit          = 'QUIT';
  cMsgShutdown      = 'SHUTDOWN';
  cMsgStopRequested = 'STOP';                          // user pressed Cancel
  cMsgFlush         = 'FLUSH';                         // worker writes its
                                                        // ResultDictionary
                                                        // snapshot to
                                                        // <workpath>/post_calc_pid<PID>.dictsnap
                                                        // and replies FLUSHED.
                                                        // Sent by leader at
                                                        // end of Dispatch so
                                                        // IDE can read the
                                                        // dict without opening
                                                        // the worker's NexusDB
                                                        // area (warm-pool lock
                                                        // contention). Worker
                                                        // stays alive after.
  cMsgRelease       = 'RELEASE';                       // close the area and let
                                                        // go of its files, so
                                                        // the manager can copy
                                                        // changed tables over
                                                        // them. Worker replies
                                                        // RELEASED and then
                                                        // waits for REOPEN. It
                                                        // can calculate nothing
                                                        // in between.
  cMsgReopen        = 'REOPEN';                        // re-open the area and
                                                        // re-run the startup
                                                        // tail. Worker replies
                                                        // READY, exactly as it
                                                        // does at spawn.
                                                        // 'REOPEN:<gen>' also
                                                        // re-arms the expression
                                                        // value cache at that
                                                        // generation. The IDE
                                                        // publishes a new
                                                        // generation on every
                                                        // calculation, so
                                                        // without this a reload
                                                        // would leave the pool
                                                        // rejectable on the very
                                                        // next claim and the
                                                        // workers would be
                                                        // respawned anyway.

  // Worker -> Manager
  cMsgReady           = 'READY';
  cMsgStatusDone      = 'STATUS:CalculationDone:';
  cMsgStatusYearTS    = 'STATUS:CalculationYearTS:';
  cMsgStatusProgress  = 'STATUS:Progress:';            // mid-calc heartbeat
  cMsgStatusMain      = 'STATUS:Main:';                // main-status text
  cMsgStatusJuliaMem  = 'STATUS:JuliaPeakMB:';         // after each NEMO run, failed
                                                        // ones too: its peak memory (MB)
  cMsgError           = 'ERROR:';
  cMsgStructuredError = 'STRERR:';
  cMsgCrashReport     = 'CRASHREPORT:';                // advisory: a crash
                                                        // report file was
                                                        // written to the
                                                        // shared work path
  cMsgGoodbye         = 'GOODBYE';
  cMsgFlushed         = 'FLUSHED';                     // ack to FLUSH
  cMsgReleased        = 'RELEASED';                    // ack to RELEASE: the
                                                        // area's files are
                                                        // closed and may be
                                                        // overwritten.

  // Heartbeat / watchdog defaults
  cWorkerReadyTimeoutMs   = 60 * 1000;          // 60s for OpenAreaForCalc + snapshot load
  cWorkerCalcTimeoutMs    = 30 * 60 * 1000;     // 30 min per scenario (covers Africa)
  // Retry budget per cell. ONE means: calculate it once, and if it fails,
  // report it rather than calculating it again.
  //
  // Was 3 (inherited from WEAP). A cell fails because the model asks for
  // something impossible or because LEAP has a defect, and neither changes
  // between attempts -- so a retry buys a second and third identical failure
  // at full calculation cost, and used to produce three identical crash
  // reports for one defect. Decided 2026-08-12.
  //
  // This constant is the single lever: every retry site tests
  // `CalcTries < cMaxCalcTries`, and CalcTries reaches 1 on first assignment.
  // Raise it here if a transient class of failure ever turns up that a retry
  // genuinely fixes.
  cMaxCalcTries           = 1;

type
  // WEAP-compat status enums (Source\ParallelCalculationForm.pas).
  TWorkerStatus = (
    wsSpawning,        // CreateProcess returned, awaiting READY
    wsReadyToCalc,     // got READY, idle
    wsCalculating,     // sent CALC, awaiting DONE/ERROR
    wsShuttingDown,    // sent QUIT, awaiting process exit
    wsDead             // process exited (graceful or otherwise)
  );

  TScenarioStatus = (
    ssUnassigned,
    ssAssigned,
    ssCalculating,
    ssCalculated,
    ssErrorCalculating
  );

  // TLEAPErrorRecord -- transport-friendly snapshot of ELEAPError. Lives
  // in this protocol unit so both the worker (writer) and leader (reader)
  // can share the type without dragging LEAPUtil into either side. The
  // IDE-side re-raise step instantiates a fresh ELEAPError from this
  // record so HandleLPException + JumpTo run with the original calc-
  // engine context (BranchID, VariableID, etc.) intact.
  TLEAPErrorRecord = record
    Valid: boolean;
    BranchID, VariableID, RegionID, ScenarioID, YearID, ErrorCode: integer;
    GotoSupportingScreen, ErrorPage: integer;
    ReportExpression, ReportYearScenario, ShowDebugTxt, IsCircular, HandleSilently: boolean;
    Headline, MessageText, ExtraFileName, ClassName: string;
    // The scenario of the CELL that failed, which is not always ScenarioID.
    // ScenarioID is where the error lies -- a Current Accounts year inside a
    // projection scenario's calculation reports Current Accounts -- and is what
    // click-to-error jumps to. The leader must match the terminal line against
    // the cell it dispatched, so it needs this one. -1 when the sender did not
    // say (an older worker); readers then fall back to ScenarioID.
    CellScenarioID: integer;
  end;

  // TCellProgressRecord -- mid-calc heartbeat fields. Mirrors the args of
  // ICalcProgress.RefreshCalcDialog so the IDE side can hand them straight
  // back to the existing serial dialog dispatcher unchanged.
  TCellProgressRecord = record
    Valid: boolean;
    ScenarioID, RegionID, BranchID, YearID: integer;
    Percent: integer;          // 0..100, computed by the worker side
    IsOpCalc: boolean;
    ExtraText: string;         // optional sub-caption (e.g. "Saving Optimized Demands")
  end;

// Helpers for the message vocabulary.
function FormatCalcMsg(const ScenarioIDs: array of integer): string; overload;
function FormatCalcMsg(ScenarioID, RegionID: integer): string; overload;
// JuliaPeakMB: the most memory any NEMO (Julia) run of this worker has used, so far -- see
// LEAPUtil.JuliaPeakMemoryBytes. Sent as a third field: '<scenID>:<elapsedMs>:<juliaPeakMB>'.
function FormatStatusDoneMsg(ScenarioID: integer; ElapsedMs: integer; JuliaPeakMB: Int64 = 0): string;
function FormatStatusYearTSMsg(ScenarioID, CalcYear, CalcTS: integer): string;
function FormatErrorMsg(ScenarioID: integer; const ErrText: string): string;

// Structured error: fully serialise an ELEAPError-shaped payload across
// the stdout pipe. Pipe-delimited base64 of all string fields keeps the
// transport line-safe regardless of headline/expression content.
function FormatStructuredErrorMsg(const Rec: TLEAPErrorRecord): string;
function TryParseStructuredErrorMsg(const Body: string; out Rec: TLEAPErrorRecord): boolean;

// Mid-calc heartbeat. Pipe-delimited; ExtraText base64'd to keep line-safe
// regardless of caption content. Format:
//   STATUS:Progress:<sid>|<rid>|<bid>|<year>|<percent>|<isopcalc>|<extratext_b64>
function FormatProgressMsg(const Rec: TCellProgressRecord): string;
function TryParseProgressMsg(const Body: string; out Rec: TCellProgressRecord): boolean;

// Main-status text (top-of-form caption: "Calculating: Area, Scenario").
//   STATUS:Main:<sid>|<text_b64>
function FormatMainStatusMsg(ScenarioID: integer; const StatusText: string): string;
function TryParseMainStatusMsg(const Body: string; out ScenarioID: integer; out StatusText: string): boolean;

// Parse the CALC body (everything after 'CALC:'). Returns scenario list
// and optional region. Region < 0 means "no region change" (worker keeps
// its current SetActiveRegion). Format: "<scen>(;<scen>)*(:<region>)?".
procedure ParseCalcBody(const Body: string; out ScenarioIDs: TArray<integer>;
                       out RegionID: integer);

// Strip prefix iff message starts with it (in-place mutation pattern,
// mirrors WEAP's BeginsWithAndRemove). Returns true if matched.
function BeginsWithAndRemove(var S: string; const Prefix: string): boolean;

// Parse 'id1;id2;...' into integers. Empty input -> empty result.
function ParseScenIDList(const S: string): TArray<integer>;

implementation

function FormatCalcMsg(const ScenarioIDs: array of integer): string;
var
  i: integer;
begin
  Result := cMsgCalculate;
  for i := 0 to High(ScenarioIDs) do
  begin
    if i > 0 then Result := Result + ';';
    Result := Result + IntToStr(ScenarioIDs[i]);
  end;
end;

function FormatCalcMsg(ScenarioID, RegionID: integer): string;
begin
  if RegionID < 0 then
    Result := cMsgCalculate + IntToStr(ScenarioID)
  else
    Result := Format('%s%d:%d', [cMsgCalculate, ScenarioID, RegionID]);
end;

procedure ParseCalcBody(const Body: string; out ScenarioIDs: TArray<integer>;
                       out RegionID: integer);
var
  ColonPos: integer;
  ScenPart, RegPart: string;
begin
  RegionID := -1;
  ColonPos := Pos(':', Body);
  if ColonPos > 0 then
  begin
    ScenPart := Copy(Body, 1, ColonPos - 1);
    RegPart  := Copy(Body, ColonPos + 1, MaxInt);
    if not TryStrToInt(Trim(RegPart), RegionID) then RegionID := -1;
  end
  else
    ScenPart := Body;
  ScenarioIDs := ParseScenIDList(ScenPart);
end;

function FormatStatusDoneMsg(ScenarioID: integer; ElapsedMs: integer; JuliaPeakMB: Int64 = 0): string;
begin
  Result := Format('%s%d:%d:%d', [cMsgStatusDone, ScenarioID, ElapsedMs, JuliaPeakMB]);
end;

function FormatStatusYearTSMsg(ScenarioID, CalcYear, CalcTS: integer): string;
begin
  Result := Format('%s%d:%d:%d', [cMsgStatusYearTS, ScenarioID, CalcYear, CalcTS]);
end;

function FormatErrorMsg(ScenarioID: integer; const ErrText: string): string;
begin
  Result := Format('%s%d:%s', [cMsgError, ScenarioID, ErrText]);
end;

function BeginsWithAndRemove(var S: string; const Prefix: string): boolean;
begin
  Result := (Length(S) >= Length(Prefix)) and
            SameText(Copy(S, 1, Length(Prefix)), Prefix);
  if Result then
    S := Copy(S, Length(Prefix) + 1, MaxInt);
end;

function ParseScenIDList(const S: string): TArray<integer>;
var
  Parts: TArray<string>;
  i, n: integer;
  v: integer;
begin
  if Trim(S) = '' then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  Parts := S.Split([';', ',']);
  SetLength(Result, Length(Parts));
  n := 0;
  for i := 0 to High(Parts) do
    if TryStrToInt(Trim(Parts[i]), v) then
    begin
      Result[n] := v;
      Inc(n);
    end;
  SetLength(Result, n);
end;

// ---- STRERR: structured ELEAPError ----
// Pipe-delimited fields. Strings base64-encoded so they survive any
// content (headlines often contain colons, newlines, parentheses).

function _Base64Enc(const S: string): string;
var
  Bytes: TBytes;
begin
  if S = '' then Exit('');
  Bytes := TEncoding.UTF8.GetBytes(S);
  Result := TNetEncoding.Base64.EncodeBytesToString(Bytes);
  // Strip CRLFs that base64 sometimes injects every 76 chars; we want
  // a single line for the protocol.
  Result := StringReplace(Result, #13, '', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '', [rfReplaceAll]);
end;

function _Base64Dec(const S: string): string;
var
  Bytes: TBytes;
begin
  if Trim(S) = '' then Exit('');
  try
    Bytes := TNetEncoding.Base64.DecodeStringToBytes(S);
    Result := TEncoding.UTF8.GetString(Bytes);
  except
    Result := '';
  end;
end;

function _PackFlags(const Rec: TLEAPErrorRecord): integer;
begin
  Result := 0;
  if Rec.ReportExpression    then Result := Result or 1;
  if Rec.ReportYearScenario  then Result := Result or 2;
  if Rec.ShowDebugTxt        then Result := Result or 4;
  if Rec.IsCircular          then Result := Result or 8;
  if Rec.HandleSilently      then Result := Result or 16;
end;

procedure _UnpackFlags(Flags: integer; var Rec: TLEAPErrorRecord);
begin
  Rec.ReportExpression   := (Flags and 1)  <> 0;
  Rec.ReportYearScenario := (Flags and 2)  <> 0;
  Rec.ShowDebugTxt       := (Flags and 4)  <> 0;
  Rec.IsCircular         := (Flags and 8)  <> 0;
  Rec.HandleSilently     := (Flags and 16) <> 0;
end;

function FormatStructuredErrorMsg(const Rec: TLEAPErrorRecord): string;
begin
  // 9 ints + 4 base64 strings + 1 int, pipe-delimited.
  // ints: BID, VID, RID, SID, YID, ErrCode, GotoSc, ErrPage, Flags
  // The trailing CellSID comes last so a reader that predates it still parses.
  Result := Format('%s%d|%d|%d|%d|%d|%d|%d|%d|%d|%s|%s|%s|%s|%d',
    [cMsgStructuredError,
     Rec.BranchID, Rec.VariableID, Rec.RegionID, Rec.ScenarioID, Rec.YearID,
     Rec.ErrorCode, Rec.GotoSupportingScreen, Rec.ErrorPage, _PackFlags(Rec),
     _Base64Enc(Rec.Headline),
     _Base64Enc(Rec.MessageText),
     _Base64Enc(Rec.ExtraFileName),
     _Base64Enc(Rec.ClassName),
     Rec.CellScenarioID]);
end;

function TryParseStructuredErrorMsg(const Body: string; out Rec: TLEAPErrorRecord): boolean;
var
  Parts: TArray<string>;
  Flags: integer;
begin
  // Body is everything after 'STRERR:' prefix has been stripped.
  Result := False;
  Rec := Default(TLEAPErrorRecord);
  Parts := Body.Split(['|']);
  if Length(Parts) < 13 then Exit;
  if not TryStrToInt(Parts[0], Rec.BranchID)            then Exit;
  if not TryStrToInt(Parts[1], Rec.VariableID)          then Exit;
  if not TryStrToInt(Parts[2], Rec.RegionID)            then Exit;
  if not TryStrToInt(Parts[3], Rec.ScenarioID)          then Exit;
  if not TryStrToInt(Parts[4], Rec.YearID)              then Exit;
  if not TryStrToInt(Parts[5], Rec.ErrorCode)           then Exit;
  if not TryStrToInt(Parts[6], Rec.GotoSupportingScreen)then Exit;
  if not TryStrToInt(Parts[7], Rec.ErrorPage)           then Exit;
  if not TryStrToInt(Parts[8], Flags)                   then Exit;
  _UnpackFlags(Flags, Rec);
  Rec.Headline      := _Base64Dec(Parts[9]);
  Rec.MessageText   := _Base64Dec(Parts[10]);
  Rec.ExtraFileName := _Base64Dec(Parts[11]);
  Rec.ClassName     := _Base64Dec(Parts[12]);
  if (Length(Parts) < 14) or (not TryStrToInt(Parts[13], Rec.CellScenarioID)) then
    Rec.CellScenarioID := -1;
  Rec.Valid := True;
  Result := True;
end;

function FormatProgressMsg(const Rec: TCellProgressRecord): string;
begin
  // 6 ints + 1 base64 string, pipe-delimited:
  // <sid>|<rid>|<bid>|<year>|<percent>|<isopcalc 0/1>|<extratext_b64>
  Result := Format('%s%d|%d|%d|%d|%d|%d|%s',
    [cMsgStatusProgress,
     Rec.ScenarioID, Rec.RegionID, Rec.BranchID, Rec.YearID, Rec.Percent,
     Ord(Rec.IsOpCalc),
     _Base64Enc(Rec.ExtraText)]);
end;

function TryParseProgressMsg(const Body: string; out Rec: TCellProgressRecord): boolean;
var
  Parts: TArray<string>;
  IsOpInt: integer;
begin
  Result := False;
  Rec := Default(TCellProgressRecord);
  Parts := Body.Split(['|']);
  if Length(Parts) < 7 then Exit;
  if not TryStrToInt(Parts[0], Rec.ScenarioID) then Exit;
  if not TryStrToInt(Parts[1], Rec.RegionID)   then Exit;
  if not TryStrToInt(Parts[2], Rec.BranchID)   then Exit;
  if not TryStrToInt(Parts[3], Rec.YearID)     then Exit;
  if not TryStrToInt(Parts[4], Rec.Percent)    then Exit;
  if not TryStrToInt(Parts[5], IsOpInt)        then Exit;
  Rec.IsOpCalc  := IsOpInt <> 0;
  Rec.ExtraText := _Base64Dec(Parts[6]);
  Rec.Valid := True;
  Result := True;
end;

function FormatMainStatusMsg(ScenarioID: integer; const StatusText: string): string;
begin
  Result := Format('%s%d|%s', [cMsgStatusMain, ScenarioID, _Base64Enc(StatusText)]);
end;

function TryParseMainStatusMsg(const Body: string; out ScenarioID: integer; out StatusText: string): boolean;
var
  Parts: TArray<string>;
begin
  Result := False;
  ScenarioID := -1;
  StatusText := '';
  Parts := Body.Split(['|']);
  if Length(Parts) < 2 then Exit;
  if not TryStrToInt(Parts[0], ScenarioID) then Exit;
  StatusText := _Base64Dec(Parts[1]);
  Result := True;
end;

end.
