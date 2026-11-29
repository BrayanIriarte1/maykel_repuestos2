# Despliegue y mantenimiento en producción

Producción actual: **https://maykel-repuestos2.cl** en un VPS de MOX (Ubuntu 24.04, 2 GB RAM, 5 GB de disco).

```
Navegador ──HTTPS──> Nginx (80/443) ──> servidor Dart (127.0.0.1:8080) ──> PostgreSQL 16
                                              ▲
                  cron cada 30 min: sync_agent ┘──> sistema.maykelrepuestos.cl
```

Carpetas en el servidor:

| Ruta | Contenido |
|---|---|
| `/opt/maykel/backend/bin/server` | servidor compilado (binario Linux) |
| `/opt/maykel/backend/tools/sync_agent` | agente de sincronización compilado |
| `/opt/maykel/backend/.env` | claves de producción (permisos 600, **nunca** a GitHub) |
| `/opt/maykel/backend/docs`, `database` | `openapi.yaml`, `schema.sql`, `migraciones.sql` |
| `/opt/maykel/backend/assets/fonts` | Roboto: fuente del PDF de la reserva (sin ella el PDF usa Helvetica y pierde tildes/ñ) |
| `/opt/maykel/backend/uploads` | fotos subidas desde el panel (se respaldan aparte: `fotos_AAAA-MM-DD.tar.gz`) |
| `/opt/maykel/app/build/web` | web Flutter compilada |
| `/opt/respaldos` | respaldos diarios de la BD (3:00) y de las fotos (3:15), 14 días |

> El servidor busca todo relativo al binario: debe quedar en `<carpeta>/backend/bin/server` y la web en `<carpeta>/app/build/web`.

En los comandos, `$h` y `$k` son variables de PowerShell (se definen una vez por ventana):
```powershell
$h = "root@179.61.200.126"
$k = "$env:USERPROFILE\.ssh\maykel_vps"      # llave SSH, sin contraseña
```
Entrar al servidor: `ssh -i $k $h`. Salir: `exit`.

---

## 1. Actualizar la página (lo que harás más seguido)

### Forma rápida (recomendada): un solo comando
Desde `C:\Users\chunc\Maykel_Repuestos-master`, con Flutter y Dart en el PATH:
```powershell
powershell -ExecutionPolicy Bypass -File .\desplegar.ps1            # web + backend
powershell -ExecutionPolicy Bypass -File .\desplegar.ps1 -Web       # solo frontend (pantallas, textos, estilos)
powershell -ExecutionPolicy Bypass -File .\desplegar.ps1 -Backend   # solo API/servidor (reinicia el servicio)
```
El script compila, sube los archivos, reinicia el servicio si corresponde y al final consulta `/api/health`.
Después recarga la página con **Ctrl+F5**. Los pasos manuales equivalentes están abajo por si necesitas hacerlos a mano.

### Pasos manuales
Todo se ejecuta **desde tu PC**, en `C:\Users\chunc\Maykel_Repuestos-master`.
Ruta de Dart/Flutter si no están en el PATH: `$env:Path = "C:\Users\chunc\flutter\bin;C:\Users\chunc\flutter\bin\cache\dart-sdk\bin;" + $env:Path`

### 1A. Solo cambió el frontend (pantallas, textos, estilos)
```powershell
cd app
flutter build web --wasm --release --no-web-resources-cdn
cd ..
tar -czf web.tar.gz -C app\build web
scp -i $k web.tar.gz "${h}:/root/"
ssh -i $k $h "rm -rf /opt/maykel/app/build/web && tar -xzf /root/web.tar.gz -C /opt/maykel/app/build && rm /root/web.tar.gz"
Remove-Item web.tar.gz
```
No hace falta reiniciar nada. Recarga con **Ctrl+F5**.

