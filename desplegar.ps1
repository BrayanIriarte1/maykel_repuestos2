<#
 Despliega a producción (VPS de MOX) desde este PC.
   .\desplegar.ps1            -> web + backend
   .\desplegar.ps1 -Web       -> solo el frontend (pantallas, textos, estilos)
   .\desplegar.ps1 -Backend   -> solo el servidor/API (reinicia el servicio)
   .\desplegar.ps1 -Nginx     -> aplica deploy/nginx_maykel.conf (HTTP/2, cache, Brotli/gzip)
 Requisitos: Flutter y Dart en el PATH y la llave SSH ~/.ssh/maykel_vps.
 Guía completa: docs/DESPLIEGUE.md
#>
param(
    [switch]$Web,
    [switch]$Backend,
    [switch]$Nginx,
    [string]$Servidor = 'root@179.61.200.126',
    [string]$Llave = "$env:USERPROFILE\.ssh\maykel_vps",
    [string]$Url = 'https://maykel-repuestos2.cl'
)
$ErrorActionPreference = 'Stop'
if (-not $Web -and -not $Backend -and -not $Nginx) { $Web = $true; $Backend = $true }
$raiz = $PSScriptRoot
$tmp = Join-Path $env:TEMP 'maykel_deploy'
New-Item -ItemType Directory -Force $tmp | Out-Null

function Ejecutar($etiqueta, [scriptblock]$bloque) {
    Write-Host "==> $etiqueta" -ForegroundColor Cyan
    & $bloque
    if ($LASTEXITCODE -ne 0) { throw "Fallo: $etiqueta (codigo $LASTEXITCODE)" }
}
function Remoto($comando) { ssh -i $Llave -o BatchMode=yes $Servidor $comando }
function Subir($origen, $destino) { scp -q -i $Llave -o BatchMode=yes $origen "${Servidor}:$destino" }

if ($Web) {
    Ejecutar 'Compilando la web (Flutter)' {
        Push-Location "$raiz\app"; flutter build web --wasm --release --no-web-resources-cdn; Pop-Location
    }
    # .br de cada archivo (Brotli): se genera aquí, la VPS tiene 1 CPU.
    Ejecutar 'Precomprimiendo la web (Brotli)' { node "$raiz\deploy\precomprimir_brotli.mjs" "$raiz\app\build\web" }
    Ejecutar 'Empaquetando la web' { tar -czf "$tmp\web.tar.gz" -C "$raiz\app\build" web }
    Ejecutar 'Subiendo la web' { Subir "$tmp\web.tar.gz" '/root/web.tar.gz' }
    Ejecutar 'Instalando la web en el servidor' {
        Remoto 'rm -rf /opt/maykel/app/build/web && tar -xzf /root/web.tar.gz -C /opt/maykel/app/build && rm /root/web.tar.gz'
    }
    # Version .gz de cada archivo comprimible: Nginx la entrega tal cual
    # (gzip_static) y no comprime en cada visita.
    Ejecutar 'Precomprimiendo la web (gzip -9)' {
        Remoto "cd /opt/maykel/app/build/web && find . -type f \( -name '*.wasm' -o -name '*.js' -o -name '*.mjs' -o -name '*.json' -o -name '*.html' -o -name '*.otf' -o -name '*.ttf' -o -name '*.bin' -o -name '*.xml' -o -name '*.txt' -o -name '*.svg' -o -name 'NOTICES' \) -exec gzip -9 -k -f {} +"
    }
}

if ($Nginx) {
    # Módulo de Nginx que entrega los .br precomprimidos (paquete oficial de Ubuntu).
    Ejecutar 'Asegurando el modulo Brotli de Nginx' {
        Remoto 'dpkg -s libnginx-mod-http-brotli-static >/dev/null 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get install -y -q libnginx-mod-http-brotli-static >/dev/null'
    }
    Ejecutar 'Subiendo la configuracion de Nginx' { Subir "$raiz\deploy\nginx_maykel.conf" '/root/nginx_maykel.conf' }
    Ejecutar 'Aplicando Nginx (con respaldo y vuelta atras si falla)' {
        Remoto 'cp /etc/nginx/sites-available/maykel /etc/nginx/sites-available/maykel.anterior && cp /root/nginx_maykel.conf /etc/nginx/sites-available/maykel && if nginx -t 2>&1; then systemctl reload nginx; else cp /etc/nginx/sites-available/maykel.anterior /etc/nginx/sites-available/maykel; echo "nginx -t fallo: se restauro la configuracion anterior"; exit 1; fi'
    }
}

if ($Backend) {
    Ejecutar 'Compilando el servidor para Linux' {
        Push-Location "$raiz\backend"
        dart pub get
        dart compile exe --target-os linux --target-arch x64 bin/server.dart -o "$tmp\server"
        if ($LASTEXITCODE -eq 0) { dart compile exe --target-os linux --target-arch x64 tools/sync_agent.dart -o "$tmp\sync_agent" }
        $codigo = $LASTEXITCODE
        Pop-Location
        $global:LASTEXITCODE = $codigo
    }
    Ejecutar 'Subiendo binarios, migraciones, fuentes y documentacion' {
        Remoto 'mkdir -p /opt/maykel/backend/{bin,tools,docs,database,assets/fonts}'
        Subir "$tmp\server" '/opt/maykel/backend/bin/server.nuevo'
        Subir "$tmp\sync_agent" '/opt/maykel/backend/tools/sync_agent.nuevo'
        Subir "$raiz\backend\database\schema.sql" '/opt/maykel/backend/database/'
        Subir "$raiz\backend\database\migraciones.sql" '/opt/maykel/backend/database/'
        Subir "$raiz\backend\docs\openapi.yaml" '/opt/maykel/backend/docs/'
        scp -q -i $Llave -o BatchMode=yes "$raiz\backend\assets\fonts\*" "${Servidor}:/opt/maykel/backend/assets/fonts/"
    }
    Ejecutar 'Reiniciando el servicio' {
        Remoto 'cd /opt/maykel/backend && chmod +x bin/server.nuevo tools/sync_agent.nuevo && mv bin/server.nuevo bin/server && mv tools/sync_agent.nuevo tools/sync_agent && systemctl restart maykel && sleep 4 && systemctl is-active maykel'
    }
}

Write-Host "==> Verificando $Url" -ForegroundColor Cyan
Start-Sleep 2
$salud = Invoke-RestMethod "$Url/api/health"
Write-Host ("Estado: {0} | ultima sincronizacion: {1}" -f $salud.status, $salud.ultima_sincronizacion) -ForegroundColor Green
Write-Host 'Listo. Recarga la página con Ctrl+F5.' -ForegroundColor Green
