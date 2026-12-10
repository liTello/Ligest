-- =====================================================================
-- LiGEST · Registro de la primera agencia y operaciones básicas (v0.1)
-- Ejecutar DESPUÉS de 20261209000000_modelo_inicial.sql
-- =====================================================================

-- Perfil del usuario actual (para la app).
create or replace function mi_perfil()
returns table (usuario_id uuid, nombre text, correo text, organizacion_id uuid, organizacion text)
language sql stable security definer set search_path = public as $$
  select u.id, u.nombre, u.correo, u.organizacion_id, o.nombre
  from usuario u left join organizacion o on o.id = u.organizacion_id
  where u.id = usuario_actual();
$$;

-- Agencias y sedes donde trabaja el usuario actual.
create or replace function mis_sedes()
returns table (agencia_id uuid, agencia text, ruc text, sede_id uuid, sede text)
language sql stable security definer set search_path = public as $$
  select a.id, coalesce(a.nombre_comercial, a.razon_social), a.ruc, s.id, s.nombre
  from agencia a
  join sede s on s.agencia_id = a.id and s.estado = 'activo'
  where a.id in (select agencias_visibles())
    and a.estado = 'activo'
  order by 2, 5;
$$;

-- Un usuario recién registrado crea su organización, su primera agencia y sede.
-- Deja listos: rol Dueño, canales de venta, conceptos, caja en efectivo y métodos de pago.
create or replace function registrar_organizacion(
  p_nombre_usuario    text,
  p_organizacion      text,
  p_ruc               text,
  p_razon_social      text,
  p_nombre_comercial  text,
  p_direccion_fiscal  text,
  p_sede              text,
  p_ciudad            text
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := usuario_actual();
  v_correo text;
  v_org uuid; v_ag uuid; v_sede uuid;
begin
  if v_uid is null then
    raise exception 'Inicie sesión antes de registrar su agencia';
  end if;
  if exists (select 1 from usuario where id = v_uid) then
    raise exception 'Este usuario ya pertenece a una organización';
  end if;

  v_correo := coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'email',
                       v_uid::text || '@sin-correo.local');

  insert into organizacion (nombre) values (p_organizacion) returning id into v_org;
  insert into agencia (organizacion_id, ruc, razon_social, nombre_comercial, direccion_fiscal)
    values (v_org, p_ruc, p_razon_social, nullif(p_nombre_comercial, ''), p_direccion_fiscal)
    returning id into v_ag;
  insert into sede (agencia_id, nombre, ciudad) values (v_ag, p_sede, p_ciudad) returning id into v_sede;

  insert into usuario (id, organizacion_id, nombre, correo) values (v_uid, v_org, p_nombre_usuario, v_correo);
  insert into usuario_asignacion (usuario_id, rol_id, agencia_id)
    select v_uid, id, null from rol where organizacion_id is null and nombre = 'Dueño';

  perform preparar_agencia(v_ag, v_sede);
  return v_ag;
end $$;

