#Requires -Version 7.6
# Local release station only. The private key never crosses the process boundary.
using namespace System.Security.Cryptography
param(
    [Parameter(Mandatory)][ValidateSet('create','public','sign')][string]$Action,
    [Parameter(Mandatory)][ValidateSet('production','test')][string]$Channel,
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]{1,40}$')][string]$KeyId,
    [string]$ExpectedSpki
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or $KeyId -cnotmatch '^[a-z0-9-]{1,40}$') { throw 'Requires Windows and a lowercase key ID' }
$folder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Xiaoxinger/UpdateKeys/$Channel"
$file = Join-Path $folder "$KeyId.dpapi"
$scope = [DataProtectionScope]::CurrentUser
$purpose = [Text.Encoding]::UTF8.GetBytes("xiaoxinger/update/v1/$Channel/$KeyId")
$key = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$secret = $null
try {
    if ($Action -eq 'create') {
        [void][IO.Directory]::CreateDirectory($folder)
        $secret = $key.ExportPkcs8PrivateKey()
        $cipher = [ProtectedData]::Protect($secret, $purpose, $scope)
        $stream = [IO.File]::Open($file, 'CreateNew', 'Write', 'None')
        try { $stream.Write($cipher, 0, $cipher.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
    } else {
        $secret = [ProtectedData]::Unprotect([IO.File]::ReadAllBytes($file), $purpose, $scope)
        $count = 0
        $key.ImportPkcs8PrivateKey($secret, [ref]$count)
        if ($count -ne $secret.Length -or $key.KeySize -ne 256) { throw 'Unexpected key' }
    }
    $public = [Convert]::ToBase64String($key.ExportSubjectPublicKeyInfo())
    if ($Action -ne 'sign') { Write-Output $public; return }
    if ($public -cne $ExpectedSpki) { throw 'Public key mismatch' }
    $payload = [Convert]::FromBase64String([Console]::ReadLine())
    if ($payload.Length -gt 65536) { throw 'Oversize manifest' }
    $body = [Text.Encoding]::UTF8.GetString($payload) | ConvertFrom-Json -AsHashtable
    if ($body.keyId -cne $KeyId -or $body.environment -cne $Channel -or
        $body.packageName -cne 'cn.bucm.campus_schedule' -or $body.schemaVersion -ne 1) {
        throw 'Manifest identity mismatch'
    }
    $format = [DSASignatureFormat]::Rfc3279DerSequence
    $hash = [HashAlgorithmName]::SHA256
    $signature = $key.SignData($payload, $hash, $format)
    if (!$key.VerifyData($payload, $signature, $hash, $format)) { throw 'Signature check failed' }
    Write-Output ([Convert]::ToBase64String($signature))
} finally {
    if ($secret) { [Array]::Clear($secret, 0, $secret.Length) }
    $key.Dispose()
}
