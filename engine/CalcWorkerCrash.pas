// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       CalcWorkerCrash
//  Purpose:    Crash reports written by a LEAPCalc process and read by LEAP.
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

unit CalcWorkerCrash;

// ---------------------------------------------------------------------------
// Worker crash reports -- the channel that carries a failure inside a
// LEAPCalc.exe worker back to the IDE that spawned it.
//
// Leaf unit, like CalcWorkerProtocol: both LEAPCalc (the writer) and MainForm
// (the reader) `uses` it, so it must not depend on anything else in LEAP.
//
// ## Why a file and not the pipe
//
// The worker already talks to the leader over stdout, but a crash report is
// the wrong shape for that pipe. CalcLeader.HandleWorkerLine parses stdout one
// line at a time, and a multi-line symbolised call stack would arrive as
// dozens of unrecognised lines. So the report travels the way
// post_calc_pid<PID>.dictsnap and post_calc_pid<PID>.exprcache already travel:
// written into the shared work path, collected by the IDE afterwards. The pipe
// carries one short advisory line (CalcWorkerProtocol.cMsgCrashReport) naming
// the file, purely so the leader's log says a report exists.
//
// ## Files
//
//   <workpath>\crash_pid<PID>_<seq>.leapbug.txt    human-readable report
//   <workpath>\crash_pid<PID>_<seq>.leapbug.json   the same, machine-readable
//
// Per-PID and per-sequence, so N workers hitting the same defect never collide
// and one worker can report more than once. The .json is written LAST, under a
// temporary name and then renamed, because the .json is what the IDE's sweep
// enumerates: a half-written report is therefore never picked up.
//
// ## What the reader does with them
//
// Nothing is submitted anywhere yet. MainForm sweeps the work path
// unconditionally at the end of a parallel dispatch, logs what it found and
// archives the files. De-duplication, classification (an ELEAPError is a
// modelling error and must never be reported as a defect) and onward
// submission to EXEWatch / Bugzilla come later, and all of them read the
// fields recorded here -- which is why the JSON carries the exception class,
// the raise-time stack and the (scenario, region) context rather than just a
// message. CGH 2026-08-11
// ---------------------------------------------------------------------------

interface

uses
  System.SysUtils;

const
  // Bumped only if the JSON field set changes incompatibly. A reader that
  // does not recognise the schema still logs the file rather than dropping it.
  cCrashSchema     = 'LEAPCalc-crash/1';

  cCrashTextExt    = '.leapbug.txt';
  cCrashJsonExt    = '.leapbug.json';
  // What the IDE's sweep enumerates. Matches the names built below.
  cCrashJsonMask   = 'crash_pid*' + cCrashJsonExt;

type
  TWorkerCrashReport = record
    Valid: boolean;
    Seq: integer;               // 1-based, per worker process
    ProcessID: cardinal;
    WhenUTC: string;            // ISO 8601, e.g. 2026-08-11T14:03:22Z
    ExePath: string;
    BuildStamp: string;         // LEAPBuildStamp.BuildStampHash -- which sources
    RunMode: string;            // 'persistent' | 'one-shot'
    Fatal: boolean;             // the worker did not survive this
    ExceptClass: string;
    MessageText: string;
    Headline: string;           // ELEAPError only; empty otherwise
    Where: string;              // the worker's own phase label
    ScenarioID: integer;        // -1 when not inside a cell
    RegionID: integer;          // -1 when not inside a cell
    AreaPath: string;           // the worker's staged copy, not the user's area
    Stack: string;              // the main-thread callstack, symbolised
    // The full madExcept bug report, verbatim, when one could be built -- the
    // same format as a report saved by the IDE's own madExcept, which is what
    // makes it importable. Empty means the .txt falls back to our own
    // rendering, which carries the same facts in a plainer layout.
    ReportText: string;
    IsMadExceptReport: boolean;
    // Filled in by the reader only.
    TextPath: string;
    JsonPath: string;
  end;

  // One defect, however many workers hit it. See GroupWorkerCrashReports.
  TWorkerCrashGroup = record
    Key: string;                        // what made these one defect
    ExceptClass: string;
    MessageText: string;
    Headline: string;
    TopFrame: string;                   // '<unit>:<routine>' -- where it broke
    Cells: string;                      // 'S=2 R=1, S=4 R=3' -- where it was hit
    WorkerCount: integer;               // distinct worker processes affected
    Reports: TArray<TWorkerCrashReport>;// [0] is the exemplar, the one to submit
  end;

