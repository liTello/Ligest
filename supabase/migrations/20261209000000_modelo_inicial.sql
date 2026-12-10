-- =====================================================================
-- LiGEST · Modelo de datos inicial (v0.1)
-- Base: Supabase (PostgreSQL 15+). Basado en el documento
-- "LiGEST – Diseño del modelo de datos (v0.1)", decisiones confirmadas
-- por li el 2026-12-09.
--
-- Principios:
--   * SaaS: organizacion -> agencia (1 RUC) -> sede.
--   * Toda tabla operativa lleva agencia_id y se protege con RLS.
--   * El dinero no se edita ni se borra: se anula con un movimiento inverso.
--   * Saldos (reserva.pagado/saldo, saldo de cuentas) los mantiene la base.
-- =====================================================================

create extension if not exists pgcrypto;


-- ---------------------------------------------------------------------
-- Tipos
-- ---------------------------------------------------------------------
create type moneda            as enum ('PEN', 'USD');
create type estado_registro   as enum ('activo', 'inactivo');
create type tipo_doc_identidad as enum ('DNI', 'CE', 'PASAPORTE', 'RUC', 'OTRO');
create type tipo_proveedor    as enum ('hotel', 'transporte', 'guia', 'operador', 'agencia_aliada', 'otro');
create type estado_reserva    as enum ('cotizacion', 'confirmada', 'en_curso', 'finalizada', 'anulada');
create type categoria_reserva as enum ('paquete', 'solo_hotel', 'solo_tours', 'otro');
create type tipo_item         as enum ('tour', 'hotel', 'pasaje', 'traslado', 'otro');
create type tipo_cuenta       as enum ('caja_efectivo', 'banco', 'billetera_digital', 'pasarela');
create type codigo_metodo     as enum ('EFECTIVO', 'TARJETA', 'TRANSFERENCIA', 'YAPE', 'PLIN', 'LINK_PAGO', 'CHEQUE');
create type estado_amortizacion as enum ('pendiente_validacion', 'vigente', 'rechazada', 'anulada');
create type estado_constancia as enum ('pendiente', 'validada', 'rechazada');
create type tipo_movimiento   as enum ('ingreso', 'egreso', 'traspaso_entrada', 'traspaso_salida', 'ajuste');
create type estado_sesion     as enum ('abierta', 'cerrada', 'cierre_forzado');
create type estado_egreso     as enum ('borrador', 'aprobado', 'pagado', 'anulado');
create type estado_traspaso   as enum ('enviado', 'aceptado', 'rechazado', 'liquidado');
create type tipo_concepto     as enum ('ingreso', 'egreso');
create type tipo_comprobante  as enum ('01', '03', '07', '08');  -- factura, boleta, NC, ND
create type estado_sunat      as enum ('pendiente', 'enviado', 'aceptado', 'aceptado_con_observaciones', 'rechazado', 'anulado');

-- Columnas de auditoría comunes (se repiten en cada tabla):
--   creado_en, creado_por, actualizado_en, actualizado_por

-- ---------------------------------------------------------------------
-- 1. Organización, agencias, sedes, usuarios y roles
-- ---------------------------------------------------------------------
create table organizacion (
  id                  uuid primary key default gen_random_uuid(),
  nombre              text not null,
  plan                text not null default 'basico',
  estado_suscripcion  text not null default 'prueba' check (estado_suscripcion in ('prueba', 'activa', 'vencida', 'suspendida')),
  fecha_vencimiento   date,
  creado_en           timestamptz not null default now(),
  actualizado_en      timestamptz not null default now()
);

create table agencia (
  id                uuid primary key default gen_random_uuid(),
  organizacion_id   uuid not null references organizacion(id),
  ruc               char(11) not null unique check (ruc ~ '^(10|15|17|20)[0-9]{9}$'),
  razon_social      text not null,
  nombre_comercial  text,
  direccion_fiscal  text not null,
  ubigeo            char(6),
  moneda_base       moneda not null default 'PEN',
  estado            estado_registro not null default 'activo',
  creado_en         timestamptz not null default now(),
  actualizado_en    timestamptz not null default now()
);
create index on agencia (organizacion_id);

create table sede (
  id              uuid primary key default gen_random_uuid(),
  agencia_id      uuid not null references agencia(id),
  nombre          text not null,
  direccion       text,
  ciudad          text,
  ubigeo          char(6),
  telefono        text,
  estado          estado_registro not null default 'activo',
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now(),
  unique (agencia_id, nombre)
);

-- usuario.id = auth.users.id de Supabase (login por correo).
create table usuario (
  id               uuid primary key,  -- references auth.users(id) en Supabase
  organizacion_id  uuid references organizacion(id),  -- nulo = superadmin de LiGEST
  nombre           text not null,
  documento        text,
  correo           text not null unique,
  telefono         text,
  es_superadmin    boolean not null default false,
  estado           estado_registro not null default 'activo',
  ultimo_acceso    timestamptz,
  creado_en        timestamptz not null default now(),
  actualizado_en   timestamptz not null default now()
);

create table permiso (
  id           uuid primary key default gen_random_uuid(),
  codigo       text not null unique,
  descripcion  text not null
);

create table rol (
  id               uuid primary key default gen_random_uuid(),
  organizacion_id  uuid references organizacion(id),  -- nulo = rol base del sistema
  nombre           text not null,
  unique nulls not distinct (organizacion_id, nombre)
);

create table rol_permiso (
  rol_id      uuid not null references rol(id) on delete cascade,
  permiso_id  uuid not null references permiso(id) on delete cascade,
  primary key (rol_id, permiso_id)
);

-- Dónde trabaja cada usuario. agencia_id nulo = toda la organización (Dueño).
create table usuario_asignacion (
  id          uuid primary key default gen_random_uuid(),
  usuario_id  uuid not null references usuario(id),
  rol_id      uuid not null references rol(id),
  agencia_id  uuid references agencia(id),
  sede_id     uuid references sede(id),
  desde       date not null default current_date,
  hasta       date,
  check (sede_id is null or agencia_id is not null)
);
create index on usuario_asignacion (usuario_id);

