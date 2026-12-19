// Author unknown. This file was not written by the Stockholm Environment Institute, which claims no
// copyright in it. LEAPCalc itself is not built from it: it holds Windows declarations and helper
// routines used by the LEAP program.

unit VistaAPI;

interface

uses Windows, ActiveX;

const
  WINDOWS_VISTA_MAJOR_VERSION = 6;

  { constants needed by RunningAsAdministrator() from WinNT.h }
  SECURITY_NT_AUTHORITY       : TSIDIdentifierAuthority = (Value: (0,0,0,0,0,5));
  SECURITY_BUILTIN_DOMAIN_RID = $20;
  DOMAIN_ALIAS_RID_ADMINS     = $220;
  ACL_REVISION2               = 2;

  {$REGION 'CSIDL_* constants'}
  { for GetFolderPath() use, translated from shlobj.h }
  CSIDL_DESKTOP                   = $0000;          // <desktop>
  CSIDL_INTERNET                  = $0001;          // Internet Explorer (icon on desktop)
  CSIDL_PROGRAMS                  = $0002;          // Start Menu\Programs
  CSIDL_CONTROLS                  = $0003;          // My Computer\Control Panel
  CSIDL_PRINTERS                  = $0004;          // My Computer\Printers
  CSIDL_PERSONAL                  = $0005;          // My Documents
  CSIDL_FAVORITES                 = $0006;          // <user name>\Favorites
  CSIDL_STARTUP                   = $0007;          // Start Menu\Programs\Startup
  CSIDL_RECENT                    = $0008;          // <user name>\Recent
  CSIDL_SENDTO                    = $0009;          // <user name>\SendTo
  CSIDL_BITBUCKET                 = $000a;          // <desktop>\Recycle Bin
  CSIDL_STARTMENU                 = $000b;          // <user name>\Start Menu
  CSIDL_MYDOCUMENTS               = CSIDL_PERSONAL; //  Personal was just a silly name for My Documents
  CSIDL_MYMUSIC                   = $000d;          // "My Music" folder
  CSIDL_MYVIDEO                   = $000e;          // "My Videos" folder
  CSIDL_DESKTOPDIRECTORY          = $0010;          // <user name>\Desktop
  CSIDL_DRIVES                    = $0011;          // My Computer
  CSIDL_NETWORK                   = $0012;          // Network Neighborhood (My Network Places)
  CSIDL_NETHOOD                   = $0013;          // <user name>\nethood
  CSIDL_FONTS                     = $0014;          // windows\fonts
  CSIDL_TEMPLATES                 = $0015;
  CSIDL_COMMON_STARTMENU          = $0016;          // All Users\Start Menu
  CSIDL_COMMON_PROGRAMS           = $0017;          // All Users\Start Menu\Programs
  CSIDL_COMMON_STARTUP            = $0018;          // All Users\Startup
  CSIDL_COMMON_DESKTOPDIRECTORY   = $0019;          // All Users\Desktop
  CSIDL_APPDATA                   = $001a;          // <user name>\Application Data
  CSIDL_PRINTHOOD                 = $001b;          // <user name>\PrintHood
  CSIDL_LOCAL_APPDATA             = $001c;          // <user name>\Local Settings\Applicaiton Data (non roaming)
  CSIDL_ALTSTARTUP                = $001d;          // non localized startup
  CSIDL_COMMON_ALTSTARTUP         = $001e;          // non localized common startup
  CSIDL_COMMON_FAVORITES          = $001f;
  CSIDL_INTERNET_CACHE            = $0020;
  CSIDL_COOKIES                   = $0021;
  CSIDL_HISTORY                   = $0022;
  CSIDL_COMMON_APPDATA            = $0023;          // All Users\Application Data
  CSIDL_WINDOWS                   = $0024;          // GetWindowsDirectory()
  CSIDL_SYSTEM                    = $0025;          // GetSystemDirectory()
  CSIDL_PROGRAM_FILES             = $0026;          // C:\Program Files
  CSIDL_MYPICTURES                = $0027;          // C:\Program Files\My Pictures
  CSIDL_PROFILE                   = $0028;          // USERPROFILE
  CSIDL_SYSTEMX86                 = $0029;          // x86 system directory (SysWow64)
  CSIDL_PROGRAM_FILESX86          = $002a;          // x86 C:\Program Files on RISC
  CSIDL_PROGRAM_FILES_COMMON      = $002b;          // C:\Program Files\Common
  CSIDL_PROGRAM_FILES_COMMONX86   = $002c;          // x86 Program Files\Common on RISC
  CSIDL_COMMON_TEMPLATES          = $002d;          // All Users\Templates
  CSIDL_COMMON_DOCUMENTS          = $002e;          // All Users\Documents
  CSIDL_COMMON_ADMINTOOLS         = $002f;          // All Users\Start Menu\Programs\Administrative Tools
  CSIDL_ADMINTOOLS                = $0030;          // <user name>\Start Menu\Programs\Administrative Tools
  CSIDL_CONNECTIONS               = $0031;          // Network and Dial-up Connections
  CSIDL_COMMON_MUSIC              = $0035;          // All Users\My Music
  CSIDL_COMMON_PICTURES           = $0036;          // All Users\My Pictures
  CSIDL_COMMON_VIDEO              = $0037;          // All Users\My Video
  CSIDL_RESOURCES                 = $0038;          // Resource Direcotry
  CSIDL_RESOURCES_LOCALIZED       = $0039;          // Localized Resource Direcotry
  CSIDL_COMMON_OEM_LINKS          = $003a;          // Links to All Users OEM specific apps
  CSIDL_CDBURN_AREA               = $003b;          // USERPROFILE\Local Settings\Application Data\Microsoft\CD Burning
  CSIDL_COMPUTERSNEARME           = $003d;          // Computers Near Me (computered from Workgroup membership)
  {$ENDREGION}

