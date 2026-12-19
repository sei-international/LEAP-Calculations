# LEAP Calculation Engine (LEAPCalc)

This is the source code of **LEAPCalc**, the program that carries out the calculations of
[LEAP](https://leap.sei.org), the Low Emissions Analysis Platform, developed by the
Stockholm Environment Institute (SEI).

It is published so that anyone can read how LEAP calculates its results: energy demand,
transformation, resources, emissions, costs and the links to optimization (NEMO) and to the
Integrated Benefits Calculator (IBC).

It is **not** the whole of LEAP. The LEAP program itself (the screens for building a model
and viewing results, the programming interface, the installer) is not part of this
repository. To build and use LEAP models you need LEAP, which is available from
<https://leap.sei.org>.

## What LEAPCalc Does

LEAP starts one or more copies of LEAPCalc when it calculates. Each copy opens a LEAP area
(a model), calculates the scenarios and regions it is given, and writes the results to
files that LEAP then reads. LEAPCalc has no screens of its own.

## Where to Start Reading

The calculations themselves are in three units in the `engine` folder: `DemandCalc.pas`
(demand), `TranCalc.pas` (transformation) and `ExpressionUnit.pas` (expressions, resources,
costs and emissions).
The program that runs them is `_leapcalc/LEAPCalc.dpr`. The shared constants, including the
numbers that identify variables, are in `LEAP2000.INC`.

The short summaries above the procedures and functions in `DemandCalc.pas`, `TranCalc.pas`,
`ExpressionUnit.pas`, `DM.pas`, `DictionaryModule.pas` and `Results.pas` were written by an
AI assistant from reading the code, so where a summary and the code disagree, the code is right.

## The Units

| File | Form file | Purpose |
|---|---|---|
| `LEAPBuildStamp.pas` |  | The build stamp by which LEAP checks that LEAPCalc was built from the same source. |
| `SEInxTable.pas` |  | LEAP's table component: a NexusDB table that notes when its data change. |
| `VistaAPI.pas` |  | Windows declarations and helper routines (author unknown; not used by LEAPCalc). |
| `_leapcalc/LEAPCalc.dpr` |  | The program: reads its command line, opens the area and runs the scenarios it is given. |
| `_leapcalc/LEAPCalcInitTrace.pas` |  | Records how far LEAPCalc's start-up got, so that a failure during start-up can be traced. |
| `_leapcalc/WorkerCalcUI.pas` |  | LEAPCalc's stand-in for the screens of the LEAP program: messages go to its log instead. |
| `engine/CalcBVEEHash.pas` |  | Hash function that gives each result (branch, variable and two further dimensions) its place in a results file. |
| `engine/CalcDataAccess.pas` |  | The data-access interface through which the calculations read an area's data. |
| `engine/CalcDataAccessDM.pas` |  | Implementation of the calculations' data-access interface on top of the area's data module (DM). |
| `engine/CalcDiagnostics.pas` |  | Raising calculation errors and collecting the diagnostic messages of a calculation. |
| `engine/CalcDictSnapshot.pas` |  | Saves and loads a snapshot of the results dictionary so that every LEAPCalc process indexes results alike. |
| `engine/CalcHostBootstrap.pas` |  | The start-up steps before a calculation that LEAP and LEAPCalc must carry out identically. |
| `engine/CalcOptimizationNEMO.pas` |  | Least-cost optimization with NEMO: writes the model's data, runs the solver and reads back its results. |
| `engine/CalcOrchestrator.pas` |  | Shared settings and records for dividing a calculation among several LEAPCalc processes. |
| `engine/CalcProfile.pas` |  | Optional timing and counting of the steps of a calculation, to find where time is spent. |
| `engine/CalcProgress.pas` |  | The interface through which the calculations report progress and check for a request to stop. |
| `engine/CalcResults.pas` |  | Reading and writing calculated results in LEAP's binary results files. |
| `engine/CalcResultsQuery.pas` |  | The interface through which the calculations query and total results held in tables. |
| `engine/CalcResultsQueryImpl.pas` |  | Implementation of the calculations' results-query interface on top of the results module. |
| `engine/CalcScripting.pas` |  | The interface through which the calculations reach the script engine that runs a model's scripts. |
| `engine/CalcSparseBin.pas` |  | The compressed (sparse) format of LEAP's binary results files. |
| `engine/CalcWorkerCrash.pas` |  | Crash reports written by a LEAPCalc process and read by LEAP. |
| `engine/CalcWorkerProtocol.pas` |  | The messages exchanged between LEAP and the LEAPCalc processes it starts. |
| `engine/DemandCalc.pas` |  | Demand calculations: activity levels, energy intensities, stock turnover, transport, costs and load shapes. |
| `engine/DictionaryModule.pas` | `DictionaryModule.dfm` | Data module for LEAP's dictionary: the tables that define variables, units, fuels and names. |
| `engine/Distributions.pas` |  | Probability distributions used by stochastic (Monte Carlo) calculations. |
| `engine/DM.pas` | `DM.dfm` | Data module for the open area: its data tables and the routines that read and write them. |
| `engine/ExprDependency.pas` |  | Tracks which expressions depend on which, so that saved expression values are reused only while still valid. |
| `engine/ExpressionUnit.pas` |  | Evaluates LEAP expressions and their functions, and calculates resources, costs and emissions. |
| `engine/ExprValueStore.pas` |  | Keeps calculated expression values on disk between sessions. |
| `engine/FunctionParser.pas` |  | Finds function calls and their parameters in the stored form of an expression. |
| `engine/GeneralDef.pas` |  | A type shared by the licensing and calculation units. |
| `engine/IBC.pas` |  | The link between LEAP and the Integrated Benefits Calculator (IBC) for air pollution and health impacts. |
| `engine/LEAPDbInfra.pas` |  | Sets up the database connections that LEAP and LEAPCalc share. |
| `engine/LEAPSignature.pas` |  | Checks whether a program file carries a valid digital signature, and whose. |
| `engine/LEAPUtil.pas` |  | Shared routines, types and global settings used throughout LEAP and LEAPCalc. |
| `engine/LEAPViewTypes.pas` |  | Stand-ins in LEAPCalc for the chart, grid and map types of the LEAP program. |
| `engine/Results.pas` | `Results.dfm` | Data module for results held in tables, and the queries that total them. |
| `engine/ScenarioExprCache.pas` |  | Remembers where each scenario's expressions are found, to speed up looking them up. |
| `engine/StBase.pas` |  | Base unit of the expression parser (from TurboPower SysTools). |
| `engine/StExprLEAP.pas` |  | The expression parser (from TurboPower SysTools, changed and extended for LEAP). |
| `engine/Stochastic.pas` |  | The state of a stochastic calculation and the random samples used by the Vary function. |
| `engine/StochasticStats.pas` |  | Reduces the runs of a stochastic calculation to statistics (mean, percentiles) and reads them back. |
| `engine/TranCalc.pas` |  | Transformation (energy supply) calculations: modules, processes, dispatch, capacity expansion and their indicators. |
| `engine/XLFileReader.pas` |  | Reads linked Excel workbook data without starting Excel. |

Some of these files are shared with the LEAP program. Where a file refers to something that
exists only in the LEAP program, the reference is inside `{$IFDEF LEAPGUI}`, which is not
defined when LEAPCalc is built, or goes through a procedure variable whose name ends in
`Screen` and which is empty in LEAPCalc.

## Building

Few people will need to build LEAPCalc. If you do, you need:

- Embarcadero Delphi 12 (RAD Studio 23.0), 64-bit Windows target.
- The libraries in the table below. One of them, NexusDB, is a commercial product that
  you must license yourself. Their licenses are listed in [THIRD-PARTY.md](THIRD-PARTY.md).
- NexusDB's unit `nxPatchPPL.pas`, copied into `_leapcalc` from your own NexusDB source,
  with its thread-pool warm-up moved out of the unit's initialization into a procedure
  named `nxPatchPPL_WarmThreadPool`. It is NexusDB's property and so is not included here.

| Component | Where to get it | Cost |
|---|---|---|
| Delphi 12 | <https://www.embarcadero.com/products/delphi> | Commercial |
| NexusDB (version 4) | <https://www.nexusdb.com> | Commercial |
| FastMM5 | <https://github.com/pleriche/FastMM5> | Free under GPL 3; a commercial license is sold by its author |
| TurboPower SysTools | <https://github.com/TurboPack/SysTools> | Free |
| DMath | <https://sourceforge.net/projects/dmath/> | Free |
| dxgettext | <https://sourceforge.net/projects/dxgettext/> | Free |
| MapWinGIS | <https://github.com/MapWindow/MapWinGIS> | Free |
| Tablacus Script Control (64-bit) | <https://github.com/tablacus/TablacusScriptControl> | Free |
| madExcept (optional, see below) | <https://www.madshi.net/madExceptDescription.htm> | Commercial; free for non-commercial use |

Open `_leapcalc/LEAPCalc.dproj` and build the Release configuration for Win64.

### madExcept Is Switched Off in This Project

SEI's own builds of LEAPCalc include madExcept, a crash-reporting library. So that you can
build without buying it, the project published here leaves it out: its list of conditional
defines contains `LEAPOPENSOURCE`.

What you lose without madExcept: if LEAPCalc crashes, its crash report names the error and
where the calculation had got to (area, scenario and region), but has no call
stack showing where in the code the error happened. Nothing else changes. The calculations
and their results are the same.

To switch madExcept on, install it, then remove `LEAPOPENSOURCE` from the project's
conditional defines (Project > Options > Building > Delphi Compiler > Conditional defines)
and enable madExcept for the project in its own settings window (Project > madExcept
settings), so that its settings are added to the program when it is built.

## A Model to Try It On

No model is included here. Install LEAP from <https://leap.sei.org>: it comes with
Freedonia, a small sample area that exercises most of the calculations.

## Using Your Own Build with LEAP

LEAP normally refuses to use a LEAPCalc that was not built together with it, because
nothing then proves that the two calculate alike. To let LEAP use a LEAPCalc you built
yourself, put it in LEAP's program folder in place of the one installed there (keep a copy
of the original), and create an empty file named `OpenSourceCalc.Yes` in the same folder.
LEAP's log file then records that a separately built LEAPCalc is in use.

Results calculated this way are your own responsibility: SEI can only support results from
LEAP as it is distributed.

## License

Except where a file says otherwise, this source code is licensed under the Apache License,
Version 2.0. See [LICENSE](LICENSE). Files that come from other projects keep their own
licenses, which are listed in [THIRD-PARTY.md](THIRD-PARTY.md).

"LEAP" and the LEAP logo are the property of the Stockholm Environment Institute. The
license does not grant permission to use them for a modified version.

## Contact

Questions about LEAP: <https://leap.sei.org> or leap@sei.org.
