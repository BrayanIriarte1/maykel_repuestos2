<#
 Configura los avisos de reserva en el servidor de producción sin dejar
 claves en archivos ni en el historial: las pide aquí (ocultas) y las escribe
 directamente en /opt/maykel/backend/.env (con respaldo), luego reinicia el servicio.

   .\configurar_notificaciones.ps1

 Correo: cuenta de Gmail con verificación en 2 pasos y una contraseña de
 aplicación (myaccount.google.com/apppasswords, 16 letras).
 WhatsApp sin Meta (opcional): CallMeBot. Guarda en tus contactos el número del
 bot que indica callmebot.com (sección «Free WhatsApp API»), envíale
 «I allow callmebot to send me messages» y te responde con tu apikey.
 Deja cualquier dato vacío (Enter) para no cambiarlo.
#>
param(
    [string]$Servidor = 'root@179.61.200.126',
    [string]$Llave = "$env:USERPROFILE\.ssh\maykel_vps"
)
$ErrorActionPreference = 'Stop'

function Leer-Secreto($texto) {
    $s = Read-Host $texto -AsSecureString
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

Write-Host ''
Write-Host '=== Correo (Gmail que envía los avisos) ===' -ForegroundColor Cyan
$smtpUser = (Read-Host 'Correo Gmail que envía (Enter = no cambiar)').Trim()
$smtpPass = ''
if ($smtpUser) { $smtpPass = (Leer-Secreto 'Contraseña de aplicación de ese Gmail (16 letras)') -replace '\s', '' }
$destinos = (Read-Host 'Correos que reciben cada reserva, separados por coma (Enter = no cambiar)').Trim() -replace '\s', ''

Write-Host ''
Write-Host '=== WhatsApp a tu número (CallMeBot, opcional) ===' -ForegroundColor Cyan
$waTel = (Read-Host 'Tu número de WhatsApp, ej. +56912345678 (Enter = omitir)').Trim() -replace '[^\d+]', ''
$waKey = ''
if ($waTel) { $waKey = (Leer-Secreto 'Apikey que te envió CallMeBot').Trim() }
# Sin apikey, CallMeBot no funciona: no se guarda el número solo.
if ($waTel -and -not $waKey) { Write-Host 'Sin apikey: se omite CallMeBot.' -ForegroundColor Yellow; $waTel = '' }

Write-Host ''
Write-Host '=== WhatsApp con Meta (API de WhatsApp Cloud, opcional) ===' -ForegroundColor Cyan
Write-Host 'Para pegar en los campos ocultos usa CLIC DERECHO (Ctrl+V puede no funcionar). No se ve nada al pegar: es normal.' -ForegroundColor Yellow
# El token se pide siempre (vence cada ~24 h y es lo que más se actualiza).
$metaToken = (Leer-Secreto 'Token de acceso de Meta (empieza con EAA; Enter = no cambiar)') -replace '\s', ''
if ($metaToken -and (-not $metaToken.StartsWith('EAA') -or $metaToken.Length -lt 100)) {
    throw "Eso no parece un token de Meta (se recibieron $($metaToken.Length) caracteres). Cópialo de nuevo con el botón de copiar de Meta y pégalo con clic derecho."
}
if ($metaToken) {
    Write-Host "Token recibido: $($metaToken.Length) caracteres. Verificando con Meta..." -ForegroundColor Green
    # Se consulta solo a Meta (dueña del token) para no guardar uno vencido o equivocado.
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $v = Invoke-RestMethod "https://graph.facebook.com/v21.0/debug_token?input_token=$metaToken&access_token=$metaToken"
    } catch {
        throw "Meta rechazó el token (puede estar vencido o incompleto). Genera uno nuevo y vuelve a intentarlo."
    }
    if (-not $v.data.is_valid) { throw 'Meta indica que el token no es válido. Genera uno nuevo.' }
    $vence = if ($v.data.expires_at) { [DateTimeOffset]::FromUnixTimeSeconds($v.data.expires_at).LocalDateTime.ToString('dd-MM-yyyy HH:mm') } else { 'no vence' }
    Write-Host "Token válido. Vence: $vence" -ForegroundColor Green
}
$metaId = (Read-Host 'Phone number ID (Enter = no cambiar)').Trim() -replace '\D', ''
$plCliente = ''; $plEquipo = ''; $telEquipo = ''
if ($metaId) {
    $plCliente = (Read-Host 'Plantilla para el cliente (Enter = confirmacion_reserva)').Trim()
    if (-not $plCliente) { $plCliente = 'confirmacion_reserva' }
    $plEquipo = (Read-Host 'Plantilla para el equipo (Enter = aviso_reserva_equipo)').Trim()
    if (-not $plEquipo) { $plEquipo = 'aviso_reserva_equipo' }
    $telEquipo = (Read-Host 'Número de WhatsApp del equipo que recibe el aviso, ej. +56912345678').Trim() -replace '\D', ''
}