### 1B. Cambió el backend (API, sync, base de datos)
```powershell
cd backend
dart compile exe --target-os linux --target-arch x64 bin/server.dart -o ..\server_linux
dart compile exe --target-os linux --target-arch x64 tools/sync_agent.dart -o ..\sync_agent_linux
cd ..
scp -i $k server_linux "${h}:/opt/maykel/backend/bin/server.nuevo"
scp -i $k sync_agent_linux "${h}:/opt/maykel/backend/tools/sync_agent.nuevo"
scp -i $k backend\database\migraciones.sql backend\database\schema.sql "${h}:/opt/maykel/backend/database/"
scp -i $k backend\docs\openapi.yaml "${h}:/opt/maykel/backend/docs/"
scp -i $k backend\assets\fonts\* "${h}:/opt/maykel/backend/assets/fonts/"
ssh -i $k $h "cd /opt/maykel/backend && chmod +x bin/server.nuevo tools/sync_agent.nuevo && mv bin/server.nuevo bin/server && mv tools/sync_agent.nuevo tools/sync_agent && systemctl restart maykel && sleep 3 && systemctl is-active maykel"
Remove-Item server_linux, sync_agent_linux
```
- Las migraciones (`migraciones.sql`) se aplican solas al arrancar el servidor. Son idempotentes.
- Debe responder `active`. Si no: `ssh -i $k $h "journalctl -u maykel -n 40 --no-pager"`.

### 1C. Cambiaron los dos
Haz 1A y luego 1B.

### 1D. Verificar después de actualizar
```powershell
curl.exe -s https://maykel-repuestos2.cl/api/health
```
Debe mostrar `"status":"ok"`. Abre la web, inicia sesión, haz una reserva de prueba y confírmala.

### Subir el código a GitHub
```powershell
git add -A
git commit -m "descripción del cambio"
git push
```
GitHub guarda solo el código. El servidor **no** se actualiza con `git push`: sigue 1A/1B.

---

## 2. Operación diaria

```powershell
ssh -i $k $h "systemctl status maykel --no-pager | head -n 5"     # ¿está corriendo?
ssh -i $k $h "journalctl -u maykel -n 50 --no-pager"               # últimos logs del servidor
ssh -i $k $h "tail -n 20 /var/log/maykel_sync.log"                 # últimas sincronizaciones
ssh -i $k $h "systemctl restart maykel"                            # reiniciar
ssh -i $k $h "df -h / | tail -n 1; free -m | head -n 2"            # disco y memoria
```
Sincronizar a mano ahora: `ssh -i $k $h "cd /opt/maykel/backend && ./tools/sync_agent --sistema"`.

### Cambiar claves o correo/WhatsApp (`.env`)
```powershell
ssh -i $k $h
nano /opt/maykel/backend/.env        # Ctrl+O, Enter para guardar; Ctrl+X para salir
systemctl restart maykel
```
Variables: ver `backend/.env.example` (`SMTP_*`, `EMAIL_DESTINO`, `WHATSAPP_*`, `SISTEMA_EMAIL`, `SISTEMA_PASS`, `CORS_ORIGIN`, `TRUST_PROXY=1`). Para el correo en producción basta con definir `SMTP_USER`, `SMTP_PASS` (contraseña de aplicación de Google) y `EMAIL_DESTINO` en `/opt/maykel/backend/.env` y ejecutar `systemctl restart maykel`; se prueba desde el panel (Configuración → Notificaciones). Para generar la contraseña de aplicación (solo el equipo de desarrollo; el panel ya no muestra esta guía al cliente): en la cuenta de Gmail que envía, activar la verificación en 2 pasos, abrir myaccount.google.com/apppasswords, crear una con el nombre «Maykel Repuestos» y copiar las 16 letras en `SMTP_PASS` (sin espacios). La sincronización también puede lanzarse a mano desde el panel («Sincronizar ahora», `POST /api/admin/sync/ejecutar`).
Si cambia la clave del sistema del cliente, solo actualiza `SISTEMA_PASS`.

