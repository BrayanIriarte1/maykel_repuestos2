-- Active: 1793756482913@@127.0.0.1@5432@maykel_repuestos2
-- ============================================================================
-- Migraciones idempotentes. El servidor las aplica al arrancar (lib/db.dart).
-- Se pueden ejecutar tantas veces como se quiera: todo usa IF NOT EXISTS.
-- ============================================================================

-- Búsqueda de texto rápida (ILIKE '%algo%') sobre el catálogo.
CREATE EXTENSION IF NOT EXISTS pg_trgm;

CREATE INDEX IF NOT EXISTS idx_productos_nombre_trgm
  ON productos USING gin (nombre gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_productos_codigo_trgm
  ON productos USING gin (codigo_interno gin_trgm_ops);

-- Búsqueda por palabras en cualquier orden, sin tildes ni mayúsculas.
-- `busqueda` junta nombre, códigos, marca, modelo y descripción; `busqueda_compacta`
-- le quita todo lo que no sea letra o número (así "0w20" encuentra "0W-20").
ALTER TABLE productos ADD COLUMN IF NOT EXISTS busqueda text GENERATED ALWAYS AS (
  lower(translate(
    coalesce(nombre, '') || ' ' || coalesce(codigo_interno, '') || ' ' || coalesce(codigo_oem, '') || ' ' ||
    coalesce(marca_referencia, '') || ' ' || coalesce(modelo_referencia, '') || ' ' ||
    coalesce(descripcion_tecnica, ''),
    'áéíóúüñÁÉÍÓÚÜÑ', 'aeiouunAEIOUUN'))
) STORED;

ALTER TABLE productos ADD COLUMN IF NOT EXISTS busqueda_compacta text GENERATED ALWAYS AS (
  regexp_replace(lower(translate(
    coalesce(nombre, '') || ' ' || coalesce(codigo_interno, '') || ' ' || coalesce(codigo_oem, '') || ' ' ||
    coalesce(marca_referencia, '') || ' ' || coalesce(modelo_referencia, '') || ' ' ||
    coalesce(descripcion_tecnica, ''),
    'áéíóúüñÁÉÍÓÚÜÑ', 'aeiouunAEIOUUN')), '[^a-z0-9]', '', 'g')
) STORED;

CREATE INDEX IF NOT EXISTS idx_productos_busqueda_trgm
  ON productos USING gin (busqueda gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_productos_busqueda_compacta_trgm
  ON productos USING gin (busqueda_compacta gin_trgm_ops);

-- Filtros más usados del catálogo público y del panel.
CREATE INDEX IF NOT EXISTS idx_productos_estado_marca
  ON productos (estado_catalogo, marca_referencia, modelo_referencia);

CREATE INDEX IF NOT EXISTS idx_productos_stock
  ON productos (stock_actual) WHERE stock_actual <= 3;

CREATE INDEX IF NOT EXISTS idx_productos_sync
  ON productos (ultima_sincronizacion DESC);

-- Claves foráneas sin índice (borrados y joins lentos).
CREATE INDEX IF NOT EXISTS idx_reserva_detalles_reserva ON reserva_detalles (reserva_id);
CREATE INDEX IF NOT EXISTS idx_reserva_detalles_producto ON reserva_detalles (producto_id);
CREATE INDEX IF NOT EXISTS idx_reservas_creado ON reservas (creado_en DESC);
CREATE INDEX IF NOT EXISTS idx_reservas_estado ON reservas (estado);
CREATE INDEX IF NOT EXISTS idx_ventas_producto ON ventas (producto_id);
CREATE INDEX IF NOT EXISTS idx_metricas_producto ON metricas_demanda (producto_id);
CREATE INDEX IF NOT EXISTS idx_usuarios_rol ON usuarios (rol_id);

-- Registros de auditoría y sincronización: consulta por fecha y limpieza.
CREATE INDEX IF NOT EXISTS idx_logs_sync_fecha ON logs_sincronizacion (fecha_inicio DESC);
CREATE INDEX IF NOT EXISTS idx_logs_auditoria_fecha ON logs_auditoria (fecha DESC);

-- Integridad: precios y stock nunca negativos (el stock ya lo exige el esquema).
ALTER TABLE productos DROP CONSTRAINT IF EXISTS productos_precio_no_negativo;
ALTER TABLE productos ADD CONSTRAINT productos_precio_no_negativo
  CHECK (precio_referencia IS NULL OR precio_referencia >= 0) NOT VALID;

-- Un nombre de producto nunca debe quedar vacío.
ALTER TABLE productos DROP CONSTRAINT IF EXISTS productos_nombre_no_vacio;
ALTER TABLE productos ADD CONSTRAINT productos_nombre_no_vacio
  CHECK (length(btrim(nombre)) > 0) NOT VALID;

-- Origen del producto: SISTEMA (viene del sync con el cliente) o MANUAL (creado en el panel).
-- Solo los de SISTEMA se ponen en stock 0 cuando el cliente deja de enviarlos.
ALTER TABLE productos ADD COLUMN IF NOT EXISTS origen VARCHAR(10) NOT NULL DEFAULT 'MANUAL';
-- Solo se ejecuta si aún no hay ningún producto marcado SISTEMA (primera vez / base restaurada).
UPDATE productos SET origen = 'SISTEMA'
  WHERE origen = 'MANUAL' AND codigo_interno NOT LIKE 'MR-%'
    AND NOT EXISTS (SELECT 1 FROM productos WHERE origen = 'SISTEMA');

-- Reservas: indica si ya se descontó su stock (confirmada/entregada), para no descontar dos veces.
ALTER TABLE reservas ADD COLUMN IF NOT EXISTS stock_descontado BOOLEAN NOT NULL DEFAULT FALSE;
CREATE INDEX IF NOT EXISTS idx_reservas_retenidas ON reservas (id) WHERE stock_descontado;

-- Ventas generadas al entregar una reserva (se anulan si la reserva deja de estar entregada).
ALTER TABLE ventas ADD COLUMN IF NOT EXISTS reserva_id INT REFERENCES reservas(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_ventas_reserva ON ventas (reserva_id) WHERE reserva_id IS NOT NULL;

-- Recuperación de contraseña: enlaces de un solo uso enviados por correo.
-- Solo se guarda el SHA-256 del enlace, nunca el enlace en sí.
CREATE TABLE IF NOT EXISTS recuperaciones_clave (
    id SERIAL PRIMARY KEY,
    usuario_id INT NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    token_hash CHAR(64) UNIQUE NOT NULL,
    expira_en TIMESTAMP NOT NULL,
    usado_en TIMESTAMP,
    ip_origen VARCHAR(64),
    creado_en TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_recuperaciones_usuario ON recuperaciones_clave (usuario_id);

-- Reservas archivadas: se quitan del tablero del panel pero nunca se borran
-- (quedan en el historial con quién y cuándo las archivó).
ALTER TABLE reservas ADD COLUMN IF NOT EXISTS archivada BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE reservas ADD COLUMN IF NOT EXISTS archivada_en TIMESTAMP;
ALTER TABLE reservas ADD COLUMN IF NOT EXISTS archivada_por VARCHAR(60);
CREATE INDEX IF NOT EXISTS idx_reservas_archivada ON reservas (archivada);