{$REGION 'Common Log File System (CLFS) functions'}
const
  CLFSW32_DLL = 'clfsw32.dll';
  {$REGION 'CLFS flags'}
  CLFS_FLAG_NO_FLAGS              = $00000000; // No flags.
  CLFS_FLAG_FORCE_APPEND          = $00000001; // Flag to force an append to log queue
  CLFS_FLAG_FORCE_FLUSH           = $00000002; // Flag to force a log flush
  CLFS_FLAG_USE_RESERVATION       = $00000004; // Flag to charge a data append to reservation
  CLFS_FLAG_REENTRANT_FILE_SYSTEM = $00000008; // Kernel mode create flag indicating a re-entrant file system.
  CLFS_FLAG_NON_REENTRANT_FILTER  = $00000010; // Kernel mode create flag indicating non-reentrant filter.
  CLFS_FLAG_REENTRANT_FILTER      = $00000020; // Kernel mode create flag indicating reentrant filter.
  CLFS_FLAG_IGNORE_SHARE_ACCESS   = $00000040; // Kernel mode create flag indicating IO_IGNORE_SHARE_ACCESS_CHECK semantics.
  CLFS_FLAG_READ_IN_PROGRESS      = $00000080; // Flag indicating read in progress and not completed.
  CLFS_FLAG_MINIFILTER_LEVEL      = $00000100; // Kernel mode create flag indicating mini-filter target.
  CLFS_FLAG_HIDDEN_SYSTEM_LOG     = $00000200; // Kernel mode create flag indicating the log and containers should be marked hidden & system.
  {$ENDREGION}

type
  PCLFS_WRITE_ENTRY = ^CLFS_WRITE_ENTRY;
  CLFS_WRITE_ENTRY  = record
    Buffer : Pointer;
    ByteLength : ULONG;
  end;

  PCLFS_LSN = ^CLFS_LSN;
  CLFS_LSN  = record
    Internal : LONGLONG;
  end;