if (-not ($smtpUser -or $destinos -or $waTel -or $metaId -or $metaToken)) { Write-Host 'No hay cambios.'; exit 0 }
if ($smtpUser -and -not $smtpPass) { throw 'Falta la contraseña de aplicación.' }

# Los valores viajan por la entrada estándar de SSH (no quedan en la línea de comandos).
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
$datos = @($smtpUser, $smtpPass, $destinos, $waTel, $waKey, $metaId, $metaToken, $plCliente, $plEquipo, $telEquipo) -join "`n"
$remoto = @'
read -r SU; read -r SP; read -r ED; read -r WT; read -r WK
read -r MI; read -r MT; read -r PC; read -r PE; read -r TE
SU=${SU#$'\xef\xbb\xbf'}
SU=${SU%$'\r'}; SP=${SP%$'\r'}; ED=${ED%$'\r'}; WT=${WT%$'\r'}; WK=${WK%$'\r'}
MI=${MI%$'\r'}; MT=${MT%$'\r'}; PC=${PC%$'\r'}; PE=${PE%$'\r'}; TE=${TE%$'\r'}
f=/opt/maykel/backend/.env
cp -p "$f" "$f.bak_$(date +%Y%m%d_%H%M)"
poner() { [ -z "$2" ] && return 0
  awk -v k="$1" -v v="$2" 'BEGIN{h=0} index($0, k"=")==1 {print k"="v; h=1; next} {print} END{if(!h) print k"="v}' "$f" > "$f.tmp" && cat "$f.tmp" > "$f" && rm -f "$f.tmp"; }
poner SMTP_HOST "${SU:+smtp.gmail.com}"; poner SMTP_PORT "${SU:+587}"; poner SMTP_SSL "${SU:+false}"
poner SMTP_USER "$SU"; poner SMTP_PASS "$SP"; poner EMAIL_DESTINO "$ED"
poner CALLMEBOT_TELEFONO "$WT"; poner CALLMEBOT_APIKEY "$WK"
poner WHATSAPP_PHONE_ID "$MI"; poner WHATSAPP_TOKEN "$MT"
poner WHATSAPP_PLANTILLA_CLIENTE "$PC"; poner WHATSAPP_PLANTILLA_EQUIPO "$PE"
poner WHATSAPP_DESTINO "$TE"; poner WHATSAPP_PLANTILLA_IDIOMA "${MI:+es}"
chgrp maykel "$f" 2>/dev/null; chmod 640 "$f"
systemctl restart maykel && sleep 3 && systemctl is-active maykel
'@
# PowerShell 5.1 altera las comillas de los argumentos a programas externos:
# el script remoto viaja en base64 y se ejecuta desde un archivo temporal.
$b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($remoto -replace "`r`n", "`n")))
$datos | ssh -i $Llave -o BatchMode=yes $Servidor "t=`$(mktemp); echo $b64 | base64 -d > `$t; bash `$t; r=`$?; rm -f `$t; exit `$r"
if ($LASTEXITCODE -ne 0) { throw 'No se pudo aplicar la configuración en el servidor.' }
Write-Host ''
Write-Host 'Listo. Prueba en el panel: Configuración -> Notificaciones (correo y WhatsApp).' -ForegroundColor Green