-- Catálogos y cuentas iniciales de una agencia/sede.
create or replace function preparar_agencia(p_agencia uuid, p_sede uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_sede_nombre text; v_caja_cf uuid; v_yape uuid; v_plin uuid; v_banco uuid; v_pos uuid;
begin
  select nombre into v_sede_nombre from sede where id = p_sede;

  insert into canal_venta (agencia_id, nombre)
  select p_agencia, x from unnest(array['Oficina', 'WhatsApp', 'Facebook', 'Instagram', 'TikTok',
                                        'Página web', 'Recomendación', 'Cliente recurrente', 'Agencia aliada']) x
  on conflict do nothing;

  insert into concepto (agencia_id, tipo, nombre)
  select p_agencia, 'egreso', x from unnest(array['Pago a hotel', 'Pago a transporte', 'Pago a guía',
     'Pago a operador', 'Comisión', 'Devolución a cliente', 'Alquiler', 'Sueldos', 'Servicios', 'Otros']) x
  on conflict do nothing;
  insert into concepto (agencia_id, tipo, nombre)
  select p_agencia, 'ingreso', x from unnest(array['Amortización reserva', 'Otros ingresos']) x
  on conflict do nothing;

  insert into cuenta_financiera (agencia_id, sede_id, tipo, nombre)
    values (p_agencia, p_sede, 'caja_efectivo', 'Caja ' || v_sede_nombre) returning id into v_caja_cf;
  insert into caja (sede_id, cuenta_financiera_id, nombre) values (p_sede, v_caja_cf, 'Caja principal');

  insert into cuenta_financiera (agencia_id, tipo, nombre) values (p_agencia, 'billetera_digital', 'Yape')
    on conflict (agencia_id, nombre) do update set nombre = excluded.nombre returning id into v_yape;
  insert into cuenta_financiera (agencia_id, tipo, nombre) values (p_agencia, 'billetera_digital', 'Plin')
    on conflict (agencia_id, nombre) do update set nombre = excluded.nombre returning id into v_plin;
  insert into cuenta_financiera (agencia_id, tipo, nombre) values (p_agencia, 'banco', 'Cuenta bancaria principal')
    on conflict (agencia_id, nombre) do update set nombre = excluded.nombre returning id into v_banco;
  insert into cuenta_financiera (agencia_id, tipo, nombre) values (p_agencia, 'pasarela', 'POS / Link de pago')
    on conflict (agencia_id, nombre) do update set nombre = excluded.nombre returning id into v_pos;

  insert into metodo_pago (agencia_id, codigo, nombre, cuenta_destino_id, requiere_constancia) values
    (p_agencia, 'EFECTIVO', 'Efectivo', null, false),
    (p_agencia, 'TARJETA', 'Tarjeta (POS)', v_pos, false),
    (p_agencia, 'TRANSFERENCIA', 'Transferencia / depósito', v_banco, true),
    (p_agencia, 'YAPE', 'Yape', v_yape, true),
    (p_agencia, 'PLIN', 'Plin', v_plin, true),
    (p_agencia, 'LINK_PAGO', 'Link de pago', v_pos, true)
  on conflict do nothing;
end $$;
revoke execute on function preparar_agencia(uuid, uuid) from public, anon, authenticated;

-- Crear una reserva con sus ítems en una sola operación.
-- p_items: [{"tipo":"tour","descripcion":"...","fecha_servicio":"2026-12-20","cantidad":2,"precio_venta":150,"costo_operativo":90}]
create or replace function crear_reserva(
  p_sede            uuid,
  p_cliente_id      uuid,
  p_num_pax         int,
  p_fecha_inicio    date,
  p_fecha_fin       date,
  p_canal_venta_id  uuid,
  p_categoria       categoria_reserva,
  p_moneda          moneda,
  p_observaciones   text,
  p_items           jsonb
) returns uuid
language plpgsql set search_path = public as $$
declare v_ag uuid; v_id uuid; it jsonb;
begin
  select agencia_id into v_ag from sede where id = p_sede;  -- RLS: solo sedes visibles
  if v_ag is null then raise exception 'Sede no encontrada'; end if;
  if jsonb_array_length(coalesce(p_items, '[]')) = 0 then
    raise exception 'La reserva necesita al menos un servicio';
  end if;

  insert into reserva (agencia_id, sede_id, cliente_id, num_pax, fecha_inicio, fecha_fin, asesor_id,
                       canal_venta_id, categoria, moneda, observaciones, creado_por)
  values (v_ag, p_sede, p_cliente_id, greatest(coalesce(p_num_pax, 1), 1), p_fecha_inicio, p_fecha_fin,
          usuario_actual(), p_canal_venta_id, p_categoria, p_moneda, nullif(p_observaciones, ''), usuario_actual())
  returning id into v_id;

  insert into reserva_pasajero (reserva_id, cliente_id, es_responsable) values (v_id, p_cliente_id, true);

  for it in select * from jsonb_array_elements(p_items) loop
    insert into reserva_item (reserva_id, tipo, descripcion, fecha_servicio, cantidad, precio_venta, costo_operativo)
    values (v_id, (it ->> 'tipo')::tipo_item, it ->> 'descripcion', nullif(it ->> 'fecha_servicio', '')::date,
            coalesce((it ->> 'cantidad')::numeric, 1), (it ->> 'precio_venta')::numeric,
            coalesce((it ->> 'costo_operativo')::numeric, 0));
  end loop;
  return v_id;
end $$;

-- Abrir caja: una sesión por caja; propone como apertura el contado del último cierre.
create or replace function abrir_caja(p_caja uuid, p_monto numeric default null) returns uuid
language plpgsql set search_path = public as $$
declare v_ag uuid; v_monto numeric; v_id uuid;
begin
  select s.agencia_id into v_ag from caja c join sede s on s.id = c.sede_id where c.id = p_caja;
  if v_ag is null then raise exception 'Caja no encontrada'; end if;
  if exists (select 1 from sesion_caja where caja_id = p_caja and estado = 'abierta') then
    raise exception 'Esta caja ya tiene una sesión abierta. Ciérrela primero.';
  end if;
  v_monto := coalesce(p_monto, (select monto_contado from sesion_caja where caja_id = p_caja
                                 and estado <> 'abierta' order by cerrada_en desc limit 1), 0);
  insert into sesion_caja (agencia_id, caja_id, usuario_id, monto_apertura)
  values (v_ag, p_caja, usuario_actual(), v_monto) returning id into v_id;
  return v_id;
end $$;