-- ---------------------------------------------------------------------
-- 2. Catálogos por agencia
-- ---------------------------------------------------------------------
create table tipo_cambio (
  agencia_id  uuid not null references agencia(id),
  fecha       date not null,
  moneda      moneda not null default 'USD',
  compra      numeric(10,4) not null check (compra > 0),
  venta       numeric(10,4) not null check (venta > 0),
  primary key (agencia_id, fecha, moneda)
);

create table canal_venta (
  id          uuid primary key default gen_random_uuid(),
  agencia_id  uuid not null references agencia(id),
  nombre      text not null,  -- oficina, WhatsApp, Facebook, web, TikTok, recomendación...
  activo      boolean not null default true,
  unique (agencia_id, nombre)
);

create table concepto (
  id          uuid primary key default gen_random_uuid(),
  agencia_id  uuid not null references agencia(id),
  tipo        tipo_concepto not null,
  nombre      text not null,
  activo      boolean not null default true,
  unique (agencia_id, tipo, nombre)
);

create table cuenta_financiera (
  id          uuid primary key default gen_random_uuid(),
  agencia_id  uuid not null references agencia(id),
  sede_id     uuid references sede(id),
  tipo        tipo_cuenta not null,
  nombre      text not null,       -- "Caja sede Cusco", "BCP soles", "Yape 987..."
  banco       text,
  numero      text,
  moneda      moneda not null default 'PEN',
  activo      boolean not null default true,
  unique (agencia_id, nombre)
);

create table metodo_pago (
  id                   uuid primary key default gen_random_uuid(),
  agencia_id           uuid not null references agencia(id),
  codigo               codigo_metodo not null,
  nombre               text not null,
  cuenta_destino_id    uuid references cuenta_financiera(id),  -- nulo en EFECTIVO: va a la caja de la sesión
  requiere_constancia  boolean not null default false,
  comision_pct         numeric(5,2) not null default 0,
  activo               boolean not null default true,
  unique (agencia_id, nombre)
);

-- ---------------------------------------------------------------------
-- 3. Clientes, proveedores y reservas
-- ---------------------------------------------------------------------
create table cliente (
  id               uuid primary key default gen_random_uuid(),
  organizacion_id  uuid not null references organizacion(id),
  tipo_doc         tipo_doc_identidad not null,
  num_doc          text not null,
  nombres          text,
  razon_social     text,
  telefono         text,
  correo           text,
  pais             char(2) default 'PE',
  direccion        text,
  creado_en        timestamptz not null default now(),
  actualizado_en   timestamptz not null default now(),
  unique (organizacion_id, tipo_doc, num_doc),
  check (nombres is not null or razon_social is not null)
);

create table proveedor (
  id               uuid primary key default gen_random_uuid(),
  agencia_id       uuid not null references agencia(id),
  tipo             tipo_proveedor not null,
  ruc_o_doc        text,
  nombre           text not null,
  contacto         text,
  telefono         text,
  cuenta_bancaria  text,
  agencia_ligest_id uuid references agencia(id),  -- si el proveedor es otra agencia que usa LiGEST
  activo           boolean not null default true
);
create index on proveedor (agencia_id);

-- Correlativos (reservas, recibos) por agencia/sede y año.
create table correlativo (
  agencia_id  uuid not null references agencia(id),
  sede_id     uuid references sede(id),
  clave       text not null,           -- 'reserva', 'recibo'
  anio        int  not null,
  ultimo      int  not null default 0,
  unique nulls not distinct (agencia_id, sede_id, clave, anio)
);

create table reserva (
  id              uuid primary key default gen_random_uuid(),
  agencia_id      uuid not null references agencia(id),
  sede_id         uuid not null references sede(id),
  codigo          text not null,                 -- R2026-000123
  fecha_registro  timestamptz not null default now(),
  cliente_id      uuid not null references cliente(id),
  num_pax         int not null default 1 check (num_pax > 0),
  fecha_inicio    date,
  fecha_fin       date,
  asesor_id       uuid references usuario(id),
  canal_venta_id  uuid references canal_venta(id),
  categoria       categoria_reserva not null default 'paquete',
  moneda          moneda not null default 'PEN',
  total           numeric(12,2) not null default 0,   -- lo mantiene la base
  pagado          numeric(12,2) not null default 0,   -- lo mantiene la base
  saldo           numeric(12,2) generated always as (total - pagado) stored,
  costo_total     numeric(12,2) not null default 0,   -- lo mantiene la base
  ajuste          numeric(12,2) not null default 0,   -- descuento (-) o recargo (+) autorizado
  estado          estado_reserva not null default 'confirmada',
  traspaso_origen_id uuid,                             -- si llegó de otra agencia (FK al final)
  observaciones   text,
  creado_en       timestamptz not null default now(),
  creado_por      uuid references usuario(id),
  actualizado_en  timestamptz not null default now(),
  unique (agencia_id, codigo),
  check (fecha_fin is null or fecha_inicio is null or fecha_fin >= fecha_inicio)
);
create index on reserva (agencia_id, fecha_registro desc);
create index on reserva (cliente_id);

create table reserva_pasajero (
  id              uuid primary key default gen_random_uuid(),
  reserva_id      uuid not null references reserva(id) on delete cascade,
  cliente_id      uuid not null references cliente(id),
  es_responsable  boolean not null default false,
  unique (reserva_id, cliente_id)
);

create table reserva_item (
  id               uuid primary key default gen_random_uuid(),
  reserva_id       uuid not null references reserva(id) on delete cascade,
  tipo             tipo_item not null,
  descripcion      text not null,
  fecha_servicio   date,
  cantidad         numeric(10,2) not null default 1 check (cantidad > 0),
  precio_venta     numeric(12,2) not null check (precio_venta >= 0),
  costo_operativo  numeric(12,2) not null default 0 check (costo_operativo >= 0),
  proveedor_id     uuid references proveedor(id),
  anulado          boolean not null default false
);
create index on reserva_item (reserva_id);

-- ---------------------------------------------------------------------
-- 4. Cajas
-- ---------------------------------------------------------------------
create table caja (
  id                    uuid primary key default gen_random_uuid(),
  sede_id               uuid not null references sede(id),
  cuenta_financiera_id  uuid not null unique references cuenta_financiera(id),  -- tipo caja_efectivo
  nombre                text not null,
  activo                boolean not null default true
);