function CreateLogFile(
  pszLogFileName : LPCWSTR;
  fDesiredAccess : ACCESS_MASK;
  dwShareMode : DWORD;
  psaLogFile : PSecurityAttributes;
  fCreateDisposition,
  fFlagsAndAttributes : ULONG) : THandle;
  stdcall; external CLFSW32_DLL;

function AddLogContainer(
  hLog : THandle;
  pcbContainer : PInt64;
  pwszContainerPath : LPWSTR;
  pReserved : Pointer) : BOOL;
  stdcall; external CLFSW32_DLL;

function CreateLogMarshallingArea(
  hLog : THandle;
  pfnAllocBuffer,
  pfnFreeBuffer,
  pvBlockAllocContext : Pointer;
  cbMarshallingBuffer,
  cMaxWriteBuffers,
  cMaxReadBuffers : ULONG;
  var ppvMarshal : Pointer) : BOOL;
  stdcall; external CLFSW32_DLL;

function ReserveAndAppendLog(
  pvMarshal : Pointer;
  rgWriteEntries : PCLFS_WRITE_ENTRY;
  cWriteEntries : ULONG;
  plsnUndoNext,
  plsnPrevious : PCLFS_LSN;
  cReserveRecords : ULONG;
  rgcbReservation : LONGLONG;
  fFlags : ULONG;
  plsn : PCLFS_LSN;
  pOverlapped : POverlapped) : BOOL;
  stdcall; external CLFSW32_DLL;

function FlushLogBuffers(
  pvMarshal : Pointer;
  pOverlapped : POverlapped) : BOOL;
  stdcall; external CLFSW32_DLL;
{$ENDREGION}

{$REGION 'Transactional NTFS (TxF) functions'}
const
  KTMW32_DLL = 'ktmw32.dll';
  { KTM flags }
  TRANSACTION_DO_NOT_PROMOTE   = 1;
  ERROR_TM_TRANSACTION_ABORTED = 6704; { not defined in any SDK .h files }

function CreateTransaction(
    lpTransactionAttributes : PSecurityAttributes;
    UOW : PGUID;
    CreateOptions : DWORD;
    IsolationLevel : DWORD;
    IsolationFlags : DWORD;
    Timeout : DWORD;
    Description : LPWSTR) : THandle;
    stdcall; external KTMW32_DLL;

function CommitTransaction(
    TransactionHandle : THandle) : BOOL;
    stdcall; external KTMW32_DLL;

function RollbackTransaction(
    TransactionHandle : THandle) : BOOL;
    stdcall; external KTMW32_DLL;

function CreateFileTransacted(
    lpFileName : LPCSTR;
    dwDesiredAccess : DWORD;
    dwShareMode : DWORD;
    lpSecurityAttributes : PSecurityAttributes;
    dwCreationDisposition : DWORD;
    dwFlagsAndAttributes : DWORD;
    hTemplateFile : THandle;
    hTransaction : THandle;
    pusMiniVersion : PByte;
    lpExtendedParameter : Pointer) : THandle;
    stdcall; external KERNEL32 name 'CreateFileTransactedA';
{$ENDREGION}

{$REGION 'Thread pool functions'}
type
  PTP_POOL              = Pointer; { from WinNT.h }
  TP_VERSION            = DWORD;
  PTP_CALLBACK_INSTANCE = Pointer;
  PTP_CLEANUP_GROUP     = Pointer;
  PTP_WORK              = Pointer;

  PTP_SIMPLE_CALLBACK               = procedure(
    Instance : PTP_CALLBACK_INSTANCE;
    Context : Pointer); stdcall;
  PTP_CLEANUP_GROUP_CANCEL_CALLBACK = procedure(
    ObjectContext,CleanupContext : Pointer); stdcall;
  PTP_WORK_CALLBACK = procedure(
    Instance : PTP_CALLBACK_INSTANCE;
    Context : Pointer;
    Work : PTP_WORK); stdcall;

  PTP_CALLBACK_ENVIRON = ^TP_CALLBACK_ENVIRON;
  TP_CALLBACK_ENVIRON  = record
    Version                    : TP_VERSION;
    Pool                       : PTP_POOL;
    CleanupGroup               : PTP_CLEANUP_GROUP;
    CleanupGroupCancelCallback : PTP_CLEANUP_GROUP_CANCEL_CALLBACK;
    RaceDll                    : Pointer;
    ActivationContext          : Pointer;
    FinalizationCallback       : PTP_SIMPLE_CALLBACK;
    Flags                      : DWORD;
  end;