### WhatsApp al cliente (API de WhatsApp Cloud de Meta)
Al reservar, el cliente recibe un WhatsApp en el teléfono que escribió en el formulario (además del correo con su PDF). Meta exige una **plantilla aprobada** para que el negocio escriba primero.
1. En developers.facebook.com: *Crear app* → tipo *Empresa* → agregar el producto **WhatsApp**. En *Configuración de la API* aparecen el **número de prueba**, su **Phone number ID** y un **token temporal** (24 h).
2. Con el número de prueba, en *Para* se agregan hasta 5 números que podrán recibir mensajes (cada uno confirma con un código).
3. En *WhatsApp Manager → Plantillas* crear `confirmacion_reserva` (categoría **Utilidad**, idioma **Español**) con el cuerpo: `Hola {{1}}, recibimos tu reserva {{2}} en Maykel Repuestos 2: {{3}}. Te avisaremos cuando esté lista para retirar en Vargas #2275, Calama.`
4. En `/opt/maykel/backend/.env`: `WHATSAPP_TOKEN`, `WHATSAPP_PHONE_ID`, `WHATSAPP_PLANTILLA_CLIENTE=confirmacion_reserva` y `WHATSAPP_PLANTILLA_IDIOMA=es`; luego `systemctl restart maykel`.
5. Probar en el panel (Configuración → Notificaciones → WhatsApp): escribir el número de destino y «Enviar WhatsApp de prueba». Mientras la plantilla no esté configurada, la prueba usa `hello_world`, que Meta crea en toda cuenta.
Para producción estable: token permanente (Usuario del sistema en Configuración del negocio) y número propio del negocio verificado.

### Rendimiento (Nginx)
`deploy/nginx_maykel.conf` activa HTTP/2, sirve la web directamente desde Nginx con archivos precomprimidos (`gzip_static`) y guarda en caché del navegador imágenes y fuentes. Se aplica con `.\desplegar.ps1 -Nginx` (valida con `nginx -t` y restaura la configuración anterior si falla).

### Respaldos
- Automático: todos los días 3:00 en `/opt/respaldos/maykel_AAAA-MM-DD.dump`.
- Descargar uno a tu PC: `scp -i $k "${h}:/opt/respaldos/*.dump" .`
- Respaldo manual ahora: `ssh -i $k $h "sudo -u postgres pg_dump -Fc maykel_repuestos2 > /opt/respaldos/manual.dump"`
- Fotos de productos (no están en el respaldo de la BD): `scp -i $k -r "${h}:/opt/maykel/backend/uploads" .\respaldo_uploads`
- **Copia fuera del servidor**: la tarea de Windows «Maykel - traer respaldos» ejecuta `deploy\traer_respaldos.ps1` cada día a las 12:00 y al iniciar sesión; copia a `OneDrive\Respaldos Maykel Repuestos 2` (últimos 30, registro en `registro.txt`). Para crearla en otro PC: `powershell -ExecutionPolicy Bypass -File .\deploy\traer_respaldos.ps1 -Programar`. Contiene datos de clientes: no compartir esa carpeta.
- Restaurar (¡reemplaza los datos actuales!):
  ```bash
  systemctl stop maykel
  sudo -u postgres pg_restore -d maykel_repuestos2 --clean --if-exists --no-owner /opt/respaldos/ARCHIVO.dump
  systemctl start maykel
  ```
  Un `.dump` hecho en PostgreSQL 18 (tu PC) **no** se puede restaurar con `pg_restore` 16 del servidor.
  Para pasar datos de tu PC al servidor usa formato SQL: `pg_dump -Fp --no-owner --no-privileges -f maykel.sql maykel_repuestos2` y en el servidor `psql -d maykel_repuestos2 -f maykel.sql` (borra antes la línea `SET transaction_timeout`).

### Sincronización con el sistema del cliente
Cron del servidor (`/etc/cron.d/maykel`): `sync_agent --sistema` cada 30 min.
Si pasan 2 h sin sincronizar, el sitio marca "Stock desactualizado". Los productos del cliente que dejan de venir en un sync completo quedan en stock 0.
No ejecutes además la tarea programada de Windows (`instalar_sync.ps1`): sobraría.