create table sesion_caja (
  id               uuid primary key default gen_random_uuid(),
  agencia_id       uuid not null references agencia(id),
  caja_id          uuid not null references caja(id),
  usuario_id       uuid not null references usuario(id),
  fecha_operacion  date not null default current_date,
  abierta_en       timestamptz not null default now(),
  monto_apertura   numeric(12,2) not null check (monto_apertura >= 0),
  cerrada_en       timestamptz,
  cerrada_por      uuid references usuario(id),
  monto_esperado   numeric(12,2),
  monto_contado    numeric(12,2),
  diferencia       numeric(12,2) generated always as (monto_contado - monto_esperado) stored,
  estado           estado_sesion not null default 'abierta',
  observacion      text,
  check (estado = 'abierta' or (cerrada_en is not null and monto_contado is not null)),
  check (diferencia is null or diferencia = 0 or observacion is not null)
);
-- Una sola sesión abierta por caja.
create unique index sesion_caja_una_abierta on sesion_caja (caja_id) where estado = 'abierta';

create table arqueo_detalle (
  id              uuid primary key default gen_random_uuid(),
  sesion_caja_id  uuid not null references sesion_caja(id) on delete cascade,
  moneda          moneda not null default 'PEN',
  denominacion    numeric(8,2) not null,
  cantidad        int not null check (cantidad >= 0),
  subtotal        numeric(12,2) generated always as (denominacion * cantidad) stored
);

create table resumen_cierre_metodo (
  sesion_caja_id   uuid not null references sesion_caja(id) on delete cascade,
  metodo_pago_id   uuid not null references metodo_pago(id),
  num_operaciones  int not null,
  total            numeric(12,2) not null,
  primary key (sesion_caja_id, metodo_pago_id)
);

-- ---------------------------------------------------------------------
-- 5. Pagos, recibos y constancias
-- ---------------------------------------------------------------------
create table amortizacion (
  id                    uuid primary key default gen_random_uuid(),
  agencia_id            uuid not null references agencia(id),
  reserva_id            uuid not null references reserva(id),
  fecha_hora            timestamptz not null default now(),
  metodo_pago_id        uuid not null references metodo_pago(id),
  cuenta_financiera_id  uuid not null references cuenta_financiera(id),
  sesion_caja_id        uuid references sesion_caja(id),  -- obligatorio si es efectivo (trigger)
  moneda                moneda not null default 'PEN',
  monto                 numeric(12,2) not null check (monto > 0),
  tipo_cambio           numeric(10,4) not null default 1,
  monto_pen             numeric(12,2) generated always as (round(monto * tipo_cambio, 2)) stored,
  referencia_operacion  text,
  estado                estado_amortizacion not null default 'vigente',
  motivo_anulacion      text,
  usuario_id            uuid not null references usuario(id),
  check (estado <> 'anulada' or motivo_anulacion is not null)
);
create index on amortizacion (reserva_id);
create index on amortizacion (agencia_id, estado);

create table recibo (
  id               uuid primary key default gen_random_uuid(),
  agencia_id       uuid not null references agencia(id),
  sede_id          uuid not null references sede(id),
  serie            text not null default 'RI',
  numero           int  not null,
  amortizacion_id  uuid not null unique references amortizacion(id),
  fecha            timestamptz not null default now(),
  monto            numeric(12,2) not null,
  anulado          boolean not null default false,
  unique (sede_id, serie, numero)
);

create table constancia (
  id                uuid primary key default gen_random_uuid(),
  amortizacion_id   uuid not null references amortizacion(id),
  archivo_url       text,           -- ruta en Supabase Storage
  numero_operacion  text,
  banco_origen      text,
  estado            estado_constancia not null default 'pendiente',
  validado_por      uuid references usuario(id),
  fecha_validacion  timestamptz,
  motivo_rechazo    text,
  creado_en         timestamptz not null default now(),
  check (estado <> 'rechazada' or motivo_rechazo is not null)
);
create index on constancia (estado, creado_en);

-- ---------------------------------------------------------------------
-- 6. Egresos, comisiones y traspasos
-- ---------------------------------------------------------------------
create table egreso (
  id                        uuid primary key default gen_random_uuid(),
  agencia_id                uuid not null references agencia(id),
  sede_id                   uuid references sede(id),
  fecha                     date not null default current_date,
  concepto_id               uuid not null references concepto(id),
  proveedor_id              uuid references proveedor(id),
  reserva_id                uuid references reserva(id),
  reserva_item_id           uuid references reserva_item(id),
  cuenta_financiera_id      uuid references cuenta_financiera(id),  -- al pagar
  sesion_caja_id            uuid references sesion_caja(id),         -- si se paga en efectivo
  moneda                    moneda not null default 'PEN',
  monto                     numeric(12,2) not null check (monto > 0),
  tipo_cambio               numeric(10,4) not null default 1,
  monto_pen                 numeric(12,2) generated always as (round(monto * tipo_cambio, 2)) stored,
  descripcion               text,
  tiene_comprobante         boolean not null default false,
  tipo_comprobante          text,
  serie_numero_comprobante  text,
  estado                    estado_egreso not null default 'borrador',
  aprobado_por              uuid references usuario(id),
  pagado_en                 timestamptz,
  creado_por                uuid references usuario(id),
  creado_en                 timestamptz not null default now(),
  check (estado <> 'pagado' or cuenta_financiera_id is not null)
);
create index on egreso (agencia_id, fecha desc);
create index on egreso (reserva_id);

create table comision (
  id                     uuid primary key default gen_random_uuid(),
  reserva_id             uuid not null references reserva(id),
  beneficiario_usuario_id   uuid references usuario(id),
  beneficiario_proveedor_id uuid references proveedor(id),
  monto                  numeric(12,2) not null check (monto > 0),
  estado                 text not null default 'pendiente' check (estado in ('pendiente', 'pagada', 'anulada')),
  egreso_id              uuid references egreso(id),
  check (num_nonnulls(beneficiario_usuario_id, beneficiario_proveedor_id) = 1)
);

