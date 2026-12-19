// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       LEAPCalcInitTrace
//  Purpose:    Records how far LEAPCalc's start-up got, so that a failure during start-up can be traced.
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

unit LEAPCalcInitTrace;

// ---------------------------------------------------------------------------
// Catch the exception that kills a worker during unit initialization.
//
// THE PROBLEM THIS EXISTS FOR
//   Starting several LEAPCalc processes at once intermittently wedges one for
//   good. A captured stack (2026-08-15) showed why:
//
//     System.@StartExe -> InitUnits -> FinalizeUnits
//       -> nxsdKeyEngineComp.Finalization
//         -> TnxBaseRegisterableEngine.Unregister -> TStringList.Delete
//           -> @FreeMem -> System.SysFreeMem -> KERNELBASE!SleepEx (forever)
//
//   Unit initialization is cut short; the RTL unwinds through FinalizeUnits;
//   and freeing memory during NexusDB's teardown parks in the allocator and
//   never returns. The process then lives on with no CPU, no stderr and no
//   READY, and the pool runs short-handed for the session.
//
// WHAT THIS UNIT FOUND
//   Not a `raise` at all -- an ACCESS VIOLATION ($C0000005) at
//   System.SysGetMem+0x5e, inside the memory allocator, at the identical
//   address in every failing process. The correlation was exact: three hung
//   processes all logged it, nine healthy ones logged nothing.
//
//   That is why the first version of this handler found nothing. It filtered on
//   Delphi's exception code, and there is no Delphi exception here to find --
//   no class, no message. An allocator that faults on the way in and then hangs
//   on the way out is a memory-manager corruption story from end to end.
//
//   Not pursued further: staggering the spawns by 100 ms removes the trigger
//   (21 hung of 240 simultaneous, 0 of 240 staggered -- see CalcLeader), and
//   the remaining candidates are large. Linking FastMM5, which this repo
//   already carries and which locks properly, is the obvious next step if it
//   ever resurfaces -- but the memory manager affects byte-for-byte results, so
//   that is gated work, not a tack-on.
//
//   Staggering the spawns avoids provoking it (21 hung of 240 simultaneous,
//   0 of 240 at a 100 ms gap), but nobody knows WHAT raises. The unwind
//   destroys the exception, and running under a debugger slows startup enough
//   that the race stops happening -- so the answer has to be captured in the
//   process itself, as it happens.
//
// WHY A VECTORED HANDLER
//   A VEH runs at the moment of the RAISE, before any unwinding, before any
//   except block, and without needing a debugger attached. LEAPCalc already
//   uses AddVectoredExceptionHandler for crash context; this installs one
//   EARLIER -- during unit initialization -- purely to observe.
//
//   It is a pure observer: it logs and returns EXCEPTION_CONTINUE_SEARCH, so
//   the exception proceeds exactly as it would have. Nothing about the run
//   changes except that a line lands in a file.
//
// OPT-IN, VIA THE ENVIRONMENT
//   Off unless LEAP_TRACE_INIT is set, so a normal run installs no handler and
//   pays nothing. The environment rather than a marker file: this runs before
//   the RTL has given us anything to resolve a marker path with, and long
//   before gl exists.
//
// PLACEMENT
//   Listed immediately after System.SysUtils in LEAPCalc.dpr, which is as early
//   as it can go while still being able to read an exception's Message. Units
//   initialised before that point (madExcept, nxPatchPPL) are not covered --
//   acceptable, because the teardown seen in the stack is NexusDB's, and every
//   NexusDB unit initialises well after SysUtils.
//
// CGH 2026-08-15
// ---------------------------------------------------------------------------

interface

// Stop tracing. Called from the first statement of LEAPCalc's main block, so
// that only the initialization phase is recorded -- exceptions during a
// calculation are somebody else's business and are already reported.
procedure EndInitPhase;

implementation

uses
  Winapi.Windows, System.SysUtils;

const
  // The SEH code Delphi raises through. The exception object is
  // ExceptionInformation[1].
  cDelphiExceptionCode = $0EEDFADE;
  // Also absent from this RTL's Winapi.Windows. 0 = "I did not handle this,
  // carry on looking" -- the only value an observer may return.
  cExceptionContinueSearch = LONG(0);