---

## 3. Seguridad (estado y reglas)

- El backend corre con el usuario sin privilegios `maykel`, solo en `127.0.0.1:8080` (`BIND_HOST=127.0.0.1`) y aislado por systemd (`/etc/systemd/system/maykel.service.d/seguridad.conf`): solo puede escribir en `uploads/`. El `.env` queda `640 root:maykel`. Todo esto lo aplica `deploy/endurecer_servidor.sh` (se puede repetir; si el servicio no levanta, vuelve atrás solo): `Get-Content deployendurecer_servidor.sh -Raw | ssh -i $k $h "tr -d '\r' | bash -s"`.
- Las reservas públicas aceptan 5 por hora por IP y por correo (`RESERVAS_POR_HORA` en el entorno del proceso para cambiarlo).
- Firewall `ufw`: solo SSH (22), 80 y 443. PostgreSQL y el puerto 8080 **no** son públicos.
- SSH: **solo con llave** (`/etc/ssh/sshd_config.d/00-hardening.conf`: `PasswordAuthentication no`, `PermitRootLogin prohibit-password`) y `fail2ban` activo (bloquea IP con intentos fallidos; revisar con `fail2ban-client status sshd`). Si pierdes la llave, entra por la consola web de MOX.
- HTTPS con Let's Encrypt (TLS 1.2 y 1.3), cabecera HSTS y compresión gzip en Nginx (`/etc/nginx/conf.d/maykel-gzip.conf`); renovación automática (`certbot renew --dry-run` para probarla).
- Acceso al servidor solo por llave SSH. No compartas por chat contraseñas, `.env` ni la llave privada `maykel_vps`.
- Las claves de `admin`, `daniel` y `vendedor` se cambian en **Admin → Usuarios**.
- `/api/docs` (Swagger) está **apagado en producción**: solo se activa con `API_DOCS=1` en el `.env`, y se usa en el PC de desarrollo. Sin esa variable responde 404. Los endpoints `/api/admin/*` además exigen sesión.
- **Recuperar contraseña**: el login tiene «¿Olvidaste tu contraseña?». Envía al correo del usuario un enlace de un solo uso que vence en 30 minutos (`/#/restablecer?t=...`); en la base solo se guarda su SHA-256 (tabla `recuperaciones_clave`). La respuesta es la misma exista o no la cuenta, hay límite de solicitudes por IP y por usuario, y todo queda en `logs_auditoria`. El enlace se arma con `SITIO_URL` (o `CORS_ORIGIN`, o `https://maykel-repuestos2.cl`), nunca con la cabecera Host. Requiere SMTP configurado.
- El repositorio es público: jamás subas `.env`, claves ni respaldos.

---

## 4. Problemas comunes

| Síntoma | Causa y solución |
|---|---|
| `502 Bad Gateway` | El servidor Dart no corre: `systemctl status maykel` y `journalctl -u maykel -n 50` |
| La web muestra la versión vieja | Ctrl+F5; si sigue, repite 1A |
| `Permission denied (publickey)` al hacer `ssh` | Falta la llave en el servidor: entra por la consola de MOX y agrega la llave pública (`maykel_vps.pub`) a `~/.ssh/authorized_keys` |
| `desplegar.ps1 ... la ejecución de scripts está deshabilitada` | Usa `powershell -ExecutionPolicy Bypass -File .\desplegar.ps1` |
| `413` al subir una foto | `client_max_body_size` de Nginx (hoy 5M); el backend acepta hasta 3 MB |
| Error de contraseña de la BD | `DB_PASS` del `.env` distinto a la clave del usuario `postgres` |
| Stock desactualizado | `tail -n 20 /var/log/maykel_sync.log`; ¿cambió la clave del sistema del cliente? |
| Disco lleno (solo 5 GB) | `df -h /`; limpiar con `apt clean`, `journalctl --vacuum-size=100M`; o pedir más disco a MOX |
| Al pegar en la consola de MOX salen `^[[200~` | Escribe el comando a mano o pega con clic derecho |

