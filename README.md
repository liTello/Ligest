# LiGEST

Sistema SaaS para agencias de viajes del Perú: reservas, cobros por amortizaciones,
cajas con cierre diario, egresos, traspasos entre agencias y facturación SUNAT.

Hecho con **Next.js 16** y **Supabase** (PostgreSQL con seguridad por agencia).

## 1. Base de datos (Supabase)

En Supabase > **SQL Editor**, ejecuta en este orden (pega cada archivo y pulsa Run):

1. `supabase/migrations/20261209000000_modelo_inicial.sql` — todas las tablas, reglas y seguridad.
2. `supabase/migrations/20261210000000_registro_y_operaciones.sql` — registro de agencias,
   creación de reservas y apertura de caja.

## 2. Correr la app en tu computadora

Necesitas [Node.js 20 o superior](https://nodejs.org).

```bash
npm install
cp .env.example .env.local   # y llena la URL y la Publishable key de tu proyecto Supabase
npm run dev
```

Abre http://localhost:3000, crea tu cuenta, confirma el correo y registra tu agencia.

En Supabase > Authentication > URL Configuration, agrega `http://localhost:3000/auth/callback`
en **Redirect URLs** para que funcione el enlace de confirmación.

## Qué hay hoy

- Crear cuenta, confirmar correo e ingresar.
- Registrar la organización, la primera agencia (RUC) y su sede. Se crean solos la caja,
  los métodos de pago (efectivo, tarjeta, transferencia, Yape, Plin, link de pago) y los canales de venta.
- Elegir agencia y sede en la barra superior.
- Reservas: lista con total, pagado y saldo; nueva reserva con cliente y servicios (precio y costo);
  detalle con margen y pagos.

## Reglas que hace cumplir la base

- Una sola sesión abierta por caja; solo se cobra en efectivo en una caja abierta hoy.
- Al cerrar caja se calcula el monto esperado; si hay diferencia, la observación es obligatoria.
- Un pago con Yape, Plin, transferencia o link queda pendiente hasta que se valida su constancia.
- `total`, `pagado` y `saldo` de la reserva se recalculan solos.
- Los movimientos de dinero no se editan ni se borran; un cobro se anula con un movimiento inverso.
- Cada usuario solo ve las agencias que tiene asignadas.

Documento de diseño: https://claude.ai/artifact/NsTJBuzjJ6vQoPZEvwoHky
