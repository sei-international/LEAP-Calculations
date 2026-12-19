# Third-Party Components

LEAPCalc is built with the components below. Only the first group is included in this
repository. The others must be obtained from their owners.

## Included in This Repository

| Files | From | License |
|---|---|---|
| `StBase.pas`, `StExprLEAP.pas` | TurboPower SysTools (the expression evaluator, changed and extended for LEAP) | Mozilla Public License 1.1 |

## Needed to Build, Not Included

| Component | Used for | License |
|---|---|---|
| NexusDB | The database that holds a LEAP area | Commercial |
| FastMM5 | Memory management | GPL 3, or a commercial license |
| TurboPower SysTools | Statistics and shared declarations (`StConst`, `StStat`) | Mozilla Public License 1.1 |
| DMath (Jean Debord) | Regression and other numerical routines | Freeware: free to use as long as no money is charged for it and its copyright notices are kept |
| dxgettext: `gnugettext` | Translation of messages | Its own permissive license (redistribution and use permitted, with or without modification) |
| dxgettext: `GTLanguageList` | List of languages | Mozilla Public License 1.1 |
| MapWinGIS | Reading map grids | Mozilla Public License 2.0 |
| A Windows script control: Tablacus Script Control (64-bit), or Microsoft Script Control | Running a model's scripts | MIT (Tablacus); proprietary (Microsoft) |

SEI's own builds also use madExcept (commercial) for crash reports. The project published
here leaves it out.

`MapWinGIS_TLB.pas` and `MSScriptControl_TLB.pas` are import units that Delphi generates
from the installed controls.
