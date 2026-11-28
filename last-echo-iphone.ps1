<#
Last Echo pe iPhone: exporta jocul ca pagina web si il face accesibil printr-o adresa https,
pe care o deschizi in Safari pe iPhone (din orice retea, nu doar din Wi-Fi-ul de acasa).

  1. Exporta proiectul (C:\MihaiProjects\last-echo) cu presetul "Web" in export\web.
  2. Porneste serverul local (last-echo-serve.mjs) pe 127.0.0.1:8060.
  3. Gazduieste dev tunnel-ul "last-echo" (creat la prima rulare): https://last-echo-8060.euw.devtunnels.ms

Fereastra trebuie sa ramana deschisa cat te joci. Inchiderea ei opreste serverul si tunelul.
Dupa ce modifici jocul, ruleaza scriptul din nou: face alt export, iar in Safari dai reload.
#>

$ErrorActionPreference = "Stop"
$Project = "C:\MihaiProjects\last-echo"
$Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.4.1-stable_win64_console.exe"
$DevTunnel = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Microsoft.devtunnel_Microsoft.Winget.Source_8wekyb3d8bbwe\devtunnel.exe"
$TunnelId = "last-echo"
$Port = 8060

Write-Host "1/3 Export web..." -ForegroundColor Cyan
New-Item -ItemType Directory -Force "$Project\export\web" | Out-Null
# Exportul rescrie project.godot (scoate setarile egale cu valorile implicite). Il pun la loc
# exact cum era, ca exportul sa nu lase diferente in Git si sa nu atinga ce ai schimbat tu.
$settings = [IO.File]::ReadAllBytes("$Project\project.godot")
try {
    & $Godot --headless --path $Project --export-release "Web" "$Project\export\web\index.html" 2>&1 | Where-Object { $_ -match 'ERROR|error' } | ForEach-Object { Write-Host $_ -ForegroundColor Red }
} finally {
    [IO.File]::WriteAllBytes("$Project\project.godot", $settings)
}
if (-not (Test-Path "$Project\export\web\index.wasm")) { throw "Exportul web nu a reusit (lipseste index.wasm). Ruleaza din nou si citeste erorile de mai sus." }
Write-Host "    gata: $Project\export\web"

Write-Host "2/3 Server local pe 127.0.0.1:$Port..." -ForegroundColor Cyan
$busy = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue
if ($busy) { throw "Portul $Port e deja folosit: probabil ruleaza deja o fereastra a acestui script. Inchide-o si incearca din nou." }
$server = Start-Process node -ArgumentList "C:\MihaiProjects\last-echo-serve.mjs", $Port -PassThru -WindowStyle Hidden

try {
    Write-Host "3/3 Tunel https..." -ForegroundColor Cyan
    & $DevTunnel show $TunnelId *> $null
    if ($LASTEXITCODE -ne 0) {
        & $DevTunnel create $TunnelId --allow-anonymous | Out-Null
        & $DevTunnel port create $TunnelId -p $Port | Out-Null
    }
    $info = & $DevTunnel show $TunnelId 2>&1 | Out-String
    $cluster = if ($info -match 'Tunnel ID\s*:\s*\S+\.(\w+)') { $Matches[1] } else { "euw" }
    $url = "https://$TunnelId-$Port.$cluster.devtunnels.ms"
    Write-Host ""
    Write-Host "Deschide pe iPhone, in Safari:  $url" -ForegroundColor Green
    Write-Host "  - Prima data apare pagina 'You are about to connect to a developer tunnel': apasa Continue."
    Write-Host "  - Roteste telefonul (landscape). Pentru ecran mai mare: Share -> Add to Home Screen."
    Write-Host "  - Lasa fereastra asta deschisa cat te joci; Ctrl+C sau inchiderea ei opreste tot."
    Write-Host ""
    & $DevTunnel host $TunnelId
} finally {
    if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
}