create table traspaso (
  id                  uuid primary key default gen_random_uuid(),
  agencia_origen_id   uuid not null references agencia(id),
  agencia_destino_id  uuid not null references agencia(id),
  reserva_origen_id   uuid not null references reserva(id),
  reserva_destino_id  uuid references reserva(id),   -- se crea al aceptar
  detalle             jsonb not null default '[]',   -- ítems traspasados
  moneda              moneda not null default 'PEN',
  monto_acordado      numeric(12,2) not null check (monto_acordado >= 0),
  estado              estado_traspaso not null default 'enviado',
  creado_en           timestamptz not null default now(),
  respondido_en       timestamptz,
  check (agencia_origen_id <> agencia_destino_id)
);
alter table reserva add constraint reserva_traspaso_origen_fk
  foreign key (traspaso_origen_id) references traspaso(id);

create table cuenta_entre_agencias (
  id                     uuid primary key default gen_random_uuid(),
  agencia_deudora_id     uuid not null references agencia(id),
  agencia_acreedora_id   uuid not null references agencia(id),
  traspaso_id            uuid not null unique references traspaso(id),
  moneda                 moneda not null default 'PEN',
  monto                  numeric(12,2) not null,
  saldo                  numeric(12,2) not null,
  estado                 text not null default 'pendiente' check (estado in ('pendiente', 'parcial', 'liquidada'))
);

-- ---------------------------------------------------------------------
-- 7. Libro único de movimientos de dinero
-- ---------------------------------------------------------------------
create table movimiento_financiero (
  id                    uuid primary key default gen_random_uuid(),
  agencia_id            uuid not null references agencia(id),
  cuenta_financiera_id  uuid not null references cuenta_financiera(id),
  fecha_hora            timestamptz not null default now(),
  tipo                  tipo_movimiento not null,
  origen_tipo           text not null check (origen_tipo in ('amortizacion', 'egreso', 'traspaso_cuentas', 'ajuste', 'liquidacion_agencias')),
  origen_id             uuid,
  moneda                moneda not null default 'PEN',
  monto                 numeric(12,2) not null,     -- con signo: + entra, - sale
  monto_pen             numeric(12,2) not null,
  sesion_caja_id        uuid references sesion_caja(id),
  anula_a_id            uuid references movimiento_financiero(id),  -- movimiento inverso
  descripcion           text,
  usuario_id            uuid references usuario(id)
);
create index on movimiento_financiero (agencia_id, fecha_hora desc);
create index on movimiento_financiero (cuenta_financiera_id, fecha_hora desc);
create index on movimiento_financiero (sesion_caja_id);

-- ---------------------------------------------------------------------
-- 8. Facturación electrónica SUNAT (vía OSE/PSE)
-- ---------------------------------------------------------------------
create table config_facturacion (
  agencia_id           uuid primary key references agencia(id),
  proveedor            text not null,           -- nubefact, efact, bizlinks...
  modo                 text not null default 'beta' check (modo in ('beta', 'produccion')),
  credenciales_vault_id uuid,                   -- secreto en Supabase Vault, nunca en texto plano
  certificado_vault_id  uuid,                   -- opcional: algunos PSE usan su propio certificado
  certificado_vence    date,
  activo               boolean not null default false
);

create table serie_comprobante (
  id            uuid primary key default gen_random_uuid(),
  agencia_id    uuid not null references agencia(id),
  sede_id       uuid not null references sede(id),
  tipo          tipo_comprobante not null,
  serie         char(4) not null check (serie ~ '^[FB][A-Z0-9]{3}$'),
  ultimo_numero int not null default 0,
  activo        boolean not null default true,
  unique (agencia_id, serie)
);

create table comprobante (
  id                  uuid primary key default gen_random_uuid(),
  agencia_id          uuid not null references agencia(id),
  sede_id             uuid not null references sede(id),
  serie_id            uuid not null references serie_comprobante(id),
  tipo                tipo_comprobante not null,
  serie               char(4) not null,
  numero              int not null,
  fecha_emision       date not null default current_date,
  cliente_id          uuid not null references cliente(id),
  tipo_doc_cliente    tipo_doc_identidad not null,
  num_doc_cliente     text not null,
  moneda              moneda not null default 'PEN',
  tipo_cambio         numeric(10,4) not null default 1,
  op_gravada          numeric(12,2) not null default 0,
  op_exonerada        numeric(12,2) not null default 0,
  op_inafecta         numeric(12,2) not null default 0,
  op_exportacion      numeric(12,2) not null default 0,
  igv                 numeric(12,2) not null default 0,
  total               numeric(12,2) not null,
  reserva_id          uuid references reserva(id),
  comprobante_ref_id  uuid references comprobante(id),   -- para notas de crédito/débito
  motivo_nota         text,
  estado_sunat        estado_sunat not null default 'pendiente',
  codigo_respuesta    text,
  mensaje_respuesta   text,
  hash                text,
  xml_url             text,
  cdr_url             text,
  pdf_url             text,
  creado_por          uuid references usuario(id),
  creado_en           timestamptz not null default now(),
  unique (agencia_id, serie, numero),
  check (tipo <> '01' or tipo_doc_cliente = 'RUC'),
  check (tipo not in ('07', '08') or (comprobante_ref_id is not null and motivo_nota is not null))
);
create index on comprobante (agencia_id, fecha_emision desc);
create index on comprobante (estado_sunat);

create table comprobante_item (
  id               uuid primary key default gen_random_uuid(),
  comprobante_id   uuid not null references comprobante(id) on delete cascade,
  reserva_item_id  uuid references reserva_item(id),
  descripcion      text not null,
  cantidad         numeric(10,2) not null,
  unidad           text not null default 'ZZ',   -- ZZ = servicio
  valor_unitario   numeric(12,4) not null,       -- sin IGV
  precio_unitario  numeric(12,4) not null,       -- con IGV
  afectacion_igv   char(2) not null default '10',-- catálogo 07 SUNAT (10 gravado, 40 exportación...)
  igv              numeric(12,2) not null default 0,
  total            numeric(12,2) not null
);