function CreateThreadpool(
    reserved : Pointer) : PTP_POOL;
    stdcall; external KERNEL32;

procedure SetThreadpoolThreadMaximum(
    ptpp : PTP_POOL;
    cthrdMost : DWORD);
    stdcall; external KERNEL32;

function SetThreadpoolThreadMinimum(
    ptpp : PTP_POOL;
    cthrdMic : DWORD) : BOOL;
    stdcall; external KERNEL32;

procedure CloseThreadpool(
    ptpp : PTP_POOL);
    stdcall; external KERNEL32;

function CreateThreadpoolWork(
    pfnwk : PTP_WORK_CALLBACK;
    pv : Pointer;
    var pcbe : TP_CALLBACK_ENVIRON) : PTP_WORK;
    stdcall; external KERNEL32;

procedure SubmitThreadpoolWork(
    pwk : PTP_WORK);
    stdcall; external KERNEL32;

{ inline Thread Pool API functions from WinNT.h }
procedure InitializeThreadpoolEnvironment(
    var pcbe : TP_CALLBACK_ENVIRON);
procedure SetThreadpoolCallbackPool(
    var pcbe : TP_CALLBACK_ENVIRON; ptpp : PTP_POOL);
{$ENDREGION}

{$REGION 'Shell common dialog interfaces'}
const
  { from ShObjIdl.h }
  CLSID_FileOpenDialog : TGUID = '{DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7}';
  CLSID_FileSaveDialog : TGUID = '{C0B4E2F3-BA21-4773-8DBA-335EC946EB8B}';

  IID_IFileOpenDialog  = '{D57C7288-D4AD-4768-BE02-9D969532D960}';
  IID_IFileSaveDialog  = '{84BCCD23-5FDE-4CDB-AEA4-AF64B83D78AB}';
  IID_IModalWindow     = '{B4DB1657-70D7-485E-8E3E-6FCB5A5C1802}';
  IID_IFileDialog      = '{42F85136-DB7E-439C-85F1-E4075D135FC8}';