// Pull the crashing thread's callstack out of a madExcept bug report: the
// block that starts at the "main thread ($xxxx):" line and runs to the next
// blank line. Returns '' if the report has no such section.
function ExtractMainThreadCallstack(const ABugReport: string): string;

// Drop the leading frames that belong to the capture machinery rather than to
// the failure: our own vectored handler, and the RTL/OS routines that raise.
//
// This is not cosmetic. De-duplication keys on the topmost LEAP-owned frame,
// and without this every defect would present the same one -- the handler --
// and collapse into a single group.
//
// An explicit list, not a pattern: the obvious shortcut of dropping anything
// starting with '@' would also drop a genuine crash inside @FreeMem, which is
// exactly the top frame of the IDE crash report this was modelled on.
function TrimCaptureFrames(const ACallstack: string): string;

// Drop whole sections from a madExcept bug report.
//
// A report is a header block of 'name : value' lines, then sections, each
// introduced by a line at column 0 that is just a name and a colon
// ('modules:', 'cpu registers:', 'main thread ($ddc):'). madExcept's viewer
// turns each section into a tab, so removing a section removes its tab.
//
// Needed because the worker's own LEAPCalc.mes does NOT control this. The
// settings that gate these sections (ShowCpuRegisters / ShowStackDump /
// Disassembly) are read off the exception object, and LEAPCalc demonstrably
// ignores its injected settings -- setting them to 0 and re-patching changed
// nothing. Measured 2026-08-12; the same reason AutomaticallySaveBugReport=1
// never wrote a file. So the worker trims its own report instead.
//
// Case-insensitive; unknown names are simply not found. CGH 2026-08-12
function RemoveReportSections(const ABugReport: string;
                              const ASectionNames: array of string): string;

// Put the REAL crashing-thread callstack into a madExcept bug report.
//
// madExcept builds the report after the stack has unwound, so its "main
// thread" section names only the raise site (for a Delphi raise, only
// KERNELBASE!RaiseException). The worker walks the true stack at first chance,
// before the unwind, and this splices that in -- keeping every other part of
// the report, and the report's format, intact. Returns ABugReport unchanged if
// there is no section to replace or no stack to put there.
function ReplaceMainThreadCallstack(const ABugReport, ACallstack: string): string;

// The human-readable rendering. Also what lands in the .txt.
function WorkerCrashReportText(const Rep: TWorkerCrashReport): string;

// '<unit>:<routine>' for the first frame of a callstack, or '' if it cannot be
// parsed. This is the crash origin: what makes two reports the same defect.
function CrashTopFrame(const AStack: string): string;

// What decides that two reports are one defect: the exception class and the
// crash origin. Deliberately excludes PID, worker index, scenario and region --
// six workers hitting one defect is one defect, not six. Those are aggregated
// into the group instead.
function CrashGroupKey(const Rep: TWorkerCrashReport): string;

// Collapse the reports from one run into one entry per distinct defect.
//
// Scope is deliberately narrow: THIS run's workers. It does not and should not
// try to match against bugs already in Bugzilla -- BugzillaDeDupe does that
// server-side, across versions, with the whole bug history to work from.
function GroupWorkerCrashReports(const Reports: TArray<TWorkerCrashReport>): TArray<TWorkerCrashGroup>;

// Build the entry for a worker that died WITHOUT writing a report -- a stack
// overflow, heap corruption, a bad callback out of Julia or Python, or an
// external kill. None of those reach the worker's own handler, so there is no
// stack and no report; this makes one anyway so the failure travels the same
// road as a real crash instead of vanishing.
//
// AReason is the leader's word for how it died and is what the key groups on,
// so several workers lost the same way in one run collapse into one entry.
function MakeWorkerDeathGroup(AProcessID: cardinal;
                              AScenarioID, ARegionID: integer;
                              const AReason, AMessage, ADetail: string): TWorkerCrashGroup;

// Put the user's comment into a madExcept bug report, as its own section just
// before the thread list.
//
// Deliberately NOT a new header line: madExcept expands the header through
// ExpandVars to build the Bugzilla title and description (BugTrackerTitle /
// BugTrackerDescr in Leap.mes), so the header block is load-bearing and left
// exactly as madExcept wrote it. A section after it is inert.
//
// Returns the report unchanged when there is no comment.
function AddCommentToBugReport(const ABugReport, AComment: string): string;

