"use client";

import { useActionState, useState } from "react";
import { crearReserva, type EstadoReserva } from "./actions";

type Item = { tipo: string; descripcion: string; fecha_servicio: string; cantidad: number; precio_venta: number; costo_operativo: number };
const nuevoItem = (): Item => ({ tipo: "tour", descripcion: "", fecha_servicio: "", cantidad: 1, precio_venta: 0, costo_operativo: 0 });

export function FormularioReserva({ canales }: { canales: { id: string; nombre: string }[] }) {
  const [estado, accion, enviando] = useActionState<EstadoReserva, FormData>(crearReserva, {});
  const [items, setItems] = useState<Item[]>([nuevoItem()]);
  const [moneda, setMoneda] = useState("PEN");

  const cambiar = (i: number, campo: keyof Item, valor: string) =>
    setItems(items.map((it, j) => (j === i ? { ...it, [campo]: ["cantidad", "precio_venta", "costo_operativo"].includes(campo) ? Number(valor) : valor } : it)));

  const total = items.reduce((s, it) => s + it.cantidad * it.precio_venta, 0);
  const costo = items.reduce((s, it) => s + it.cantidad * it.costo_operativo, 0);
  const fmt = (n: number) => new Intl.NumberFormat("es-PE", { style: "currency", currency: moneda }).format(n);

  return (
    <form action={accion} className="space-y-6">
      <input type="hidden" name="items" value={JSON.stringify(items.filter((it) => it.descripcion.trim()))} />

      <section className="tarjeta space-y-4">
        <h2 className="font-semibold">Cliente responsable</h2>
        <div className="grid gap-4 sm:grid-cols-4">
          <div>
            <label className="etiqueta">Documento</label>
            <select name="tipo_doc" className="campo">
              <option value="DNI">DNI</option><option value="CE">Carné de extranjería</option>
              <option value="PASAPORTE">Pasaporte</option><option value="RUC">RUC</option>
            </select>
          </div>
          <div><label className="etiqueta">Número</label><input name="num_doc" required className="campo" /></div>
          <div className="sm:col-span-2"><label className="etiqueta">Nombre o razón social</label><input name="cliente_nombre" required className="campo" /></div>
          <div><label className="etiqueta">Teléfono</label><input name="telefono" className="campo" /></div>
          <div className="sm:col-span-2"><label className="etiqueta">Correo</label><input name="correo" type="email" className="campo" /></div>
        </div>
        <p className="text-xs text-slate-500">Si el documento ya existe, se usa el cliente guardado.</p>
      </section>

      <section className="tarjeta space-y-4">
        <h2 className="font-semibold">Datos de la reserva</h2>
        <div className="grid gap-4 sm:grid-cols-4">
          <div><label className="etiqueta">N.º de pasajeros</label><input name="num_pax" type="number" min={1} defaultValue={1} className="campo" /></div>
          <div><label className="etiqueta">Fecha de inicio</label><input name="fecha_inicio" type="date" className="campo" /></div>
          <div><label className="etiqueta">Fecha de fin</label><input name="fecha_fin" type="date" className="campo" /></div>
          <div>
            <label className="etiqueta">Moneda</label>
            <select name="moneda" className="campo" value={moneda} onChange={(e) => setMoneda(e.target.value)}>
              <option value="PEN">Soles (PEN)</option><option value="USD">Dólares (USD)</option>
            </select>
          </div>
          <div>
            <label className="etiqueta">Categoría</label>
            <select name="categoria" className="campo">
              <option value="paquete">Paquete turístico</option><option value="solo_hotel">Solo hotel</option>
              <option value="solo_tours">Solo tours</option><option value="otro">Otro</option>
            </select>
          </div>
          <div>
            <label className="etiqueta">Canal de venta</label>
            <select name="canal_venta_id" className="campo">
              <option value="">—</option>
              {canales.map((c) => <option key={c.id} value={c.id}>{c.nombre}</option>)}
            </select>
          </div>
          <div className="sm:col-span-2"><label className="etiqueta">Observaciones</label><input name="observaciones" className="campo" /></div>
        </div>
      </section>

      <section className="tarjeta space-y-3">
        <h2 className="font-semibold">Servicios</h2>
        <div className="hidden gap-2 text-xs font-medium text-slate-500 sm:grid sm:grid-cols-12">
          <span className="col-span-2">Tipo</span><span className="col-span-4">Descripción</span><span className="col-span-2">Fecha</span>
          <span>Cant.</span><span>Precio</span><span>Costo</span><span />
        </div>
        {items.map((it, i) => (
          <div key={i} className="grid gap-2 sm:grid-cols-12">
            <select className="campo sm:col-span-2" value={it.tipo} onChange={(e) => cambiar(i, "tipo", e.target.value)}>
              <option value="tour">Tour</option><option value="hotel">Hotel</option><option value="pasaje">Pasaje</option>
              <option value="traslado">Traslado</option><option value="otro">Otro</option>
            </select>
            <input className="campo sm:col-span-4" placeholder="Ej.: Full day Pozuzo" value={it.descripcion} onChange={(e) => cambiar(i, "descripcion", e.target.value)} />
            <input className="campo sm:col-span-2" type="date" value={it.fecha_servicio} onChange={(e) => cambiar(i, "fecha_servicio", e.target.value)} />
            <input className="campo" type="number" min={1} step="1" value={it.cantidad} onChange={(e) => cambiar(i, "cantidad", e.target.value)} aria-label="Cantidad" />
            <input className="campo" type="number" min={0} step="0.01" value={it.precio_venta} onChange={(e) => cambiar(i, "precio_venta", e.target.value)} aria-label="Precio de venta" />
            <input className="campo" type="number" min={0} step="0.01" value={it.costo_operativo} onChange={(e) => cambiar(i, "costo_operativo", e.target.value)} aria-label="Costo operativo" />
            <button type="button" className="text-sm text-red-600 disabled:opacity-30" disabled={items.length === 1}
              onClick={() => setItems(items.filter((_, j) => j !== i))}>Quitar</button>
          </div>
        ))}
        <button type="button" className="boton-sec" onClick={() => setItems([...items, nuevoItem()])}>Agregar servicio</button>
        <div className="flex flex-wrap justify-end gap-6 border-t pt-3 text-sm">
          <span>Total venta: <b>{fmt(total)}</b></span>
          <span>Costo: <b>{fmt(costo)}</b></span>
          <span>Margen: <b className={total - costo >= 0 ? "text-emerald-700" : "text-red-700"}>{fmt(total - costo)}</b></span>
        </div>
      </section>

      {estado.error && <p className="rounded bg-red-50 p-3 text-sm text-red-700">{estado.error}</p>}
      <div className="flex justify-end"><button className="boton" disabled={enviando}>Guardar reserva</button></div>
    </form>
  );
}