create table comprobante_pago (
  comprobante_id   uuid not null references comprobante(id) on delete cascade,
  amortizacion_id  uuid not null references amortizacion(id),
  monto            numeric(12,2) not null,
  primary key (comprobante_id, amortizacion_id)
);

create table resumen_diario (
  id          uuid primary key default gen_random_uuid(),
  agencia_id  uuid not null references agencia(id),
  tipo        text not null check (tipo in ('resumen_boletas', 'comunicacion_baja')),
  fecha       date not null,
  ticket      text,
  estado      estado_sunat not null default 'pendiente',
  items       jsonb not null default '[]'
);

create table envio_sunat (
  id              uuid primary key default gen_random_uuid(),
  comprobante_id  uuid references comprobante(id),
  resumen_id      uuid references resumen_diario(id),
  intento         int not null default 1,
  fecha           timestamptz not null default now(),
  request         jsonb,
  response        jsonb,
  ticket          text,
  check (num_nonnulls(comprobante_id, resumen_id) = 1)
);

-- ---------------------------------------------------------------------
-- 9. Auditoría
-- ---------------------------------------------------------------------
create table auditoria (
  id               bigint generated always as identity primary key,
  organizacion_id  uuid,
  agencia_id       uuid,
  usuario_id       uuid,
  fecha_hora       timestamptz not null default now(),
  tabla            text not null,
  registro_id      text,
  accion           text not null,   -- INSERT, UPDATE, DELETE
  antes            jsonb,
  despues          jsonb
);
create index on auditoria (agencia_id, fecha_hora desc);

-- =====================================================================
-- Funciones y triggers
-- =====================================================================

-- Usuario actual (Supabase: auth.uid()). Se puede sobreescribir en pruebas.
create or replace function usuario_actual() returns uuid
language sql stable as $$
  select coalesce(
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid,
    nullif(current_setting('ligest.usuario_id', true), '')::uuid
  );
$$;

-- Agencias que puede ver el usuario actual.
create or replace function agencias_visibles() returns setof uuid
language sql stable security definer set search_path = public as $$
  select a.id
  from usuario u
  join usuario_asignacion ua on ua.usuario_id = u.id
                            and current_date between ua.desde and coalesce(ua.hasta, 'infinity')
  join agencia a on (ua.agencia_id = a.id)
                 or (ua.agencia_id is null and a.organizacion_id = u.organizacion_id)
  where u.id = usuario_actual() and u.estado = 'activo';
$$;

create or replace function organizacion_actual() returns uuid
language sql stable security definer set search_path = public as $$
  select organizacion_id from usuario where id = usuario_actual();
$$;

-- ¿El usuario actual tiene el permiso en esa agencia?
create or replace function tiene_permiso(p_codigo text, p_agencia uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from usuario u
    join usuario_asignacion ua on ua.usuario_id = u.id
                              and current_date between ua.desde and coalesce(ua.hasta, 'infinity')
    join rol_permiso rp on rp.rol_id = ua.rol_id
    join permiso p on p.id = rp.permiso_id and p.codigo = p_codigo
    left join agencia a on a.id = p_agencia
    where u.id = usuario_actual()
      and (ua.agencia_id = p_agencia or (ua.agencia_id is null and a.organizacion_id = u.organizacion_id))
  );
$$;

-- Siguiente número de un correlativo (con bloqueo de fila).
create or replace function siguiente_correlativo(p_agencia uuid, p_sede uuid, p_clave text, p_anio int)
returns int language plpgsql as $$
declare v int;
begin
  insert into correlativo (agencia_id, sede_id, clave, anio, ultimo)
  values (p_agencia, p_sede, p_clave, p_anio, 1)
  on conflict (agencia_id, sede_id, clave, anio)
  do update set ultimo = correlativo.ultimo + 1
  returning ultimo into v;
  return v;
end $$;

-- Código de reserva R2026-000123 por agencia.
create or replace function reserva_asignar_codigo() returns trigger language plpgsql as $$
declare n int; y int := extract(year from coalesce(new.fecha_registro, now()));
begin
  if new.codigo is null then
    n := siguiente_correlativo(new.agencia_id, null, 'reserva', y);
    new.codigo := 'R' || y || '-' || lpad(n::text, 6, '0');
  end if;
  return new;
end $$;
create trigger trg_reserva_codigo before insert on reserva
  for each row execute function reserva_asignar_codigo();

-- Recalcula total, costo y pagado de una reserva.
create or replace function reserva_recalcular(p_reserva uuid) returns void language sql as $$
  update reserva r set
    total = coalesce((select sum(precio_venta * cantidad) from reserva_item
                      where reserva_id = r.id and not anulado), 0) + r.ajuste,
    costo_total = coalesce((select sum(costo_operativo * cantidad) from reserva_item
                            where reserva_id = r.id and not anulado), 0),
    pagado = coalesce((select sum(case when a.moneda = r.moneda then a.monto
                                       when r.moneda = 'PEN' then a.monto_pen
                                       else round(a.monto_pen / nullif(a.tipo_cambio, 0), 2) end)
                       from amortizacion a
                       where a.reserva_id = r.id and a.estado = 'vigente'), 0),
    actualizado_en = now()
  where r.id = p_reserva;
$$;

create or replace function trg_recalcular_reserva() returns trigger language plpgsql as $$
begin
  perform reserva_recalcular(coalesce(new.reserva_id, old.reserva_id));
  return null;
end $$;
create trigger trg_item_recalcula after insert or update or delete on reserva_item
  for each row execute function trg_recalcular_reserva();
create trigger trg_amort_recalcula after insert or update of estado, monto on amortizacion
  for each row execute function trg_recalcular_reserva();

