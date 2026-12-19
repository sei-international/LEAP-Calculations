// LEAP: Low Emissions Analysis Platform. Calculation engine (LEAPCalc).
// https://leap.sei.org
// Author: Charles Heaps (leap@sei.org)
// Copyright (c) Stockholm Environment Institute
//
// Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in
// compliance with the License. You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software distributed under the License is
// distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and limitations under the License.

program LEAPCalc;

// LEAPCalc - headless LEAP calc worker. Entry: Run LeapCalc. Exit 0/1.
// Same calc engine LEAP.exe (the IDE) links, but NO UI: opens an area, calculates
// the requested scenarios/regions, writes LSB1 result bins. The IDE spawns a pool
// of these for parallel calc (CalcLeader); you can also run one by hand. Running
// `leapcalc` with no args (or --help / -h) prints this usage.
// Parity traps: _leapcalc/HOST-PARITY.md. Phases: _leapcalc/README.md.
//
// ===========================================================================
// WATCH -- TWO BUILD-LEVEL FACTS THAT MAKE FAILURES SILENT *HERE* BUT LOUD IN
// THE IDE. Read these before concluding "the worker is the stable one".
//
//   1. Range + overflow checking are ON in Leap.dproj (:94, :100) and ABSENT
//      from _leapcalc/LEAPCalc.dproj. Identical bad arithmetic RAISES in the IDE
//      and WRAPS SILENTLY here -- and this is where parallel calc runs, so the
//      silent side is the one doing most of the work.
//
//      Measured 2026-07-28: a stale NEMO set left SummarizeSet indexing
//      BranchArray out of range. The IDE raised ERangeError and refused to
//      write a bin; LEAPCalc did an out-of-bounds READ and fed garbage
//      DMDMethod/BranchType into the optimization, producing a confident,
//      bit-reproducible, WRONG answer. Its stability was the absence of a
//      check, not correctness.
//
//   2. DCC_AssertionsAtRuntime = false in BOTH projects. EVERY Assert(...) in
//      the calc path is a NO-OP in shipping builds, including upstream's
//      Assert(FileExists(...)) in LoadResults and the Assert(v > 0) guards in
//      the Sankey/energy-balance writers. Do NOT add an Assert and consider a
//      thing guarded. If it must fail, raise.
//
//   Consequence for debugging: when the IDE and this worker disagree, the IDE
//   raising is EVIDENCE, not noise -- it is often the only one of the two that
//   can tell you something is wrong at all.
// ===========================================================================
//
// QUICK START -- a manual run can be just --area; everything else defaults:
//   leapcalc.exe --area="C:\LEAP Areas\Freedonia"
//
// ARGS  ([default] in brackets; parsed in ParseAndValidateConfig)
//   --area=PATH           REQUIRED -- area folder to calc (the one input you must give).
//   --dicpath=PATH        dictionary folder (the variables/units/functions the calc
//                         needs; area-independent). [%TEMP%\_LEAPDictionaryNX0]
//   --scenario=N|ALL|CSV  scenario(s); ALL = every IncludeInResults, CSE first. [ALL]
//   --regions=ALL|CSV     region(s). [the area's saved IsCalc selection]
//   --workpath=PATH       output dir for Results-S<id>R<rid>.bin (and, in shared modes,
//                         where peer/CSE bins are READ). Fresh dir per run unless you
//                         intend bin-sharing. [%TEMP%\LEAPCalc_<area>_<timestamp>]
//   --exprcache=PATH      expression value cache: the side-cache folder the IDE resolved
//                         for the REAL area. Omitted = feature off. Cannot be worked out
//                         here (keyed on the real area path; ours is a staged copy).
//   --exprcache-gen=N     the generation token those values were written with; exported
//                         additions are stamped with it so the IDE's import accepts them.
//   --first-region=N      area-level "first" region for region-independent expressions
//                         (GWPs, optimization, load shapes). Set only to match a non-1
//                         first region the IDE used; else omit. [1]
//   --persistent          stay alive as a stdin CALC server (one `CALC:sid:rid` per
//                         cell) so one warm worker does many cells -- CalcLeader pools
//                         these. [one-shot: calc the --scenario set, then exit]
//   --insuf-cap=0|1|2     insufficient-capacity handling; MIRRORS THE IDE'S Settings choice
//                         (0=stop+error, 1=warn+continue, 2=error in NEMO). Changes calc
//                         OUTCOME, so the leader must forward it or a pooled worker aborts
//                         a calc the IDE would have completed. [0 = the IDE's own fallback]
//   --emit-diagnostics=1  stream the calc warnings/info as `DIAG:` stdout lines + write
//                         <workpath>\Diag*.json. [off: zero overhead, byte- and
//                         protocol-identical to omitting it]
//   --pack-dict           pack the --dicpath folder's NexusDB tables before opening them
//                         (rebuilds string-index keys for THIS machine's NLS version).
//                         Needed the first time a dictionary lands on a machine with a
//                         different Windows NLS version (e.g. a cloud worker; $2F08/12040
//                         on open otherwise). Idempotent: packs only tables that need it.
//                         [off: byte-identical to omitting it]
//   --pack-area           the same repair for the --area folder. [off]
//   --help, -h            print this usage and exit.
//
// ARGS -- advanced (you rarely need these; only --dictsnap matters in production)
//   --dictsnap=PATH       the result-key->slot-index map (ResultDictionary). The IDE
//                         hands one to every parallel worker -> ~6x faster (skips per-
//                         worker re-discovery, ~770->130 ms/cell on Africa) AND pins them
//                         to one slot layout so bins are byte-identical across workers.
//                         Omit it: the map is fresh-walked during calc (the normal path).
//                         (LDS1; producer: --write-dictsnap=PATH.)
//   The rest is experimental or for development/inspection:
//   --load-from-area      seed ResultDictionary from the area's saved ResultsStructure
//                         (for the --dump-* tools; not normal calc; --dictsnap wins).
//   --dump-area-meta=PATH  --dump-bvee-map  --dump-branches  --dump-regions
//   --dump-scenarios      open the area, write the file, then EXIT (no calc).
//
// HOW HEADLESS DIFFERS FROM THE IDE
//   Same engine -> for a normal, current-version area the result bins are byte-
//   identical (the parity gate proves it). What differs are side effects:
//   * Bins only, NO "calculated" stamp. The worker writes bins but not the area's
//     ResultsStructure table or per-region last-calculated timestamps
//     (lastchangedcalculated.nx1) -- the IDE leader owns that. So pointing --workpath
//     at the --area folder drops byte-identical bins there (the worker never deletes
//     area files), but the IDE will RE-CALC on open unless its own bookkeeping is
//     already current. Bins-in-area != "the IDE shows them as fresh".
//   * No UI. Confirmations the IDE pops mid-calc (CalcConfirm) are auto-answered with
//     the default; there are no dialogs.
//   * Diagnostics go to JSON, not a table. The IDE persists them to the area's
//     diagnostics.nx1 (DM.DiagnosticTable, shown by DiagForm); the worker has none, so
//     --emit-diagnostics gives DIAG: lines + Diag*.json instead.
//   * No calc-event VBScript hooks (e.g. "Before Transformation") -- CAN change results.
//   * No old-area version migration on open -- CAN change results.
//
// LIVE CALLERS (tested every gate/bench -- copy real arg sets from these):
//   _scripts\LEAPCalc_prepush.ps1 (parity gate)   _scripts\bench_lib.ps1 (bench)
//   CalcLeader.pas (production: IDE-spawned parallel worker pool)

{$APPTYPE CONSOLE}
{$I LEAPDEFINES.INC}

// Bundle the VERSIONINFO resource: LEAPUtil.GetBuildInfo walks it via
// VerQueryValue, so without it any optimization scenario (which reads the
// software version through CalcOptimizationNEMO) AVs inside KERNELBASE.
{$R *.RES}

// Error logging: class + message + ELEAPError.Headline (LogErrWithStack).
// No stack-trace provider is wired; add one on demand.

uses
  // FastMM5 FIRST -- ahead of even madExcept, on FastMM's own instruction, and
  // satisfying nxPatchPPL's "after any memory management units" by the same
  // ordering. See the long note in Leap.dpr for why LEAP uses it at all, why
  // both binaries do, and the licence position.
  //
  // This binary is where it matters most: unit initialization here
  // intermittently died with an access violation inside System.SysGetMem and
  // then hung forever in SysFreeMem while unwinding (see LEAPCalcInitTrace),
  // leaving a worker alive but mute. Measured 2026-08-15 over simultaneous
  // starts: 21 hung of 240 on the RTL allocator, 0 of 120 on FastMM5.
  //
  // NOT a clean bill of health. The underlying defect is still there -- FastMM
  // still reports EInvalidPointer twice during startup, i.e. something frees a
  // pointer it should not -- but it detects and survives what the RTL allocator
  // silently corrupted. Finding that free is the remaining work; the debug-mode
  // build exists for it. CGH 2026-08-15
  FastMM5,
  // nxPatchPPL FIRST (NexusDB's instruction: "after any memory management
  // units" -- this project has no custom MM, so it leads). Its initialization
  // sets nxPatchPPLPresent, which gates TnxTable.PackTable under
  // NX_INDEX_BUILD_MULTITHREADED: without it, --pack-dict/--pack-area die
  // with $3001/12289 "The server must be compiled with nxPatchPPL" -- exactly
  // what the first Server 2022 cloud pack hit.
  //
  // CORRECTION, CGH 2026-08-29. This note used to say Leap.dpr does NOT link
  // nxPatchPPL, and that the IDE's GUI-startup PackFolder therefore carried the
  // same latent failure on NLS-mismatched machines. That is WRONG and it cost a
  // session chasing it. The IDE has always linked the unit -- Leap.dpr:63,
  // spelled `nxpatchPPL`, which is why a case-sensitive search for `nxPatchPPL`
  // finds nothing there. Both link maps carry real code for it (M=nxPatchPPL),
  // so nxPatchPPLPresent is True in both and neither host is refused a pack.
  //
  // If you need to know whether a unit reached a binary, read the .map. A uses
  // clause can be spelled any way Pascal likes, and units arrive indirectly.
  // madExcept FIRST. It patches the RTL's exception machinery during its unit
  // initialisation, and anything that installs its own hooks before it can leave
  // those patches ineffective -- which is what "stack: none available" looked
  // like when it sat after nxPatchPPL. nxPatchPPL's own "must be first" note is
  // about MEMORY MANAGEMENT units specifically; madExcept is not one, and its
  // initialisation does not allocate through the patched paths.
  // madExcept, for CALL STACKS -- not for reporting. Its initialisation patches
  // SysUtils.Exception.GetStackTrace so that E.StackTrace gives the stack from
  // where an exception was RAISED rather than where it was caught, which is what
  // LogErrWithStack has always wanted and never had. Every form of UI and every
  // upload is switched off in LEAPCalc.mes; the IDE owns reporting.
  //
  // Inert unless madExceptPatch.exe has injected that .mes as a resource -- see
  // _scripts\build_LEAPCalc.bat. A build without the patch step still runs, it
  // just logs no stacks. CGH 2026-08-11
  //
  // LEAPOPENSOURCE: defined only in the project file of the published copy of this source, so that
  // LEAPCalc can be built by someone who does not have madExcept. A crash report then has no call
  // stack. Never defined in SEI's own builds. CGH 2026-11-26
{$IFNDEF LEAPOPENSOURCE}
  madExcept,
  madListModules,
  madLinkDisAsm,
{$ENDIF}
  // LOCAL COPY -- see _leapcalc/nxPatchPPL.pas for what differs from the
  // shared 4.7520 unit and why. Named explicitly because the shared tree is
  // linked from precompiled .dcu files, so a source edit there would not be
  // compiled. CGH 2026-08-19
  nxPatchPPL in 'nxPatchPPL.pas',
  // Patched vendor units compiled from the copies in the repo -- the same copies
  // the IDE compiles, so the worker and the IDE never diverge on them. Named
  // explicitly for the same reason as nxPatchPPL. See ..\vendor-patches\README.md.
  // CGH 2026-10-17
  gnugettext in '..\vendor-patches\dxgettext\gnugettext.pas',
  GTLanguageList in '..\vendor-patches\dxgettext\GTLanguageList.pas',
  StConst in '..\vendor-patches\Systools\StConst.pas',
  System.SysUtils,
  // As early as a unit can go and still read an exception's Message. Installs a
  // vectored handler (opt-in via LEAP_TRACE_INIT) that records any exception
  // raised while units are still initialising -- the one thing nothing else
  // can see, because the RTL's unwind destroys it and a debugger's overhead
  // stops the race happening at all. Pure observer. CGH 2026-08-15
  LEAPCalcInitTrace in 'LEAPCalcInitTrace.pas',
  System.DateUtils,           // TTimeZone -- crash reports are stamped in UTC
  System.Diagnostics,
  System.IOUtils,
  System.Contnrs,             // TStack for SaveCursorStack init
  System.Classes,             // TComponent -- walking a data module's components on RELEASE
  Data.DB,                    // TDataSet -- closing them, so the area's files can be replaced
  nxdb,                       // TnxTable -- which of those to re-open after a RESTAGE
  System.Generics.Collections, // TList<TCalcDiagRecord> (opt-in diag capture)
  System.JSON,                // Diag*.json serialization (opt-in --emit-diagnostics)
  Winapi.ActiveX,             // CoInitialize for NexusDB engine
  Winapi.Windows,             // ExitProcess for clean fast exit
  LEAPDbInfra,                // ApplyInfraDefaults / ConnectDatabase / Wire+Open helpers
  DM,                         // Tdatamodule1
  DictionaryModule,           // TDictionary
  CalcDataAccess,             // InitCalcDataAccess, CalcData
  CalcDataAccessDM,           // TCalcDataAccessDM (interface impl over datamodule1)
  CalcDiagnostics,            // InitCalcDiagnostics, InitCalcUI
  WorkerCalcUI in 'WorkerCalcUI.pas',   // headless ICalcUI -- RunScript refuses
  CalcResultsQuery,           // InitCalcResultsQuery
  CalcResultsQueryImpl,       // CreateCalcResultsQuery factory
  CalcResults,                // InitBinaryResults / OpenBinaryResults
  CalcHostBootstrap,          // RunCalcHostBootstrap (canonical pre-scenario init)
  Results,                    // TResultsModule: backs ICalcResultsQuery -- aggregating reads + non-binary (env/indicator) results store
  DemandCalc,                 // MarkDemandFuels, FillDeviceParents
  TranCalc,                   // MainCalculation, CheckLoadShapes, ScanKeyAssumptions
  CalcOptimizationNEMO,       // PurgeNEMOScenarioFiles -- per-cell scratch cleanup
  ExpressionUnit,             // InitFnList, InitFuelProps
  ExprDependency,             // expression value cache: force-on, load, purge, handback
  Distributions,              // Vary(): the distributions (inverse CDFs, hashing)
  Stochastic,                 // Vary(): run index, seed, group and call-site draw
  StochasticStats,            // statistic bins of a stochastic calculation (read by CalcResults; the IDE makes them); a run's indicators into its bin
  IBC,                        // a stochastic run's IBC step and read-back, in the worker (2026-10-31)
  CalcDictSnapshot,           // post-CSE BVEE map load (replaces fresh-walk)
  CalcWorkerProtocol,         // persistent worker message vocabulary (WEAP-style)
  CalcWorkerCrash,            // crash reports handed back through the work path
  CalcProgress,               // ICalcProgress dispatcher (engine -> host)
  LEAPBuildStamp,             // BuildStampHash -- answers --build-stamp so LEAP.exe can
                              // prove this worker was built from the same sources
  LEAPUtil;                   // gl, InitVariables, InitResultCategories, etc.

type
  TLEAPCalcRunMode = (rmOneShot, rmPersistent);

  { CLI args parsed once at startup. }
  TLEAPCalcConfig = record
    AreaPath, DicPath, WorkPath: string;
    ScenStr, RegStr, FirstRegStr: string;
    DictSnapPath: string;
    WriteDictSnapPath: string;
    // --exprcache=<folder> / --exprcache-gen=<n>: the expression value cache
    // (see ExprDependency). The folder is the side cache resolved by the IDE for
    // the REAL area -- this process cannot work it out, because it is keyed on a
    // hash of the area path and our area is a per-slot staged copy, and because
    // the marker that switches the whole feature on lives in the real LEAP Areas
    // folder, which we also cannot see. Empty = off, which is what an IDE with
    // no marker sends.
    ExprCacheFolder: string;
    ExprCacheGen: UInt64;
    ScenIDs, RegIDs, RequestedIDs: TArray<Integer>;
    FirstRegOverride: Integer;
    RunMode: TLEAPCalcRunMode;
    // --test-crash: raise a deliberate exception mid-cell. Developer/gate
    // only; see the use site in ExecutePersistentCalcCell.
    TestCrash: Boolean;
    EmitDiagnostics: Boolean;   // --emit-diagnostics=1: capture+stream calc diags (off by default)
    // --pack-dict / --pack-area: rebuild NexusDB string-index keys for THIS
    // machine's Windows NLS version before opening the tables. Needed the
    // first time a dictionary/area lands on a machine whose sort tables
    // differ from the ones the keys were built under (e.g. a Server 2022
    // cloud worker vs this Win11 dev box -- $2F08/12040 on open otherwise).
    // Idempotent (packs only stale tables); off by default and byte-
    // identical to omitting when nothing needs packing.
    PackDict: Boolean;
    PackArea: Boolean;
    // --insuf-cap=N: the IDE's Settings "insufficient capacity" choice
    // (InsufCapLEAPError=0 / InsufCapLEAPWarning=1 / InsufCapSolverError=2,
    // LEAP2000.INC:3040-3042). MUST be forwarded by the leader: the IDE reads
    // it from HKCU and it changes calc OUTCOME, not just messaging -- see
    // ApplyInitDictionaryGlDefaults.
    InsufCapHandling: Integer;
    CalcTimeoutMins: Double;
    // Solver licence status, mirroring gl.FastCheckGurobiLicense /
    // gl.FastCheckMOSEKLicense. -1 = not supplied, probe Julia locally.
    //
    // MUST be forwarded by the leader, for the same reason as --insuf-cap: it
    // changes calc OUTCOME. The IDE sets those flags in UpdateNEMOStatus, which
    // the worker does not call, so they defaulted to False -- and GetSolverInfo
    // then reports Gurobi/MOSEK as NOT INSTALLED (LEAPUtil.pas, lpsGUROBI /
    // lpsMOSEK), so a worker silently picked HiGHS for scenarios the IDE solves
    // with Gurobi. Different solver, potentially different optimum on a
    // degenerate LP: parallel and serial can disagree on optimized scenarios.
    GurobiLicensed, MosekLicensed: Integer;
  end;

  { Runtime state set during host phases. }
  TLEAPCalcSession = record
    CSEBranchID, CSEID: Integer;
    AllZap: Boolean;
    TotalSw: TStopwatch;
    TotalCalcMs: Int64;
    // Which cell this worker is inside, for a crash report to name. Kept
    // current by the two calc loops; -1 outside a cell (startup, shutdown,
    // the pre-scenario validation pass). A worker is single-threaded, so one
    // pair of fields is the whole story.
    CtxScenarioID, CtxRegionID: Integer;
    // Crash reports written by this process so far -- both the file-name
    // sequence and the cap that stops a defect in a per-year loop filling the
    // work path.
    CrashSeq: Integer;
  end;

var
  GConfig: TLEAPCalcConfig;
  GSession: TLEAPCalcSession;
  // Tick at the earliest point this unit runs, so every LogErr line can say how
  // far into the worker's life it happened. Set in the initialization section
  // rather than here, because a var initialiser cannot call GetTickCount.
  GStartTick: cardinal = 0;

// --- pre-unwind exception context (see InstallCrashContextCapture) ----------
var
  GCalcThreadId: DWORD = 0;          // the thread that runs the calculation
  GLastExceptContext: TContext;      // its context at the moment of the raise
  GLastExceptAddr: Pointer = nil;
  GLastExceptContextValid: Boolean = False;
  // How often the handler fires on a clean run -- decides whether it can
  // afford to walk the stack rather than just copy the context. Measured
  // 2026-08-12 on Freedonia, all scenarios: ZERO. A headless calculation
  // raises nothing in normal operation, so the walk below is free until
  // something actually goes wrong. Worth re-checking on a big model.
  GFirstChanceCount: Int64 = 0;
  // The raise-time call stack, walked while the stack is still standing.
  GLastExceptStack: string = '';
  GInVectoredHandler: Boolean = False;

function AddVectoredExceptionHandler(First: ULONG; Handler: Pointer): Pointer; stdcall;
  external 'kernel32.dll' name 'AddVectoredExceptionHandler';

// Copy the thread context at FIRST CHANCE -- before Windows unwinds the stack.
//
// This exists because everything else we tried gives a one-frame stack. By the
// time an `except` block runs, the frames between the raise and the handler
// have been unwound and no madExcept call can recover them (measured four ways
// on 2026-08-12, including raising three calls deep). A vectored handler runs
// during the search phase, with the whole stack still standing, so the context
// captured here is the one that produces a real call stack when handed to
// CreateBugReport later.
//
// Deliberately does almost nothing: one struct copy, no walking, no report
// building, no allocation, no try..except (which would re-enter this handler).
// It fires on EVERY first-chance exception in the process, including the many
// that are raised and caught in normal operation, so anything expensive here
// would be paid thousands of times per calculation.
//
// Always returns EXCEPTION_CONTINUE_SEARCH: this observes, it never handles.
// CGH 2026-08-12
function LEAPCalcVectoredHandler(ExceptionInfo: PExceptionPointers): LONG; stdcall;
const
  cContinueSearch = LONG(0);   // EXCEPTION_CONTINUE_SEARCH
begin
  Result := cContinueSearch;
  // Only the calculation thread. NexusDB and the RTL run threads of their own,
  // and letting them overwrite the captured context would mean reporting the
  // wrong stack -- worse than reporting none.
  if GetCurrentThreadId <> GCalcThreadId then Exit;
  if (ExceptionInfo = nil) or (ExceptionInfo^.ContextRecord = nil)
     or (ExceptionInfo^.ExceptionRecord = nil) then Exit;
  // Cast: the RTL declares ContextRecord as an untyped pointer.
  GLastExceptContext := PContext(ExceptionInfo^.ContextRecord)^;
  GLastExceptAddr := ExceptionInfo^.ExceptionRecord^.ExceptionAddress;
  GLastExceptContextValid := True;
  Inc(GFirstChanceCount);

  // WALK THE STACK HERE, live, on this thread, while it is still standing.
  //
  // This is the one moment the full chain exists. madExcept will not walk from
  // a supplied CONTEXT on Win64 -- tried, and it reports only the frame the
  // context's Rip lands in, which for a Delphi raise is KERNELBASE!
  // RaiseException. But a LIVE walk of the current thread works, and here the
  // current thread IS the crashing thread and nothing has unwound yet.
  //
  // Re-entrancy guard: the walk goes through madExcept, and if anything in
  // there raised, this handler would be called again from inside itself.
  if GInVectoredHandler then Exit;
  GInVectoredHandler := True;
  try
    {$IFNDEF LEAPOPENSOURCE}GLastExceptStack := GetThreadStackTrace(0, True {hideUglyItems});{$ENDIF}
  finally
    GInVectoredHandler := False;
  end;
