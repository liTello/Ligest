# LiGEST · base de datos (Supabase)

`supabase/migrations/20261209000000_modelo_inicial.sql` crea todo el modelo de datos v0.1:
organizaciones, agencias, sedes, usuarios y roles; clientes, proveedores y reservas;
amortizaciones con recibo y constancias; cajas con cierre diario; egresos y traspasos;
libro único de movimientos; facturación SUNAT; auditoría; seguridad por agencia (RLS)
y vistas para el consolidado.

## Cómo aplicarlo

1. Crea un proyecto en https://supabase.com (región São Paulo, la más cercana a Perú).
2. Abre **SQL Editor**, pega el archivo completo y ejecútalo. O con la CLI:
   `supabase db push` desde esta carpeta.
3. Al crear un usuario en Supabase Auth, inserta su fila en `usuario` con el mismo `id`
   y asígnale un rol en `usuario_asignacion`.

## Reglas que hace cumplir la base

- Una sola sesión abierta por caja; solo se cobra en efectivo en una caja abierta hoy.
- Al cerrar caja (`select cerrar_caja(sesion, monto_contado, observacion)`) se calcula
  el monto esperado; si hay diferencia, la observación es obligatoria.
- Un pago con Yape, Plin o link queda pendiente hasta que se valida su constancia.
- `reserva.total`, `pagado` y `saldo` se recalculan solos.
- Los movimientos de dinero no se editan ni se borran; un cobro se anula con un
  movimiento inverso.
- Cada usuario solo ve las agencias que tiene asignadas.

Probado el 2026-12-09 en PostgreSQL 16 con un flujo completo (reserva, cobro en efectivo,
cobro con Yape validado, cierre de caja, anulación y aislamiento entre organizaciones).