-- Reglas al registrar una amortización.
create or replace function amortizacion_validar() returns trigger language plpgsql as $$
declare m metodo_pago; s sesion_caja; c caja;
begin
  select * into m from metodo_pago where id = new.metodo_pago_id;
  if m.agencia_id <> new.agencia_id then
    raise exception 'El método de pago no pertenece a la agencia';
  end if;

  if m.codigo = 'EFECTIVO' then
    if new.sesion_caja_id is null then
      raise exception 'Un cobro en efectivo necesita una caja abierta';
    end if;
    select * into s from sesion_caja where id = new.sesion_caja_id;
    if s.estado <> 'abierta' or s.fecha_operacion <> current_date then
      raise exception 'La caja no está abierta hoy: ciérrela y abra una nueva sesión';
    end if;
    select * into c from caja where id = s.caja_id;
    new.cuenta_financiera_id := c.cuenta_financiera_id;
  else
    new.sesion_caja_id := null;
    new.cuenta_financiera_id := coalesce(new.cuenta_financiera_id, m.cuenta_destino_id);
  end if;

  if tg_op = 'INSERT' then
    new.estado := case when m.requiere_constancia then 'pendiente_validacion' else 'vigente' end;
  end if;
  return new;
end $$;
create trigger trg_amort_validar before insert on amortizacion
  for each row execute function amortizacion_validar();

-- Cuando una amortización queda vigente: recibo + movimiento. Si se anula: movimiento inverso.
create or replace function amortizacion_efectos() returns trigger language plpgsql as $$
declare r reserva; n int; mov uuid; ses uuid;
begin
  select * into r from reserva where id = new.reserva_id;

  if new.estado = 'vigente' and (tg_op = 'INSERT' or old.estado <> 'vigente') then
    n := siguiente_correlativo(new.agencia_id, r.sede_id, 'recibo', extract(year from now())::int);
    insert into recibo (agencia_id, sede_id, numero, amortizacion_id, monto)
    values (new.agencia_id, r.sede_id, n, new.id, new.monto);

    insert into movimiento_financiero (agencia_id, cuenta_financiera_id, tipo, origen_tipo, origen_id,
                                       moneda, monto, monto_pen, sesion_caja_id, usuario_id, descripcion)
    values (new.agencia_id, new.cuenta_financiera_id, 'ingreso', 'amortizacion', new.id,
            new.moneda, new.monto, new.monto_pen, new.sesion_caja_id, new.usuario_id,
            'Amortización reserva ' || r.codigo);

  elsif tg_op = 'UPDATE' and old.estado = 'vigente' and new.estado = 'anulada' then
    update recibo set anulado = true where amortizacion_id = new.id;
    select id into mov from movimiento_financiero
      where origen_tipo = 'amortizacion' and origen_id = new.id and anula_a_id is null
      order by fecha_hora limit 1;
    -- Si fue en efectivo, la devolución sale de la caja abierta hoy (no de un turno ya cerrado).
    if new.sesion_caja_id is not null then
      select s.id into ses from sesion_caja s
        join sesion_caja o on o.id = new.sesion_caja_id and o.caja_id = s.caja_id
        where s.estado = 'abierta' and s.fecha_operacion = current_date;
      if ses is null then
        raise exception 'Para anular un cobro en efectivo abra hoy la caja donde se devolverá el dinero';
      end if;
    end if;
    insert into movimiento_financiero (agencia_id, cuenta_financiera_id, tipo, origen_tipo, origen_id,
                                       moneda, monto, monto_pen, sesion_caja_id, anula_a_id, usuario_id, descripcion)
    values (new.agencia_id, new.cuenta_financiera_id, 'ajuste', 'amortizacion', new.id,
            new.moneda, -new.monto, -new.monto_pen, ses, mov, usuario_actual(),
            'Anulación: ' || new.motivo_anulacion);
  end if;
  return null;
end $$;
create trigger trg_amort_efectos after insert or update of estado on amortizacion
  for each row execute function amortizacion_efectos();

-- Validar o rechazar una constancia cambia el estado de su amortización.
create or replace function constancia_aplicar() returns trigger language plpgsql as $$
begin
  if new.estado = 'validada' and old.estado <> 'validada' then
    new.validado_por := usuario_actual();
    new.fecha_validacion := now();
    update amortizacion set estado = 'vigente'
      where id = new.amortizacion_id and estado = 'pendiente_validacion';
  elsif new.estado = 'rechazada' and old.estado <> 'rechazada' then
    new.validado_por := usuario_actual();
    new.fecha_validacion := now();
    update amortizacion set estado = 'rechazada'
      where id = new.amortizacion_id and estado = 'pendiente_validacion';
  end if;
  return new;
end $$;
create trigger trg_constancia_aplicar before update of estado on constancia
  for each row execute function constancia_aplicar();

-- El dinero no se borra ni se edita.
create or replace function prohibir_cambio() returns trigger language plpgsql as $$
begin
  raise exception 'Los registros de % no se modifican ni se borran: registre un movimiento inverso', tg_table_name;
end $$;
create trigger trg_mov_inmutable before update or delete on movimiento_financiero
  for each row execute function prohibir_cambio();
create trigger trg_recibo_no_borrar before delete on recibo
  for each row execute function prohibir_cambio();
create trigger trg_amort_no_borrar before delete on amortizacion
  for each row execute function prohibir_cambio();

-- Una amortización solo puede cambiar su estado (no su monto, reserva, etc.).
create or replace function amortizacion_solo_estado() returns trigger language plpgsql as $$
begin
  if (new.monto, new.reserva_id, new.metodo_pago_id, new.moneda, new.tipo_cambio)
     is distinct from (old.monto, old.reserva_id, old.metodo_pago_id, old.moneda, old.tipo_cambio) then
    raise exception 'Una amortización no se edita: anúlela y registre otra';
  end if;
  if old.estado in ('anulada', 'rechazada') then
    raise exception 'La amortización ya está %', old.estado;
  end if;
  return new;
end $$;
create trigger trg_amort_solo_estado before update on amortizacion
  for each row execute function amortizacion_solo_estado();

-- Una reserva con pagos vigentes no se anula.
create or replace function reserva_validar_anulacion() returns trigger language plpgsql as $$
begin
  if new.estado = 'anulada' and old.estado <> 'anulada' and new.pagado > 0 then
    raise exception 'La reserva % tiene pagos vigentes: registre la devolución antes de anularla', new.codigo;
  end if;
  return new;
end $$;
create trigger trg_reserva_anulacion before update of estado on reserva
  for each row execute function reserva_validar_anulacion();