// The same for any section: ATitle (without the colon) and its text, one
// indented line per line of AText. The update channel rides this way
// (2026-10-15). Returns the report unchanged when AText is empty.
function AddSectionToBugReport(const ABugReport, ATitle, AText: string): string;

// Hand the groups worth telling the user about to whoever shows the dialog.
//
// The sweep runs in the `finally` of the parallel dispatch, which can be
// unwinding an exception -- no place to put a modal dialog. So it queues here
// and the calculation's outermost caller collects and shows them once
// everything has settled. Take clears the queue, so a dialog is shown once.
procedure QueueWorkerCrashGroups(const AGroups: TArray<TWorkerCrashGroup>);
function TakeWorkerCrashGroups: TArray<TWorkerCrashGroup>;

// NOTE: there is deliberately NO cross-run "already reported" memory. One was
// built and removed on 2026-08-12 -- staying quiet about a repeated failure
// made the second calculation look successful. De-duplication is within a
// single run only.

// Writer (worker side). Returns the bare file name of the .txt on success --
// that is what the advisory stdout line quotes. Never raises: a failure to
// record a crash must not turn into a second crash.
function WriteWorkerCrashReport(const AWorkPath: string;
                                const Rep: TWorkerCrashReport;
                                out ATextFileName: string): boolean;

// Reader (IDE side). Every report sitting in AWorkPath, oldest name first.
// Never raises; an unreadable or unparseable file is skipped.
function CollectWorkerCrashReports(const AWorkPath: string): TArray<TWorkerCrashReport>;

// Move a collected report's two files into ADestFolder (created if needed),
// prefixing the names with a sortable timestamp so successive runs accumulate
// rather than overwrite. Returns false if the .json could not be moved, in
// which case the caller should delete instead -- leaving it in the work path
// means the next dispatch sweeps it again.
function ArchiveWorkerCrashReport(const Rep: TWorkerCrashReport;
                                  const ADestFolder: string): boolean;

// Remove a collected report's two files. Never raises.
procedure DeleteWorkerCrashReport(const Rep: TWorkerCrashReport);

implementation

uses
  System.Classes, System.IOUtils, System.JSON,
  System.Generics.Collections, System.Generics.Defaults;

function CrashBaseName(ProcessID: cardinal; Seq: integer): string;
begin
  Result := Format('crash_pid%d_%d', [ProcessID, Seq]);
end;

function ExtractMainThreadCallstack(const ABugReport: string): string;
var
  Lines: TArray<string>;
  i: integer;
  Started: boolean;
  SB: TStringBuilder;
