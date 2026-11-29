# Copia los respaldos diarios del servidor (base de datos y fotos) a una
# carpeta de OneDrive, para que existan fuera del VPS.
#
# Uso (desde la raiz del proyecto):
#   powershell -ExecutionPolicy Bypass -File .\deploy\traer_respaldos.ps1
#   powershell -ExecutionPolicy Bypass -File .\deploy\traer_respaldos.ps1 -Programar
#     (-Programar crea una tarea de Windows que lo ejecuta cada dia a las 12:00
#      y al iniciar sesion, por si el PC estaba apagado a esa hora)
#
# Solo descarga los archivos que todavia no estan en la carpeta y conserva los
# ultimos 30 de cada tipo. Requiere la llave SSH ~/.ssh/maykel_vps.
param(
    [switch]$Programar,
    [string]$Destino = (Join-Path $(if ($env:OneDrive) { $env:OneDrive } else { $env:USERPROFILE }) 'Respaldos Maykel Repuestos 2'),
    [int]$Conservar = 30,
    [string]$Servidor = 'root@179.61.200.126',
    [string]$Llave = "$env:USERPROFILE\.ssh\maykel_vps"
)
$ErrorActionPreference = 'Stop'

if ($Programar) {
    $accion = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
    $disparadores = @(
        (New-ScheduledTaskTrigger -Daily -At '12:00'),
        (New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME")
    )
    $ajustes = New-ScheduledTaskSettingsSet -StartWhenAvailable -RunOnlyIfNetworkAvailable `
        -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName 'Maykel - traer respaldos' -Action $accion `
        -Trigger $disparadores -Settings $ajustes -Force `
        -Description 'Copia los respaldos diarios del servidor de maykel-repuestos2.cl a OneDrive.' | Out-Null
    Write-Host "Tarea programada creada: 'Maykel - traer respaldos' (12:00 y al iniciar sesion)."
    return
}

New-Item -ItemType Directory -Force $Destino | Out-Null
$registro = Join-Path $Destino 'registro.txt'
function Anotar($texto) {
    $linea = "$(Get-Date -Format 'yyyy-MM-dd HH:mm')  $texto"
    Add-Content -Path $registro -Value $linea -Encoding UTF8
    Write-Host $linea
}

try {
    $remotos = ssh -i $Llave -o BatchMode=yes -o ConnectTimeout=20 $Servidor 'ls -1 /opt/respaldos'
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo conectar con el servidor.' }
    $patron = '^(maykel|fotos)_\d{4}-\d{2}-\d{2}\.(dump|tar\.gz)$'
    $nuevos = 0
    foreach ($nombre in ($remotos | Where-Object { $_ -match $patron })) {
        $local = Join-Path $Destino $nombre
        if ((Test-Path $local) -and (Get-Item $local).Length -gt 0) { continue }
        $temporal = "$local.parcial"
        scp -q -i $Llave -o BatchMode=yes "${Servidor}:/opt/respaldos/$nombre" $temporal
        if ($LASTEXITCODE -ne 0) { throw "Fallo la descarga de $nombre." }
        Move-Item -Force $temporal $local
        $nuevos++
    }
    foreach ($tipo in 'maykel_*.dump', 'fotos_*.tar.gz') {
        Get-ChildItem $Destino -Filter $tipo | Sort-Object Name -Descending |
            Select-Object -Skip $Conservar | Remove-Item
    }
    $ultimo = Get-ChildItem $Destino -Filter 'maykel_*.dump' | Sort-Object Name -Descending | Select-Object -First 1
    Anotar "OK: $nuevos archivo(s) nuevo(s). Ultimo respaldo de la base: $($ultimo.Name)"
}
catch {
    Anotar "ERROR: $($_.Exception.Message)"
    exit 1
}