---

## 5. Instalación desde cero (otro VPS)

Resumen de lo que se hizo; usa Ubuntu 24.04 LTS con acceso root por SSH y ≥ 20 GB de disco si es posible.

1. **DNS:** registros `A` para `@` y `www` hacia la IP del VPS (`nslookup tudominio.cl`).
2. **Llave SSH:** `ssh-keygen -t ed25519 -f $env:USERPROFILE\.ssh\maykel_vps -N '""'` y agrega la `.pub` a `/root/.ssh/authorized_keys` del servidor.
3. **Programas:** `apt update && apt install -y postgresql nginx certbot python3-certbot-nginx ufw`
4. **Carpetas y archivos:** crea `/opt/maykel/{backend/{bin,tools,docs,database,uploads,assets/fonts},app/build}` y sube con `scp`: `server`, `sync_agent` (compilados con `--target-os linux`, ver 1B), `openapi.yaml`, `schema.sql`, `migraciones.sql`, `assets/fonts/*` y la web (1A). Con el script `desplegar.ps1` esto es automático una vez creadas las carpetas.
5. **Base de datos:** `sudo -u postgres createdb maykel_repuestos2`, restaura `maykel.sql` (ver Respaldos) o usa `schema.sql` + `migraciones.sql` si parte vacía. Clave nueva: `ALTER USER postgres PASSWORD '...'`. El archivo SQL debe estar en `/tmp` (el usuario `postgres` no lee `/root`).
6. **`.env`** (`chmod 600`): `PORT=8080`, `DB_*`, `JWT_SECRET` y `SYNC_API_TOKEN` (`openssl rand -hex 32`), `CORS_ORIGIN=https://tudominio.cl`, `TRUST_PROXY=1`, `SISTEMA_URL/EMAIL/PASS/BODEGAS`.
7. **Servicio** `/etc/systemd/system/maykel.service`:
   ```
   [Unit]
   Description=Maykel Repuestos 2
   After=network.target postgresql.service
   [Service]
   WorkingDirectory=/opt/maykel/backend
   ExecStart=/opt/maykel/backend/bin/server
   Restart=always
   RestartSec=5
   [Install]
   WantedBy=multi-user.target
   ```
   `systemctl daemon-reload && systemctl enable --now maykel`
8. **Nginx** `/etc/nginx/sites-available/maykel` (enlazado en `sites-enabled`, sin el `default`):
   ```
   server {
       listen 80 default_server;
       server_name tudominio.cl www.tudominio.cl _;
       client_max_body_size 5M;
       location / {
           proxy_pass http://127.0.0.1:8080;
           proxy_set_header Host $host;
           proxy_set_header X-Forwarded-For $remote_addr;
           proxy_set_header X-Forwarded-Proto $scheme;
       }
   }
   ```
   `nginx -t && systemctl reload nginx`
9. **HTTPS:** `certbot --nginx -d tudominio.cl -d www.tudominio.cl --redirect --agree-tos -m tu@correo.cl -n`
10. **Firewall:** `ufw allow OpenSSH && ufw allow 'Nginx Full' && ufw --force enable`
11. **Cron** `/etc/cron.d/maykel` (permisos 644):
    ```
    SHELL=/bin/bash
    */30 * * * * root cd /opt/maykel/backend && ./tools/sync_agent --sistema >> /var/log/maykel_sync.log 2>&1
    0 3 * * * postgres pg_dump -Fc maykel_repuestos2 > /opt/respaldos/maykel_$(date +\%F).dump && find /opt/respaldos -name '*.dump' -mtime +14 -delete
    ```
    y `mkdir -p /opt/respaldos && chown postgres /opt/respaldos`.
12. **Prueba final:** `https://tudominio.cl`, login, reserva de prueba, que `/api/docs` responda 404, y `./tools/sync_agent --sistema` sin errores.