-- Egreso pagado -> movimiento de salida.
create or replace function egreso_efectos() returns trigger language plpgsql as $$
begin
  if new.estado = 'pagado' and (tg_op = 'INSERT' or old.estado <> 'pagado') then
    if new.sesion_caja_id is not null and not exists (
         select 1 from sesion_caja where id = new.sesion_caja_id
           and estado = 'abierta' and fecha_operacion = current_date) then
      raise exception 'La caja no está abierta hoy';
    end if;
    insert into movimiento_financiero (agencia_id, cuenta_financiera_id, tipo, origen_tipo, origen_id,
                                       moneda, monto, monto_pen, sesion_caja_id, usuario_id, descripcion)
    values (new.agencia_id, new.cuenta_financiera_id, 'egreso', 'egreso', new.id,
            new.moneda, -new.monto, -new.monto_pen, new.sesion_caja_id, usuario_actual(), new.descripcion);
  end if;
  return null;
end $$;
create trigger trg_egreso_efectos after insert or update of estado on egreso
  for each row execute function egreso_efectos();

-- Cierre de caja: calcula el monto esperado y guarda el resumen por método.
create or replace function cerrar_caja(p_sesion uuid, p_contado numeric, p_observacion text default null)
returns sesion_caja language plpgsql as $$
declare s sesion_caja;
begin
  select * into s from sesion_caja where id = p_sesion for update;
  if s.estado <> 'abierta' then
    raise exception 'La sesión ya está cerrada';
  end if;

  insert into resumen_cierre_metodo (sesion_caja_id, metodo_pago_id, num_operaciones, total)
  select p_sesion, a.metodo_pago_id, count(*), sum(a.monto_pen)
  from amortizacion a
  where a.estado in ('vigente', 'pendiente_validacion')
    and a.usuario_id = s.usuario_id
    and a.fecha_hora >= s.abierta_en
    and exists (select 1 from caja c join sede sd on sd.id = c.sede_id
                where c.id = s.caja_id and sd.agencia_id = a.agencia_id)
  group by a.metodo_pago_id;

  update sesion_caja set
    monto_esperado = s.monto_apertura + coalesce((select sum(monto_pen) from movimiento_financiero
                                                  where sesion_caja_id = p_sesion), 0),
    monto_contado = p_contado,
    observacion = p_observacion,
    cerrada_en = now(),
    cerrada_por = usuario_actual(),
    estado = case when s.fecha_operacion < current_date then 'cierre_forzado'::estado_sesion
                  else 'cerrada'::estado_sesion end
  where id = p_sesion
  returning * into s;
  return s;
end $$;

-- Auditoría genérica.
create or replace function auditar() returns trigger language plpgsql security definer
set search_path = public as $$
declare v_ag uuid; v_row jsonb;
begin
  v_row := to_jsonb(coalesce(new, old));
  v_ag := nullif(v_row ->> 'agencia_id', '')::uuid;
  insert into auditoria (organizacion_id, agencia_id, usuario_id, tabla, registro_id, accion, antes, despues)
  values ((select organizacion_id from agencia where id = v_ag), v_ag, usuario_actual(),
          tg_table_name, v_row ->> 'id', tg_op,
          case when tg_op <> 'INSERT' then to_jsonb(old) end,
          case when tg_op <> 'DELETE' then to_jsonb(new) end);
  return null;
end $$;

