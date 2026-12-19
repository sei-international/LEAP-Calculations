// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       LEAPSignature
//  Purpose:    Checks whether a program file carries a valid digital signature, and whose.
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

unit LEAPSignature;

// Is a program file signed, and by whom? Used before LEAP starts another program on a model's behalf.
// Moved here from VistaAPI.pas, unchanged, so that the calculation engine needs nothing else from that
// unit. CGH 2026-11-26

interface

uses
  Winapi.Windows;

{
  Replaces the sigcheck.exe shell-out that lived in Tdatamodule1.CheckSignature.

  Winapi.Windows already declares WINTRUST_DATA (union exposed as the pFile
  property), WINTRUST_FILE_INFO, WinVerifyTrust, PCCERT_CONTEXT and the WTD_* /
  TRUST_E_$800B* / CERT_E_* constants, with layouts fixed at RTL compile time --
  immune to this project's alignment options. Only what it omits is declared
  here.

  The signer's name is read from the trust provider's own state data
  (WTHelperProvDataFromStateData and friends), NOT via CryptQueryObject.
  CryptQueryObject only understands PE files; LEAP verifies .vbs/.js scripts,
  whose signatures are base64 comment blocks handled by the Windows Script Host
  SIP (wshext.dll), and it returns FALSE for those -- which would blank the
  publisher and block every script. The WTHelper route is SIP-agnostic and is
  what PowerShell's Get-AuthenticodeSignature uses.
}
const
  WINTRUST_DLL = 'wintrust.dll';
  CRYPT32_DLL = 'crypt32.dll';

  { winerror.h -- the $80096xxx TRUST_E family, absent from Winapi.Windows.
    The $800B0xxx members (TRUST_E_NOSIGNATURE, TRUST_E_SUBJECT_NOT_TRUSTED,
    TRUST_E_EXPLICIT_DISTRUST, CERT_E_*) are already declared there. }
  TRUST_E_SYSTEM_ERROR = HRESULT($80096001);
  TRUST_E_NO_SIGNER_CERT = HRESULT($80096002);
  TRUST_E_COUNTER_SIGNER = HRESULT($80096003);
  TRUST_E_CERT_SIGNATURE = HRESULT($80096004);
  TRUST_E_TIME_STAMP = HRESULT($80096005);
  TRUST_E_BAD_DIGEST = HRESULT($80096010);
  TRUST_E_BASIC_CONSTRAINTS = HRESULT($80096019);
  CRYPT_E_SECURITY_SETTINGS = HRESULT($80092026);

  { wintrust.h -- WINTRUST_DATA.dwUIContext }
  WTD_UICONTEXT_EXECUTE = 0;

  { wincrypt.h -- CertGetNameString dwType. CERT_NAME_SIMPLE_DISPLAY_TYPE is
    what sigcheck.exe printed in its Publisher CSV column; verified
    byte-identical on both SEI signing certificates, so the existing
    ScriptPublisherSEI comparison carries over unchanged. }
  CERT_NAME_SIMPLE_DISPLAY_TYPE = 4;

{$ALIGN 8} { the C structs below are laid out with the MSVC default pack of 8;
             a packed record would misplace pCert by 4 bytes on Win64 }
type
  { wintrust.h -- opaque here; only ever handed straight back to WTHelper* }
  PCRYPT_PROVIDER_DATA = Pointer;
  PCRYPT_PROVIDER_SGNR = Pointer;

  { wintrust.h -- CRYPT_PROVIDER_CERT. Declared in full so the layout is
    self-documenting, but only pCert is ever read, and it has sat at offset
    4 (Win32) / 8 (Win64) since Windows 2000. }
  PCRYPT_PROVIDER_CERT = ^CRYPT_PROVIDER_CERT;

  CRYPT_PROVIDER_CERT = record
    cbStruct: DWORD;
    pCert: PCCERT_CONTEXT; { owned by the provider state -- never free it }
    fCommercial: BOOL;
    fTrustedRoot: BOOL;
    fSelfSigned: BOOL;
    fTestCert: BOOL;
    dwRevokedReason: DWORD;
    dwConfidence: DWORD;
    dwError: DWORD;
    pTrustListContext: Pointer; { CTL_CONTEXT* }
    fTrustListSignerCert: BOOL;
    pCtlContext: Pointer; { PCCTL_CONTEXT }
    dwCtlError: DWORD;
    fIsCyclic: BOOL;
    pChainElement: Pointer; { PCERT_CHAIN_ELEMENT }
  end;
{$ALIGN ON}