type
  IModalWindow = interface(IUnknown)
    [IID_IModalWindow]
    function Show(hwndParent : HWND) : HRESULT; stdcall;
  end;

  SIGDN    = DWORD;
  SICHINTF = DWORD;
  SFGAOF   = ULONG;

  IShellItem = interface(IUnknown)
    function BindToHandler({ todo }) : HRESULT; stdcall;
    function GetParent(var ppsi : IShellItem) : HRESULT; stdcall;
    function GetDisplayName(sigdnName : SIGDN; ppszName : PLPWSTR) : HRESULT; stdcall;
    function GetAttributes(sfgaoMask : SFGAOF; var psfgaoAttribs : SFGAOF) : HRESULT; stdcall;
    function Compare(psi : IShellItem; hint : SICHINTF; var piOrder : integer) : HRESULT; stdcall;
  end;

  IShellItemFilter = interface(IUnknown) { todo } end;
  IShellItemArray = interface(IUnknown) { todo } end;
  IPropertyStore = interface(IUnknown) { todo } end;
  IPropertyDescriptionList = interface(IUnknown) { todo } end;
  IFileOperationProgressSink = interface(IUnknown) { todo } end;

  IFileDialog = interface(IModalWindow)
    [IID_IFileDialog]
    function SetFileTypes({ todo }) : HRESULT; stdcall;
    function SetFileTypeIndex(iFileType : UINT) : HRESULT; stdcall;
    function GetFileTypeIndex(piFileType : PUINT) : HRESULT; stdcall;
    function Advise({ todo }) : HRESULT; stdcall;
    function Unadvise(dwCookie : DWORD) : HRESULT; stdcall;
    function SetOptions(fos : DWORD) : HRESULT; stdcall;
    function GetOptions(pfos : PDWORD) : HRESULT; stdcall;
    function SetDefaultFolder(psi : IShellItem) : HRESULT; stdcall;
    function SetFolder(psi : IShellItem) : HRESULT; stdcall;
    function GetFolder(var ppsi : IShellItem) : HRESULT; stdcall;
    function GetCurrentSelection(var ppsi : IShellItem) : HRESULT; stdcall;
    function SetFileName(pszName : LPCWSTR) : HRESULT; stdcall;
    function GetFileName(pszName : PLPWSTR) : HRESULT; stdcall;
    function SetTitle(pszTitle : LPCWSTR) : HRESULT; stdcall;
    function SetOkButtonLabel(pszText : LPCWSTR) : HRESULT; stdcall;
    function SetFileNameLabel(pszLabel : LPCWSTR) : HRESULT; stdcall;
    function GetResult(var ppsi : IShellItem) : HRESULT; stdcall;
    function AddPlace({ todo }) : HRESULT; stdcall;
    function SetDefaultExtension(pszDefaultExtension : LPCWSTR) : HRESULT; stdcall;
    function Close(hr : HRESULT) : HRESULT; stdcall;
    function SetClientGuid(guid : PGUID) : HRESULT; stdcall;
    function ClearClientData() : HRESULT; stdcall;
    function SetFilter(pFilter : IShellItemFilter) : HRESULT; stdcall;
  end;

  IFileOpenDialog = interface(IFileDialog)
    [IID_IFileOpenDialog]
    function GetResults(var ppenum : IShellItemArray) : HRESULT; stdcall;
    function GetSelectedItems(var ppsai : IShellItemArray) : HRESULT; stdcall;
  end;

  IFileSaveDialog = interface(IFileDialog)
    [IID_IFileSaveDialog]
    function SetSaveAsItem(psi : IShellItem) : HRESULT; stdcall;
    function SetProperties(pStore : IPropertyStore) : HRESULT; stdcall;
    function SetCollectedProperties(pList : IPropertyDescriptionList; fAppendDefault : BOOL) : HRESULT; stdcall;
    function GetProperties(var ppStore : IPropertyStore) : HRESULT; stdcall;
    function ApplyProperties(psi : IShellItem; pStore : IPropertyStore; hwnd : HWND; pSink : IFileOperationProgressSink) : HRESULT; stdcall;
  end;
{$ENDREGION}


{ other helper functions }
function IsVistaOrLater : boolean;
function RunningAsAdministrator : boolean;
function GetFolderPath(Folder : integer) : string;
function GetTempPath : string;
function CoCreateInstanceAsAdmin(hwnd : HWND;
  const clsid: TCLSID; const iid: TIID; out pv) : HRESULT;

implementation

uses SysUtils, ShFolder;

function IsVistaOrLater : boolean;
begin
  Result := CheckWin32Version(WINDOWS_VISTA_MAJOR_VERSION);
end;

type
  { winnt.h }
  ACE_HEADER = record
    AceType  : BYTE;
    AceFlags : BYTE;
    AceSize  : WORD;
  end;
  ACCESS_ALLOWED_ACE = record
    Header   : ACE_HEADER;
    Mask     : ACCESS_MASK;
    SidStart : DWORD;
  end;

function RunningAsAdministrator : boolean;
{
Code translated from Microsoft KB article 118626:
http://support.microsoft.com/kb/118626
}
const
  ACCESS_READ  = 1;
  ACCESS_WRITE = 2;