begin
  Result := '';
  if Trim(ABugReport) = '' then Exit;
  Started := False;
  Lines := ABugReport.Split([#13#10, #10]);
  SB := TStringBuilder.Create;
  try
    for i := 0 to High(Lines) do
      begin
        if not Started then
          begin
            // "main thread ($2b98):" -- madExcept always labels the crashing
            // thread this way, even in a console program with no VCL.
            if Lines[i].TrimLeft.StartsWith('main thread', True) then
              Started := True;
            Continue;
          end;
        if Trim(Lines[i]) = '' then
          Break;                       // blank line ends the section
        SB.Append(Lines[i]).AppendLine;
      end;
    Result := SB.ToString.TrimRight;
  finally
    SB.Free;
  end;
end;

function WorkerCrashReportText(const Rep: TWorkerCrashReport): string;
var
  SB: TStringBuilder;

  procedure Line(const Caption, Value: string);
  begin
    SB.Append(Format('%-12s: %s', [Caption, Value])).AppendLine;
  end;

begin
  SB := TStringBuilder.Create;
  try
    SB.Append('LEAP worker crash report').AppendLine;
    SB.Append('------------------------').AppendLine;
    Line('schema', cCrashSchema);
    Line('when (UTC)', Rep.WhenUTC);
    Line('process', Format('pid %d, %s, report %d',
                           [Rep.ProcessID, Rep.RunMode, Rep.Seq]));
    Line('worker exe', Rep.ExePath);
    Line('build stamp', Rep.BuildStamp);
    Line('area copy', Rep.AreaPath);
    Line('context', Format('scenario %d, region %d, at [%s]',
                           [Rep.ScenarioID, Rep.RegionID, Rep.Where]));
    if Rep.Fatal then
      Line('outcome', 'FATAL -- the worker process did not survive this')
    else
      Line('outcome', 'caught -- the worker stayed alive');
    SB.AppendLine;
    Line('exception', Rep.ExceptClass);
    Line('message', Rep.MessageText);
    if Trim(Rep.Headline) <> '' then
      Line('headline', Rep.Headline);
    SB.AppendLine;
    if Trim(Rep.Stack) <> '' then
      begin
        SB.Append('call stack (madExcept GetCrashStackTrace):').AppendLine;
        SB.Append(Rep.Stack).AppendLine;
      end
    else
      // Say which of the two it is. An empty stack here almost always means
      // the binary was built without the madExceptPatch step, not that the
      // failure had no stack -- see _scripts\build_LEAPCalc.bat.
      SB.Append('call stack: none available (madExcept settings resource not injected?)').AppendLine;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function CrashTopFrame(const AStack: string): string;
// A frame looks like one of:
//   01dcf720 LEAPCalc.exe LEAPCalc   609 TestCrashInnermost
//   014ede42 +05a LEAPCalc.exe LEAPCalc 326 +3 SomeRoutine
//   7ffb2c21 +12 KERNEL32.DLL  BaseThreadInitThunk        (no unit, no line)
// so: routine is the last column; the unit is the column before the line
// number, when there is one.
var
  Lines, Parts: TArray<string>;
  i, First: integer;
  Routine, UnitName: string;
  Dummy: integer;
begin
  Result := '';
  if Trim(AStack) = '' then Exit;
  Lines := AStack.Split([#13#10, #10]);
  for i := 0 to High(Lines) do
    begin
      if Trim(Lines[i]) = '' then Continue;
      Parts := Lines[i].Trim.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      if Length(Parts) < 2 then Continue;
      Routine := Parts[High(Parts)];
      UnitName := '';
      // Walk back past an optional relative-line column ('+3') to find the
      // line number; the unit sits immediately before it.
      First := High(Parts) - 1;
      if (First >= 0) and Parts[First].StartsWith('+') then Dec(First);
      if (First >= 1) and TryStrToInt(Parts[First], Dummy) then
        UnitName := Parts[First - 1];
      if UnitName <> '' then
        Result := UnitName + ':' + Routine
      else
        Result := Routine;
      Exit;
    end;
end;

function CrashGroupKey(const Rep: TWorkerCrashReport): string;
var
  Top: string;
begin
  Top := CrashTopFrame(Rep.Stack);
  if Top = '' then
    // No parseable stack. Fall back to the message, which at least keeps two
    // genuinely different failures apart -- but never to the PID or the cell,
    // which would defeat the whole purpose.
    Top := '?' + Copy(Trim(Rep.MessageText), 1, 80);
  Result := Format('SYM|%s|%s', [Rep.ExceptClass, Top]);
end;

function GroupWorkerCrashReports(const Reports: TArray<TWorkerCrashReport>): TArray<TWorkerCrashGroup>;
var
  Index: TDictionary<string, integer>;
  Pids: TDictionary<string, byte>;
  Groups: TList<TWorkerCrashGroup>;
  Grp: TWorkerCrashGroup;
  Key, Cell, PidKey: string;
  i, At: integer;
begin
  SetLength(Result, 0);
  if Length(Reports) = 0 then Exit;
  Index := TDictionary<string, integer>.Create;
  Pids := TDictionary<string, byte>.Create;
  Groups := TList<TWorkerCrashGroup>.Create;
  try
    for i := 0 to High(Reports) do
      begin
        Key := CrashGroupKey(Reports[i]);
        if not Index.TryGetValue(Key, At) then
          begin
            Grp := Default(TWorkerCrashGroup);
            Grp.Key := Key;
            Grp.ExceptClass := Reports[i].ExceptClass;
            Grp.MessageText := Reports[i].MessageText;
            Grp.Headline := Reports[i].Headline;
            Grp.TopFrame := CrashTopFrame(Reports[i].Stack);
            At := Groups.Add(Grp);
            Index.Add(Key, At);
          end;
        Grp := Groups[At];
        Grp.Reports := Grp.Reports + [Reports[i]];
        // Where it was hit, aggregated rather than keyed on.
        Cell := Format('S=%d R=%d', [Reports[i].ScenarioID, Reports[i].RegionID]);
        if Pos(Cell, Grp.Cells) = 0 then
          if Grp.Cells = '' then
            Grp.Cells := Cell
          else
            Grp.Cells := Grp.Cells + ', ' + Cell;
        PidKey := Key + '#' + IntToStr(Reports[i].ProcessID);
        if not Pids.ContainsKey(PidKey) then
          begin
            Pids.Add(PidKey, 0);
            Inc(Grp.WorkerCount);
          end;
        Groups[At] := Grp;
      end;
    Result := Groups.ToArray;
  finally
    Groups.Free;
    Pids.Free;
    Index.Free;
  end;
end;

function RemoveReportSections(const ABugReport: string;
                              const ASectionNames: array of string): string;

  // 'modules:' yes. 'date/time          : 2026-...' no -- a header line has
  // content after the colon. Returns '' when the line is not a section head.
  function SectionNameOf(const ALine: string): string;
  begin
    Result := '';
    if (ALine = '') or (ALine[1] = ' ') or (ALine[1] = #9) then Exit;
    if not ALine.EndsWith(':') then Exit;
    Result := Copy(ALine, 1, Length(ALine) - 1).Trim;
  end;

  function IsDropped(const AName: string): boolean;
  var
    k: integer;
  begin
    Result := False;
    for k := Low(ASectionNames) to High(ASectionNames) do
      if SameText(AName, ASectionNames[k]) then
        Exit(True);
  end;

var
  Lines: TArray<string>;
  i: integer;
  Name: string;
  Dropping: boolean;
  SB: TStringBuilder;
begin
  Result := ABugReport;
  if (Trim(ABugReport) = '') or (Length(ASectionNames) = 0) then Exit;
  Lines := ABugReport.Split([#13#10, #10]);
  Dropping := False;
  SB := TStringBuilder.Create;
  try
    for i := 0 to High(Lines) do
      begin
        Name := SectionNameOf(Lines[i]);
        // Every section head decides afresh, so the section AFTER a dropped
        // one comes back on.
        if Name <> '' then
          Dropping := IsDropped(Name);
        if not Dropping then
          SB.Append(Lines[i]).AppendLine;
      end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function AddCommentToBugReport(const ABugReport, AComment: string): string;
begin
  Result := AddSectionToBugReport(ABugReport, 'user comment', AComment);
end;

function AddSectionToBugReport(const ABugReport, ATitle, AText: string): string;
var
  Lines: TArray<string>;
  i: integer;
  Inserted: boolean;
  SB: TStringBuilder;

  procedure EmitComment;
  var
    CLines: TArray<string>;
    j: integer;
  begin
    SB.Append(ATitle).Append(':').AppendLine;
    CLines := AText.Split([#13#10, #10]);
    for j := 0 to High(CLines) do
      SB.Append('  ').Append(CLines[j]).AppendLine;
    SB.AppendLine;
  end;

begin
  Result := ABugReport;
  if (Trim(ABugReport) = '') or (Trim(AText) = '') then Exit;
  Lines := ABugReport.Split([#13#10, #10]);
  Inserted := False;
  SB := TStringBuilder.Create;
  try
    for i := 0 to High(Lines) do
      begin
        if (not Inserted) and Lines[i].TrimLeft.StartsWith('main thread', True) then
          begin
            EmitComment;
            Inserted := True;
          end;
        SB.Append(Lines[i]).AppendLine;
      end;
    // No thread list to sit in front of -- put it at the end rather than lose it.
    if not Inserted then
      EmitComment;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function MakeWorkerDeathGroup(AProcessID: cardinal;
                              AScenarioID, ARegionID: integer;
                              const AReason, AMessage, ADetail: string): TWorkerCrashGroup;
var
  Rep: TWorkerCrashReport;
begin
  Rep := Default(TWorkerCrashReport);
  Rep.Valid       := True;
  Rep.ProcessID   := AProcessID;
  Rep.Fatal       := True;
  Rep.ExceptClass := 'WorkerDied';
  Rep.MessageText := AMessage;
  Rep.Where       := AReason;
  Rep.ScenarioID  := AScenarioID;
  Rep.RegionID    := ARegionID;
  // No stack, and that IS the finding rather than an omission. ADetail says
  // where the worker's output went, which is the only evidence there is.
  Rep.ReportText  := ADetail;

  Result := Default(TWorkerCrashGroup);
  Result.Key         := 'DIED|' + AReason;
  Result.ExceptClass := Rep.ExceptClass;
  Result.MessageText := Rep.MessageText;
  Result.TopFrame    := '';
  Result.Cells       := Format('S=%d R=%d', [AScenarioID, ARegionID]);
  Result.WorkerCount := 1;
  Result.Reports     := [Rep];
end;

var
  GPendingCrashGroups: TArray<TWorkerCrashGroup>;

procedure QueueWorkerCrashGroups(const AGroups: TArray<TWorkerCrashGroup>);
begin
  GPendingCrashGroups := GPendingCrashGroups + AGroups;
end;

function TakeWorkerCrashGroups: TArray<TWorkerCrashGroup>;
begin
  Result := GPendingCrashGroups;
  SetLength(GPendingCrashGroups, 0);
end;

function TrimCaptureFrames(const ACallstack: string): string;
const
  // Everything between the raise and our handler. Order does not matter; the
  // trim stops at the first frame that is not one of these.
  cCaptureFrames: array[0..8] of string = (
    'LEAPCalcVectoredHandler',
    '@InternalRaiseAtExcept',
    '@RaiseExcept',
    '@RaiseAtExcept',
    '@HandleAnyException',
    '@DbgExcNotify',
    'RaiseException',
    'RtlRaiseException',
    'KiUserExceptionDispatcher');

  function IsCaptureFrame(const ALine: string): boolean;
  var
    Parts: TArray<string>;
    Routine: string;
    k: integer;
  begin
    Result := False;
    Parts := ALine.Trim.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
    if Length(Parts) = 0 then Exit;
    Routine := Parts[High(Parts)];       // the routine name is the last column
    for k := Low(cCaptureFrames) to High(cCaptureFrames) do
      if SameText(Routine, cCaptureFrames[k]) then
        Exit(True);
  end;

var
  Lines: TArray<string>;
  First, i: integer;
  SB: TStringBuilder;
begin
  Result := ACallstack;
  if Trim(ACallstack) = '' then Exit;
  Lines := ACallstack.Split([#13#10, #10]);
  First := 0;
  while (First <= High(Lines)) and
        ((Trim(Lines[First]) = '') or IsCaptureFrame(Lines[First])) do
    Inc(First);
  // If that consumed everything, the stack was nothing but plumbing -- keep
  // the original rather than hand back an empty stack.
  if First > High(Lines) then Exit;
  SB := TStringBuilder.Create;
  try
    for i := First to High(Lines) do
      SB.Append(Lines[i]).AppendLine;
    Result := SB.ToString.TrimRight;
  finally
    SB.Free;
  end;
end;

function ReplaceMainThreadCallstack(const ABugReport, ACallstack: string): string;
var
  Lines, NewLines: TArray<string>;
  i, j: integer;
  State: (BeforeSection, InSection, AfterSection);
  SB: TStringBuilder;
begin
  Result := ABugReport;
  if (Trim(ABugReport) = '') or (Trim(ACallstack) = '') then Exit;
  Lines := ABugReport.Split([#13#10, #10]);
  NewLines := ACallstack.Split([#13#10, #10]);
  State := BeforeSection;
  SB := TStringBuilder.Create;
  try
    for i := 0 to High(Lines) do
      case State of
        BeforeSection:
          begin
            SB.Append(Lines[i]).AppendLine;
            if Lines[i].TrimLeft.StartsWith('main thread', True) then
              begin
                State := InSection;
                for j := 0 to High(NewLines) do
                  if Trim(NewLines[j]) <> '' then
                    SB.Append(NewLines[j]).AppendLine;
              end;
          end;
        InSection:
          // Swallow madExcept's own post-unwind frames until the blank line
          // that ends the section.
          if Trim(Lines[i]) = '' then
            begin
              State := AfterSection;
              SB.AppendLine;
            end;
        AfterSection:
          SB.Append(Lines[i]).AppendLine;
      end;
    if State <> BeforeSection then
      Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function WriteWorkerCrashReport(const AWorkPath: string;
                                const Rep: TWorkerCrashReport;
                                out ATextFileName: string): boolean;
var
  Base, Dir, TxtPath, JsonPath, TmpPath: string;
  Obj: TJSONObject;
begin
  Result := False;
  ATextFileName := '';
  try
    if Trim(AWorkPath) = '' then Exit;
    Dir := IncludeTrailingPathDelimiter(AWorkPath);
    if not DirectoryExists(Dir) then Exit;

    Base     := CrashBaseName(Rep.ProcessID, Rep.Seq);
    TxtPath  := Dir + Base + cCrashTextExt;
    JsonPath := Dir + Base + cCrashJsonExt;
    TmpPath  := JsonPath + '.tmp';

    // Prefer madExcept's own report: it is the format the IDE's madExcept can
    // import and display, and it carries the thread list and machine details
    // our rendering does not. Fall back to ours when no report could be built.
    if Trim(Rep.ReportText) <> '' then
      TFile.WriteAllText(TxtPath, Rep.ReportText, TEncoding.UTF8)
    else
      TFile.WriteAllText(TxtPath, WorkerCrashReportText(Rep), TEncoding.UTF8);

    Obj := TJSONObject.Create;
    try
      Obj.AddPair('schema', cCrashSchema);
      Obj.AddPair('seq', TJSONNumber.Create(Rep.Seq));
      Obj.AddPair('pid', TJSONNumber.Create(Rep.ProcessID));
      Obj.AddPair('when_utc', Rep.WhenUTC);
      Obj.AddPair('exe', Rep.ExePath);
      Obj.AddPair('build_stamp', Rep.BuildStamp);
      Obj.AddPair('run_mode', Rep.RunMode);
      Obj.AddPair('fatal', TJSONBool.Create(Rep.Fatal));
      Obj.AddPair('exception_class', Rep.ExceptClass);
      Obj.AddPair('message', Rep.MessageText);
      Obj.AddPair('headline', Rep.Headline);
      Obj.AddPair('where', Rep.Where);
      Obj.AddPair('scenario_id', TJSONNumber.Create(Rep.ScenarioID));
      Obj.AddPair('region_id', TJSONNumber.Create(Rep.RegionID));
      Obj.AddPair('area_path', Rep.AreaPath);
      Obj.AddPair('stack', Rep.Stack);
      // Tells the reader whether the .txt beside this file can be handed to
      // madExcept's ImportBugReport, or is only our own plain rendering.
      Obj.AddPair('madexcept_report', TJSONBool.Create(Rep.IsMadExceptReport));
      // Temp-then-rename: the sweep enumerates *.leapbug.json, so the .json
      // must not exist under its real name until it is complete.
      TFile.WriteAllText(TmpPath, Obj.ToString, TEncoding.UTF8);
    finally
      Obj.Free;
    end;
    if TFile.Exists(JsonPath) then
      TFile.Delete(JsonPath);
    TFile.Move(TmpPath, JsonPath);

    ATextFileName := Base + cCrashTextExt;
    Result := True;
  except
    // Deliberately silent. The caller is already handling an exception; a
    // failure to record it is logged by the caller, not raised from here.
    Result := False;
  end;
end;

function JStr(Obj: TJSONObject; const Name: string): string;
var
  V: TJSONValue;
begin
  Result := '';
  if Obj = nil then Exit;
  V := Obj.Values[Name];
  if (V <> nil) and not(V is TJSONNull) then
    Result := V.Value;
end;

function JInt(Obj: TJSONObject; const Name: string; Def: integer): integer;
var
  V: TJSONValue;
begin
  Result := Def;
  if Obj = nil then Exit;
  V := Obj.Values[Name];
  if V <> nil then
    Result := StrToIntDef(V.Value, Def);
end;

function JBool(Obj: TJSONObject; const Name: string): boolean;
var
  V: TJSONValue;
begin
  Result := False;
  if Obj = nil then Exit;
  V := Obj.Values[Name];
  Result := (V is TJSONBool) and TJSONBool(V).AsBoolean;
end;

function ReadOneCrashReport(const AJsonPath: string;
                            out Rep: TWorkerCrashReport): boolean;
var
  Root: TJSONValue;
  Obj: TJSONObject;
begin
  Result := False;
  Rep := Default(TWorkerCrashReport);
  try
    Root := TJSONObject.ParseJSONValue(TFile.ReadAllText(AJsonPath, TEncoding.UTF8));
    if Root = nil then Exit;
    try
      if not(Root is TJSONObject) then Exit;
      Obj := TJSONObject(Root);
      Rep.Seq         := JInt(Obj, 'seq', 0);
      Rep.ProcessID   := cardinal(JInt(Obj, 'pid', 0));
      Rep.WhenUTC     := JStr(Obj, 'when_utc');
      Rep.ExePath     := JStr(Obj, 'exe');
      Rep.BuildStamp  := JStr(Obj, 'build_stamp');
      Rep.RunMode     := JStr(Obj, 'run_mode');
      Rep.Fatal       := JBool(Obj, 'fatal');
      Rep.ExceptClass := JStr(Obj, 'exception_class');
      Rep.MessageText := JStr(Obj, 'message');
      Rep.Headline    := JStr(Obj, 'headline');
      Rep.Where       := JStr(Obj, 'where');
      Rep.ScenarioID  := JInt(Obj, 'scenario_id', -1);
      Rep.RegionID    := JInt(Obj, 'region_id', -1);
      Rep.AreaPath    := JStr(Obj, 'area_path');
      Rep.Stack       := JStr(Obj, 'stack');
      Rep.IsMadExceptReport := JBool(Obj, 'madexcept_report');
    finally
      Root.Free;
    end;
    Rep.JsonPath := AJsonPath;
    // Load the report text into memory now. The caller archives these files
    // straight afterwards, so anything holding a path is left pointing at a
    // file that has moved -- and the dialog needs the text, not the path.
    try
      if TFile.Exists(Copy(AJsonPath, 1, Length(AJsonPath) - Length(cCrashJsonExt))
                      + cCrashTextExt) then
        Rep.ReportText := TFile.ReadAllText(
          Copy(AJsonPath, 1, Length(AJsonPath) - Length(cCrashJsonExt)) + cCrashTextExt,
          TEncoding.UTF8);
    except
      Rep.ReportText := '';
    end;
    // Not ChangeFileExt: the two extensions are compound (.leapbug.json ->
    // .leapbug.txt) and a dot anywhere in the folder path would misdirect it.
    Rep.TextPath := Copy(AJsonPath, 1, Length(AJsonPath) - Length(cCrashJsonExt))
                    + cCrashTextExt;
    Rep.Valid := True;
    Result := True;
  except
    Result := False;
  end;
end;

function CollectWorkerCrashReports(const AWorkPath: string): TArray<TWorkerCrashReport>;
var
  Files: TArray<string>;
  i, n: integer;
  Rep: TWorkerCrashReport;
begin
  SetLength(Result, 0);
  try
    if (Trim(AWorkPath) = '') or not DirectoryExists(AWorkPath) then Exit;
    Files := TDirectory.GetFiles(AWorkPath, cCrashJsonMask);
    if Length(Files) = 0 then Exit;
    TArray.Sort<string>(Files);
    SetLength(Result, Length(Files));
    n := 0;
    for i := 0 to High(Files) do
      if ReadOneCrashReport(Files[i], Rep) then
        begin
          Result[n] := Rep;
          Inc(n);
        end;
    SetLength(Result, n);
  except
    SetLength(Result, 0);
  end;
end;

function ArchiveWorkerCrashReport(const Rep: TWorkerCrashReport;
                                  const ADestFolder: string): boolean;
var
  Dir, Stamp, DestTxt, DestJson: string;
begin
  Result := False;
  try
    if Trim(ADestFolder) = '' then Exit;
    Dir := IncludeTrailingPathDelimiter(ADestFolder);
    if not DirectoryExists(Dir) then
      TDirectory.CreateDirectory(Dir);
    // Sortable and collision-proof across runs: the work path reuses
    // crash_pid<PID>_<seq> names, and PIDs get recycled.
    Stamp := FormatDateTime('yyyymmdd-hhnnss', Now) + '_';
    DestJson := Dir + Stamp + ExtractFileName(Rep.JsonPath);
    DestTxt  := Dir + Stamp + ExtractFileName(Rep.TextPath);
    if TFile.Exists(Rep.TextPath) then
      begin
        if TFile.Exists(DestTxt) then TFile.Delete(DestTxt);
        TFile.Move(Rep.TextPath, DestTxt);
      end;
    if TFile.Exists(Rep.JsonPath) then
      begin
        if TFile.Exists(DestJson) then TFile.Delete(DestJson);
        TFile.Move(Rep.JsonPath, DestJson);
      end;
    Result := True;
  except
    Result := False;
  end;
end;

procedure DeleteWorkerCrashReport(const Rep: TWorkerCrashReport);
begin
  try
    if (Rep.TextPath <> '') and TFile.Exists(Rep.TextPath) then
      TFile.Delete(Rep.TextPath);
  except
  end;
  try
    if (Rep.JsonPath <> '') and TFile.Exists(Rep.JsonPath) then
      TFile.Delete(Rep.JsonPath);
  except
  end;
end;

end.