end;

procedure InstallCrashContextCapture;
begin
  GCalcThreadId := GetCurrentThreadId;
  // First=1: run before any other vectored handler, so the context is captured
  // before anything else can interfere with it.
  AddVectoredExceptionHandler(1, @LEAPCalcVectoredHandler);
end;

procedure LogErr(const S: string);
// Milliseconds since this worker started, on every line.
//
// The sequence of milestones below -- NexusDB session, area tables open,
// pre-IADS init, OpenAreaForCalc -- was already a decent map of startup. What
// it could not answer was WHERE a slow start spends its time, because nothing
// was timed: eight workers of nine reporting READY in 1.4 s while the ninth
// took over a minute looked the same in the log as eight fast ones. An elapsed
// stamp turns every existing milestone into a measurement, at the cost of one
// subtraction per line. GStartTick is captured in the initialization section,
// so the first line already carries how long the process took to reach it.
// CGH 2026-08-15
begin
  try
    WriteLn(ErrOutput, Format('[LEAPCalc +%dms] ', [GetTickCount - GStartTick]), S);
    Flush(ErrOutput);
  except
  end;
end;

// EmitStructuredErrorIfELEAPError lives below, after WritePersistentLine
// which it depends on; forward-declared here so it can be reached from
// the error-logging helpers above its definition.
//
// Returns True when it actually wrote a STRERR line. That line is TERMINAL --
// it ends the cell as far as the leader is concerned -- so a caller that also
// writes an ERROR line must skip it when this returned True. See the protocol
// invariant at GCalcCellDepth and LogPersistentCalcFailure.
function EmitStructuredErrorIfELEAPError(E: Exception; const CellSID: Integer): Boolean; forward;

// Same reason: WriteCrashReportForException emits an advisory stdout line, so
// it must sit below WritePersistentLine, but LogErrWithStack calls it.
procedure WriteCrashReportForException(const Where: string; E: Exception;
  const Stack: string; Fatal: Boolean); forward;

// Log a caught exception: class + message (+ ELEAPError.Headline).
// Fatal=True means the worker process is about to die of this, which the
// crash report records -- the IDE cannot tell the two apart from the outside.
procedure LogErrWithStack(const Where: string; E: Exception;
  Fatal: Boolean = False);
var
  MsgText, Stack: string;
begin
  // ELEAPError carries its text in Headline, not Exception.Message;
  // without this, RaiseLPError failures log as empty "ELEAPError " lines.
  MsgText := E.Message;
  if E is ELEAPError then
    begin
      if Trim(ELEAPError(E).Headline) <> '' then
        MsgText := ELEAPError(E).Headline;
      if (Trim(E.Message) <> '') and (Trim(E.Message) <> Trim(MsgText)) then
        MsgText := MsgText + ' | ' + E.Message;
    end;
  // "warned" is the right word for the caught-and-continued cases this
  // routine was written for, and the wrong one for a failure the worker does
  // not survive. Say which happened.
  if Fatal then
    LogErr(Format('  %s FATAL: %s %s', [Where, E.ClassName, MsgText]))
  else
    LogErr(Format('  %s warned: %s %s', [Where, E.ClassName, MsgText]));
  // AND THE STACK, which this routine has promised in its name since it was
  // written and never delivered -- the header said so: "No stack-trace provider
  // is wired; add one on demand." madExcept is that provider, and E.StackTrace
  // now returns the RAISE-time stack because madExcept patched
  // SysUtils.Exception.GetStackTrace at startup.
  //
  // Empty when the binary was built without the madExceptPatch step, which is a
  // build-discipline failure rather than a runtime one; say which it is, so a
  // missing stack is never mistaken for a crash that had none.
  // CGH 2026-08-11
  // ASK madExcept DIRECTLY, not through Delphi's Exception.StackTrace.
  //
  // The RTL property returned an empty string here even with madExcept linked,
  // its settings resource injected (the patch tool reports "Binary patched") and
  // madExcept first in the uses clause. Whatever hooks Exception.StackTrace is
  // not in force in this program. GetCrashStackTrace is madExcept's own call and
  // does not depend on that hook -- it reads the crashing thread's stack
  // directly.
  //
  // E.StackTrace is kept as a fallback purely so this still says something on a
  // build where madExcept is absent. CGH 2026-08-11
  //
  // EXPECT ONE FRAME HERE, and understand why before trying to fix it.
  //
  // What comes back is the raise site -- module, unit, line, routine -- and
  // nothing above it. That is not a madExcept limitation and not a settings
  // problem. Measured 2026-08-11:
  //   * hideUglyItems on/off, dumbTrace on, and a genuine AV (nil write)
  //     instead of a raise: all give the same single frame.
  //   * GetThreadStackTrace(0) from this same spot gives a proper four-frame
  //     walk (LogErrWithStack <- the cell loop <- RunLEAPCalc <- initialization),
  //     so the WALKER IS FINE.
  //   * CreateBugReport(etNormal, E, ExceptAddr, ...) produces the full
  //     madExcept envelope -- header, every thread, 20 KB -- and its main
  //     thread section is still this one frame.
  //   * Raising three calls deep (TestCrashOutermost -> Middle -> Innermost)
  //     still reports ONLY Innermost. That is the test that could have
  //     refuted this, and did not: the callers really are gone.
  //
  // The cause is Win64 SEH: by the time an `except` block runs, the frames
  // between the raise point and the handler have already been unwound. They
  // are gone. Catching at cell level therefore costs the entire path into the
  // failure, no matter which madExcept call is used to look for it.
  //
  // Getting the deep stack means capturing BEFORE the unwind -- either by
  // letting the exception go unhandled so madExcept's own handler sees it
  // (which is how the IDE's Help > TestError report gets its full chain), or
  // by getting madExcept's raise-time hook working here so E.StackTrace is
  // populated (it patches SysUtils.Exception.RaisingException -- madExcept.pas
  // ~20387 -- and that patch is evidently not taking effect in this binary).
  // CGH 2026-08-11
  Stack := '';
  try
    {$IFNDEF LEAPOPENSOURCE}Stack := GetCrashStackTrace(True {hideUglyItems});{$ENDIF}
  except
    Stack := '';
  end;
  if Trim(Stack) = '' then
    try
      Stack := E.StackTrace;
    except
      Stack := '';
    end;
  if Trim(Stack) <> '' then
    LogErr('  stack:' + sLineBreak + Stack)
  else
    LogErr('  stack: none available');
  // The stack is only useful to whoever can act on it, and that is not this
  // process -- a worker has no user. Hand the whole thing to the IDE through
  // the shared work path. Every worker failure funnels through this routine,
  // so this is the one place that has to write a report. CGH 2026-08-11
  WriteCrashReportForException(Where, E, Stack, Fatal);
end;

// Write one stdout line deterministically over a redirected pipe. Pascal
// WriteLn can buffer indefinitely on a Windows pipe, so we use Win32
// WriteFile + FlushFileBuffers and the leader sees the line at once.
procedure WritePersistentLine(const S: string);
var
  H: THandle;
  AnsiLine: AnsiString;
  BytesWritten: DWORD;
begin
  H := GetStdHandle(STD_OUTPUT_HANDLE);
  if (H = 0) or (H = INVALID_HANDLE_VALUE) then Exit;
  AnsiLine := AnsiString(S) + #10;  // LF only; leader's ReadLn handles either
  if Length(AnsiLine) > 0 then
    WriteFile(H, AnsiLine[1], Length(AnsiLine), BytesWritten, nil);
  // Best-effort: FlushFileBuffers can fail with ERROR_INVALID_FUNCTION on
  // a pipe; safe to ignore -- the WriteFile above delivers immediately.
  try FlushFileBuffers(H); except end;
end;

const
  // A defect inside a per-year or per-branch loop can fail thousands of times
  // in one cell, and the leader retries a failed cell cMaxCalcTries times on
  // top of that. The first few reports say everything the later ones would;
  // the rest would only fill the work path the IDE then has to sweep.
  cMaxCrashReportsPerWorker = 20;

// Hand a failure to whoever can act on it. Writes
// <workpath>\crash_pid<PID>_<seq>.leapbug.txt and its .json sidecar, then
// tells the leader one line that they exist. Never raises and never blocks
// the failure path it is reporting on -- see CalcWorkerCrash.pas for why the
// report travels as a file rather than down this pipe. CGH 2026-08-11
procedure WriteCrashReportForException(const Where: string; E: Exception;
  const Stack: string; Fatal: Boolean);
var
  Rep: TWorkerCrashReport;
  TextFileName: string;
begin
  try
    // CLASSIFY FIRST. Two kinds of failure, and they must never be confused:
    //
    //   ELEAPError        a MODELLING error -- the user's model says something
    //                     impossible. It travels back as STRERR:, lands in
    //                     LEAP's diagnostics and click-to-error, and is not a
    //                     defect in LEAP. Filing it as a bug would be wrong.
    //   StopCalcException the user pressed Cancel. Not an error at all.
    //
    // Everything else is a defect: worth a crash report, worth showing the
    // user, worth submitting. CGH 2026-08-12
    if (E is ELEAPError) or (E is StopCalcException) then Exit;
    if GConfig.WorkPath = '' then Exit;
    if GSession.CrashSeq >= cMaxCrashReportsPerWorker then
      begin
        if GSession.CrashSeq = cMaxCrashReportsPerWorker then
          begin
            Inc(GSession.CrashSeq);   // log the ceiling once, not per failure
            LogErr(Format('  crash report: %d written, suppressing the rest from this worker',
              [cMaxCrashReportsPerWorker]));
          end;
        Exit;
      end;
    Inc(GSession.CrashSeq);

    Rep := Default(TWorkerCrashReport);
    Rep.Seq         := GSession.CrashSeq;
    Rep.ProcessID   := GetCurrentProcessId;
    Rep.WhenUTC     := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss"Z"',
                                      TTimeZone.Local.ToUniversalTime(Now));
    Rep.ExePath     := ParamStr(0);
    Rep.BuildStamp  := BuildStampHash;
    if GConfig.RunMode = rmPersistent then
      Rep.RunMode := 'persistent'
    else
      Rep.RunMode := 'one-shot';
    Rep.Fatal       := Fatal;
    Rep.ExceptClass := E.ClassName;
    Rep.MessageText := E.Message;
    if E is ELEAPError then
      Rep.Headline := ELEAPError(E).Headline;
    Rep.Where       := Where;
    Rep.ScenarioID  := GSession.CtxScenarioID;
    Rep.RegionID    := GSession.CtxRegionID;
    Rep.AreaPath    := GConfig.AreaPath;
    Rep.Stack       := Stack;

    // The full madExcept report, built from the context the vectored handler
    // captured BEFORE the stack unwound. That context is the whole reason this
    // produces a real call stack rather than just the raise site; without it,
    // CreateBugReport reports one frame however it is called.
    //
    // Everything else in the report -- machine, memory, version, command line,
    // callstack CRCs, every other thread -- madExcept fills in itself.
    if GLastExceptContextValid then
      try
        // Rsp/Rbp from the captured context, not zero: madExcept scans the
        // stack between those pointers, so with zeros it has no range to scan
        // and reports only the frame the context's Rip lands in -- which for a
        // Delphi raise is KERNELBASE!RaiseException, i.e. useless.
{$IFNDEF LEAPOPENSOURCE}
        Rep.ReportText := CreateBugReport(etNormal, E, GLastExceptAddr,
                                          GCalcThreadId,
                                          GLastExceptContext.Rsp,
                                          GLastExceptContext.Rbp,
                                          @GLastExceptContext, False);
{$ELSE}
        Rep.ReportText := ''; // no madExcept: the plain rendering below is used
{$ENDIF}
        // Splice the real, pre-unwind stack over madExcept's own (which was
        // built after the unwind and names only the raise site). Everything
        // else in the report -- machine, memory, version, command line,
        // callstack CRCs, every other thread -- stays exactly as madExcept
        // wrote it, so the file is still a report its own reader accepts.
        // Trim the report to the sections a LEAP crash report shows: general
        // and call stacks. The module list is pages of detail no user can act
        // on. LEAPCalc.mes cannot do this -- see RemoveReportSections -- so it
        // is done here. Also keeps the report well under EXEWatch's 24 KB
        // stack limit.
        Rep.ReportText := RemoveReportSections(Rep.ReportText,
          ['cpu registers', 'stack dump', 'disassembling', 'hardware',
           'processes', 'error details', 'modules']);
        var DeepStack: string := TrimCaptureFrames(GLastExceptStack);
        if Trim(DeepStack) <> '' then
          begin
            Rep.ReportText := ReplaceMainThreadCallstack(Rep.ReportText, DeepStack);
            Rep.Stack := DeepStack;
          end;
        Rep.IsMadExceptReport := Trim(Rep.ReportText) <> '';
      except
        on E2: Exception do
          begin
            Rep.ReportText := '';
            Rep.IsMadExceptReport := False;
            LogErr(Format('  crash report: CreateBugReport failed (%s: %s) -- ' +
              'falling back to the plain rendering', [E2.ClassName, E2.Message]));
          end;
      end;

    if WriteWorkerCrashReport(GConfig.WorkPath, Rep, TextFileName) then
      begin
        LogErr('  crash report: ' + TextFileName);
        // Advisory only. The leader logs it; the IDE reads the files
        // themselves from the work path at the end of dispatch.
        WritePersistentLine(cMsgCrashReport + TextFileName);
      end
    else
      // Say so rather than lose the failure silently: the stack is already in
      // this log, but nothing would have reached the IDE.
      LogErr('  crash report: could not be written to ' + GConfig.WorkPath);
  except
    on E2: Exception do
      try
        LogErr(Format('  crash report: FAILED %s: %s', [E2.ClassName, E2.Message]));
      except
      end;
  end;
end;

// --test-crash raises from three frames down, deliberately. Raising at the
// same spot that catches proves nothing about the crash report: there is
// nothing between the raise and the handler, so a one-frame stack is the
// correct answer and tells you nothing about whether deeper frames survive.
// A real defect is always several frames inside the engine. CGH 2026-08-12
procedure TestCrashInnermost;
begin
  raise EAccessViolation.Create('Deliberate test crash from LEAPCalc --test-crash');
end;

procedure TestCrashMiddle;
begin
  TestCrashInnermost;
end;

procedure TestCrashOutermost;
begin
  TestCrashMiddle;
end;

// --- headless calc-diagnostics capture (opt-in via --emit-diagnostics) ------
// When enabled, InstallCalcInterfaces wires WorkerDiagSink into the engine
// (CalcDiagnostics) so each deduped diagnostic the IDE would add to its table
// is instead (a) streamed as a DIAG: stdout line and (b) accumulated for a
// per-unit Diag*.json. When disabled (default) the sink is never wired, so
// AddDiagNosticMessage remains a no-op exactly as before.
var
  GDiagRecords: TList<TCalcDiagRecord>;

procedure WorkerDiagSink(const Rec: TCalcDiagRecord);
var
  Msg: string;