var
  dwStatus            : DWORD;
  dwAccessMask        : DWORD;
  dwAccessDesired     : DWORD;
  dwACLSize           : DWORD;
  dwStructureSize     : DWORD;
  pACL                : Windows.PACL;
  psidAdmin           : PSID;
  hToken              : THandle;
  hImpersonationToken : THandle;
  ps                  : PRIVILEGE_SET;
  GenericMapping      : GENERIC_MAPPING;
  psdAdmin            : PSECURITY_DESCRIPTOR;
  SystemSidAuthority  : TSIDIdentifierAuthority;
  AccessStatus        : LONGBOOL;

begin
  Result := false;
  dwStructureSize := SizeOf(PRIVILEGE_SET);
  pACL := nil;
  psidAdmin := nil;
  hToken := 0;
  hImpersonationToken := 0;
  psdAdmin := nil;
  SystemSidAuthority := SECURITY_NT_AUTHORITY;
  {
  Determine if the current thread is running as a user that
  is a member of the local admins group. To do this, create
  a security descriptor that has a DACL which has an ACE that
  allows only local aministrators access. Then, call AccessCheck
  with the current thread's token and the security descriptor. It
  will say whether the user could access an object if it had that
  security descriptor. Note: you do not need to actually create
  the object. Just checking access against the security descriptor
  alone will be sufficient.
  }
  try
    {
    AccessCheck() requires an impersonation token.  We first get a
    primary token and then create a duplicate impersonation token.
    The impersonation token is not actually assigned to the thread,
    but is used in the call to AccessCheck. Thus, this function
    itself never impersonates, but does use the identity of the
    thread. If the thread was impersonating already, this function
    uses that impersonation context.
    }
    if (not OpenThreadToken(GetCurrentThread(),
        TOKEN_DUPLICATE or TOKEN_QUERY,true,&hToken)) then begin
      if (GetLastError() <> ERROR_NO_TOKEN) then exit;
      if (not OpenProcessToken(GetCurrentProcess(),
          TOKEN_DUPLICATE or TOKEN_QUERY,&hToken)) then exit;
      if (not DuplicateToken(hToken,SecurityImpersonation,
          @hImpersonationToken)) then exit;
      {
      Create the binary representation of the well-known SID that
      represents the local administrators group.  Then create the
      security descriptor and DACL with an ACE that allows only
      local admins access. After that, perform the access check.
      This will determine whether the current user is a local admin.
      }
      if (not AllocateAndInitializeSid(
          &SystemSidAuthority,2,
          SECURITY_BUILTIN_DOMAIN_RID,
          DOMAIN_ALIAS_RID_ADMINS,
          0,0,0,0,0,0,&psidAdmin)) then exit;
      psdAdmin := Pointer(LocalAlloc(LPTR,SECURITY_DESCRIPTOR_MIN_LENGTH));
      if (psdAdmin = nil) then exit;
      if (not InitializeSecurityDescriptor(psdAdmin,
          SECURITY_DESCRIPTOR_REVISION)) then exit;
      { Compute size needed for the ACL. }
      dwACLSize := SizeOf(ACL)+SizeOf(ACCESS_ALLOWED_ACE)+
                  GetLengthSid(psidAdmin)-SizeOf(DWORD);
      pACL := Pointer(LocalAlloc(LPTR,dwACLSize));
      if (pACL = nil) then exit;
      if (not InitializeAcl(pACL^,dwACLSize,ACL_REVISION2)) then exit;
      dwAccessMask := ACCESS_READ or ACCESS_WRITE;
      if (not AddAccessAllowedAce(pACL^,ACL_REVISION2,
          dwAccessMask,psidAdmin)) then exit;
      if (not SetSecurityDescriptorDacl(psdAdmin,true,
          pACL,false)) then exit;
      {
      AccessCheck validates a security descriptor somewhat; set the
      group and owner so that enough of the security descriptor is
      filled out to make AccessCheck happy.
      }
      SetSecurityDescriptorGroup(psdAdmin,psidAdmin,false);
      SetSecurityDescriptorOwner(psdAdmin,psidAdmin,false);
      if (not IsValidSecurityDescriptor(psdAdmin)) then exit;
      dwAccessDesired := ACCESS_READ;
      {
      Initialize GenericMapping structure even though you
      do not use generic rights.
      }
      GenericMapping.GenericRead := ACCESS_READ;
      GenericMapping.GenericWrite := ACCESS_WRITE;
      GenericMapping.GenericExecute := 0;
      GenericMapping.GenericAll := ACCESS_READ or ACCESS_WRITE;
      if (not AccessCheck(psdAdmin,hImpersonationToken,
          dwAccessDesired,GenericMapping,ps,dwStructureSize,
          dwStatus,AccessStatus)) then begin
        AccessStatus := false;
      end;
    end;
  finally
    { Clean up. }
    if (pACL <> nil) then LocalFree(HLOCAL(pACL));
    if (psdAdmin <> nil) then LocalFree(HLOCAL(psdAdmin));
    if (psidAdmin <> nil) then FreeSid(psidAdmin);
    if (hImpersonationToken <> 0) then CloseHandle(hImpersonationToken);
    if (hToken <> 0) then CloseHandle(hToken);
  end;
  Result := AccessStatus;