// Winapi.Windows in this RTL declares neither of these, so they are imported
// here -- the same way LEAPCalc.dpr imports AddVectoredExceptionHandler for its
// own crash-context handler. PExceptionPointers (RTL) is the parameter type;
// PEXCEPTION_POINTERS is a Win32 spelling that does not exist here.
function AddVectoredExceptionHandler(First: ULONG; Handler: Pointer): Pointer; stdcall;
  external 'kernel32.dll' name 'AddVectoredExceptionHandler';
function RemoveVectoredExceptionHandler(Handle: Pointer): ULONG; stdcall;
  external 'kernel32.dll' name 'RemoveVectoredExceptionHandler';
// Stack capture at the moment of the raise. The reason this has to happen
// in-process, rather than under a debugger: cdb's overhead slows startup enough
// that the race never occurs, so the exception it is meant to catch never
// fires. Verified twice -- once for the hang, once for this. RtlCaptureStack-
// BackTrace costs a few microseconds and does not perturb the timing.
function RtlCaptureStackBackTrace(FramesToSkip, FramesToCapture: ULONG;
  BackTrace: Pointer; BackTraceHash: PULONG): USHORT; stdcall;
  external 'kernel32.dll' name 'RtlCaptureStackBackTrace';

var
  GHandler: Pointer = nil;
  GInitPhase: Boolean = True;
  GLogPath: string = '';

procedure AppendLine(const S: string);
// Raw Win32 append. Deliberately not TFile/TStreamWriter: this runs inside an
// exception handler during unit initialization, where the less of the RTL we
// lean on -- and the less we allocate -- the better.
var
  H: THandle;
  Data: AnsiString;
  Written: DWORD;