begin
  if GDiagRecords <> nil then
    GDiagRecords.Add(Rec);
  // One line per diagnostic. Message is last so internal ':' is harmless;
  // flatten CR/LF so it stays a single protocol line.
  Msg := StringReplace(Rec.Message, #13, ' ', [rfReplaceAll]);
  Msg := StringReplace(Msg, #10, ' ', [rfReplaceAll]);
  WritePersistentLine(Format('DIAG:%d:%d:%d:%d:%d:%d:%s',
    [Rec.MsgType, Rec.BranchID, Rec.ScenarioID, Rec.RegionID, Rec.YearID, Rec.Order, Msg]));
end;

// Reset diag state at the start of a calc unit (mirrors the IDE clearing its
// diagnostic table + DiagOrder:=1 per CalculateLEAP). No-op unless enabled.
procedure BeginDiagUnit;
begin
  if not GConfig.EmitDiagnostics then Exit;
  ResetCalcDiagnostics;
  if GDiagRecords <> nil then GDiagRecords.Clear;
  gl.DiagOrder := 1;
end;

// Serialize the current unit's accumulated diagnostics to APath (JSON array).
procedure FlushDiagJson(const APath: string);
var
  Arr: TJSONArray;
  Obj: TJSONObject;
  Rec: TCalcDiagRecord;
begin
  if not GConfig.EmitDiagnostics then Exit;
  if GDiagRecords = nil then Exit;
  Arr := TJSONArray.Create;
  try
    for Rec in GDiagRecords do
    begin
      Obj := TJSONObject.Create;
      Obj.AddPair('order', TJSONNumber.Create(Rec.Order));
      Obj.AddPair('severity', TJSONNumber.Create(Rec.MsgType));   // 0=warning 1=error 2=info
      Obj.AddPair('branch', TJSONNumber.Create(Rec.BranchID));
      Obj.AddPair('scenario', TJSONNumber.Create(Rec.ScenarioID));
      Obj.AddPair('region', TJSONNumber.Create(Rec.RegionID));
      Obj.AddPair('year', TJSONNumber.Create(Rec.YearID));
      Obj.AddPair('message', Rec.Message);
      Arr.AddElement(Obj);
    end;
    try
      TFile.WriteAllText(APath, Arr.ToString, TEncoding.UTF8);
    except
      on E: Exception do LogErr('FlushDiagJson failed: ' + E.Message);
    end;
  finally
    Arr.Free;
  end;
end;

// Emit a STRERR: line iff E is an ELEAPError, carrying the full error
// record across the leader-worker pipe so the leader can re-raise it on
// the IDE thread (native HandleLPException -> click-to-error). No-ops for
// non-ELEAPError; best-effort -- a failed write never masks the raise.
function EmitStructuredErrorIfELEAPError(E: Exception; const CellSID: Integer): Boolean;
var
  Rec: TLEAPErrorRecord;
begin
  Result := False;
  if not (E is ELEAPError) then
    begin
      // Not a LEAP-raised error, so the leader gets no structured Headline and
      // falls back to the plain "[Where] Message" protocol line -- which for
      // some exception classes (e.g. EAbort) IS the blank message, and shows
      // the user a bare "[SomeProcedure]" with nothing else. Logged here so
      // that failure mode is diagnosable instead of silent, as it was for
      // scenario "CO2 $50" (2026-08-28): the fallback then had no record of
      // what the real exception class even was.
      LogErr(Format('  EmitStructuredErrorIfELEAPError: %s is not ELEAPError, no structured error sent', [E.ClassName]));
      Exit;
    end;
  try
    Rec := Default(TLEAPErrorRecord);
    Rec.Valid              := True;
    Rec.ClassName          := E.ClassName;
    Rec.MessageText        := E.Message;
    Rec.Headline           := ELEAPError(E).Headline;
    Rec.ExtraFileName      := ELEAPError(E).ExtraFileName;
    Rec.BranchID           := ELEAPError(E).BranchID;
    Rec.VariableID         := ELEAPError(E).VariableID;
    Rec.RegionID           := ELEAPError(E).RegionID;
    Rec.ScenarioID         := ELEAPError(E).ScenarioID;
    Rec.YearID             := ELEAPError(E).YearID;
    Rec.ErrorCode          := ELEAPError(E).ErrorCode;
    Rec.GotoSupportingScreen := ELEAPError(E).GotoSupportingScreen;
    Rec.ErrorPage          := ELEAPError(E).ErrorPage;
    Rec.ReportExpression   := ELEAPError(E).ReportExpression;
    Rec.ReportYearScenario := ELEAPError(E).ReportYearScenario;
    Rec.ShowDebugTxt       := ELEAPError(E).ShowDebugTxt;
    Rec.IsCircular         := ELEAPError(E).IsCircular;
    Rec.HandleSilently     := ELEAPError(E).HandleSilently;
    // The cell the leader dispatched, which the leader matches this line
    // against. Not the error's ScenarioID: an error in a Current Accounts year
    // names Current Accounts while the cell is a projection scenario, and
    // without this the leader could not place the line and the cell hung.
    Rec.CellScenarioID     := CellSID;
    WritePersistentLine(FormatStructuredErrorMsg(Rec));
    Result := True;   // TERMINAL line sent -- caller must not send another
  except
    // Swallow; the caller's ERROR: line is the fallback, and Result stays
    // False so the caller knows to send it. Logged (not silent) so a failure
    // here is diagnosable rather than invisible.
    on SE: Exception do
      LogErr('  EmitStructuredErrorIfELEAPError: failed to send structured error: ' + SE.ClassName + ': ' + SE.Message);
  end;
end;

// Read one stdin line (LF or CRLF) via Win32 ReadFile -- same pipe
// rationale as WritePersistentLine. Returns:
//   '' ,  AtEof=False : empty line (skip)
//   '' ,  AtEof=True  : pipe closed (leader exited / stdin EOF)
//   text, AtEof=False : a line, CR stripped if CRLF
function ReadPersistentLine(out AtEof: boolean): string;
var
  H: THandle;
  C: AnsiChar;
  BytesRead: DWORD;
  Buf: AnsiString;
  ReadOk: boolean;
begin
  Result := '';
  AtEof := False;
  Buf := '';
  H := GetStdHandle(STD_INPUT_HANDLE);
  if (H = 0) or (H = INVALID_HANDLE_VALUE) then
  begin
    AtEof := True;
    Exit;
  end;
  while True do
  begin
    BytesRead := 0;
    ReadOk := ReadFile(H, C, 1, BytesRead, nil);
    if (not ReadOk) or (BytesRead = 0) then
    begin
      // Pipe closed (ERROR_BROKEN_PIPE) or read failed -> EOF.
      AtEof := True;
      Result := string(Buf);
      Exit;
    end;
    if C = #10 then  // LF terminator
    begin
      // Strip a leading UTF-8 BOM (.NET Process.StandardInput.WriteLine
      // emits one on the first line). Done on the AnsiString side, before
      // the string() conversion -- afterwards the bytes lose encoding intent.
      if (Length(Buf) >= 3) and (Buf[1] = #$EF) and (Buf[2] = #$BB) and (Buf[3] = #$BF) then
        Delete(Buf, 1, 3);
      Result := string(Buf);
      // Strip trailing CR if sender used CRLF.
      if (Length(Result) > 0) and (Result[Length(Result)] = #13) then
        SetLength(Result, Length(Result) - 1);
      Exit;
    end;
    Buf := Buf + C;
  end;
end;

// Set IncludeInResults := True on the listed scenario + CSE root (needed
// for inheritance) and False on all others. Run at the top of every
// persistent CALC so OpenBinaryResults touches only this calc's bins,
// avoiding cross-scenario stub collisions in shared-WorkPath mode.
procedure FastTurnOnScenariosExclusively(const ListedID, CSEScenarioID: integer);
var
  S: integer;
  KeepID: integer;
begin
  for S := 0 to High(ScenarioArray) do
  begin
    KeepID := ScenarioArray[S].ID;
    if (KeepID = ListedID) or
       ((CSEScenarioID >= 0) and (KeepID = CSEScenarioID)) then
      ScenarioArray[S].IncludeInResults := True
    else if not IsCA(KeepID) then  // never disable CA
      ScenarioArray[S].IncludeInResults := False;
  end;
end;

// AssertCalcReady -- preflight contract that fires immediately when an
// IDE-vs-worker init drift is present, instead of crashing deep in
// CalcVar / WriteResult. Each invariant is a labeled fail-fast site: the
// first violation raises with its exact name, so stderr names the missing
// init step directly rather than surfacing as an opaque downstream AV.
procedure AssertCalcReady;
var
  S, ScenarioCount: Integer;
  Failed: TArray<string>;

  procedure Check(const Cond: Boolean; const Msg: string);
  begin
    if not Cond then
      begin
        SetLength(Failed, Length(Failed) + 1);
        Failed[High(Failed)] := Msg;
      end;
  end;

begin
  SetLength(Failed, 0);

  // === Object inits (created in IDE startup / OpenAreaForCalc) ===
  Check(SaveCursorStack <> nil,        'SaveCursorStack nil (worker SaveCursorStack init)');
  Check(NewMemStoreDictionary <> nil,  'NewMemStoreDictionary nil (OAFC)');
  Check(ResultDictionary <> nil,       'ResultDictionary nil (OAFC)');
  Check(CacheDictionary <> nil,        'CacheDictionary nil (OAFC)');
  Check(RegionHidesDictionary <> nil,  'RegionHidesDictionary nil (OAFC)');

  // === Path globals (gl.* string fields the calc engine reads) ===
  Check(gl.CurrentAreaPath <> '',      'gl.CurrentAreaPath empty (--area arg)');
  Check(gl.WorkPath <> '',             'gl.WorkPath empty (--workpath arg)');
  Check(gl.DictionaryPath <> '',       'gl.DictionaryPath empty (NEMO.SQLite lookup will fail)');
  Check(gl.RoamingSettingsPath <> '',  'gl.RoamingSettingsPath empty (JuliaPackages cache miss)');

  // === Array populations (init procs that must have run via OAFC + worker prelude) ===
  Check(Length(BranchArray) > 0,       'BranchArray empty (InitBranches did not run)');
  Check(Length(ScenarioArray) > 0,     'ScenarioArray empty (InitScenarios did not run)');
  Check(Length(UsedRegionArray) > 0,   'UsedRegionArray empty (InitRegions did not run)');
  Check(Length(VariableArray) > 0,     'VariableArray empty (InitVariables did not run)');
  Check(Length(FnList) > 0,            'FnList empty (InitFnList did not run)');

  // === Init flags ===
  Check(BranchesCached,                'BranchesCached false (CalcVar / GetResultX assert this)');

  // === Cross-field consistency invariants ===
  // If any scenario is optimized, FastNEMOInstalled must be true, else
  // SetSolver (ExpressionUnit) raises an empty-message ELEAPError mid-CalcVar.
  Check((not gl.AnyScenariosOptimized) or gl.FastNEMOInstalled,
    'AnyScenariosOptimized=true but FastNEMOInstalled=false -- _Yes/SetSolver will raise');

  // gl.NumCalcRegions must reflect the post-override UsedRegionArray.
  // GetDimList result-dim assembly reads NumCalcRegions; mismatch ->
  // bin layout drift on harness-driven multi-region batches.
  Check(gl.NumCalcRegions = Length(UsedRegionArray),
    Format('gl.NumCalcRegions=%d != Length(UsedRegionArray)=%d', [gl.NumCalcRegions, Length(UsedRegionArray)]));

  // gl.NumCalcScenarios must equal the count of (IncludeInResults and not CA) scenarios.
  ScenarioCount := 0;
  for S := 0 to High(ScenarioArray) do
    if ScenarioArray[S].IncludeInResults and (ScenarioArray[S].ID <> CurrentAccountsID) then
      Inc(ScenarioCount);
  Check(gl.NumCalcScenarios = ScenarioCount,
    Format('gl.NumCalcScenarios=%d != IncludeInResults-non-CA count=%d', [gl.NumCalcScenarios, ScenarioCount]));

  // FastJulia/NEMO consistency: if FastJulia, JuliaPackages must be populated
  // (otherwise HasJuliaPackage returns SolverPluginMissing for everything).
  Check((not gl.FastJuliaInstalled) or (Length(gl.JuliaPackages) > 0),
    'FastJuliaInstalled=true but JuliaPackages empty -- HasJuliaPackage will fail');

  if Length(Failed) = 0 then
    LogErr(Format('  AssertCalcReady OK: %d branches, %d scenarios, %d regions, %d variables, %d packages',
      [Length(BranchArray), Length(ScenarioArray), Length(UsedRegionArray),
       Length(VariableArray), Length(gl.JuliaPackages)]))
  else
    begin
      LogErr(Format('AssertCalcReady FAILED with %d violation(s):', [Length(Failed)]));
      for S := 0 to High(Failed) do
        LogErr('  X ' + Failed[S]);
      raise ELEAPError.Create(Format('Preflight contract violation (%d failures, see stderr)', [Length(Failed)]));
    end;
end;

// Pre-mark RegIsCalculated[r]=true for any non-empty
// Results-S<id>R<rid>.bin already in WorkPath. The harness pre-stages
// reference bins for cross-scenario reads (CSE inheritance); without
// this, OpenBinaryResults Rewrites them. Pattern: Results-S<id>R<rid>.bin
// with non-zero size. Zero-byte placeholders are skipped so the worker
// writes them fresh.
procedure PreMarkPrestagedBins(const WorkPath: string);
var
  WorkSearch, BinName, ScenIDStr, RegIDStr: string;
  BinFn: string;
  i, ScenID, RegID, SX, RX: Integer;
  Sz: Int64;
  Files: TArray<string>;
begin
  WorkSearch := WorkPath;
  if (Length(WorkSearch) > 0) and (WorkSearch[Length(WorkSearch)] <> '\') then
    WorkSearch := WorkSearch + '\';
  if not System.IOUtils.TDirectory.Exists(WorkSearch) then Exit;
  Files := System.IOUtils.TDirectory.GetFiles(WorkSearch, 'Results-S*R*.bin');
  for BinFn in Files do
    begin
      Sz := System.IOUtils.TFile.GetSize(BinFn);
      if Sz <= 0 then Continue;
      BinName := ExtractFileName(BinFn);
      ScenIDStr := '';
      RegIDStr := '';
      i := 10; // 'Results-S' is 9 chars; first digit at index 10 (1-based)
      while (i <= Length(BinName)) and CharInSet(BinName[i], ['0'..'9']) do
        begin ScenIDStr := ScenIDStr + BinName[i]; Inc(i); end;
      if (i <= Length(BinName)) and (BinName[i] = 'R') then
        begin
          Inc(i);
          while (i <= Length(BinName)) and CharInSet(BinName[i], ['0'..'9']) do
            begin RegIDStr := RegIDStr + BinName[i]; Inc(i); end;
        end;
      if not TryStrToInt(ScenIDStr, ScenID) then Continue;
      if not TryStrToInt(RegIDStr, RegID) then Continue;
      SX := GetScenario(ScenID).Index;
      RX := GetRegion(RegID).UsedIndex;
      if (SX < 0) or (SX > High(ScenarioArray)) then Continue;
      if (RX < 0) or (RX > High(ScenarioArray[SX].RegIsCalculated)) then Continue;
      ScenarioArray[SX].RegIsCalculated[RX] := True;
      try
        WriteLn(ErrOutput, Format('[LEAPCalc] prestaged: S%d R%d (%d bytes) marked RegIsCalculated',
          [ScenID, RegID, Sz]));
        Flush(ErrOutput);
      except
      end;
    end;
end;


// Load per-region input map grids for the currently-IncludeInResults region(s)
// of a grid-mapping area. LoadInputMapGrids only fills InputMapGrid rows for
// IncludeInResults regions, so this MUST run again after every SetActiveRegion
// swap -- a region swapped in later (not IIR at startup) would otherwise read an
// EMPTY grid and AllocateToMap would emit wrong geographic results (byte-DIFF vs
// the cold per-region lanes; observed on Three region map R2/R3). No-op for
// non-mapping areas. On any load failure the flag stays False -> AllocateToMap
// no-ops (energy-only), never an AV.
procedure LoadWorkerMapGridsForActiveRegion;
begin
  gl.MapWinGISInstalledOK := False;
  if gl.MapEmissions then
    try
      if datamodule1.LoadInputMapGrids('TIF') then  // 'TIF' = MapgridExtension (LEAP2000.INC)
        gl.MapWinGISInstalledOK := True;
      LogErr(Format('worker map-grid load: MapEmissions=1 loaded=%d', [Ord(gl.MapWinGISInstalledOK)]));
    except
      on E: Exception do
      begin
        gl.MapWinGISInstalledOK := False;
        LogErr('worker map-grid load FAILED (maps disabled for this calc, energy-only): ' + E.ClassName + ': ' + E.Message);
      end;
    end;
end;


// Swap the worker's active region filter to R at runtime (startup with
// --regions=<single>, or a persistent CALC requesting a different region).
// Rebuilds UsedRegionArray=[R], re-derives UsedIndex, resizes per-scenario
// arrays to 1, reopens the BinaryResult handles, and re-marks prestaged
// bins so OpenBinaryResults reads (not truncates) them. ~10-50 ms, no
// NexusDB reopen. Bounds per-worker peak to one region (~100 MB on Africa
// vs ~5.5 GB if all 55 regions were resident).
procedure SetActiveRegion(R: Integer);
var
  S, FoundIdx: Integer;
begin
  // Locate region in RegionArray.
  FoundIdx := -1;
  for S := 0 to High(RegionArray) do
    if RegionArray[S].ID = R then
    begin
      FoundIdx := S;
      Break;
    end;
  if FoundIdx < 0 then
    raise Exception.CreateFmt('SetActiveRegion: region ID %d not found in RegionArray', [R]);

  // Reset all regions to excluded; mark only R.
  for S := 0 to High(RegionArray) do
  begin
    RegionArray[S].IncludeInResults := False;
    RegionArray[S].UsedIndex := -1;
  end;
  RegionArray[FoundIdx].IncludeInResults := True;
  RegionArray[FoundIdx].UsedIndex := 0;

  SetLength(UsedRegionArray, 1);
  UsedRegionArray[0] := R;
  // FirstRegionID is intentionally NOT overridden here: it's an area-level
  // session-stable constant (IDE default 1) used for area-level expression
  // lookups (IPCCGWPs, ModuleOptimization, LoadShape-from-expression, ...).
  // A per-cell override would make those read the cell's region instead of
  // Template, causing quiet content drift (GWP multipliers, ScenarioEffects).
  // Set once at startup or via --first-region=N.
  gl.NumCalcRegions := 1;

  // Resize per-scenario per-region arrays. Existing RegIsCalculated
  // markers are dropped (they were for the old region) -- we re-establish
  // them via PreMarkPrestagedBins below by scanning the WorkPath for
  // existing Results-S*R<R>.bin files.
  for S := 0 to High(ScenarioArray) do
  begin
    SetLength(ScenarioArray[S].RegIsCalculated,    1);
    SetLength(ScenarioArray[S].RegLastChanged,     1);
    SetLength(ScenarioArray[S].RegLastCalculated,  1);
    ScenarioArray[S].RegIsCalculated[0]   := False;
    ScenarioArray[S].RegLastChanged[0]    := 0;
    ScenarioArray[S].RegLastCalculated[0] := 0;
  end;

  // Reopen BinaryResult handles for [scens, 1]: InitBinaryResults closes
  // any open BinFile before resizing -- safe mid-switch (R0 -> R5).
  InitBinaryResults;

  // Re-mark RegIsCalculated[0] := True for any non-empty bin already on
  // disk for this region. The IDE pre-calced CSE for every region, so
  // the CSE bin for R should exist in shared WorkPath; without this
  // mark, OpenBinaryResults would Rewrite (truncate) it.
  PreMarkPrestagedBins(gl.WorkPath);

  LogErr(Format('SetActiveRegion: R=%d (UsedIndex=0, UsedRegionArray=[%d]); FirstRegionID kept stable at %d',
                [R, R, FirstRegionID]));

  // Re-load this region's input map grids (no-op unless gl.MapEmissions).
  // InputMapGrid rows are populated only for IncludeInResults regions, so the
  // region we just swapped in had an empty grid until now -> without this,
  // AllocateToMap produces wrong map results for every non-warmup region.
  LoadWorkerMapGridsForActiveRegion;
end;

function GetArg(const Key: string): string;
var
  I: Integer;
  S, Prefix: string;
begin
  Result := '';
  Prefix := Key + '=';
  for I := 1 to ParamCount do
    begin
      S := ParamStr(I);
      if S.StartsWith(Prefix) then
        begin
          Result := S.Substring(Prefix.Length);
          Exit;
        end;
    end;
end;

// Returns true iff the bare key (e.g. --persistent) is present, with or
// without an =value suffix. Used for boolean flags.
function HasArg(const Key: string): boolean;
var
  I: Integer;
  S: string;
begin
  Result := False;
  for I := 1 to ParamCount do
    begin
      S := ParamStr(I);
      if SameText(S, Key) or S.StartsWith(Key + '=') then
        Exit(True);
    end;
end;

// Parse a CSV of integers (or 'ALL') from the commandline. Returns
// length=0 if the value is 'ALL' (caller expands later) or empty.
function ParseIntCsv(const Key, Value: string): TArray<Integer>;
var
  P: Integer;
  Part: string;
  N: Integer;
begin
  SetLength(Result, 0);
  if SameText(Value, 'ALL') or (Value = '') then Exit;
  P := 1;
  while P <= Length(Value) do
    begin
      Part := '';
      while (P <= Length(Value)) and (Value[P] <> ',') do
        begin Part := Part + Value[P]; Inc(P); end;
      if P <= Length(Value) then Inc(P); // skip comma
      Part := Trim(Part);
      if Part = '' then Continue;
      if not TryStrToInt(Part, N) then
        raise Exception.CreateFmt('bad %s=%s (expected int, ALL, or csv)',
          [Key, Part]);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := N;
    end;
end;

// --- progress (ICalcProgress -> stdout STATUS:) ---
type
  TWorkerProgressUI = class(TInterfacedObject, ICalcProgress)
  public
    procedure TestForStopBtn(ScenarioID, RegionID: Integer);
    procedure RefreshCalcDialog(const ExtraText: string;
      const BranchID, YearID, RegionID, ScenarioID: Integer;
      const IsOpCalc: boolean; ForceView: boolean);
    procedure SolverWaitTick;
    procedure RefreshParallelHeaderLine;
    procedure InitCalcDialogStrings;
    procedure UpdateMainStatus(const StatusText: string);
    procedure BeginSubProgress(const Caption, SubCaption: string; Total: integer);
    procedure UpdateSubProgress(Current: integer);
    procedure EndSubProgress;
  end;

var
  FStdinHandle: THandle = 0;
  FStdinBuf: AnsiString = '';
  GLastSid, GLastRid, GLastYear: integer;
  GLastSidInit: boolean = False;
  GLastStopPollTickMs: cardinal = 0;
  // Progress heartbeat is a per-year STATUS:Progress write on the stdout pipe.
  // For a slow-draining consumer (a non-compiled leader) a pool of workers can
  // block on the pipe write mid-MainCalculation. Gate it so we can confirm/avoid
  // that without touching result bytes (progress NEVER affects bins).
  GProgressEnvChecked: boolean = False;
  GProgressEnabled: boolean = True;
  GLastProgressMs: cardinal = 0;

function _GetStdin: THandle;
begin
  if FStdinHandle = 0 then
    FStdinHandle := GetStdHandle(STD_INPUT_HANDLE);
  Result := FStdinHandle;
end;

function PollStopRequested: boolean;
var
  H: THandle;
  TotalAvail: DWORD;
  Buf: array[0..511] of AnsiChar;
  BytesRead: DWORD;
  Eol: Integer;
  Line: AnsiString;
begin
  Result := False;
  H := _GetStdin;
  if (H = 0) or (H = INVALID_HANDLE_VALUE) then Exit;
  TotalAvail := 0;
  if not PeekNamedPipe(H, nil, 0, nil, @TotalAvail, nil) then Exit;
  if TotalAvail = 0 then
  begin
    if Pos(#10, string(FStdinBuf)) = 0 then Exit;
  end
  else
  begin
    if TotalAvail > SizeOf(Buf) then TotalAvail := SizeOf(Buf);
    if not ReadFile(H, Buf[0], TotalAvail, BytesRead, nil) then Exit;
    if BytesRead = 0 then Exit;
    SetString(Line, PAnsiChar(@Buf[0]), BytesRead);
    FStdinBuf := FStdinBuf + Line;
  end;
  while True do
  begin
    Eol := Pos(#10, string(FStdinBuf));
    if Eol = 0 then Break;
    Line := Copy(FStdinBuf, 1, Eol - 1);
    Delete(FStdinBuf, 1, Eol);
    if (Line <> '') and (Line[Length(Line)] = #13) then
      SetLength(Line, Length(Line) - 1);
    if SameText(string(Line), cMsgStopRequested) then
      Result := True;
  end;
end;

function _ProgressShouldEmit(Sid, Rid, Year: integer): boolean;
const
  cProgressMinIntervalMs = 200;   // <= ~5 heartbeats/sec within a cell
var
  NowMs: cardinal;
begin
  if not GProgressEnvChecked then
  begin
    GProgressEnvChecked := True;
    // LEAPCalc_NOPROGRESS=1 fully silences progress (for consumers that ignore
    // it, e.g. the bench) -- zero stdout-pipe traffic.
    GProgressEnabled := (GetEnvironmentVariable('LEAPCalc_NOPROGRESS') <> '1');
  end;
  if not GProgressEnabled then Exit(False);
  NowMs := GetTickCount;
  // Always emit on a (scenario,region) cell change so a UI shows the transition
  // immediately, and reset the throttle window.
  if (not GLastSidInit) or (Sid <> GLastSid) or (Rid <> GLastRid) then
  begin
    GLastSid := Sid; GLastRid := Rid; GLastYear := Year;
    GLastSidInit := True;
    GLastProgressMs := NowMs;
    Exit(True);
  end;
  // Within a cell, throttle the per-year heartbeat to a fixed wall-clock rate.
  // The old per-year emit floods the stdout pipe; a slow-draining leader then
  // blocks the worker's WriteFile mid-MainCalculation -- THE warm-pool
  // serialization (Freedonia warm-parallel 6s -> 1.4s once throttled, and it
  // scales worse with longer calcs like Africa). Progress is a heartbeat only;
  // throttling never changes result bytes (byte-MATCH stays 8/8).
  if (NowMs - GLastProgressMs) >= cProgressMinIntervalMs then
  begin
    GLastYear := Year;
    GLastProgressMs := NowMs;
    Result := True;
  end
  else
    Result := False;
end;

procedure TWorkerProgressUI.TestForStopBtn(ScenarioID, RegionID: Integer);
var
  Now: cardinal;
begin
  Now := GetTickCount;
  if (Now - GLastStopPollTickMs) < 100 then Exit;
  GLastStopPollTickMs := Now;
  if PollStopRequested then
    raise StopCalcException.Create('Calculation cancelled by user.');
end;

procedure TWorkerProgressUI.RefreshCalcDialog(const ExtraText: string;
  const BranchID, YearID, RegionID, ScenarioID: Integer;
  const IsOpCalc: boolean; ForceView: boolean);
var
  Rec: TCellProgressRecord;
begin
  if not _ProgressShouldEmit(ScenarioID, RegionID, YearID) then Exit;
  Rec := Default(TCellProgressRecord);
  Rec.Valid := True;
  Rec.ScenarioID := ScenarioID;
  Rec.RegionID := RegionID;
  Rec.BranchID := BranchID;
  Rec.YearID := YearID;
  Rec.Percent := 0;
  Rec.IsOpCalc := IsOpCalc;
  Rec.ExtraText := ExtraText;
  WritePersistentLine(FormatProgressMsg(Rec));
end;

procedure TWorkerProgressUI.SolverWaitTick;
begin
  // Nothing to pump. The Optimization Monitor lives in the IDE, which tails the
  // shared work path while this worker solves -- see ICalcProgress.SolverWaitTick.
end;

procedure TWorkerProgressUI.RefreshParallelHeaderLine;
begin
  // headless worker has no dialog -- no-op
end;

procedure TWorkerProgressUI.InitCalcDialogStrings;
begin
end;

procedure TWorkerProgressUI.UpdateMainStatus(const StatusText: string);
begin
  WritePersistentLine(FormatMainStatusMsg(-1, StatusText));
end;

procedure TWorkerProgressUI.BeginSubProgress(const Caption, SubCaption: string; Total: integer);
begin
end;

procedure TWorkerProgressUI.UpdateSubProgress(Current: integer);
begin
end;

procedure TWorkerProgressUI.EndSubProgress;
begin
end;


// --- dump-tool helpers ---
type
  TTextDumpWriter = reference to procedure(var F: TextFile; out RowCount: Integer);

procedure WriteTextDump(const ArgKey, LogLabel: string; const Writer: TTextDumpWriter);
var
  Path: string;
  F: TextFile;
  Rows: Integer;
begin
  Path := GetArg(ArgKey);
  if Path = '' then Exit;
  try
    AssignFile(F, Path);
    Rewrite(F);
    try
      Writer(F, Rows);
    finally
      CloseFile(F);
    end;
    LogErr(Format('--%s: wrote %d rows to %s', [LogLabel, Rows, Path]));
  except
    on E: Exception do
    begin
      LogErr(Format('--%s failed: %s %s', [LogLabel, E.ClassName, E.Message]));
      Winapi.Windows.ExitProcess(1);
    end;
  end;
end;

procedure RunCalcIndicatorsFor(const ScenIDs: TArray<Integer>);
var
  I, SID: Integer;
begin
  if not gl.IncIndicators then Exit;
  LogErr('CalcIndicators (gl.IncIndicators=true)');
  for I := 0 to High(ScenIDs) do
  begin
    SID := ScenIDs[I];
    try
      CalcIndicators(SID);
    except
      on E: Exception do
        LogErrWithStack(Format('CalcIndicators S=%d FAILED', [SID]), E);
    end;
  end;
end;

procedure MarkWarmupBinsForPersistent;
var
  I, SIdx, R: Integer;
begin
  if GConfig.RunMode <> rmPersistent then Exit;
  // HOST-PARITY.md#warmup bins
  for I := 0 to High(GConfig.ScenIDs) do
  begin
    SIdx := GetScenario(GConfig.ScenIDs[I]).Index;
    if (SIdx >= 0) and (SIdx <= High(ScenarioArray)) then
      for R := 0 to High(ScenarioArray[SIdx].RegIsCalculated) do
        ScenarioArray[SIdx].RegIsCalculated[R] := True;
  end;
end;

// --- ParseAndValidateConfig: CLI -> GConfig ---
procedure ParseAndValidateConfig;
begin
  GConfig.AreaPath     := GetArg('--area');
  GConfig.DicPath      := GetArg('--dicpath');
  GConfig.WorkPath     := GetArg('--workpath');
  GConfig.ScenStr      := GetArg('--scenario');
  GConfig.RegStr       := GetArg('--regions');       // '' / ALL / csv
  GConfig.FirstRegStr  := GetArg('--first-region');  // optional explicit override
  GConfig.DictSnapPath := GetArg('--dictsnap');      // optional, see CalcDictSnapshot
  // --write-dictsnap=<path>: persist the in-memory ResultDictionary at
  // shutdown so later workers can spawn with --dictsnap=<that path> and
  // share an identical BVEE keyset (deterministic pools). No-op if empty.
  GConfig.WriteDictSnapPath := GetArg('--write-dictsnap');
  // Expression value cache. Both are supplied by the IDE or neither; an
  // unparseable generation means "do not use the cache", because a cell stamped
  // with the wrong token would be rejected on import anyway and a value served
  // against the wrong map is the one failure this feature must never have.
  GConfig.ExprCacheFolder := GetArg('--exprcache');
  if not TryStrToUInt64(GetArg('--exprcache-gen'), GConfig.ExprCacheGen) then
    begin
      GConfig.ExprCacheGen := 0;
      GConfig.ExprCacheFolder := '';
    end;
  // --emit-diagnostics=1: capture calc warnings/info and stream them as DIAG:
  // stdout lines + write <workpath>\Diag*.json. OFF by default so the bench/
  // gate and production paths stay byte- and protocol-identical (sink unwired).
  GConfig.EmitDiagnostics := GetArg('--emit-diagnostics') = '1';
  GConfig.TestCrash := HasArg('--test-crash');
  // --pack-dict / --pack-area: NLS index-key repair before table open.
  // See TLEAPCalcConfig and WireNexusSession.
  GConfig.PackDict := HasArg('--pack-dict');
  GConfig.PackArea := HasArg('--pack-area');
  // --insuf-cap=N: mirror the IDE's gl.InsufCapHandling. Absent => 0
  // (InsufCapLEAPError), which is also the IDE's registry-absent fallback at
  // DictionaryModule.pas:9466-9469, so an un-forwarded spawn behaves as before.
  if not TryStrToInt(GetArg('--insuf-cap'), GConfig.InsufCapHandling) then
    GConfig.InsufCapHandling := InsufCapLEAPError;
  if not (GConfig.InsufCapHandling in [InsufCapLEAPError, InsufCapLEAPWarning, InsufCapSolverError]) then
    raise Exception.CreateFmt('bad --insuf-cap=%d (expected 0, 1 or 2)', [GConfig.InsufCapHandling]);
  // --calc-timeout-mins=N: mirror the IDE's Settings: Optimization solver time
  // limit. Absent, or unparseable, means 60 -- NOT 0, because 0 is meaningful
  // here (no limit) and an un-forwarded spawn must not silently become
  // unlimited. Fractions are allowed, so this is parsed as a float with
  // invariant settings -- a comma decimal separator on the IDE side would
  // otherwise arrive as something the worker cannot read.
  if not TryStrToFloat(GetArg('--calc-timeout-mins'), GConfig.CalcTimeoutMins,
                       TFormatSettings.Invariant) then
    GConfig.CalcTimeoutMins := 60;
  if (GConfig.CalcTimeoutMins < 0) or (GConfig.CalcTimeoutMins > 4320) then
    GConfig.CalcTimeoutMins := 60;
  // --gurobi-lic / --mosek-lic: mirror the IDE's already-probed licence status.
  // Absent (-1) means "probe locally" -- correct for a hand run, but the pool
  // forwards them so N workers don't each spawn Julia just to re-derive an
  // answer the IDE already has.
  if not TryStrToInt(GetArg('--gurobi-lic'), GConfig.GurobiLicensed) then
    GConfig.GurobiLicensed := -1;
  if not TryStrToInt(GetArg('--mosek-lic'), GConfig.MosekLicensed) then
    GConfig.MosekLicensed := -1;
  GConfig.FirstRegOverride := -1;
  if (GConfig.FirstRegStr <> '') and (not TryStrToInt(GConfig.FirstRegStr, GConfig.FirstRegOverride)) then
    raise Exception.CreateFmt('bad --first-region=%s (expected int)', [GConfig.FirstRegStr]);

  // --area is the one irreducible input (it names WHICH model to calc and can't
  // be guessed), so it stays required. The other three get sensible defaults so
  // a manual run can be as short as `LEAPCalc.exe --area="...\Freedonia"`.
  // Defaults fire ONLY when the arg is omitted; every gate/bench/production
  // caller passes all four explicitly, so their behaviour is byte-unchanged.
  if GConfig.AreaPath = '' then
    raise Exception.Create('missing --area (the area folder to calc, e.g. ' +
      '--area="C:\LEAP Areas\Freedonia"). Run --help for usage.');

  // --dicpath default: the conventional shared dictionary the IDE/bench export
  // to %TEMP%\_LEAPDictionaryNX0 (see _scripts\paths.ps1). The dictionary is
  // area-independent, so this is the right copy for any manual run; the
  // DirectoryExists check below gives a clear error if it isn't there yet.
  if GConfig.DicPath = '' then
  begin
    GConfig.DicPath := TPath.Combine(TPath.GetTempPath, '_LEAPDictionaryNX0');
    LogErr('--dicpath omitted; defaulting to ' + GConfig.DicPath);
  end;

  // --scenario default: ALL (every IncludeInResults scenario, CSE first) -- the
  // useful default for "just calc this whole area". Set BEFORE ParseIntCsv below.
  if GConfig.ScenStr = '' then
  begin
    GConfig.ScenStr := 'ALL';
    LogErr('--scenario omitted; defaulting to ALL');
  end;

  // --workpath default: a telling, unique temp dir so a manual run never has to
  // invent a scratch path, and its bins are easy to find afterwards. Built from
  // the area's folder name + a timestamp; created by ForceDirectories below.
  if GConfig.WorkPath = '' then
  begin
    GConfig.WorkPath := TPath.Combine(TPath.GetTempPath,
      Format('LEAPCalc_%s_%s',
        [TPath.GetFileName(ExcludeTrailingPathDelimiter(GConfig.AreaPath)),
         FormatDateTime('yyyymmdd_hhnnss', Now)]));
    LogErr('--workpath omitted; defaulting to ' + GConfig.WorkPath);
  end;
  // In --persistent mode, --scenario is the initial warmup scenario; after
  // it calcs, the worker enters the stdin CALC loop. The warmup primes
  // BinaryResult arrays, the NexusDB session, and ResultDictionary so
  // subsequent CALCs run hot.
  if not DirectoryExists(GConfig.AreaPath) then
    raise Exception.CreateFmt('area folder not found: %s', [GConfig.AreaPath]);
  if not DirectoryExists(GConfig.DicPath) then
    raise Exception.CreateFmt('dictionary folder not found: %s', [GConfig.DicPath]);
  ForceDirectories(GConfig.WorkPath);

  // --scenario: single int, ALL (every IncludeInResults scenario, CSE
  // first), or CSV (CSE first if present). --regions: omitted = honour the
  // area's saved IsCalc state; CSV = force exactly those regions.
  // ALL is expanded after Init (needs arrays populated).
  GConfig.ScenIDs := ParseIntCsv('--scenario', GConfig.ScenStr);
  GConfig.RegIDs  := ParseIntCsv('--regions',  GConfig.RegStr);

  LogErr(Format('args: area="%s" dicpath="%s" scenario=%s regions=%s first-region=%s workpath="%s" insuf-cap=%d dictsnap="%s" emit-diagnostics=%s',
    [GConfig.AreaPath, GConfig.DicPath, GConfig.ScenStr, GConfig.RegStr, GConfig.FirstRegStr, GConfig.WorkPath,
     GConfig.InsufCapHandling, GConfig.DictSnapPath, BoolToStr(GConfig.EmitDiagnostics, True)]));
  if HasArg('--persistent') then
    GConfig.RunMode := rmPersistent
  else
    GConfig.RunMode := rmOneShot;

end;


// --- ConfigurePersistentStderr: PID-scoped stderr in pool mode ---
procedure ConfigurePersistentStderr;
begin
  // HOST-PARITY.md#stderr-pid
  if (GConfig.RunMode = rmPersistent) and (GConfig.WorkPath <> '') then
  begin
    var ErrLogPath := IncludeTrailingPathDelimiter(GConfig.WorkPath) +
                      Format('worker_stderr_%d.log', [GetCurrentProcessId]);
    // FILE_SHARE_DELETE as well as READ.
    //
    // This handle is held for the worker's whole life, and it lives in the
    // SHARED work folder that the IDE wipes when an area opens. Without delete
    // sharing, Windows refuses to remove it while we are running, so every area
    // open logged one "Deletefiles: Failed to delete ... used by another
    // process" per live worker.
    //
    // With it, the wipe succeeds: the file is unlinked and our handle stays
    // valid, so writes carry on into a file nobody can see. That is the right
    // trade for a diagnostic log -- the alternative is a failure message on a
    // routine operation, every single time. CGH 2026-08-15
    var ErrH := CreateFileW(PWideChar(ErrLogPath),
                            GENERIC_WRITE,
                            FILE_SHARE_READ or FILE_SHARE_DELETE,
                            nil, CREATE_ALWAYS,
                            FILE_ATTRIBUTE_NORMAL, 0);
    if ErrH <> INVALID_HANDLE_VALUE then
      SetStdHandle(STD_ERROR_HANDLE, ErrH);
  end;

end;


// --- InitWorkerSession (sub-phases; order is parity-critical — HOST-PARITY.md) ---

procedure CreateWorkerObjects;
begin
  Dictionary    := TDictionary.Create(nil);
  datamodule1   := Tdatamodule1.Create(nil);
  ResultsModule := TResultsModule.Create(nil);
  LogErr('Dictionary + Tdatamodule1 + TResultsModule created');
  // HOST-PARITY.md#save-cursor-stack
  SaveCursorStack := TStack.Create;
end;

procedure WireNexusSession;

  // NexusDB string indexes are stamped with the Windows NLS (sort-table)
  // version they were built under and refuse to open under another one:
  // "Current NLS version differs from NLS version of stored keys"
  // ($2F08/12040). Nothing in the headless path repairs that (the only
  // pack in the product runs at GUI startup, which LEAPCalc bypasses by
  // design), so a dictionary that works on the machine that built it dies
  // on a cloud image with different sort tables. Detect that exact error
  // and name the fix instead of surfacing raw NexusDB text.
  function IsNLSVersionError(const Msg: string): Boolean;
  begin
    Result := (Pos('$2F08', Msg) > 0) or (Pos('12040', Msg) > 0);
  end;

begin
  Dictionary.nxServerEngine.Active := True;
  Dictionary.nxSession.Open;
  LEAPDbInfra.ConnectDatabase(Dictionary.DicDatabase, Dictionary.nxSession,
    GConfig.DicPath, True);
  LEAPDbInfra.ConnectDatabase(datamodule1.nxDatabase, Dictionary.nxSession,
    GConfig.AreaPath, True);
  LogErr('NexusDB session opened, DBs connected');
  // --pack-dict / --pack-area MUST run in this window: session open, no
  // table opened yet (an NLS-stale index fails at table OPEN, and the
  // --dump-* tool window at RunDumpToolsIfRequested is already too late --
  // InitWorkerSession has thrown by then). Idempotent: only stale tables
  // are packed, so a second run finds 0 and the calc output is
  // byte-identical to a run without the flag.
  if GConfig.PackDict then
    LEAPDbInfra.PackTablesNeedingPack(Dictionary.nxSession, GConfig.DicPath,
      procedure(S: string)
      begin
        LogErr('--pack-dict: ' + S);
      end);
  if GConfig.PackArea then
    LEAPDbInfra.PackTablesNeedingPack(Dictionary.nxSession, GConfig.AreaPath,
      procedure(S: string)
      begin
        LogErr('--pack-area: ' + S);
      end);
  LEAPDbInfra.WireComponentDatabases(datamodule1, datamodule1.nxDatabase);
  LEAPDbInfra.WireComponentDatabases(Dictionary, Dictionary.DicDatabase);
  LEAPDbInfra.WireComponentDatabases(ResultsModule, datamodule1.nxDatabase);
  try
    LEAPDbInfra.OpenNamedTables(datamodule1,
      ['StaticData', 'ScenarioData', 'MasterStructure',
       'TEDEnvData', 'TEDEffects', 'UserVarData', 'LifeCycleData']);
  except
    on E: Exception do
      if IsNLSVersionError(E.Message) then
        raise Exception.CreateFmt(
          'Area at "%s" was indexed under a different Windows NLS version ' +
          '(sort tables differ between Windows builds). Re-run with ' +
          '--pack-area to rebuild its index keys for this machine. [%s]',
          [GConfig.AreaPath, E.Message])
      else
        raise;
  end;
  try
    LEAPDbInfra.OpenNamedTables(Dictionary,
      ['Variables', 'TEDVariables', 'DicTables', 'DicFields',
       'Dimensions', 'DicIndexes']);
  except
    on E: Exception do
      if IsNLSVersionError(E.Message) then
        raise Exception.CreateFmt(
          'Dictionary at "%s" was indexed under a different Windows NLS ' +
          'version (sort tables differ between Windows builds). Re-run with ' +
          '--pack-dict to rebuild its index keys for this machine. [%s]',
          [GConfig.DicPath, E.Message])
      else
        raise;
  end;
  LEAPDbInfra.OpenNamedTables(datamodule1,
    ['Results', 'EnvResults', 'ResultsStructure', 'DeviceParents']);
  LogErr('area tables open');
end;

procedure InstallCalcInterfaces;
begin
  // HOST-PARITY.md#calc-interfaces
  InitCalcDataAccess(TCalcDataAccessDM.Create(datamodule1));
  InitCalcResultsQuery(CreateCalcResultsQuery);
  InitCalcDiagnostics(nil);
  // ICalcUI. Almost all of it is no-ops here (no screen), which is exactly what
  // the unwired default already did -- EXCEPT RunScript, whose silence meant a
  // "Before Transformation" script was skipped and the calculation carried on
  // to different numbers. TWorkerCalcUI raises instead. See WorkerCalcUI.pas.
  InitCalcUI(CreateWorkerCalcUI);
  // Scripting. InitScripting is what sets gl.ScriptingAvailable, and it lives in
  // TDictionary.InitDictionary -- which this worker deliberately skips
  // (HOST-PARITY), so CALL() in an expression used to fail here with a
  // misleading "Windows Scripting Host unavailable".
  //
  // InitCalcScripting is deliberately NOT wired alongside it, and that omission
  // is the safety property, not an oversight. It supplies the LEAP automation
  // object that GetScriptControl injects as "LEAP". This worker is connected to
  // the SAME area database as the IDE (see ConnectDatabase on GConfig.AreaPath
  // below), so an automation object here would let a user script write into the
  // live shared database from N processes at once. Without it, CALL scripts
  // that compute from their arguments work, and any script touching LEAP.*
  // fails immediately and visibly instead.
  InitScripting;
  if GConfig.EmitDiagnostics then
  begin
    if GDiagRecords = nil then
      GDiagRecords := TList<TCalcDiagRecord>.Create;
    InitCalcDiagSink(WorkerDiagSink);
    LogErr('calc-diagnostics capture ENABLED (--emit-diagnostics): DIAG: stream + Diag*.json');
  end;
  if FileExists(Gl.LEAPAreasFolder + '_LEAP_NO_PROGRESS') then
    LogErr('LEAP_NO_PROGRESS marker present -- progress UI disabled')
  else
    InitCalcProgress(TWorkerProgressUI.Create);
  LogErr('calc-engine interfaces installed');
end;

procedure SeedAreaPathGlobals;
begin
  // HOST-PARITY.md#path-globals
  gl.LEAPAreasFolder :=
    IncludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(GConfig.AreaPath)));
  gl.CurrentArea     := ExtractFileName(ExcludeTrailingPathDelimiter(GConfig.AreaPath));
  gl.CalcTimeoutMins := GConfig.CalcTimeoutMins;
  gl.CurrentAreaPath := IncludeTrailingPathDelimiter(GConfig.AreaPath);
  gl.WorkPath        := IncludeTrailingPathDelimiter(GConfig.WorkPath);
  gl.ProgramPath     := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  gl.DictionaryInstancePath := IncludeTrailingPathDelimiter(GConfig.DicPath);
  gl.DictionaryPath := IncludeTrailingPathDelimiter(GConfig.DicPath);
  FirstRegionID := 1;
end;

procedure InitPreAreaExpressionGlobals;
begin
  // HOST-PARITY.md#pre-area-globals
  InitResultCategories;
  InitVariables;
  InitFuelProps;
  InitFnList;
  InitJuliaConditions;
  CalcInternalStr           := '<Calculated>';
  CalcToBeOptimizedComment  := '0 ?To be Optimized';
  CalcOptimizationComment2  := '?Optimized on';
end;

procedure ProbeJuliaNemoPackages;
var
  JuliaPath: string;
begin
  // HOST-PARITY.md#julia-nemo
  gl.RoamingSettingsPath := IncludeTrailingPathDelimiter(
    IncludeTrailingPathDelimiter(GetEnvironmentVariable('APPDATA')) +
    'Stockholm Environment Institute\LEAP');
  if not DirectoryExists(gl.RoamingSettingsPath) then
    gl.RoamingSettingsPath := IncludeTrailingPathDelimiter(
      TPath.Combine(TPath.GetTempPath, 'LEAPCalc_roaming'));
  ForceDirectories(gl.RoamingSettingsPath);
  // Where CPLEX and Xpress are installed. The IDE finds these in InitDictionary, which the
  // worker skips -- so they stayed blank, GetSolverInfo reported both as not installed, and
  // Yes(Xpress) silently ran Gurobi in parallel calculation (Bugzilla 593). CGH 2026-11-24
  try
    FindSolverLocationsFromEnvironment;
    LogErr(Format('  solver locations: cplex="%s" xpress="%s"', [gl.SolverLocationCPLEX, gl.SolverLocationXpress]));
  except
    on E: Exception do
      LogErr('  solver location lookup failed: ' + E.Message);
  end;
  try
    gl.FastJuliaInstalled := (JuliaInstalled(JuliaPath, gl.JuliaVer, gl.NEMOVer) <> -1);
    LogErr(Format('  Julia probe: installed=%d JuliaVer=%g NEMOVer=%g RoamingDir=%s',
      [Ord(gl.FastJuliaInstalled), gl.JuliaVer, gl.NEMOVer, gl.RoamingSettingsPath]));
    if gl.FastJuliaInstalled then
    begin
      try
        GetJuliaPackages(gl.JuliaPackages);
      except
        on E: Exception do
          LogErr(Format('  GetJuliaPackages AVed (%s); falling back to registry-only seed',
            [E.Message]));
      end;
      if (Length(gl.JuliaPackages) = 0) and (gl.NEMOVer > 0) then
      begin
        SetLength(gl.JuliaPackages, 1);
        gl.JuliaPackages[0].Name       := 'NemoMod';
        gl.JuliaPackages[0].Version    := FloatToStr(gl.NEMOVer);
        gl.JuliaPackages[0].VersionVal := gl.NEMOVer;
        LogErr(Format('  JuliaPackages synthesised from registry: NemoMod %g', [gl.NEMOVer]));
      end;
      LogErr(Format('  JuliaPackages count=%d', [Length(gl.JuliaPackages)]));
      gl.FastNEMOInstalled := (gl.JuliaVer <> 0) and (gl.NEMOVer <> 0)
        and (Length(gl.JuliaPackages) > 0);
      LogErr(Format('  FastNEMOInstalled=%d (JuliaVer=%g NEMOVer=%g pkgs=%d)',
        [Ord(gl.FastNEMOInstalled), gl.JuliaVer, gl.NEMOVer, Length(gl.JuliaPackages)]));
      // Solver licences. The IDE derives these in UpdateNEMOStatus, which the
      // worker does not call -- so they stayed False and GetSolverInfo reported
      // Gurobi and MOSEK as not installed, silently downgrading optimized
      // scenarios to HiGHS. Prefer the leader's forwarded values (it has
      // already paid for the probe); fall back to probing for a hand run.
      if gl.FastNEMOInstalled then
      begin
        if GConfig.GurobiLicensed >= 0 then
          gl.FastCheckGurobiLicense := (GConfig.GurobiLicensed <> 0)
        else
          try
            gl.FastCheckGurobiLicense := GurobiLicenseFilePresent;
          except
            on E: Exception do
              LogErr('  Gurobi licence probe failed: ' + E.Message);
          end;
        if GConfig.MosekLicensed >= 0 then
          gl.FastCheckMOSEKLicense := (GConfig.MosekLicensed <> 0)
        else
          try
            gl.FastCheckMOSEKLicense := MosekLicenseFilePresent;
          except
            on E: Exception do
              LogErr('  MOSEK licence probe failed: ' + E.Message);
          end;
        LogErr(Format('  solver licences: gurobi=%d mosek=%d (source=%s)',
          [Ord(gl.FastCheckGurobiLicense), Ord(gl.FastCheckMOSEKLicense),
           iif(GConfig.GurobiLicensed >= 0, 'leader', 'local probe')]));
      end;
    end;
  except
    on E: Exception do
      LogErr(Format('  Julia/NEMO probe warned: %s %s (calc continues)',
        [E.ClassName, E.Message]));
  end;
end;

procedure ApplyInitDictionaryGlDefaults;
begin
  // HOST-PARITY.md#init-dictionary-gl-defaults
  gl.WriteZeros           := True;
  gl.ShowBYVal            := True;
  gl.ShowLHYVal           := False;
  gl.ShowFSYVal           := False;
  gl.DontCheckShares      := False;
  // WATCH: this is a USER SETTING, not a constant. The IDE loads it from HKCU
  // (DictionaryModule.pas:9466-9469), persists it (MainForm.pas:5065) and
  // exposes it as a 3-way radio group; 0 is only the registry-ABSENT fallback.
  // It changes calc OUTCOME: at CalcOptimizationNEMO.pas:894-903 value 1 adds a
  // warning diagnostic and CONTINUES, while 0 and 2 RaiseLPError -- which in a
  // pooled worker propagates to MainForm.pas:4187-4213 and aborts the whole
  // IDE calc. Value 2 additionally omits the Unserved tech (:2154). Hardcoding
  // 0 here silently overrode the user's choice until 2026-07-28; the leader now
  // forwards it via --insuf-cap (CalcLeader.pas SpawnWorker).
  gl.InsufCapHandling     := GConfig.InsufCapHandling;
  gl.AllowDebugMode       := False;
  gl.DebugMode            := False;
  gl.EnableExtractionAccounts := False;
  // LEAP Cloud Data Server. The IDE sets this in InitDictionary
  // (DictionaryModule.pas), which the worker skips -- so it defaulted to False
  // here, and ExpressionUnit._GenInterp gates the whole LCDS branch on it:
  //   else if (nParm > 0) and DataServerRefInParmList(aParm[0])
  //           and gl.AllowLEAPCloudDataServer then
  // With it False the branch was skipped, evaluation fell through to the plain
  // numeric/year parse, and any Interp(LCDS, ...) expression died with
  // 'First parameter "LCDS" ... is not a valid number or year'. Current
  // Accounts hid it: the IDE computes CA itself before dispatch, so only
  // SCENARIO expressions ever reached a worker. See InitCloudDataSets for the
  // other two halves (dataset list + cached series).
  gl.AllowLEAPCloudDataServer := True;
  // Opt-in fuel-requirement trace, armed by the same marker the IDE reads so a
  // serial LEAP.log and a worker LEAP_leapcalc_<pid>.log can be diffed line for
  // line. Off unless the marker exists.
  LogErr('pre-IADS init complete');
end;

procedure InitCloudDataSets;
// LEAP Cloud Data Server state the worker needs before any Interp(LCDS, ...)
// can resolve. Both halves live behind IDE-only entry points:
//
//   * InitLEAPDataSets is called from InitDictionary -- which the worker skips.
//     Without it the dataset list is empty and GetLEAPDataSet returns ID = -1,
//     so evaluation raises 'Invalid data set name' instead of reading data.
//     AllowRefresh=False: the cached JSON is shared via gl.RoamingSettingsPath
//     and N pooled workers must not race to rewrite it (the IDE that spawned
//     them refreshed it already).
//
//   * LoadExcelCache is called from TDictionary.OpenAreaFiles, reached only via
//     OpenArea / AskandSave -- the IDE paths. The worker opens through
//     OpenAreaForCalc, so it never ran. Without the cache every worker would
//     re-query the cloud per series (ExpressionUnit._GenInterp ->
//     GetDataServerData): slow, network-dependent, and a BYTE-PARITY hazard,
//     because the worker's values would come from a live server response rather
//     than the same cached values the IDE used. Staging now copies
//     leapcache.txt for exactly this reason (CalcOrchestrator.StageFolder-
//     WithHardlinks).
//
// Ordered AFTER OpenAreaForCalcHost, not woven into the existing sequence:
// HOST-PARITY.md warns against reordering init without a prepush byte-MATCH.
// LoadExcelCache sets CWD to the area folder, which is where OpenAreaForCalcHost
// leaves it anyway, so the cwd-oafc invariant is preserved either way.
begin
  // InitCountries FIRST, and NOT gated on the LCDS switch -- country lookups are
  // not an LCDS convenience, they are load-bearing for calc.
  //
  // It is called from exactly one place in the IDE: TDictionary.InitDictionary
  // (DictionaryModule.pas), which the worker skips -- the same trap as
  // InitLEAPDataSets two lines below it. Without it CountryNameDictionary is
  // empty, so GetCountryFromName returns a "Bad Country" record with Code3 = ''.
  //
  // That is catastrophic and SILENT. ExpressionUnit._GenInterp resolves a
  // region's ISO3 via GetCountryFromName(region name); with no country table the
  // code is blank, and on a multi-region multinational area the LCDS branch then
  // takes its `Result := 0; Exit` path -- no error, no diagnostic. Every
  // Interp(LCDS, ...) yields 0, which propagates through the key-assumption
  // chain (GDP -> activity level -> demand) until TOTAL DEMAND IS ZERO for every
  // region. Only regions small enough for the absolute convergence criteria to
  // exceed their remaining (export-only) requirements raise anything; every
  // other region completes with silently wrong numbers.
  try
    InitCountries;
  except
    on E: Exception do
      LogErr('InitCountries failed: ' + E.Message);
  end;
  LogErr(Format('countries initialized: %d', [Length(CountryArray)]));
  // Region aggregation functions usable in expressions -- fMean, fMax, fMin,
  // fCount, fStdDev, fMedian, fGeometricMean, fVariance, fHarmonicMean, fRank.
  // Populates datamodule1.RegionFunctionList; also only ever called from
  // InitDictionary, so the worker had an EMPTY list and any expression using
  // one of these could not resolve it.
  try
    InitRegionFunctions;
  except
    on E: Exception do
      LogErr('InitRegionFunctions failed: ' + E.Message);
  end;
  LogErr(Format('region functions initialized: %d',
                [datamodule1.RegionFunctionList.Count]));
  // LoadExcelCache FIRST, and NOT gated on the LCDS switch -- the same trap as
  // InitCountries above.
  //
  // leapcache.txt holds the EXCEL ranges as well as the cloud series, and Excel
  // links have nothing to do with the Cloud Data Server. Behind that gate, an
  // area with the cloud server switched off -- which an Excel-only area
  // naturally has -- left every worker with an empty cache. The worker then
  // could not answer an Interp(Book.xlsx, Range) from the cache, and cannot open
  // Excel, so every scenario using one failed with "Excel spreadsheet not
  // found". The file was staged, loaded by nobody. CGH 2026-08-11
  try
    LoadExcelCache;
  except
    on E: Exception do
      LogErr('LoadExcelCache failed: ' + E.Message);
  end;
  LogErr(Format('linked-data cache loaded: %d entries', [Length(ExcelResultsCache)]));

  if not gl.AllowLEAPCloudDataServer then
    Exit;
  try
    InitLEAPDataSets(True {silent}, False {AllowRefresh});
  except
    on E: Exception do
      LogErr('InitLEAPDataSets failed: ' + E.Message);
  end;
  LogErr(Format('cloud data sets initialized: %d sets', [Length(LEAPDataSets)]));
end;

procedure OpenAreaForCalcHost;
var
  AreaVer: Integer;
  VerTxt: string;
begin
  // Calculate an area only in the format this LEAP writes. The IDE guarantees that
  // on open: an area from an older LEAP first goes through the dictionary update --
  // table layouts AND the PostOpenUpdatesNNN data migrations. A worker has no such
  // step, so an older area reached it untouched and was calculated in a shape the
  // IDE never calculates. Since main 05d7842 (dictionary 536 adds
  // Diagnostics.VariableID) every diagnostic then failed the scenario with "Field
  // 'VariableID' not found"; a migration that changes data rather than layout would
  // change results silently. The IDE's own workers are staged from the area it has
  // already updated, so only areas handed to a worker directly (harness, cloud) are
  // refused. Same test as a copied area in LEAPUtil. A NEWER area is calculated
  // as-is, which is what the IDE does once its warning is accepted.
  AreaVer := ReadVersionFromFile(gl.CurrentAreaPath + VerFile);
  if AreaVer < DictionaryVersion then
    begin
      if AreaVer = 0 then
        VerTxt := 'no readable ' + VerFile
      else
        VerTxt := 'format ' + IntToStr(AreaVer);
      raise Exception.CreateFmt('The area at "%s" was saved with an older version of LEAP ' +
        '(%s; this LEAPCalc calculates format %d). Open it once in LEAP to update it, then calculate.',
        [ExcludeTrailingPathDelimiter(gl.CurrentAreaPath), VerTxt, DictionaryVersion]);
    end;
  if AreaVer > DictionaryVersion then
    LogErr(Format('WARNING: area format %d is newer than this LEAPCalc (%d); calculated as-is, as the IDE does',
      [AreaVer, DictionaryVersion]));
  // Expression value cache: switch it on and say where the values are BEFORE the
  // area opens, because OpenAreaForCalc is what asks for the load. Nothing
  // happens if the IDE sent no folder, which is what it sends when the
  // _LEAP_EXPR_CACHE marker is absent -- the marker itself is invisible from
  // here, since gl.LEAPAreasFolder is our scratch root. CGH 2026-08-10
  ExprCacheForceOn(GConfig.ExprCacheFolder, GConfig.ExprCacheGen);
  // HOST-PARITY.md#cwd-oafc
  MySetCurrentDir(gl.CurrentAreaPath);
  // Stamped line either side of the call, so the +Nms in the margins split
  // startup into the part a RESTAGE command could skip (everything before
  // here: process create, VCL init, the dictionary open, session wiring) and
  // the part it could not (the area open itself, which is what reading a
  // changed model costs). OpenAreaForCalc prints its own per-step breakdown
  // and a TOTAL in between. CGH 2026-08-18
  LogErr('OpenAreaForCalc starting');
  Dictionary.OpenAreaForCalc;
  LogErr('OpenAreaForCalc complete');
  // HOST-PARITY.md#gj2pj
  gl.GJ2PJ := datamodule1.SameClassConvUnits(GigajoulesUnit, PetajoulesUnit);
  LogErr(Format('gl.GJ2PJ initialized: %g', [gl.GJ2PJ]));
  // HOST-PARITY.md#hide-errors-until-calc
  gl.HideErrorsUntilCalc := False;
end;

procedure InitWorkerSession;
begin
  CreateWorkerObjects;
  WireNexusSession;
  InstallCalcInterfaces;
  SeedAreaPathGlobals;
  InitPreAreaExpressionGlobals;
  ProbeJuliaNemoPackages;
  ApplyInitDictionaryGlDefaults;
  OpenAreaForCalcHost;
  InitCloudDataSets;
end;


// --- ApplyRegionOverrides: --regions / --first-region ---
procedure ApplyRegionOverrides;
var
  I, RI, UsedIdx: Integer;
begin
  // HOST-PARITY.md#first-region-id #reg-array-resize
  if Length(GConfig.RegIDs) > 0 then
      begin
        for I := 0 to High(RegionArray) do
          RegionArray[I].IncludeInResults := False;
        SetLength(UsedRegionArray, 0);
        for RI := 0 to High(GConfig.RegIDs) do
          for I := 0 to High(RegionArray) do
            if RegionArray[I].ID = GConfig.RegIDs[RI] then
              begin
                RegionArray[I].IncludeInResults := True;
                SetLength(UsedRegionArray, Length(UsedRegionArray) + 1);
                UsedRegionArray[High(UsedRegionArray)] := RegionArray[I].ID;
                Break;
              end;
        if Length(UsedRegionArray) <> Length(GConfig.RegIDs) then
          raise Exception.CreateFmt(
            'requested %d regions in --regions but only resolved %d',
            [Length(GConfig.RegIDs), Length(UsedRegionArray)]);
        // HOST-PARITY.md#reg-array-resize
        UsedIdx := 0;
        for I := 0 to High(RegionArray) do
          if RegionArray[I].IncludeInResults then
            begin
              RegionArray[I].UsedIndex := UsedIdx;
              Inc(UsedIdx);
            end
          else
            RegionArray[I].UsedIndex := -1;
        // HOST-PARITY.md#first-region-id
        if GConfig.FirstRegOverride > 0 then
          FirstRegionID := GConfig.FirstRegOverride;

        // HOST-PARITY.md#reg-array-resize
        for I := 0 to High(ScenarioArray) do
          begin
            SetLength(ScenarioArray[I].RegIsCalculated,    Length(UsedRegionArray));
            SetLength(ScenarioArray[I].RegLastChanged,     Length(UsedRegionArray));
            SetLength(ScenarioArray[I].RegLastCalculated,  Length(UsedRegionArray));
            for RI := 0 to High(UsedRegionArray) do
              begin
                ScenarioArray[I].RegIsCalculated[RI]   := False;
                ScenarioArray[I].RegLastChanged[RI]    := 0;
                ScenarioArray[I].RegLastCalculated[RI] := 0;
              end;
          end;

        LogErr(Format('--regions selection applied: UsedRegionArray=%d FirstRegionID=%d',
          [Length(UsedRegionArray), FirstRegionID]));
      end;

end;


// --- LoadResultSnapshots: dictsnap ---
procedure LoadResultSnapshots;
var
  DictEntries: Int64;
begin
  // HOST-PARITY.md — ExpConstantArray + ResultDimArray (IDE OpenArea / InitDictionary paths)
  AddConstants(AreaBranchID, 0, FirstRegionID, CurrentAccountsID, nil, True, True);
    AddConstants(AreaBranchID, 0, FirstRegionID, CurrentAccountsID, nil, False, True);
  InitResultDims;
  LogErr('ResultDimArray populated');

  // HOST-PARITY.md#fresh-walk-dict
  if Assigned(ResultDictionary) then ResultDictionary.Clear;

    // --load-from-area: populate ResultDictionary from the area's
    // ResultsStructure.nx1 (the IDE's startup path) -- for diagnostic dumps
    // reflecting the area's saved post-calc state. Mutually exclusive with
    // --dictsnap (--dictsnap wins).
    if HasArg('--load-from-area') and (GConfig.DictSnapPath = '') then
    begin
      try
        ExpressionUnit.LoadResultDictionary;
        LogErr(Format('--load-from-area: ResultDictionary loaded from area NexusDB; entries=%d',
                      [ResultDictionary.Count]));
      except
        on E: Exception do
          LogErr(Format('--load-from-area FAILED: %s: %s', [E.ClassName, E.Message]));
      end;
    end;

    if GConfig.DictSnapPath <> '' then
    begin
      CalcDictSnapshot.OnLoadFallback :=
        procedure(const Msg: string)
        begin
          LogErr('snapshot fallback: ' + Msg);
        end;
      DictEntries := CalcDictSnapshot.ReadSnapshot(GConfig.DictSnapPath);
      if DictEntries >= 0 then
      begin
        LogErr(Format('ResultDictionary loaded from snapshot: %d entries (path=%s)',
                      [DictEntries, GConfig.DictSnapPath]));
      end
      else
      begin
        LogErr('ResultDictionary cleared (snapshot unavailable, fresh-walk)');
      end;
    end
    else
    begin
      LogErr('ResultDictionary cleared (no --dictsnap, fresh-walk, mirror IDE ZapResultsStructure)');
    end;

end;


// --- RunDumpToolsIfRequested: metadata-only early exit ---
function RunDumpToolsIfRequested: Boolean;
var
  Path: string;
begin
  Result := False;

  WriteTextDump('--dump-bvee-map', 'dump-bvee-map',
    procedure(var F: TextFile; out RowCount: Integer)
    var
      Arr: TResultDictionaryArray;
      I: Integer;
    begin
      WriteLn(F, 'BVEE'#9'BranchID'#9'VariableID'#9'ExtraID1'#9'ExtraID2');
      Arr := ResultDictionary.ToArray;
      for I := 0 to High(Arr) do
        WriteLn(F, Format('%d'#9'%d'#9'%d'#9'%d'#9'%d',
          [Arr[I].Value, Arr[I].Key.Branch, Arr[I].Key.Variable,
           Arr[I].Key.E1ID, Arr[I].Key.E2ID]));
      RowCount := Length(Arr);
    end);

  WriteTextDump('--dump-branches', 'dump-branches',
    procedure(var F: TextFile; out RowCount: Integer)
    var
      I: Integer;
    begin
      WriteLn(F, 'BranchID'#9'BranchType'#9'ParentID'#9'Name'#9'FullName');
      for I := 0 to High(BranchArray) do
        WriteLn(F, Format('%d'#9'%d'#9'%d'#9'%s'#9'%s',
          [BranchArray[I].BranchID, BranchArray[I].BranchType,
           BranchArray[I].ParentID, BranchArray[I].Name, BranchArray[I].FullName]));
      RowCount := Length(BranchArray);
    end);

  Path := GetArg('--dump-area-meta');
  if Path <> '' then
  try
    var metaF: TextFile;
    AssignFile(metaF, Path);
    Rewrite(metaF);
    try
      WriteLn(metaF, '{');
      WriteLn(metaF, Format('  "BaseYear": %d,',           [gl.BaseYear]));
      WriteLn(metaF, Format('  "EndYear": %d,',            [gl.EndYear]));
      WriteLn(metaF, Format('  "MaxLifeCycleYears": %d,',  [gl.MaxLifeCycleYears]));
      WriteLn(metaF, Format('  "YearOffset": %d,',         [gl.YearOffset]));
      WriteLn(metaF, Format('  "BinFileRecSize": %d,',     [gl.BinFileRecSize]));
      WriteLn(metaF, Format('  "WriteResultsEvery": %d,',  [gl.WriteResultsEvery]));
      WriteLn(metaF, Format('  "FirstScenarioYear": %d,',  [gl.FirstScenarioYear]));
      WriteLn(metaF, Format('  "SaveAllResults": %s,',     [LowerCase(BoolToStr(gl.SaveAllResults, True))]));
      WriteLn(metaF, Format('  "ShowEnvironment": %s,',    [LowerCase(BoolToStr(gl.ShowEnvironment, True))]));
      WriteLn(metaF, Format('  "ShowCosts": %s,',          [LowerCase(BoolToStr(gl.ShowCosts, True))]));
      WriteLn(metaF, Format('  "IncNonEnergy": %s,',       [LowerCase(BoolToStr(gl.IncNonEnergy, True))]));
      WriteLn(metaF, Format('  "IncIndicators": %s,',      [LowerCase(BoolToStr(gl.IncIndicators, True))]));
      WriteLn(metaF, Format('  "UseIBC": %s,',             [LowerCase(BoolToStr(gl.UseIBC, True))]));
      WriteLn(metaF, Format('  "UsedEffectCount": %d,',    [gl.UsedEffectCount]));
      // 2026.7 (#21): area-wide gl.AssumeRegionalTrade became per-scenario
      // RegionalTradeAllowed. Meta field name kept for bench_3mode's coupling
      // gate; value = any scenario allows trade (conservative, matches the
      // IDE dispatch gate).
      WriteLn(metaF, Format('  "AssumeRegionalTrade": %s,',[LowerCase(BoolToStr(AnyScenarioAllowsRegionalTrade, True))]));
      WriteLn(metaF, Format('  "NetworkFlows": %s,',       [LowerCase(BoolToStr(gl.NetworkFlows, True))]));
      WriteLn(metaF,        '  "BinNoResValue": -88776600.0');
      WriteLn(metaF, '}');
    finally
      CloseFile(metaF);
    end;
    LogErr(Format('--dump-area-meta: wrote %s', [Path]));
  except
    on E: Exception do
    begin
      LogErr(Format('dump-area-meta failed: %s %s', [E.ClassName, E.Message]));
      Winapi.Windows.ExitProcess(1);
    end;
  end;

  WriteTextDump('--dump-regions', 'dump-regions',
    procedure(var F: TextFile; out RowCount: Integer)
    var
      I: Integer;
    begin
      WriteLn(F, 'Index'#9'ID'#9'UsedIndex'#9'InheritRegionID'#9'CalcOrder'#9'IncludeInResults'#9'Name'#9'Abbreviation');
      for I := 0 to High(RegionArray) do
        WriteLn(F, Format('%d'#9'%d'#9'%d'#9'%d'#9'%d'#9'%s'#9'%s'#9'%s',
          [RegionArray[I].Index, RegionArray[I].ID, RegionArray[I].UsedIndex,
           RegionArray[I].InheritRegionID, RegionArray[I].CalcOrder,
           BoolToStr(RegionArray[I].IncludeInResults, True),
           RegionArray[I].Name, RegionArray[I].Abbreviation]));
      RowCount := Length(RegionArray);
    end);

  WriteTextDump('--dump-scenarios', 'dump-scenarios',
    procedure(var F: TextFile; out RowCount: Integer)
    var
      I: Integer;
    begin
      WriteLn(F, 'Index'#9'ID'#9'ParentID'#9'Order'#9'OptModuleID'#9'IncludeInResults'#9'IsOptimized'#9'InheritList'#9'Name'#9'Abbrev');
      for I := 0 to High(ScenarioArray) do
        WriteLn(F, Format('%d'#9'%d'#9'%d'#9'%d'#9'%d'#9'%s'#9'%s'#9'%s'#9'%s'#9'%s',
          [ScenarioArray[I].Index, ScenarioArray[I].ID, ScenarioArray[I].ParentID,
           ScenarioArray[I].Order, ScenarioArray[I].OptModuleID,
           BoolToStr(ScenarioArray[I].IncludeInResults, True),
           BoolToStr(ScenarioArray[I].IsOptimized, True),
           ScenarioArray[I].InheritList, ScenarioArray[I].Name, ScenarioArray[I].Abbrev]));
      RowCount := Length(ScenarioArray);
    end);

  if (GetArg('--dump-bvee-map') <> '') or (GetArg('--dump-area-meta') <> '') or
     (GetArg('--dump-branches') <> '') or (GetArg('--dump-regions') <> '') or
     (GetArg('--dump-scenarios') <> '') then
  begin
    WriteLn('OK dump-only');
    System.Flush(Output);
    System.Flush(ErrOutput);
    Winapi.Windows.ExitProcess(0);
  end;
end;


// --- PlanScenarios: CSE-first expansion ---
procedure PlanScenarios;
var
  S, RI: Integer;
  ScenList: string;
begin
  // MainForm.CalculateLEAP-equivalent prelude.
    // via InitScenVisVars now: the worker default is false, so RSCPrimarySupply*
    // result vars would be omitted -> BVEE/bin-layout drift on opt areas. The
    // Num{Calc,Scenarios}/AnyScenariosOptimized recompute runs just before
    // AssertCalcReady so both see the same scenario-array state.
    InitScenVisVars;

    for S := 0 to High(ScenarioArray) do
      ScenarioArray[S].OptModuleID := GetOptimizationModuleID(ScenarioArray[S].ID);
    gl.CalculatingLEAP := True;
    GSession.CSEID := GetCSEScenarioID(False, GSession.CSEBranchID);

    // Mirror the IDE so DemandCalc.CalcDemandCosts' CSE-scenario consistency
    // check sees the right global. Without this, gl.CSEScenarioID stays 0
    // ("All Scenarios") and any branch with a real CSE assignment raises
    // ELEAPError "using both All Scenarios and <name>".
    gl.EndogInitialized := False;
    if not gl.ShowCosts then
      gl.CSEScenarioID := -1
    else
      gl.CSEScenarioID := GSession.CSEID;

    // CSE-root auto-promote (mirror of TLEAPApplication.Calculate). If
    // the area-on-disk has the CSE-root scenario with IncludeInResults=
    // false (e.g. the regression harness selected only a non-CSE target),
    // promote it in-memory before CalculateLEAP runs. Without this, the
    // CSE-IIR check in CalculateLEAP raises LPError ->
    // worker exits with empty bins for non-CSE scenarios. The promote
    // keeps calc semantics correct (CSE is always calc'd as the CSE
    // pre-pass anyway) and unblocks the worker on areas where the
    // IIR-state has CSE-root unchecked.
    if (gl.CSEScenarioID <> -1) then
      for S := 0 to High(ScenarioArray) do
        if (ScenarioArray[S].ID = gl.CSEScenarioID)
           and (not ScenarioArray[S].IncludeInResults)
           and (ScenarioArray[S].ID <> CurrentAccountsID) then
          begin
            ScenarioArray[S].IncludeInResults := True;
            Break;
          end;

    // Expand --scenario=ALL now that ScenarioArray is populated.
    // IDE order: CSE first (IsFirstScen=true), then non-CSE scenarios
    // marked IncludeInResults. Mirror that.
    if SameText(GConfig.ScenStr, 'ALL') then
      begin
        if (GSession.CSEID <> -1) then
          begin
            SetLength(GConfig.ScenIDs, 1);
            GConfig.ScenIDs[0] := GSession.CSEID;
          end;
        for S := 0 to High(ScenarioArray) do
          if ScenarioArray[S].IncludeInResults
             and (ScenarioArray[S].ID <> GSession.CSEID) then
            begin
              SetLength(GConfig.ScenIDs, Length(GConfig.ScenIDs) + 1);
              GConfig.ScenIDs[High(GConfig.ScenIDs)] := ScenarioArray[S].ID;
            end;
      end
    else
      begin
        // For explicit comma-list, FORCE IncludeInResults=true on each
        // listed scenario so MainCalculation actually runs (its first check
        // is `if MainScenRec.IncludeInResults then`).
        for RI := 0 to High(GConfig.ScenIDs) do
          for S := 0 to High(ScenarioArray) do
            if ScenarioArray[S].ID = GConfig.ScenIDs[RI] then
              begin
                ScenarioArray[S].IncludeInResults := True;
                Break;
              end;
        // Canonicalize iteration order: rebuild GConfig.ScenIDs in ScenarioArray index
        // order (CSE first, then the explicitly-listed scenarios). BVEE indices
        // are allocated lazily in calc-walk order, so iteration order determines
        // bin layout, and this matches the IDE's collated walk. Restrict to the
        // caller's IDs only -- re-including every IIR-true scenario would turn
        // `--scenario=3` into "S=2 + S=3" and leak bins between passes.
        SetLength(GConfig.RequestedIDs, Length(GConfig.ScenIDs));
        for RI := 0 to High(GConfig.ScenIDs) do
          GConfig.RequestedIDs[RI] := GConfig.ScenIDs[RI];
        SetLength(GConfig.ScenIDs, 0);
        if (GSession.CSEID <> -1) then
          begin
            SetLength(GConfig.ScenIDs, 1);
            GConfig.ScenIDs[0] := GSession.CSEID;
          end;
        for S := 0 to High(ScenarioArray) do
          if (ScenarioArray[S].ID <> GSession.CSEID) then
            begin
              // Only include if the caller explicitly asked for this ID.
              for RI := 0 to High(GConfig.RequestedIDs) do
                if ScenarioArray[S].ID = GConfig.RequestedIDs[RI] then
                  begin
                    SetLength(GConfig.ScenIDs, Length(GConfig.ScenIDs) + 1);
                    GConfig.ScenIDs[High(GConfig.ScenIDs)] := ScenarioArray[S].ID;
                    Break;
                  end;
            end;
        // Set IncludeInResults := False on scenarios NOT in GConfig.ScenIDs, else
        // OpenBinaryResults creates empty stub bins for every saved-IIR
        // scenario. That wastes file handles and, in shared-GConfig.WorkPath mode,
        // makes N workers collide on each other's stubs (Rewrite wants
        // exclusive write). CSE + the listed scenarios keep IIR=true.
        for S := 0 to High(ScenarioArray) do
        begin
          var InScenIDs: boolean := False;
          for RI := 0 to High(GConfig.ScenIDs) do
            if ScenarioArray[S].ID = GConfig.ScenIDs[RI] then
            begin
              InScenIDs := True;
              Break;
            end;
          if not InScenIDs then
            ScenarioArray[S].IncludeInResults := False;
        end;
      end;
    ScenList := '';
    for S := 0 to High(GConfig.ScenIDs) do
      begin
        if S > 0 then ScenList := ScenList + ',';
        ScenList := ScenList + IntToStr(GConfig.ScenIDs[S]);
      end;
    LogErr(Format('scenario plan: CSE=%d, run %d scenarios in order: %s',
      [GSession.CSEID, Length(GConfig.ScenIDs), ScenList]));

end;


// --- PrepareCalcRun: bootstrap + OpenBinaryResults ---
procedure PrepareCalcRun;
var
  Hooks: CalcHostBootstrap.TBootstrapHooks;
  S: Integer;
begin
  // Expression value cache: mirror MainForm.CalculateLEAP, which does these two
  // together just before calculating. The load is deferred out of area open
  // because the validity fingerprint moves while InitBranches and InitScenarios
  // fill the region and scenario arrays; by here it has settled. Once per
  // process -- ExprCacheLoadPendingIfDue is a no-op after the first call.
  ExprCacheLoadPendingIfDue;
  // How much the load brought in: nothing else says so in a worker. CGH 2026-12-14
  LogErr('expression cache after load: ' + ExprCacheCounts);
  ExprCachePurgeVolatile;
  LogErr('expression cache after volatile purge: ' + ExprCacheCounts);
  // The table of which demand branches need a share-sum check is indexed by position in
  // BranchArray and decided once. A restaged worker has re-read the model, so an edit that kept
  // the branch count (a unit changed to share, a parent's method changed, one branch added and
  // another deleted) would leave the old answers and let shares that do not sum to 100% pass.
  // Dropped here, as MainForm.CalculateLEAP does, so the spawn and REOPEN routes both start
  // clean. Bug 560. CGH 2026-11-03
  DemandCalc.ResetShareCheckCache;
  // A restaged worker has a replaced ResultsStructure table and a refilled key dictionary, but
  // the process-wide list of keys already written still names those of the table it wrote before.
  // SaveResultDictionary would then append only the keys it believes are new: a primary-key
  // failure when the new table already holds them, or rows missing when it does not. Dropped here,
  // as MainForm.CalculateLEAP does, so the first write of every calculation is a full one on the
  // spawn and REOPEN routes alike. Bug 544. CGH 2026-11-03
  ResetSavedResultStructure;
  ResetAggRowCache; // the aggregate-row cache belongs to one calculation of one area (bug 545). CGH 2026-11-03

  // HOST-PARITY.md#conv-fac-cache
  SetLength(ConvFacCache, Length(BranchArray), Length(VariableArray));
    gl.AnyResultsWritten := False;

    // Canonical pre-scenario init lives in CalcHostBootstrap so this
    // worker and the IDE share the same sequence:
    //   MySetCurrentDir, DoPrimaryCalc, CalcRegion/Year/Scenario := 0,
    //   SetUpStaticTransformationData, InitializeFuelResults,
    //   ResultsChanged/HasAnyResultRefs := true, CalculatingLEAP := true,
    //   ScanKeyAssumptions, InitTimeSlicesAndYearlyShapes, MarkDemandFuels.
    // Worker passes nil for SetUpUI / DoIBC / DoBeforeCalc (headless,
    // no IBC scripts, no user pre-calc script).
    Hooks := Default(CalcHostBootstrap.TBootstrapHooks);
    Hooks.DoPrimaryCalcInitial := gl.ShowTransformation and
      (GetIsWritten(DMDPrimaryEnergyDemandID, 0) or
       GetIsWritten(0, ESecDirectIndirectGWP100));
    RunCalcHostBootstrap(Hooks);

    // Map-emission areas: load the IDE-built, staged per-region map grids
    // (LOAD-only; the IDE's BuildMapGrids already produced the TIFs) for the
    // warmup/initial region. MUST be re-run on every region swap --
    // SetActiveRegion calls LoadWorkerMapGridsForActiveRegion to do so.
    LoadWorkerMapGridsForActiveRegion;

  InitBinaryResults;

  // HOST-PARITY.md#prestaged-bins
  PreMarkPrestagedBins(GConfig.WorkPath);

    GSession.AllZap := OpenBinaryResults(False);
    LogErr(Format('OpenBinaryResults AllZap=%d', [Ord(GSession.AllZap)]));

    if GSession.AllZap then
      FillDeviceParents;
    gl.StrucSaved := False;

  // HOST-PARITY.md#validation-wrap
  // 2026.7 (#21): the one-shot CheckLoadShapes became the per-scenario
  // CheckLoadShapesandOutputs(ScenarioID, OptModuleID) -- mirror MainForm's
  // pre-calc validation loop exactly.
  if gl.ShowTransformation then
      begin
        for S := 0 to High(ScenarioArray) do
          if ScenarioArray[S].IncludeInResults
             and (ScenarioArray[S].ID <> CurrentAccountsID) then
            begin
              try CheckModuleLoadShapes(ScenarioArray[S].ID);
              except on E: Exception do LogErrWithStack(
                Format('CheckModuleLoadShapes(scen=%d)', [ScenarioArray[S].ID]), E); end;
              if ScenarioArray[S].OptModuleID <> 0 then
                try GetModuleIsOptimized(ScenarioArray[S].OptModuleID, ScenarioArray[S].ID, True);
                except on E: Exception do LogErrWithStack(
                  Format('GetModuleIsOptimized(opt=%d scen=%d)',
                    [ScenarioArray[S].OptModuleID, ScenarioArray[S].ID]), E); end;
              try CheckLoadShapesandOutputs(ScenarioArray[S].ID, ScenarioArray[S].OptModuleID);
              except on E: Exception do LogErrWithStack(
                Format('CheckLoadShapesandOutputs(scen=%d opt=%d)',
                  [ScenarioArray[S].ID, ScenarioArray[S].OptModuleID]), E); end;
            end;
      end;

    MakeNonEnergyBranches;
    MakeIndicatorBranches;

    // Diagnostic: log the array bounds that gate the WriteCapCosts cost-balance
    // loop. If counts differ between worker and IDE, the loop iterates differently.
    LogErr(Format('preflight: NumModules=%d StaticModuleData=%d BranchArray=%d ScenarioArray=%d UsedRegionArray=%d',
      [gl.NumModules, Length(StaticModuleData), Length(BranchArray),
       Length(ScenarioArray), Length(UsedRegionArray)]));

    // Recompute derived globals here -- AFTER the explicit-CSV / ALL
    // scenario handling has finalized GConfig.ScenIDs and ScenarioArray
    // IncludeInResults -- so the recompute and AssertCalcReady below see
    // the same scenario-array state.
    gl.AnyScenariosOptimized := False;
    for S := 0 to High(ScenarioArray) do
      if ScenarioArray[S].IsOptimized then
        begin
          gl.AnyScenariosOptimized := True;
          Break;
        end;
    gl.NumCalcRegions := Length(UsedRegionArray);
    gl.NumCalcScenarios := 0;
    for S := 0 to High(ScenarioArray) do
      if ScenarioArray[S].IncludeInResults
         and (ScenarioArray[S].ID <> CurrentAccountsID) then
        Inc(gl.NumCalcScenarios);
    LogErr(Format('post-override globals: AnyScenariosOptimized=%d NumCalcRegions=%d NumCalcScenarios=%d',
      [Ord(gl.AnyScenariosOptimized), gl.NumCalcRegions, gl.NumCalcScenarios]));

    // Preflight contracts: catches IDE-vs-worker init drift at the
    // earliest possible moment instead of via output-mismatch hours
    // later. Each violation is a labeled fail-fast site; the human
    // reading stderr can identify the missing init step instantly.
    AssertCalcReady;

    // Mirror MainForm.CalculateLEAP (MainForm.pas:4656-4658): clear the per-calc
    // diagnostics table and reset gl.DiagOrder before calc. The IDE does this so
    // every Calculate starts from an empty table; the worker didn't. So when an area
    // arrives carrying pre-existing diagnostics.nx1 rows (the new NEMO areas do), the
    // first AddDiagnosticMessage during optimization -- which Appends with
    // Order := gl.DiagOrder, a NexusDB primary key -- collided with an existing row
    // and raised "DiagnosticTable: Key violation", aborting the scenario. EmptyTable
    // + DiagOrder := 1 makes every append's key unique, exactly as in the IDE.
    try
      datamodule1.DiagnosticTable.Active := True;
      datamodule1.DiagnosticTable.EmptyTable;
    except
      on E: Exception do
        LogErr('PrepareCalcRun: DiagnosticTable clear skipped: ' + E.Message);
    end;
    gl.DiagOrder := 1;

end;


// --- RunOneShotScenarioLoop: MainCalculation batch ---
procedure RunOneShotScenarioLoop;
var
  PartIdx, RunOne: Integer;
  IsFirstScen, CARan: Boolean;
  RunSw: TStopwatch;
begin
  // HOST-PARITY.md#persistent-skip-warmup
  GSession.TotalSw := TStopwatch.StartNew;
  GSession.TotalCalcMs := 0;
  BeginDiagUnit;   // diag capture: one set per one-shot run (= one IDE CalculateLEAP)

  // 2026.7 calculate-CA-once (mirror MainForm.CalculateLEAP): compute Current
  // Accounts ONCE up front as the canonical store of CA-year results that
  // non-overriding scenarios reuse. Must run before any projection scenario
  // INCLUDING the CSE cost-reference (skipped scenarios seed fossil reserves /
  // capacity from the CA boundary snapshot taken here). Skip when CA is itself
  // the CSE scenario (the CSE cell then computes it) and in persistent mode
  // (the leader pre-stages the canonical CA bin into the slot instead).
  // NOTE: do NOT gate on datamodule1.CurrentAccountsNeedsCalc here. Each one-shot
  // worker process zaps its ResultDictionary (fresh BVEE walk), so it must
  // (re)DISCOVER the CA tuples FIRST -- exactly as the IDE reference does in its
  // fresh calc -- to get byte-identical BVEE index ordering. CurrentAccountsNeedsCalc
  // returns false as soon as a CA bin is staged in the (per-gate SHARED) workpath,
  // which made later cells skip the forced-CA pass and discover CA tuples out of
  // order -> dependent-scenario bins byte-DIFFered from the IDE (values identical,
  // slot order shifted). Recomputing CA per cell is cheap and restores byte-parity.
  // CurrentAccountsPassRuns: the same test MainForm.CalculateLEAP makes, on the one switch
  // (gl.SkipCAInScenarios, LEAPUtil.InitScenarios). Main 3862a65 turned calculate-CA-once off and
  // taught the IDE's two sites to consult it, but not this mirror: every one-shot cell still
  // calculated Current Accounts a second time, wrote a Results-S1R<r>.bin that Leap.exe no longer
  // writes (and that Leap.exe's display, wherever the file lands, reads every scenario's base years
  // from - see NewReadResult), and ran its own scenario second where the IDE runs it first.
  CARan := False;
  if (GConfig.RunMode <> rmPersistent)
     and (gl.CSEScenarioID <> CurrentAccountsID)
     and CurrentAccountsPassRuns then
    begin
      // Force a GENUINE CA recompute. The prestage step (PrestageMarkCalculated)
      // marks CA's regions RegIsCalculated=true whenever a CA bin already sits in
      // the workpath -- which it does from a prior cell in the per-gate SHARED
      // workpath. MainCalculation(CA) then SKIPS its per-region year loop, leaving
      // fossil RemainingStockGJ at the UNDEPLETED base seed; SnapshotCABoundaryStock
      // captures that wrong stock, and scenarios that seed from it (TranCalc.
      // GetBaseYearStocks) get a stock that differs from the IDE (which recomputes
      // CA fresh). Clearing the flags makes CA truly recompute + deplete, so the
      // snapshot -- and every dependent scenario's resource stock -- matches the IDE.
      var caFlagIdx: integer := GetScenario(CurrentAccountsID).Index;
      for var caRgn: integer := 0 to High(ScenarioArray[caFlagIdx].RegIsCalculated) do
        ScenarioArray[caFlagIdx].RegIsCalculated[caRgn] := False;
      ScenarioArray[caFlagIdx].Calculating := True;
      GSession.CtxScenarioID := CurrentAccountsID;   // for a crash report to name
      GSession.CtxRegionID := -1;                    // this pass covers every region
      try
        try
          SetUpScenarioGWPs(CurrentAccountsID);
          RunSw := TStopwatch.StartNew;
          LogErr(Format('> MainCalculation S=%d (calculate-CA-once forced pass)',
            [CurrentAccountsID]));
          MainCalculation(CurrentAccountsID, True, GSession.AllZap);
          RunSw.Stop;
          GSession.TotalCalcMs := GSession.TotalCalcMs + RunSw.ElapsedMilliseconds;
          LogErr(Format('< MainCalculation S=%d CA pass (%d ms)',
            [CurrentAccountsID, RunSw.ElapsedMilliseconds]));
          CARan := True;
        except
          on E: Exception do
            begin
              LogErrWithStack('MainCalculation calculate-CA-once pass FAILED -- continuing', E);
              EmitStructuredErrorIfELEAPError(E, CurrentAccountsID);
            end;
        end;
      finally
        ScenarioArray[GetScenario(CurrentAccountsID).Index].Calculating := False;
        GSession.CtxScenarioID := -1;
        GSession.CtxRegionID := -1;
      end;
    end;

  for PartIdx := 0 to High(GConfig.ScenIDs) do
  begin
    if GConfig.RunMode = rmPersistent then
        begin
          LogErr(Format('persistent: SKIPPING initial calc for S=%d (leader-dispatched)',
                        [GConfig.ScenIDs[PartIdx]]));
          Continue;
        end;
        RunOne := GConfig.ScenIDs[PartIdx];
        // IsFirstScen mirrors the IDE: consumed by the CA forced pass when it
        // ran; otherwise by the CSE cell at position 0 (pre-2026.7 behavior).
        IsFirstScen := (not CARan) and (PartIdx = 0) and (RunOne = GSession.CSEID);
        ScenarioArray[GetScenario(RunOne).Index].Calculating := True;
        GSession.CtxScenarioID := RunOne;   // for a crash report to name
        GSession.CtxRegionID := -1;         // a one-shot cell computes every region
        try
          try
            SetUpScenarioGWPs(RunOne);
            RunSw := TStopwatch.StartNew;
            LogErr(Format('> MainCalculation S=%d IsFirst=%d (cell %d/%d)',
              [RunOne, Ord(IsFirstScen), PartIdx + 1, Length(GConfig.ScenIDs)]));
            // See the persistent path: --test-crash must work here too, or it can
            // only be exercised through the IDE.
            if GConfig.TestCrash then
              TestCrashOutermost;
            // Same claim as the persistent path: a one-shot run computes every
            // region it holds for this scenario.
            for var ecx := 0 to High(UsedRegionArray) do
              ExprCacheNoteCellComputed(RunOne, UsedRegionArray[ecx]);
            MainCalculation(RunOne, IsFirstScen, GSession.AllZap);
            RunSw.Stop;
            GSession.TotalCalcMs := GSession.TotalCalcMs + RunSw.ElapsedMilliseconds;
            LogErr(Format('< MainCalculation S=%d (%d ms)',
              [RunOne, RunSw.ElapsedMilliseconds]));
          except
            on E: Exception do
              begin
                LogErrWithStack(
                  Format('MainCalculation S=%d (cell %d/%d) FAILED -- continuing to next scenario',
                    [RunOne, PartIdx + 1, Length(GConfig.ScenIDs)]), E);
                // STRERR: lets a parent leader (when running this as
                // a one-shot inside a TLeader pool) propagate the
                // structured error fields up to the IDE.
                EmitStructuredErrorIfELEAPError(E, RunOne);
              end;
          end;
        finally
          ScenarioArray[GetScenario(RunOne).Index].Calculating := False;
          GSession.CtxScenarioID := -1;
          GSession.CtxRegionID := -1;
        end;
      end;
    GSession.TotalSw.Stop;
    LogErr(Format('all scenarios complete: %d cells, total %d ms (calc %d ms)',
      [Length(GConfig.ScenIDs), GSession.TotalSw.ElapsedMilliseconds, GSession.TotalCalcMs]));
    FlushDiagJson(IncludeTrailingPathDelimiter(GConfig.WorkPath) + 'Diag.json');

end;


// --- RunStartupIndicators: post-calc CalcIndicators ---
procedure RunStartupIndicators;
begin
  RunCalcIndicatorsFor(GConfig.ScenIDs);
end;


// --- RunPersistentCalcServer (sub-phases; HOST-PARITY.md) ---

function ExprCacheExportFolder: string;
// Beside the dictionary snapshot, in the shared work path the IDE can read, and
// per-PID so N workers never collide.
begin
  Result := IncludeTrailingPathDelimiter(GConfig.WorkPath) +
    Format('post_calc_pid%d.exprcache', [GetCurrentProcessId]);
end;

procedure ExportExprCacheAdditions(const Why: string);
begin
  if GConfig.ExprCacheFolder = '' then Exit;
  try
    // Log the hit rate from inside the worker. In parallel mode this is where the
    // cache either earns its keep or does not, and the IDE cannot see it. Inside the
    // try: reporting is diagnostics, and a fault in it must not escape the FLUSH
    // handler and take the worker down. Bug 549. CGH 2026-11-03
    ExprCacheReport('worker cells');
    LogErr('expression cache at ' + Why + ': ' + ExprCacheCounts);
    ExprCacheExportAdditions(ExprCacheExportFolder, GConfig.ExprCacheGen);
    LogErr(Format('persistent: %s exported expression cache additions to %s',
      [Why, ExprCacheExportFolder]));
  except
    // Never fatal. The additions are an optimisation; losing them costs the next
    // run some re-evaluation and nothing else.
    on E: Exception do
      LogErr(Format('persistent: %s ExprCacheExportAdditions failed: %s: %s',
        [Why, E.ClassName, E.Message]));
  end;
end;

procedure PersistentHandleFlush;
var
  SnapPath: string;
begin
  SnapPath := IncludeTrailingPathDelimiter(GConfig.WorkPath) +
    Format('post_calc_pid%d.dictsnap', [GetCurrentProcessId]);
  try
    CalcDictSnapshot.WriteSnapshot(SnapPath);
    LogErr('persistent: FLUSH wrote snapshot ' + SnapPath);
  except
    on E: Exception do
      LogErr(Format('persistent: FLUSH WriteSnapshot failed: %s: %s',
        [E.ClassName, E.Message]));
  end;
  // Same moment, same reason: this is the one point where the IDE has asked for
  // everything this worker knows, and it collects both files in one pass.
  ExportExprCacheAdditions('FLUSH');
  WritePersistentLine(cMsgFlushed);
end;

procedure LogPersistentCalcFailure(const SID: Integer; const Where: string; E: Exception);
var
  efH: THandle;
  efAnsi: AnsiString;
  efBW: DWORD;
  ProtocolMsg: string;
begin
  // HOST-PARITY.md#persistent-errors-log
  try
    efH := CreateFileW(
      PWideChar(IncludeTrailingPathDelimiter(GConfig.WorkPath) + 'persistent_errors.log'),
      GENERIC_WRITE, FILE_SHARE_READ, nil,
      OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    if efH <> INVALID_HANDLE_VALUE then
    begin
      SetFilePointer(efH, 0, nil, FILE_END);
      efAnsi := AnsiString(Format('=== ERROR S=%d [%s] %s: %s'#13#10,
        [SID, Where, E.ClassName, E.Message]));
      WriteFile(efH, efAnsi[1], Length(efAnsi), efBW, nil);
      CloseHandle(efH);
    end;
  except
  end;
  LogErrWithStack(Format('persistent: S=%d FAILED at [%s]', [SID, Where]), E);

  // EXACTLY ONE TERMINAL LINE PER CELL. STRERR: and ERROR: are BOTH terminal --
  // each one ends the cell and frees the slot at the leader -- so sending both
  // for a single failure hands the leader a spare terminal line with no cell
  // left to belong to.
  //
  // That spare line is not harmless. The leader frees the slot on the STRERR,
  // immediately assigns the next queued cell to that now-idle worker, and then
  // the ERROR: arrives and is applied to the slot's CURRENT cell -- a different,
  // perfectly healthy scenario, which is marked failed carrying the first
  // scenario's error text.
  //
  // Diagnosed 2026-08-28 on "Time Slice Demo": "Bad Scenario" (S=12) fails for
  // real, and its second terminal line landed on "CO2 $50" (S=7), which had
  // solved cleanly. It only bites when cells outnumber workers -- with a cell
  // waiting there is something to reassign into the freed slot. That matches
  // the evidence exactly: a 10-cell run failed CO2 $50 every time, a 3-cell
  // run of the same scenarios passed it, and serial never saw it.
  //
  // So: ERROR: is now the FALLBACK, sent only when no STRERR went out (a
  // non-ELEAPError, or a STRERR that failed to serialise).
  if not EmitStructuredErrorIfELEAPError(E, SID) then
    begin
      // ELEAPError carries its text in Headline, not Exception.Message (see
      // LogErrWithStack above) -- one raised the conventional way in this
      // codebase (Headline set, Messagestring left '') has a BLANK .Message,
      // so without this the user gets a bare "[MainCalculation] " and no
      // message at all.
      ProtocolMsg := E.Message;
      if E is ELEAPError then
        begin
          if Trim(ELEAPError(E).Headline) <> '' then
            ProtocolMsg := ELEAPError(E).Headline;
          if (Trim(E.Message) <> '') and (Trim(E.Message) <> Trim(ProtocolMsg)) then
            ProtocolMsg := ProtocolMsg + ' | ' + E.Message;
        end;
      WritePersistentLine(FormatErrorMsg(SID, Format('[%s] %s', [Where, ProtocolMsg])));
    end;
end;

// Are scenario ScenID's results already present in the workpath for this region?
// (Written by the IDE or a prior on-demand pass, or, since bug 613, saved with the
// area and listed by the IDE: ResolveBinFileName looks in both places.) RID = -1 (region-coupled) -> require a bin for EVERY used
// region. This is the signal that lets ExecutePersistentCalcCell skip an on-demand
// prerequisite pass in production (where CA / the CSE reference are always staged)
// and run it only for a standalone client that never staged them.
function PersistentScenarioResultsPresent(const ScenID, RID: Integer): Boolean;
var
  r: Integer;
begin
  if RID >= 0 then
    Result := FileExists(ResolveBinFileName(ScenID, RID))
  else
  begin
    Result := True;
    for r := 0 to High(UsedRegionArray) do
      if not FileExists(ResolveBinFileName(ScenID, UsedRegionArray[r])) then
      begin
        Result := False;
        Break;
      end;
  end;
end;

var
  // Protocol invariant (2026-07-30): one CALC -> exactly ONE terminal line
  // (STATUS:CalculationDone or ERROR). The on-demand prerequisite recursion
  // below re-enters this routine; without the depth gate each frame emitted
  // its own terminal line, the leader (which attributes terminal lines to the
  // slot's current cell, not to the scenario id in the message) marked the
  // DEPENDENT cell done when the CA frame finished, and the next CALC it sent
  // landed mid-calc where PollStopRequested destroys every non-STOP stdin
  // line -- from there every terminal line was attributed one cell behind.
  // Only depth 1 speaks on stdout.
  GCalcCellDepth: Integer = 0;
  // Inner-frame failure summary for the outer frame's single ERROR line.
  GPrereqFailMsg: string = '';

function ExecutePersistentCalcCell(const SID, BatchRID: Integer;
  var FirstCalcInSession: Boolean; var CurrentRegionID: Integer): Boolean;
var
  Where: string;
  SIdx: Integer;
  // CalcSw is NOT profiling -- its elapsed time goes back to the leader in the
  // status-done message. The swap/open/total stopwatches that sat beside it fed
  // tleader_prof.log only, and went with it. CGH 2026-08-13
  CalcSw: TStopwatch;
  bsx, brx: Integer;
  IsTarget: Boolean;
  nidx, rr: Integer;
  PrevCtxSID, PrevCtxRID: Integer;

  // The failure path for the two exception kinds this cell CATCHES. Shared by
  // both `on` clauses below, because Pascal has no way to name two classes in
  // one clause and the alternative -- catching Exception and re-raising what
  // we do not want -- would defeat the whole point: by the time a handler has
  // run, the frames between the raise and here are gone, so a re-raised defect
  // arrives at madExcept with no call stack. CGH 2026-08-12
  procedure HandleCaughtCellFailure(E: Exception);
  begin
    if SIdx >= 0 then
      try
        ScenarioArray[SIdx].Calculating := False;
      except
      end;
    if GCalcCellDepth > 1 then
    begin
      // Prerequisite frame: no stdout protocol traffic. Record the failure
      // for the outer frame's single ERROR line; stderr keeps the detail.
      GPrereqFailMsg := Format('[%s] %s: %s', [Where, E.ClassName, E.Message]);
      LogErrWithStack(Format('persistent: prerequisite S=%d FAILED at [%s] -- dependent cell will abort',
        [SID, Where]), E);
    end
    else
      LogPersistentCalcFailure(SID, Where, E);
  end;

begin
  Result := False;
  Where := 'unknown';
  SIdx := GetScenario(SID).Index;
  Inc(GCalcCellDepth);
  // Name this cell in any crash report raised below. Saved and restored
  // rather than set and cleared, because this routine recurses to compute an
  // absent prerequisite -- and the failure of a nested CA pass belongs to CA,
  // not to the cell that asked for it.
  PrevCtxSID := GSession.CtxScenarioID;
  PrevCtxRID := GSession.CtxRegionID;
  GSession.CtxScenarioID := SID;
  GSession.CtxRegionID := BatchRID;
  try

  // A CALC for a scenario this worker has never heard of. Refused here, by ID,
  // rather than left to fail somewhere below: every per-scenario array in the
  // process is sized from the scenario set this worker opened, so a stranger's
  // ID indexes past the end of whichever one is touched first -- and with range
  // checking off in this project that surfaces as an access violation naming an
  // address, not a scenario.
  //
  // How a stranger arrives: each slot is staged from the LAST SAVED area folder
  // (MainForm.pas:4429), so a scenario created in the IDE's work folder after
  // the area was last saved reaches no worker at all. The retrospective MACC's
  // temporary MACC$<parent> scenarios are exactly that -- made in pass 2 and
  // deleted again at the end of it, never saved -- which is how every worker
  // came to fail one of them at once.
  //
  // A defect, not a modelling error, so it is deliberately a plain Exception:
  // the dispatch should not have happened, and the crash report is the point.
  // GetScenario returns ID = -1 for an unknown scenario and a real Index for
  // every scenario the worker does hold, Current Accounts included, so this
  // cannot fire on the CA prerequisite computed below. CGH 2026-08-17
  if GetScenario(SID).ID = -1 then
  begin
    Where := 'unknown scenario';
    raise Exception.CreateFmt('scenario %d is not in the area this worker opened (%d scenarios staged from ' +
      'the last saved area folder), so it cannot be calculated', [SID, Length(ScenarioArray)]);
  end;

  // calc-CA-once + CSE robustness (2026.7): a projection scenario has two in-session
  // prerequisites that the one-shot path auto-computes (forced-CA pass + CSE-first
  // auto-prepend) but a bare persistent CALC: does not. In production the IDE leader
  // computes and pre-stages both, so these guards are a no-op (byte-parity preserved).
  // A standalone persistent client -- or the bench warm lanes -- may drive CALC: for a
  // single dependent scenario WITHOUT them, silently yielding wrong values. Guarantee
  // correctness in every mode by computing each absent prerequisite on-demand FIRST,
  // in dependency order (CA, then the CSE reference), matching the IDE / one-shot order.
  if SID <> CurrentAccountsID then
  begin
    // (1) Current Accounts: dependent scenarios read CA-year results via the
    // NewReadResult redirect from the CA bin and seed fossil reserves / capacity from
    // the CA boundary snapshot taken during the CA calc. Compute if absent.
    if ScenarioSkipsCAYears(SID) and (not PersistentScenarioResultsPresent(CurrentAccountsID, BatchRID)) then
    begin
      LogErr(Format('persistent: CA results absent for dependent S=%d R=%d -> ' +
        'computing Current Accounts (S=%d) on-demand first', [SID, BatchRID, CurrentAccountsID]));
      if not ExecutePersistentCalcCell(CurrentAccountsID, BatchRID, FirstCalcInSession, CurrentRegionID) then
      begin
        // A dependent scenario computed against a failed CA would be silently
        // wrong -- abort THIS cell instead. Only the outermost frame speaks.
        GPrereqFailMsg := Format('prerequisite Current Accounts (S=%d) failed: %s',
          [CurrentAccountsID, GPrereqFailMsg]);
        if GCalcCellDepth = 1 then
          WritePersistentLine(FormatErrorMsg(SID, GPrereqFailMsg));
        Exit;
      end;
    end;
    // (2) CSE reference scenario (e.g. Baseline): branches using the cost-of-saved-
    // energy method compute costs relative to gl.CSEScenarioID, which must be
    // computed IN-SESSION (the IDE gates on it being set to calculate -- MainForm.pas
    // :4763 -- then computes it at :4772; staging only its bin is NOT enough, the CSE
    // math reads the reference from in-flight calc state). One-shot auto-prepends it;
    // the persistent path must too. Computing it recurses into (1) so CA lands first.
    if (gl.CSEScenarioID > 0) and (gl.CSEScenarioID <> CurrentAccountsID)
       and (SID <> gl.CSEScenarioID)
       and (not PersistentScenarioResultsPresent(gl.CSEScenarioID, BatchRID)) then
    begin
      LogErr(Format('persistent: CSE reference S=%d results absent for dependent S=%d R=%d -> ' +
        'computing CSE reference on-demand first', [gl.CSEScenarioID, SID, BatchRID]));
      if not ExecutePersistentCalcCell(gl.CSEScenarioID, BatchRID, FirstCalcInSession, CurrentRegionID) then
      begin
        GPrereqFailMsg := Format('prerequisite CSE reference scenario (S=%d) failed: %s',
          [gl.CSEScenarioID, GPrereqFailMsg]);
        if GCalcCellDepth = 1 then
          WritePersistentLine(FormatErrorMsg(SID, GPrereqFailMsg));
        Exit;
      end;
    end;
  end;
  try
    if (BatchRID >= 0) and (BatchRID <> CurrentRegionID) then
    begin
      Where := 'SetActiveRegion';
      SetActiveRegion(BatchRID);
      CurrentRegionID := BatchRID;
    end;
    // --test-crash: raise a deliberate exception in the middle of a cell, so the
    // whole failure path can be exercised on demand -- LogErrWithStack, the
    // structured error, the leader's retry, and (once it exists) the crash
    // report handed back to the IDE. The IDE has Help > TestError for exactly
    // this reason; a worker had no equivalent, so the reporting chain could only
    // be tested by waiting for a real defect. Never set in normal operation:
    // nothing passes it but a developer and the gate. CGH 2026-08-11
    if GConfig.TestCrash then
      begin
        Where := 'test-crash';
        // Through the helpers, not an inline raise: this is the path the IDE
        // actually drives, so it is the one whose test crash needs to sit
        // several frames down. Raising here would report a stack starting at
        // this routine -- correct, but it would prove nothing about whether
        // deeper frames survive.
        TestCrashOutermost;
      end;
    Where := 'FastTurnOnScenariosExclusively';
    if SIdx >= 0 then
      ScenarioArray[SIdx].IncludeInResults := True;
    gl.NumCalcScenarios := 0;
    for nidx := 0 to High(ScenarioArray) do
      if ScenarioArray[nidx].IncludeInResults
         and (ScenarioArray[nidx].ID <> CurrentAccountsID) then
        Inc(gl.NumCalcScenarios);

    Where := 'OpenBinaryResults (assign BinFile for newly-IIR scenarios)';
    // HOST-PARITY.md#open-binary-per-calc #shared-workpath-race
    for bsx := 0 to High(ScenarioArray) do
      for brx := 0 to High(UsedRegionArray) do
      begin
        IsTarget := (ScenarioArray[bsx].ID = SID) and
          ((BatchRID < 0) or (UsedRegionArray[brx] = BatchRID));
        if IsTarget then
          ScenarioArray[bsx].RegIsCalculated[brx] := False
        else
          ScenarioArray[bsx].RegIsCalculated[brx] := True;
      end;
    GSession.AllZap := OpenBinaryResults(False);

    Where := 'BeforeScenario hook';
    if SIdx >= 0 then
      ScenarioArray[SIdx].Calculating := True;

    Where := 'SetUpScenarioGWPs';
    SetUpScenarioGWPs(SID);

    BeginDiagUnit;   // diag capture: one set per persistent cell
    // One CALC message is one calculation, so it gets the same volatile purge
    // the IDE runs per CalculateLEAP. Without it a cell would inherit the
    // previous cell's values for expressions that read a calculated RESULT --
    // results the previous cell has just changed, and which no edit would ever
    // invalidate. CGH 2026-08-10
    ExprCachePurgeVolatile;
    // Claim the cells this CALC covers, so the export at FLUSH hands back what
    // we worked out and not the whole store we loaded. BatchRID < 0 means the
    // cell is the scenario across every region we hold.
    // ...except for a stochastic run scenario, whose values are its own and die with it.
    if not IsStochasticRunScenario(SID) then
      if BatchRID >= 0 then
        ExprCacheNoteCellComputed(SID, BatchRID)
      else
        for bsx := 0 to High(UsedRegionArray) do
          ExprCacheNoteCellComputed(SID, UsedRegionArray[bsx]);
    CalcSw := TStopwatch.StartNew;
    Where := 'MainCalculation';
    try
      // Stochastic: this cell's run number and seed, from the scenario row the IDE snapshotted
      // (0 for a real scenario). Set here, after any prerequisite cell has run. CGH 2026-10-25
      if SIdx >= 0 then
        begin
          StochasticRunIndex := ScenarioArray[SIdx].RunIndex;
          StochasticSeed := ScenarioArray[SIdx].RandomSeed;
          StochasticLatinRuns := StochasticLatinRunCount;
        end
      else
        StochasticRunIndex := 0;
      // HOST-PARITY.md#first-calc-is-first-scen
      MainCalculation(SID, FirstCalcInSession, GSession.AllZap);
      FirstCalcInSession := False;
    finally
      if SIdx >= 0 then
        ScenarioArray[SIdx].Calculating := False;
      // Stochastic: the run's samples go to a file in the work folder, one per cell, that the IDE
      // joins with the run's bins (StochasticStats.KeepStochasticRunBins)
      if StochasticRunIndex > 0 then
        FlushVarySamples(IncludeTrailingPathDelimiter(GConfig.WorkPath) + Format('Samples-S%dC%d.bin', [SID, BatchRID + 1]))
      else
        ClearVarySamples;
    end;
    CalcSw.Stop;

    // A stochastic run does its IBC step here, in the worker, rather than in the IDE after the
    // batch: IBC.EXE on this cell's input files, then its results into the run scenario's
    // Indicator expressions in this worker's copy of the area. The run scenario dies with the
    // batch, so nothing of that has to go back; only the indicator values below, in the bin.
    // Base scenarios keep the IDE's IBC step (Current Accounts' expressions come from the
    // first of them). An IBC error fails the run, as in serial. CGH 2026-10-31
    if (StochasticRunIndex > 0) and gl.UseIBC then
    begin
      Where := 'IBC';
      IBCRunForCell(SID, BatchRID);
      IBCReadBackForCell(SID, BatchRID);
    end;

    // Only for a stochastic run. The indicators of every other scenario are calculated by LEAP
    // itself once all the scenarios are finished, and what a worker worked out was thrown away.
    // It must not even try: an indicator may read the results of another scenario, which another
    // worker may still be calculating. CGH 2026-12-17
    if gl.IncIndicators and (StochasticRunIndex > 0) then
    begin
      Where := 'CalcIndicators';
      CalcIndicators(SID); // a run's indicators are its results: a failure fails the run
      // ... and into the run's bin, which is what the IDE keeps of a run (StochasticStats)
      Where := 'WriteRunIndicatorResultsForCell';
      if WriteRunIndicatorResultsForCell(SID, BatchRID) = 0 then
        LogErr(Format('persistent: S=%d R=%d: the run bin was not found for its indicators', [SID, BatchRID]));
    end;

    if SIdx >= 0 then
      for rr := 0 to High(ScenarioArray[SIdx].RegIsCalculated) do
        ScenarioArray[SIdx].RegIsCalculated[rr] := True;

    if GConfig.EmitDiagnostics then
      if BatchRID >= 0 then
        FlushDiagJson(IncludeTrailingPathDelimiter(GConfig.WorkPath) + Format('Diag-S%dR%d.json', [SID, BatchRID]))
      else
        FlushDiagJson(IncludeTrailingPathDelimiter(GConfig.WorkPath) + Format('Diag-S%d.json', [SID]));

    // Drop this scenario's NEMO handshake database now that its results have
    // been read back into the bins. A slot is not one scenario: N is capped at
    // the cell count but never raised, so 5 cells over 4 slots means one worker
    // solves two -- and with the warm pool a slot outlives the Calculate that
    // created it. Without this the slot keeps a ~3 MB database for every
    // scenario it has EVER solved, which is how area_slot0 came to hold both
    // NEMO_2 and NEMO_7.
    //
    // Keyed on the SID that just finished, so a prerequisite frame cannot
    // delete the database of the outer scenario still solving above it. Safe
    // to call for a non-optimized scenario: there is simply nothing to delete.
    // Success path only -- after a failure the database is what a post-mortem
    // needs, and the leader's CleanupScratch removes the whole tree anyway.
    // CGH 2026-08-15
    if not gl.KeepIntermediateResults then
      try PurgeNEMOScenarioFiles(gl.CurrentAreaPath, SID); except end;

    Result := True;
    // One terminal line per CALC: prerequisite frames (depth > 1) succeed
    // silently on stdout; only the frame answering the leader's CALC reports.
    if GCalcCellDepth = 1 then
      WritePersistentLine(FormatStatusDoneMsg(SID, CalcSw.ElapsedMilliseconds, JuliaPeakMemoryBytes div (1024 * 1024)))
    else
      LogErr(Format('persistent: prerequisite S=%d R=%d computed OK (%d ms, protocol-silent)',
        [SID, BatchRID, CalcSw.ElapsedMilliseconds]));
  // Everything is caught here, deliberately, and the classification of what is
  // a defect happens inside WriteCrashReportForException instead.
  //
  // The obvious-looking alternative -- catch only ELEAPError and let a defect
  // propagate so madExcept handles it -- was built and MEASURED on 2026-08-12,
  // and produces NO REPORT AT ALL. madExcept's automatic exception handling
  // never engages in LEAPCalc: it is a console program with no VCL Application
  // object, so the RTL handles an unhandled exception in its own frame and
  // simply prints it. Proven with both a raised exception and a genuine access
  // violation; neither wrote a file. Do not "simplify" to that shape.
  // CGH 2026-08-12
  except
    on E: Exception do
      HandleCaughtCellFailure(E);
  end;
  finally
    Dec(GCalcCellDepth);
    GSession.CtxScenarioID := PrevCtxSID;
    GSession.CtxRegionID := PrevCtxRID;
  end;
end;

var
  // Tables closed by RELEASE, to be re-opened by REOPEN. Held across the two
  // messages because that is exactly the window in which this worker owns no
  // open area at all.
  GReleasedTables: TArray<TDataSet>;

// --- RESTAGE: pick up an edited model without dying and being respawned ---
//
// A persistent worker holds the model it opened at spawn. Until now the only
// way to give it different data was to kill it and start another one, which
// cost a full process start plus everything after it -- measured at 5.1-7.3 s
// for a pool of ten on Africa, of which the area open is only 1.3 s. Nothing
// about the PROCESS is invalidated by an edit, so nothing about the process
// needs to be thrown away.
//
// Two messages rather than one, because NexusDB holds the area folder open
// through the SESSION and the manager cannot copy over files this process has
// not let go of yet:
//
//   RELEASE  -> close every open dataset + the session's inactive tables and
//               folders, reply RELEASED, and wait. The DICTIONARY's own tables
//               stay active and therefore stay open: a dictionary changes with
//               a LEAP version, never with a model edit, so it is never
//               restaged and never re-read.
//   REOPEN   -> re-run the startup tail and reply READY.
//
// REOPEN calls the same procedures, in the same order, that RunLEAPCalc calls
// after InitWorkerSession. That is deliberate and worth keeping: any divergence
// between "ready at spawn" and "ready after a reload" is a chance for the two
// to compute different answers from the same model, which is the failure mode
// this subsystem can least afford. One sequence, used twice. CGH 2026-08-18
// Plus the linked-data cache read that InitWorkerSession does inside InitCloudDataSets, since
// a restage brings a new LEAPCache.txt (bug 568). CGH 2026-11-03
procedure PersistentHandleRelease;
var
  Closed: Integer;

  procedure CloseOwnedDataSets(Owner: TComponent);
  var
    c: Integer;
    DS: TDataSet;
  begin
    if Owner = nil then Exit;
    // Every dataset, not just every table: one open query keeps its underlying
    // table ACTIVE, and CloseInactiveTables only releases inactive ones. Same
    // reasoning as MainForm.SnapshotLiveTablesForWorkers, which is the IDE
    // side of this identical problem.
    for c := 0 to Owner.ComponentCount - 1 do
      if (Owner.Components[c] is TDataSet) and TDataSet(Owner.Components[c]).Active then
      begin
        DS := TDataSet(Owner.Components[c]);
        // Remember the TABLES so REOPEN can put them back. They were opened by
        // their own Active property when the database connected, and nothing in
        // the re-open sequence opens them again -- OpenAreaForCalc's very first
        // step reads globals straight out of StaticData and ASSUMES it is open.
        // Without this the whole pool died there on every reload:
        // "StaticData: Cannot perform this operation on a closed dataset",
        // ten identical crash reports, one per worker. CGH 2026-08-19
        //
        // Queries are deliberately NOT reopened, matching the IDE: reopening one
        // would re-run whatever SQL happened to be sitting in it.
        if DS is TnxTable then
        begin
          SetLength(GReleasedTables, Length(GReleasedTables) + 1);
          GReleasedTables[High(GReleasedTables)] := DS;
        end;
        try
          DS.Close;
          Inc(Closed);
        except
        end;
      end;
  end;

begin
  Closed := 0;
  SetLength(GReleasedTables, 0);
  try
    CloseBinaryResults;
    CloseOwnedDataSets(datamodule1);
    CloseOwnedDataSets(ResultsModule);
    Dictionary.CloseSessionFiles;
    LogErr(Format('RELEASE: closed %d datasets, released area files', [Closed]));
    WritePersistentLine(cMsgReleased);
  except
    on E: Exception do
      begin
        // No RELEASED: the manager waits, times out, and falls back to killing
        // and respawning us -- today's behaviour, which is always available and
        // always correct. Saying nothing is safer than claiming a release we
        // did not achieve, because the manager would then copy over files we
        // still hold and the copies would fail silently.
        LogErrWithStack('RELEASE FAILED -- manager will fall back to respawn', E);
        WritePersistentLine(cMsgError + '0:RELEASE failed: ' + E.Message);
      end;
  end;
end;

procedure PersistentHandleReopen(const Body: string);
// Body is whatever followed 'REOPEN', empty or ':<expression-cache-generation>'.
var
  Sw: TStopwatch;
  NewGen: UInt64;
  k: Integer;
begin
  try
    Sw := TStopwatch.StartNew;
    // Re-arm the expression value cache BEFORE the area opens, for the same
    // reason the spawn path does it there: OpenAreaForCalc is what asks for the
    // load. The IDE stamps a new generation every calculation, so a worker that
    // kept the one from its spawn would be judged out of date on the next claim
    // and killed -- the reload would have bought nothing.
    if (Body <> '') and TryStrToUInt64(Body, NewGen) then
      begin
        GConfig.ExprCacheGen := NewGen;
        LogErr(Format('REOPEN: expression cache generation now %u', [NewGen]));
      end;
    // Forget every expression value this worker worked out or loaded before. A re-read means the
    // model was edited: the IDE dropped the values the edit affects and published the rest, but
    // this process still held its own copies, and nothing on this path removed them -- the
    // validity fingerprint covers structure and settings, not the text of an expression. So a
    // worker that had already calculated a scenario served the pre-edit values for it, and the
    // results did not change after the edit. Emptied here, the worker is in the state of one
    // just started: OpenAreaForCalc asks for the load, and what comes back is what the IDE
    // still believes. CGH 2026-12-14
    ExprCacheClearAll('model re-read by a calculation worker');
    // Put back exactly what RELEASE closed, before anything reads from it.
    // These now open onto the REPLACED files, which is the whole point of the
    // exercise.
    for k := 0 to High(GReleasedTables) do
      if (GReleasedTables[k] <> nil) and (not GReleasedTables[k].Active) then
        GReleasedTables[k].Open;
    LogErr(Format('REOPEN: re-opened %d tables closed by RELEASE', [Length(GReleasedTables)]));
    SetLength(GReleasedTables, 0);
    OpenAreaForCalcHost;
    // The linked-data cache (Excel and Cloud Data Server values) is read by InitCloudDataSets at
    // spawn and by nothing in the re-read sequence. The restage has just copied the IDE's current
    // LEAPCache.txt over this slot's (TLeader.CopyLinkedDataCache), so without this a worker
    // reopened after a workbook refresh kept the values it was spawned with: the scenarios came
    // out from old numbers while Current Accounts used the new ones. LoadExcelCache empties the
    // in-memory cache before it reads, so calling it again is safe. Bug 568. CGH 2026-11-03
    try
      LoadExcelCache;
    except
      on E: Exception do
        LogErr('REOPEN: LoadExcelCache failed: ' + E.Message);
    end;
    LogErr(Format('REOPEN: linked-data cache reloaded: %d entries', [Length(ExcelResultsCache)]));
    ApplyRegionOverrides;
    LoadResultSnapshots;
    PlanScenarios;
    PrepareCalcRun;
    MarkWarmupBinsForPersistent;
    Sw.Stop;
    LogErr(Format('REOPEN: model re-read and ready in %d ms', [Sw.ElapsedMilliseconds]));
    WritePersistentLine(cMsgReady);
  except
    on E: Exception do
      begin
        // Half-open is the one state we must never report as ready: the model
        // this worker would calculate from is now unknown. Say so and let the
        // manager replace us.
        LogErrWithStack('REOPEN FAILED -- worker is not usable, manager must respawn', E);
        WritePersistentLine(cMsgError + '0:REOPEN failed: ' + E.Message);
      end;
  end;
end;

procedure ReportJuliaPeakToLeader(const PeakMB: Int64);
begin
  WritePersistentLine(cMsgStatusJuliaMem + IntToStr(PeakMB));
end;

procedure RunPersistentCalcServer;
var
  FirstCalcInSession: Boolean;
  CurrentRegionID: Integer;
  AtEof: Boolean;
  Line: string;
  BatchIDs: TArray<Integer>;
  BatchRID: Integer;
  I: Integer;
begin
  LogErr('persistent mode: entering CALC loop on stdin');
  JuliaRunReporter := ReportJuliaPeakToLeader; // LEAPUtil: each NEMO run's peak memory, to the leader
  WritePersistentLine(cMsgReady);

  FirstCalcInSession := True;
  CurrentRegionID := -999;
  if Length(UsedRegionArray) >= 1 then
    CurrentRegionID := UsedRegionArray[0];

  while True do
  begin
    Line := ReadPersistentLine(AtEof);
    if AtEof then
    begin
      LogErr('persistent: stdin EOF, exiting loop');
      Break;
    end;
    Line := Trim(Line);
    if Line = '' then Continue;
    LogErr('persistent: rx ' + Line);

    if SameText(Line, cMsgQuit) or SameText(Line, cMsgShutdown) then
    begin
      LogErr('persistent: quit requested');
      Break;
    end;

    if SameText(Line, cMsgFlush) then
    begin
      PersistentHandleFlush;
      Continue;
    end;

    if SameText(Line, cMsgRelease) then
    begin
      PersistentHandleRelease;
      Continue;
    end;

    if SameText(Copy(Line, 1, Length(cMsgReopen)), cMsgReopen) then
    begin
      // 'REOPEN' or 'REOPEN:<generation>'. The colon is stripped here so the
      // handler sees either an empty string or the number alone.
      PersistentHandleReopen(Copy(Line, Length(cMsgReopen) + 2, MaxInt));
      Continue;
    end;

    if BeginsWithAndRemove(Line, cMsgCalculate) then
    begin
      ParseCalcBody(Line, BatchIDs, BatchRID);
      for I := 0 to High(BatchIDs) do
      begin
        // which saved results may be read where they are; see WriteSavedBinsList
        try
          ReadSavedBinsList;
        except
          on E: Exception do
            LogErr('persistent: could not read the list of saved results: ' + E.Message);
        end;
        ExecutePersistentCalcCell(BatchIDs[I], BatchRID, FirstCalcInSession, CurrentRegionID);
      end;
      Continue;
    end;

    LogErr('persistent: unrecognized message, ignoring: ' + Line);
  end;

  WritePersistentLine(cMsgGoodbye);
  LogErr('persistent: exiting CALC loop');
end;


// --- FinalizeWorker: snapshots + exit ---
procedure FinalizeWorker;
begin
  // One-shot only. A one-shot run is never sent a FLUSH, so this is its only
  // chance to hand anything back. In PERSISTENT mode the IDE has already
  // collected and deleted the export folders by the time QUIT arrives, so
  // writing again here just leaves a folder behind for the next run to find,
  // re-read and reject on its generation -- 18 folders for 6 workers, and
  // growing. CGH 2026-08-10
  if GConfig.RunMode <> rmPersistent then
    ExportExprCacheAdditions('shutdown');

  // --write-dictsnap: soft-fail persist of ResultDictionary for --dictsnap reuse.
    if GConfig.WriteDictSnapPath <> '' then
    begin
      try
        var dictEntries: Int64 := CalcDictSnapshot.WriteSnapshot(GConfig.WriteDictSnapPath);
        LogErr(Format('--write-dictsnap: wrote %d entries to %s',
                      [dictEntries, GConfig.WriteDictSnapPath]));
      except
        on E: Exception do
          LogErr(Format('--write-dictsnap: FAILED %s: %s', [E.ClassName, E.Message]));
      end;
    end;

    CloseBinaryResults;

  LogErr(Format('first-chance exceptions seen this run: %d', [GFirstChanceCount]));

  WriteLn(Format('OK scenarios=%d elapsed_ms=%d',
    [Length(GConfig.ScenIDs), GSession.TotalSw.ElapsedMilliseconds]));
  System.Flush(Output);
  System.Flush(ErrOutput);

  // HOST-PARITY.md#exit-process
  Winapi.Windows.ExitProcess(0);

end;

// --- PrintUsage: human-facing --help text (mirrors the file header) ---
// Printed to stdout (a human ran this by hand), then exit 0. Kept in sync with
// the header's CLI-ARGS block; the defaults shown here are the ones applied in
// ParseAndValidateConfig.
procedure PrintUsage;
begin
  WriteLn('LEAPCalc -- headless LEAP calc worker (same engine as LEAP.exe, no UI).');
  WriteLn('Opens an area, calculates scenarios/regions, writes LSB1 result bins.');
  WriteLn;
  WriteLn('QUICK START -- a manual run can be just --area; everything else defaults:');
  WriteLn('  LEAPCalc.exe --area="C:\LEAP Areas\Freedonia"');
  WriteLn;
  WriteLn('ARGS  ([default] in brackets)');
  WriteLn('  --area=PATH           REQUIRED -- area folder to calc.');
  WriteLn('  --dicpath=PATH        dictionary folder.             [%TEMP%\_LEAPDictionaryNX0]');
  WriteLn('  --scenario=N|ALL|CSV  scenario(s); ALL = every IncludeInResults, CSE first.   [ALL]');
  WriteLn('  --regions=ALL|CSV     region(s).                     [area''s saved selection]');
  WriteLn('  --workpath=PATH       output dir for Results-S<id>R<rid>.bin.');
  WriteLn('                        [%TEMP%\LEAPCalc_<area>_<timestamp>]');
  WriteLn('  --first-region=N      area-level "first" region (region-independent exprs).   [1]');
  WriteLn('  --persistent          stay alive as a stdin CALC server.            [one-shot]');
  WriteLn('  --emit-diagnostics=1  DIAG: stdout lines + <workpath>\Diag*.json.         [off]');
  WriteLn('  --gurobi-lic=0|1      solver licence status, mirrors what the IDE probed via Julia.');
  WriteLn('  --mosek-lic=0|1       Omit to probe locally. Changes which SOLVER is used, so the');
  WriteLn('                        leader forwards both: without them Gurobi/MOSEK read as not');
  WriteLn('                        installed and optimized scenarios fall back to HiGHS.');
  WriteLn('  --insuf-cap=0|1|2     insufficient-capacity handling, mirrors the IDE''s Settings');
  WriteLn('                        choice: 0=error, 1=warn+continue, 2=error in NEMO.      [0]');
  WriteLn('  --pack-dict           pack the --dicpath folder''s NexusDB tables before opening');
  WriteLn('                        them (rebuilds string-index keys for THIS machine''s NLS).');
  WriteLn('                        Needed the first time a dictionary lands on a machine with');
  WriteLn('                        a different Windows NLS version (e.g. a cloud worker).');
  WriteLn('                        Idempotent: packs only tables that need it.          [off]');
  WriteLn('  --pack-area           same repair for the --area folder.                   [off]');
  WriteLn('  --help, -h            print this usage and exit.');
  WriteLn('  --build-stamp         print this build''s source stamp and exit. LEAP.exe runs');
  WriteLn('                        this to confirm the worker matches it before dispatching');
  WriteLn('                        parallel calc; on a mismatch it calculates serially.');
  WriteLn;
  WriteLn('ADVANCED -- you rarely need these; only --dictsnap matters in production:');
  WriteLn('  --dictsnap=PATH       result-key->slot-index map. The IDE hands one to every');
  WriteLn('                        parallel worker -> ~6x faster AND byte-identical bins');
  WriteLn('                        across workers. Omit it: the map is fresh-walked during');
  WriteLn('                        calc (the normal path). (--write-dictsnap=PATH saves one.)');
  WriteLn('  The rest is experimental or for development/inspection:');
  WriteLn('  --load-from-area      seed the map from the area saved ResultsStructure (for');
  WriteLn('                        the --dump-* tools; not normal calc).');
  WriteLn('  --dump-area-meta=PATH / --dump-bvee-map / --dump-branches / --dump-regions /');
  WriteLn('  --dump-scenarios      open the area, write the file, then exit (no calc).');
  WriteLn;
  WriteLn('HOW HEADLESS DIFFERS FROM THE IDE  (same engine -> bins byte-identical for a');
  WriteLn('normal current-version area; what differs is side effects, two of which CAN');
  WriteLn('change results):');
  WriteLn('  * Bins only, no "calculated" stamp -- the worker writes result bins but NOT the');
  WriteLn('    area''s ResultsStructure / last-calculated timestamps. So --workpath=<area>');
  WriteLn('    drops byte-identical bins in the area (it never deletes files), but the IDE');
  WriteLn('    still RE-CALCS on open unless its own bookkeeping is already current.');
  WriteLn('  * No UI -- mid-calc confirmations (CalcConfirm) are auto-answered with the default.');
  WriteLn('  * Diagnostics -- the IDE persists them to the area diagnostics.nx1 table; the');
  WriteLn('    worker has none, so --emit-diagnostics gives DIAG: lines + Diag*.json instead.');
  WriteLn('  * No calc-event VBScript hooks (e.g. "Before Transformation") -- CAN change results.');
  WriteLn('  * No old-area version migration on open -- CAN change results.');
  WriteLn;
  WriteLn('LIVE CALLERS (copy real arg sets): _scripts\LEAPCalc_prepush.ps1,');
  WriteLn('_scripts\bench_lib.ps1, CalcLeader.pas.');
  System.Flush(Output);
end;

// --- orchestrator ---
procedure RunLEAPCalc;
begin
  // Before anything else, so a crash during startup is reported as fully as one
  // during a calculation.
  InstallCrashContextCapture;
  // No cell yet. Zero is a real scenario ID, so a crash report written during
  // startup or shutdown has to say "outside a cell" rather than blame S=0.
  GSession.CtxScenarioID := -1;
  GSession.CtxRegionID := -1;
  // Print usage + exit 0 (before any DB/COM init) when there's nothing to do:
  //   * no args at all  -> the discoverable "what do I run?" path, AND
  //   * --help / -h / /? -> the universal convention.
  // Every real caller passes args, so a bare run was previously just the
  // `missing --area` error; turning it into help is strictly friendlier.
  if (ParamCount = 0) or HasArg('--help') or HasArg('-h') or HasArg('/?') then
  begin
    PrintUsage;
    Winapi.Windows.ExitProcess(0);
  end;
  // Build-stamp probe. Answered HERE -- before ParseAndValidateConfig, COM and
  // NexusDB -- so LEAP.exe's startup check costs a bare process start and needs
  // no area, no dictionary and no --workpath. Exactly one line on stdout, so the
  // caller (LEAPCalcCheck.CaptureBuildStamp) can read it without parsing.
  if HasArg('--build-stamp') then
  begin
    WriteLn(BuildStampHash);
    System.Flush(Output);
    Winapi.Windows.ExitProcess(0);
  end;
  ParseAndValidateConfig;
  ConfigurePersistentStderr;
  CoInitialize(nil);
  InitWorkerSession;
  ApplyRegionOverrides;
  LoadResultSnapshots;
  if RunDumpToolsIfRequested then
    Exit;
  PlanScenarios;
  PrepareCalcRun;
  RunOneShotScenarioLoop;
  MarkWarmupBinsForPersistent;
  // Persistent mode SKIPPED the warmup calc above (cells arrive via CALC
  // messages), so there are no results to compute indicators FROM --
  // running them here charged every spawned pool worker for an
  // indicators pass over an empty ResultDictionary at startup, and on
  // IncIndicators areas could write indicator values derived from
  // nothing. One-shot mode keeps the pass: its loop really calculated.
  if GConfig.RunMode <> rmPersistent then
    RunStartupIndicators;
  if GConfig.RunMode = rmPersistent then
    RunPersistentCalcServer;
  FinalizeWorker;
end;


// Windows EcoQoS / PowerThrottling opt-out (Win10 1709+).
// The worker is ALWAYS background -- spawned by IDE / LeapWorker /
// bench harness, never has a UI of its own. Without opting out,
// Windows ECO-throttles the worker, slowing every parallel fan-out
// in the prepush gate, bench, and IDE TLeader pool. The IDE itself
// has the same opt-out (Leap.dpr). Microsoft-documented escape
// hatch via SetProcessInformation; no priority elevation.
type
  PROCESS_POWER_THROTTLING_STATE = record
    Version: DWORD;
    ControlMask: DWORD;
    StateMask: DWORD;
  end;
const
  ProcessPowerThrottling = 4;
  PROCESS_POWER_THROTTLING_CURRENT_VERSION = 1;
  PROCESS_POWER_THROTTLING_EXECUTION_SPEED = $1;
function SetProcessInformation(hProcess: THandle;
  ProcessInformationClass: DWORD; ProcessInformation: Pointer;
  ProcessInformationLength: DWORD): BOOL; stdcall;
  external 'kernel32.dll' name 'SetProcessInformation';

var
  PowerThrottleState: PROCESS_POWER_THROTTLING_STATE;
  OSVerInfo: TOSVersionInfo;

begin
  // First statement of the program: everything LogErr reports is measured from
  // here. Note this is already some way into the process's life -- Windows has
  // loaded a 44 MB image and run every unit's initialization before reaching
  // it -- so a worker whose FIRST logged line already shows a large elapsed
  // time was slow to LOAD, not slow to open the area. That distinction is the
  // point of the stamp. CGH 2026-08-15
  GStartTick := GetTickCount;
  // Unit initialization is over -- everything from here is the program proper,
  // and exceptions in it are already reported through the crash path.
  LEAPCalcInitTrace.EndInitPhase;
  // Thread-pool warm-up, moved here out of nxPatchPPL's initialization section
  // (see the CGH 2026-08-19 note there). It has to run AFTER unit
  // initialization, not during it: starting ProcessorCount pool threads while
  // the main thread is still initializing units put several threads into
  // FastMM5's small-block arena at once, and killed 63 of 240 workers launched
  // simultaneously. Here there is nothing left to race with. CGH 2026-08-19
  nxPatchPPL_WarmThreadPool;
  // Announce arrival before doing anything else.
  //
  // The point is what an EMPTY stderr then means. A slow worker was found alive
  // with nothing written at all, which was consistent with two very different
  // stories: it had reached our code and was stuck early, or it had not reached
  // our code yet at all. With this line, silence can only mean the latter --
  // the process had not got as far as the first statement of the program, so
  // the time went into loading the 44 MB image and running unit initialization,
  // before anything LEAP controls. If instead this line is present with a large
  // stamp on the NEXT line, the delay is in our startup and the stamps say
  // which step. CGH 2026-08-15
  //
  // NOT on a query-only invocation. LEAPCalcCheck.CaptureBuildStamp runs
  // `LEAPCalc --build-stamp` with hStdError pointed at the SAME pipe as
  // hStdOutput and takes the FIRST line, so anything written to stderr before
  // the stamp is read AS the stamp -- and LEAP then reports "LEAPCalc.exe does
  // not match this version of LEAP" and disables parallel calculation, on two
  // binaries that match perfectly. The one-line-on-stdout contract of these
  // modes covers stderr too, for that reason. CGH 2026-08-15
  if not (HasArg('--build-stamp') or HasArg('--help') or HasArg('-h') or
          HasArg('/?') or (ParamCount = 0)) then
    LogErr('worker process start');
  // Disable Windows EcoQoS throttling for THIS process. TOSVersionInfo
  // is used directly (vs Vcl.TOSVersion) because LEAPCalc is a console
  // {$APPTYPE CONSOLE} program that minimizes VCL surface; the bare
  // Win32 GetVersionEx is one call, no VCL dependency.
  // ERROR_INVALID_PARAMETER on pre-Win10 is silently ignored -- this
  // is a perf optimization, not a correctness gate.
  OSVerInfo.dwOSVersionInfoSize := SizeOf(OSVerInfo);
  if GetVersionEx(OSVerInfo) and (OSVerInfo.dwMajorVersion >= 10) then
  begin
    FillChar(PowerThrottleState, SizeOf(PowerThrottleState), 0);
    PowerThrottleState.Version     := PROCESS_POWER_THROTTLING_CURRENT_VERSION;
    PowerThrottleState.ControlMask := PROCESS_POWER_THROTTLING_EXECUTION_SPEED;
    PowerThrottleState.StateMask   := 0;  // 0 = throttling OFF
    SetProcessInformation(GetCurrentProcess, ProcessPowerThrottling,
                          @PowerThrottleState, SizeOf(PowerThrottleState));
  end;
  try
    RunLEAPCalc;
    ExitCode := 0;
  except
    on E: Exception do
      begin
        // The one exception that kills the worker. Fatal=True so the crash
        // report says the process did not survive -- from the IDE's side a
        // dead worker and one that reported and carried on look the same.
        //
        // Removing this catch-all so madExcept could handle it was tried and
        // measured on 2026-08-12: madExcept never engages in this console
        // program, so the exception produced no report at all. See the cell
        // loop's except block.
        LogErrWithStack('ERR -- unhandled, worker exiting', E, True);
        try
          System.Flush(Output);
          System.Flush(ErrOutput);
        except
        end;
        // ExitProcess instead of ExitCode + return-from-main. The latter
        // runs unit Finalization which can AV in System.Rtti or NexusDB
        // cleanup and stall the harness's WaitForExit. Failures in the
        // worker are reported via LogErr to stderr; the harness sees
        // exit=1 and treats it as a non-fatal observe-mode result.
        Winapi.Windows.ExitProcess(1);
        ExitCode := 1;
      end;
  end;
end.