end;

function GetFolderPath(Folder : integer) : string;
const SHGFP_TYPE_CURRENT = 0; { shlobj.h }
var Path : array[0..MAX_PATH] of char;
begin
  Result := '';
  Path := '';
  if (SHGetFolderPath(0,Folder,0,
      SHGFP_TYPE_CURRENT,Path) = S_OK) then begin
    Result := Path;
  end;
end;

type
  TBindOpts3 = record { objidl.h }
    cbStruct            : DWORD;
    grfFlags            : DWORD;
    grfMode             : DWORD;
    dwTickCountDeadline : DWORD;
    dwTrackFlags        : DWORD;
    dwClassContext      : DWORD;
    locale              : LCID;
    pServerInfo         : PCOSERVERINFO;
    hwnd                : HWND;
  end;

function CoCreateInstanceAsAdmin(hwnd : HWND;
  const clsid: TCLSID; const iid: TIID; out pv) : HRESULT;
{
Code translated from MSDN article "The COM Elevation Moniker":
http://msdn.microsoft.com/library/default.asp?url=/library/en-us/com/html/1595ebb8-65af-4609-b3e7-a21209e64391.asp
}
var
  pszName : WideString;
  bo      : TBindOpts3;

begin
  pszName := 'Elevation:Administrator!new:'+GUIDToString(clsid);
  ZeroMemory(@bo,SizeOf(bo));
  bo.cbStruct := SizeOf(bo);
  bo.hwnd := hwnd;
  bo.dwClassContext := CLSCTX_LOCAL_SERVER;
  //Result := CoGetObject(PWideString(pszName),@bo,iid,@pv);
  Result := CoGetObject(PWideChar(pszName),@bo,iid,@pv);    //CGH
end;

function GetTempPath : string;
var Buffer : array[0..MAX_PATH] of char;
begin
  if (Windows.GetTempPath(SizeOf(Buffer),Buffer) = 0) then begin
    Result := '.'; { current directory in case of failure }
  end
  else begin
    Result := Buffer;
  end;
end;

{ inline Thread Pool API functions from WinNT.h }
procedure InitializeThreadpoolEnvironment(var pcbe : TP_CALLBACK_ENVIRON);
begin
  pcbe.Version := 1;
  pcbe.Pool := nil;
  pcbe.CleanupGroup := nil;
  pcbe.CleanupGroupCancelCallback := nil;
  pcbe.RaceDll := nil;
  pcbe.ActivationContext := nil;
  pcbe.FinalizationCallback := nil;
  pcbe.Flags := 0;
end;

procedure SetThreadpoolCallbackPool(
    var pcbe : TP_CALLBACK_ENVIRON; ptpp : PTP_POOL);
begin
  pcbe.Pool := ptpp;
end;

end.