begin
  if GLogPath = '' then Exit;
  H := CreateFileW(PWideChar(GLogPath), FILE_APPEND_DATA,
                   FILE_SHARE_READ or FILE_SHARE_WRITE, nil,
                   OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if H = INVALID_HANDLE_VALUE then Exit;
  try
    Data := AnsiString(S) + AnsiString(#13#10);
    WriteFile(H, PAnsiChar(Data)^, Length(Data), Written, nil);
  finally
    CloseHandle(H);
  end;
end;

procedure LogStack;
// The call stack at the raise, as RVAs into LEAPCalc.exe.
//
// RVAs, not absolute addresses, so the log is directly usable: subtract nothing,
// just look 'RVA - $1000' up in LEAPCalc.map's "Publics by Value", which is how
// every other address in this investigation was resolved. Frames outside the
// image (ntdll, kernel32) are printed as absolute and are rarely the answer.
var
  Frames: array[0..29] of Pointer;
  Captured: USHORT;
  Base, Addr: NativeUInt;
  i: integer;
  Line: string;
begin
  Captured := RtlCaptureStackBackTrace(1, Length(Frames), @Frames[0], nil);
  if Captured = 0 then Exit;
  Base := NativeUInt(GetModuleHandle(nil));
  Line := '';
  for i := 0 to Captured - 1 do
  begin
    Addr := NativeUInt(Frames[i]);
    if (Addr > Base) and (Addr - Base < $10000000) then
      Line := Line + Format(' +%x', [Addr - Base])
    else
      Line := Line + Format(' [%x]', [Addr]);
  end;
  AppendLine('    stack (RVA into LEAPCalc.exe):' + Line);
end;

function InitTraceHandler(ExceptionInfo: PExceptionPointers): LONG; stdcall;
var
  Obj: TObject;
  ClassNm, MsgTxt: string;
  Addr: NativeUInt;
begin
  // ALWAYS continue the search: an observer that swallowed the exception would
  // change the very behaviour it is here to explain.
  Result := cExceptionContinueSearch;
  if not GInitPhase then Exit;
  if ExceptionInfo = nil then Exit;
  if ExceptionInfo.ExceptionRecord = nil then Exit;
  // EVERY first-chance exception, not just Delphi's.
  //
  // The first version filtered on cDelphiExceptionCode and logged nothing at
  // all on a run that hung -- which was evidence, just not of what I assumed:
  // whatever ends unit initialization here need not be a `raise`. An access
  // violation, a C++ or SEH exception from a third-party DLL, or a stack
  // overflow all arrive with their own codes and would have been filtered out.
  // So record the code for anything that fires, and decode the object only for
  // the Delphi one. Noise is affordable: this is armed only by an environment
  // variable, and only until the main block starts. CGH 2026-08-15
  ClassNm := '<unreadable>';
  MsgTxt := '';
  Addr := NativeUInt(ExceptionInfo.ExceptionRecord.ExceptionAddress);
  // Delphi packs the exception object into ExceptionInformation[1]. The whole
  // body is guarded: a malformed record here must not turn a diagnostic into a
  // second crash on top of the first one.
  try
    if ExceptionInfo.ExceptionRecord.ExceptionCode = cDelphiExceptionCode then
    begin
      if ExceptionInfo.ExceptionRecord.NumberParameters >= 2 then
      begin
        Obj := TObject(ExceptionInfo.ExceptionRecord.ExceptionInformation[1]);
        if Obj <> nil then
        begin
          ClassNm := Obj.ClassName;
          if Obj is Exception then
            MsgTxt := Exception(Obj).Message;
        end;
      end;
      AppendLine(Format('pid %d  Delphi exception during unit init: %s: %s  (at $%x)',
                        [GetCurrentProcessId, ClassNm, MsgTxt, Addr]));
    end
    else
      // Address matters most here: fed back through LEAPCalc.map it names the
      // function, the same way the hung process's stack was resolved.
      AppendLine(Format('pid %d  exception $%x during unit init at $%x (flags $%x)',
                        [GetCurrentProcessId,
                         ExceptionInfo.ExceptionRecord.ExceptionCode,
                         Addr,
                         ExceptionInfo.ExceptionRecord.ExceptionFlags]));
    LogStack;
  except
    // Nothing useful to do here, and nothing that may escape.
  end;
end;

procedure EndInitPhase;
begin
  GInitPhase := False;
  if GHandler <> nil then
  begin
    RemoveVectoredExceptionHandler(GHandler);
    GHandler := nil;
  end;
end;

initialization
  // EXPERIMENT 2026-08-15, opt-in, under test -- see LEAP_FORCE_MULTITHREAD below.
  //
  // The fault that ends unit initialization is an ACCESS VIOLATION inside
  // System.SysGetMem -- the allocator itself, not any LEAP code. Delphi's
  // memory manager skips its locks entirely while IsMultiThread is False, which
  // it is until the first TThread is created. Anything that allocates from a
  // second thread before that point -- a Windows thread-pool callback, a DLL
  // that starts its own thread -- races the main thread through unlocked free
  // lists. The observed 18 thread-pool threads make that possible, an AV in
  // SysGetMem is what it looks like when it happens, and the later hang in
  // SysFreeMem is the corrupted allocator refusing to make progress.
  //
  // Forcing the locks on from the earliest point we control tests that.
  //
  // MEASURED 2026-08-15, and it did NOT help: 7 hung of 96 with the flag off,
  // 5 of 96 with it on. Kept, with the numbers, so the experiment is not
  // repeated from scratch -- and because the test is weaker than it looks:
  // this unit initialises after madExcept, which starts threads of its own, so
  // the race may already be under way before the flag is set. Proving it either
  // way needs IsMultiThread set ahead of madExcept, which the uses clause in
  // LEAPCalc.dpr documents as needing to be first.
  if GetEnvironmentVariable('LEAP_FORCE_MULTITHREAD') <> '' then
    IsMultiThread := True;
  if GetEnvironmentVariable('LEAP_TRACE_INIT') <> '' then
  begin
    // One file per process: several workers start at once, and interleaved
    // appends from a dozen processes would be unreadable exactly when it
    // matters. TPath is not used -- SysUtils' GetEnvironmentVariable is enough
    // and pulls in less this early.
    GLogPath := IncludeTrailingPathDelimiter(GetEnvironmentVariable('TEMP')) +
                Format('LEAPCalc-init-%d.log', [GetCurrentProcessId]);
    // First = 1: ahead of any other vectored handler, so the record is seen
    // before anything else can act on it.
    GHandler := AddVectoredExceptionHandler(1, @InitTraceHandler);
  end;

finalization
  EndInitPhase;

end.