do $$
declare t text;
begin
  foreach t in array array['reserva', 'reserva_item', 'amortizacion', 'constancia', 'sesion_caja',
                           'egreso', 'traspaso', 'comprobante', 'usuario_asignacion', 'config_facturacion']
  loop
    execute format('create trigger trg_auditar after insert or update or delete on %I
                    for each row execute function auditar()', t);
  end loop;
end $$;

-- =====================================================================
-- Seguridad por agencia (Row Level Security)
-- =====================================================================
do $$
declare t text;
begin
  -- Tablas con agencia_id directo
  foreach t in array array['sede', 'tipo_cambio', 'canal_venta', 'concepto', 'cuenta_financiera',
                           'metodo_pago', 'proveedor', 'reserva', 'sesion_caja', 'amortizacion',
                           'recibo', 'egreso', 'movimiento_financiero', 'serie_comprobante',
                           'comprobante', 'resumen_diario', 'config_facturacion', 'correlativo']
  loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy por_agencia on %I using (agencia_id in (select agencias_visibles()))
                    with check (agencia_id in (select agencias_visibles()))', t);
  end loop;
end $$;

alter table agencia enable row level security;
create policy por_agencia on agencia using (id in (select agencias_visibles()));

alter table organizacion enable row level security;
create policy propia on organizacion using (id = organizacion_actual());

alter table cliente enable row level security;
create policy por_organizacion on cliente using (organizacion_id = organizacion_actual())
  with check (organizacion_id = organizacion_actual());

alter table usuario enable row level security;
create policy misma_organizacion on usuario using (organizacion_id = organizacion_actual() or id = usuario_actual());

-- Tablas hijas: heredan de su padre
alter table reserva_item enable row level security;
create policy por_reserva on reserva_item using (reserva_id in (select id from reserva));
alter table reserva_pasajero enable row level security;
create policy por_reserva on reserva_pasajero using (reserva_id in (select id from reserva));
alter table comision enable row level security;
create policy por_reserva on comision using (reserva_id in (select id from reserva));
alter table constancia enable row level security;
create policy por_amortizacion on constancia using (amortizacion_id in (select id from amortizacion));
alter table caja enable row level security;
create policy por_sede on caja using (sede_id in (select id from sede));
alter table arqueo_detalle enable row level security;
create policy por_sesion on arqueo_detalle using (sesion_caja_id in (select id from sesion_caja));
alter table resumen_cierre_metodo enable row level security;
create policy por_sesion on resumen_cierre_metodo using (sesion_caja_id in (select id from sesion_caja));
alter table comprobante_item enable row level security;
create policy por_comprobante on comprobante_item using (comprobante_id in (select id from comprobante));
alter table comprobante_pago enable row level security;
create policy por_comprobante on comprobante_pago using (comprobante_id in (select id from comprobante));
alter table envio_sunat enable row level security;
create policy por_comprobante on envio_sunat using (comprobante_id in (select id from comprobante)
                                                  or resumen_id in (select id from resumen_diario));
alter table traspaso enable row level security;
create policy por_agencia on traspaso using (agencia_origen_id in (select agencias_visibles())
                                          or agencia_destino_id in (select agencias_visibles()));
alter table cuenta_entre_agencias enable row level security;
create policy por_agencia on cuenta_entre_agencias using (agencia_deudora_id in (select agencias_visibles())
                                                       or agencia_acreedora_id in (select agencias_visibles()));
alter table usuario_asignacion enable row level security;
create policy misma_organizacion on usuario_asignacion using (usuario_id in (select id from usuario));
alter table auditoria enable row level security;
create policy por_agencia on auditoria using (agencia_id in (select agencias_visibles()));

-- =====================================================================
-- Vistas para el consolidado (respetan RLS con security_invoker)
-- =====================================================================
create view v_saldo_cuenta with (security_invoker = true) as
  select cf.agencia_id, cf.id as cuenta_financiera_id, cf.nombre, cf.tipo, cf.moneda,
         coalesce(sum(m.monto), 0) as saldo
  from cuenta_financiera cf
  left join movimiento_financiero m on m.cuenta_financiera_id = cf.id
  group by cf.id;

create view v_resumen_diario with (security_invoker = true) as
  select m.agencia_id, (m.fecha_hora at time zone 'America/Lima')::date as fecha,
         sum(m.monto_pen) filter (where m.tipo = 'ingreso' or (m.tipo = 'ajuste' and m.origen_tipo = 'amortizacion')) as ingresos_pen,
         -sum(m.monto_pen) filter (where m.tipo = 'egreso') as egresos_pen,
         sum(m.monto_pen) filter (where m.tipo in ('ingreso', 'egreso', 'ajuste')) as neto_pen
  from movimiento_financiero m
  group by 1, 2;

create view v_cuentas_por_cobrar with (security_invoker = true) as
  select r.agencia_id, r.id as reserva_id, r.codigo, r.cliente_id, r.moneda, r.total, r.pagado, r.saldo,
         r.fecha_inicio,
         case when current_date - r.fecha_registro::date <= 30 then '0-30'
              when current_date - r.fecha_registro::date <= 60 then '31-60'
              else '60+' end as antiguedad
  from reserva r
  where r.estado <> 'anulada' and r.saldo > 0;

create view v_margen_reserva with (security_invoker = true) as
  select r.agencia_id, r.id as reserva_id, r.codigo, r.total, r.costo_total,
         coalesce((select sum(c.monto) from comision c where c.reserva_id = r.id and c.estado <> 'anulada'), 0) as comisiones,
         r.total - r.costo_total
           - coalesce((select sum(c.monto) from comision c where c.reserva_id = r.id and c.estado <> 'anulada'), 0) as utilidad_estimada,
         coalesce((select sum(e.monto_pen) from egreso e where e.reserva_id = r.id and e.estado = 'pagado'), 0) as egresos_pagados_pen
  from reserva r
  where r.estado <> 'anulada';

create view v_alertas_caja with (security_invoker = true) as
  select s.agencia_id, s.id as sesion_caja_id, s.caja_id, s.usuario_id, s.fecha_operacion,
         'sin_cerrar' as alerta
  from sesion_caja s where s.estado = 'abierta' and s.fecha_operacion < current_date
  union all
  select s.agencia_id, s.id, s.caja_id, s.usuario_id, s.fecha_operacion, 'diferencia'
  from sesion_caja s where s.diferencia <> 0
  union all
  select a.agencia_id, a.id, null, a.usuario_id, a.fecha_hora::date, 'constancia_pendiente_24h'
  from amortizacion a where a.estado = 'pendiente_validacion' and a.fecha_hora < now() - interval '24 hours';

-- =====================================================================
-- Datos base
-- =====================================================================
insert into permiso (codigo, descripcion) values
  ('reserva.crear', 'Crear y editar reservas'),
  ('reserva.anular', 'Anular reservas'),
  ('amortizacion.crear', 'Registrar cobros'),
  ('amortizacion.anular', 'Anular cobros'),
  ('constancia.validar', 'Validar constancias de pago'),
  ('caja.abrir', 'Abrir caja'),
  ('caja.cerrar', 'Cerrar caja'),
  ('caja.cierre_forzado', 'Cerrar una caja de otro día'),
  ('egreso.crear', 'Registrar egresos'),
  ('egreso.aprobar', 'Aprobar egresos'),
  ('traspaso.gestionar', 'Enviar y aceptar traspasos'),
  ('comprobante.emitir', 'Emitir comprobantes SUNAT'),
  ('config.agencia', 'Configurar agencia, sedes, métodos y facturación'),
  ('usuario.gestionar', 'Gestionar usuarios y roles'),
  ('consolidado.ver', 'Ver el consolidado de todas las agencias');

insert into rol (organizacion_id, nombre) values
  (null, 'Dueño'), (null, 'Gerente de agencia'), (null, 'Supervisor'),
  (null, 'Asesor de ventas'), (null, 'Cajero'), (null, 'Contador'), (null, 'Solo lectura');

insert into rol_permiso (rol_id, permiso_id)
select r.id, p.id from rol r cross join permiso p
where r.organizacion_id is null and (
     r.nombre = 'Dueño'
  or (r.nombre = 'Gerente de agencia' and p.codigo <> 'consolidado.ver')
  or (r.nombre = 'Supervisor' and p.codigo in ('reserva.crear', 'reserva.anular', 'amortizacion.crear',
        'amortizacion.anular', 'constancia.validar', 'caja.abrir', 'caja.cerrar', 'caja.cierre_forzado',
        'egreso.crear', 'egreso.aprobar', 'traspaso.gestionar', 'comprobante.emitir'))
  or (r.nombre = 'Asesor de ventas' and p.codigo in ('reserva.crear', 'amortizacion.crear', 'traspaso.gestionar'))
  or (r.nombre = 'Cajero' and p.codigo in ('amortizacion.crear', 'caja.abrir', 'caja.cerrar', 'egreso.crear', 'comprobante.emitir'))
  or (r.nombre = 'Contador' and p.codigo in ('comprobante.emitir', 'egreso.aprobar'))
);