function WTHelperProvDataFromStateData(hStateData: THandle): PCRYPT_PROVIDER_DATA; stdcall; external WINTRUST_DLL;
function WTHelperGetProvSignerFromChain(pProvData: PCRYPT_PROVIDER_DATA; idxSigner: DWORD; fCounterSigner: BOOL; idxCounterSigner: DWORD): PCRYPT_PROVIDER_SGNR; stdcall; external WINTRUST_DLL;
function WTHelperGetProvCertFromChain(pSgnr: PCRYPT_PROVIDER_SGNR; idxCert: DWORD): PCRYPT_PROVIDER_CERT; stdcall; external WINTRUST_DLL;
function CertGetNameStringW(pCertContext: PCCERT_CONTEXT; dwType: DWORD; dwFlags: DWORD; pvTypePara: Pointer; pszNameString: LPWSTR; cchNameString: DWORD): DWORD; stdcall; external CRYPT32_DLL;

type
  { Verdict from VerifyAuthenticodeSignature. Anything but asValid means "do
    not run this file". }
  TAuthenticodeStatus = (
    asValid,        { signature present, digest intact, chain trusted }
    asNoSignature,  { no signature at all }
    asBadSignature, { signature present but tampered / distrusted }
    asUntrusted,    { digest intact, certificate chain rejected }
    asError);       { verification could not complete -- treat as untrusted }

function VerifyAuthenticodeSignature(const FileName: string; out SignerName: string; out TrustStatus: HRESULT): TAuthenticodeStatus;

implementation

uses
  System.SysUtils;

function VerifyAuthenticodeSignature(const FileName: string; out SignerName: string; out TrustStatus: HRESULT): TAuthenticodeStatus;

var
  FileInfo: WINTRUST_FILE_INFO;
  TrustData: WINTRUST_DATA;
  ProvData: PCRYPT_PROVIDER_DATA;
  Signer: PCRYPT_PROVIDER_SGNR;
  ProvCert: PCRYPT_PROVIDER_CERT;
  LastErr: HRESULT;
  cchName: DWORD;
  HadSignerCert: boolean;
  NameBuf: array [0 .. 511] of WideChar;

begin
  SignerName := '';
  TrustStatus := E_FAIL;
  HadSignerCert := false;
  result := asError; // fail closed: every early exit leaves this as asError

  if FileName = '' then
    exit;

  ZeroMemory(@FileInfo, SizeOf(FileInfo));
  FileInfo.cbStruct := SizeOf(FileInfo);
  FileInfo.pcwszFilePath := PWideChar(FileName);
  FileInfo.hFile := 0; // let the SIP open the file itself
  // nil => CryptSIPRetrieveSubjectGuid picks the SIP by file type. That is
  // what routes .vbs/.js to wshext.dll; hardcoding the PE SIP GUID here would
  // make every script come back unverifiable.
  FileInfo.pgKnownSubject := nil;

  ZeroMemory(@TrustData, SizeOf(TrustData));
  TrustData.cbStruct := SizeOf(TrustData);
  TrustData.dwUIChoice := WTD_UI_NONE; // never any UI -- runs in leapcore too
  // Revocation off, deliberately: verification stays local, so an offline
  // machine is not blocked. (sigcheck.exe, run without -r, did check it.)
  // With it on, a machine with no connectivity gets CERT_E_REVOCATION_FAILURE
  // -> every script blocked, after a per-CRL stall inside a calculation.
  // WTD_CACHE_ONLY_URL_RETRIEVAL makes verification purely local and fast.
  TrustData.fdwRevocationChecks := WTD_REVOKE_NONE;
  TrustData.dwUnionChoice := WTD_CHOICE_FILE;
  TrustData.pFile := @FileInfo;
  TrustData.dwStateAction := WTD_STATEACTION_VERIFY; // keep state for the signer
  TrustData.dwProvFlags := WTD_SAFER_FLAG or WTD_REVOCATION_CHECK_NONE or WTD_CACHE_ONLY_URL_RETRIEVAL;
  TrustData.dwUIContext := WTD_UICONTEXT_EXECUTE;
  // Deliberately NOT set: WTD_LIFETIME_SIGNING_FLAG. It rejects timestamped
  // signatures once the signing certificate expires, and Functions.vbs is
  // signed with one that expired 2023-02-11 -- setting it breaks every area.

  // INVALID_HANDLE_VALUE for hwnd is the documented "no window, never UI".
  TrustStatus := WinVerifyTrust(HWND(INVALID_HANDLE_VALUE), WINTRUST_ACTION_GENERIC_VERIFY_V2, @TrustData);
  LastErr := HRESULT(GetLastError); // read before ANY other API call
  try
    // Read the signer's subject while the provider state is alive. Do it even
    // on failure: a file signed by the wrong publisher, or with an expired
    // chain, still has a name worth reporting.
    ProvData := WTHelperProvDataFromStateData(TrustData.hWVTStateData);
    if ProvData <> nil then
      begin
        Signer := WTHelperGetProvSignerFromChain(ProvData, 0, false, 0);
        if Signer <> nil then
          begin
            ProvCert := WTHelperGetProvCertFromChain(Signer, 0); // 0 = leaf
            if (ProvCert <> nil) and (ProvCert^.pCert <> nil) then
              begin
                HadSignerCert := true;
                // Returns the count INCLUDING the terminating null, so 1 = empty.
                cchName := CertGetNameStringW(ProvCert^.pCert, CERT_NAME_SIMPLE_DISPLAY_TYPE, 0, nil, @NameBuf[0], Length(NameBuf));
                if cchName > 1 then
                  begin
                    NameBuf[High(NameBuf)] := #0;
                    SignerName := trim(string(PWideChar(@NameBuf[0])));
                  end;
              end;
          end;
      end;
  finally
    // Release the provider state. ProvCert^.pCert is INVALID after this, which
    // is why the name was copied into a Delphi string above.
    TrustData.dwStateAction := WTD_STATEACTION_CLOSE;
    WinVerifyTrust(HWND(INVALID_HANDLE_VALUE), WINTRUST_ACTION_GENERIC_VERIFY_V2, @TrustData);
  end;

  case TrustStatus of
    S_OK:
      result := asValid;
    TRUST_E_NOSIGNATURE:
      // Two disambiguators, because the WSH SIP is coarse. GetLastError
      // separates "genuinely unsigned" from "signature unreadable" -- but for
      // a TAMPERED script the SIP reports plain TRUST_E_NOSIGNATURE on both
      // channels while still yielding the signer's certificate in the state
      // data. Verified empirically against IBCAfterCalc.vbs with an appended
      // line: verdict NOSIGNATURE, signer present. So a recovered signer cert
      // means "there IS a signature and it does not verify" = tampered --
      // the same test Get-AuthenticodeSignature uses for HashMismatch.
      if HadSignerCert then
        result := asBadSignature
      else if (LastErr = TRUST_E_NOSIGNATURE) or (LastErr = TRUST_E_SUBJECT_FORM_UNKNOWN) or (LastErr = TRUST_E_PROVIDER_UNKNOWN) then
        result := asNoSignature
      else
        result := asBadSignature;
    TRUST_E_SUBJECT_FORM_UNKNOWN, TRUST_E_PROVIDER_UNKNOWN:
      if HadSignerCert then
        result := asBadSignature
      else
        result := asNoSignature;
    TRUST_E_BAD_DIGEST, TRUST_E_SUBJECT_NOT_TRUSTED, TRUST_E_EXPLICIT_DISTRUST, TRUST_E_CERT_SIGNATURE, TRUST_E_COUNTER_SIGNER, TRUST_E_NO_SIGNER_CERT:
      result := asBadSignature;
    CERT_E_EXPIRED, CERT_E_VALIDITYPERIODNESTING, CERT_E_ROLE, CERT_E_PATHLENCONST, CERT_E_CRITICAL, CERT_E_PURPOSE, CERT_E_ISSUERCHAINING, CERT_E_MALFORMED, CERT_E_UNTRUSTEDROOT, CERT_E_CHAINING, CERT_E_REVOKED, CERT_E_UNTRUSTEDTESTROOT, CERT_E_REVOCATION_FAILURE, CERT_E_CN_NO_MATCH, CERT_E_WRONG_USAGE, CERT_E_UNTRUSTEDCA, CERT_E_INVALID_POLICY, CERT_E_INVALID_NAME, TRUST_E_BASIC_CONSTRAINTS, TRUST_E_TIME_STAMP:
      result := asUntrusted;
  else
    // TRUST_E_SYSTEM_ERROR, CRYPT_E_SECURITY_SETTINGS, anything unforeseen
    result := asError;
  end;
end;

end.
