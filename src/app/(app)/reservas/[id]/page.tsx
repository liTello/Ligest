import Link from "next/link";
import { notFound } from "next/navigation";
import { getContexto } from "@/lib/contexto";
import { dinero, fecha, ESTADO_RESERVA } from "@/lib/formato";

const TIPO: Record<string, string> = { tour: "Tour", hotel: "Hotel", pasaje: "Pasaje", traslado: "Traslado", otro: "Otro" };
const ESTADO_PAGO: Record<string, string> = {
  pendiente_validacion: "Por validar", vigente: "Vigente", rechazada: "Rechazado", anulada: "Anulado",
};

export default async function ReservaPage({ params }: PageProps<"/reservas/[id]">) {
  const { id } = await params;
  const { supabase } = await getContexto();

  const { data: r } = await supabase
    .from("reserva")
    .select("*, cliente:cliente_id(tipo_doc, num_doc, nombres, razon_social, telefono, correo), canal:canal_venta_id(nombre), sede:sede_id(nombre)")
    .eq("id", id).maybeSingle();
  if (!r) notFound();

  const [{ data: items }, { data: pagos }] = await Promise.all([
    supabase.from("reserva_item").select("*").eq("reserva_id", id).order("fecha_servicio", { nullsFirst: false }),
    supabase.from("amortizacion").select("id, fecha_hora, moneda, monto, estado, metodo:metodo_pago_id(nombre), recibo(serie, numero)")
      .eq("reserva_id", id).order("fecha_hora"),
  ]);

  const m = r.moneda as string;
  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-3">
        <Link href="/reservas" className="text-sm text-sky-700 hover:underline">← Reservas</Link>
        <h1 className="text-xl font-bold">{r.codigo}</h1>
        <span className="rounded bg-slate-200 px-2 py-0.5 text-xs">{ESTADO_RESERVA[r.estado] ?? r.estado}</span>
      </div>

      <div className="grid gap-4 sm:grid-cols-3">
        <div className="tarjeta"><p className="text-sm text-slate-500">Total</p><p className="text-2xl font-bold">{dinero(r.total, m)}</p></div>
        <div className="tarjeta"><p className="text-sm text-slate-500">Pagado</p><p className="text-2xl font-bold text-emerald-700">{dinero(r.pagado, m)}</p></div>
        <div className="tarjeta"><p className="text-sm text-slate-500">Saldo</p><p className="text-2xl font-bold text-amber-700">{dinero(r.saldo, m)}</p></div>
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        <div className="tarjeta space-y-1 text-sm">
          <h2 className="mb-2 font-semibold">Cliente</h2>
          <p className="font-medium">{r.cliente?.nombres ?? r.cliente?.razon_social}</p>
          <p>{r.cliente?.tipo_doc} {r.cliente?.num_doc}</p>
          {r.cliente?.telefono && <p>{r.cliente.telefono}</p>}
          {r.cliente?.correo && <p>{r.cliente.correo}</p>}
          <h2 className="mb-2 mt-4 font-semibold">Reserva</h2>
          <p>Sede: {r.sede?.nombre}</p>
          <p>Fechas: {fecha(r.fecha_inicio)} al {fecha(r.fecha_fin)}</p>
          <p>Pasajeros: {r.num_pax}</p>
          <p>Canal: {r.canal?.nombre ?? "—"}</p>
          <p>Margen estimado: <b>{dinero(Number(r.total) - Number(r.costo_total), m)}</b></p>
          {r.observaciones && <p className="text-slate-600">{r.observaciones}</p>}
        </div>

        <div className="tarjeta lg:col-span-2">
          <h2 className="mb-2 font-semibold">Servicios</h2>
          <table className="w-full text-sm">
            <thead className="text-left text-slate-500"><tr><th>Tipo</th><th>Descripción</th><th>Fecha</th><th className="text-right">Cant.</th><th className="text-right">Precio</th><th className="text-right">Costo</th></tr></thead>
            <tbody>
              {(items ?? []).map((it) => (
                <tr key={it.id} className={`border-t ${it.anulado ? "text-slate-400 line-through" : ""}`}>
                  <td className="py-1">{TIPO[it.tipo]}</td><td>{it.descripcion}</td><td>{fecha(it.fecha_servicio)}</td>
                  <td className="text-right">{Number(it.cantidad)}</td><td className="text-right">{dinero(it.precio_venta, m)}</td><td className="text-right">{dinero(it.costo_operativo, m)}</td>
                </tr>
              ))}
            </tbody>
          </table>

          <h2 className="mb-2 mt-6 font-semibold">Pagos</h2>
          {(pagos ?? []).length === 0 ? (
            <p className="text-sm text-slate-500">Sin pagos todavía. El registro de cobros llega en la siguiente entrega.</p>
          ) : (
            <table className="w-full text-sm">
              <thead className="text-left text-slate-500"><tr><th>Fecha</th><th>Método</th><th>Recibo</th><th>Estado</th><th className="text-right">Monto</th></tr></thead>
              <tbody>
                {(pagos ?? []).map((p) => {
                  const rec = Array.isArray(p.recibo) ? p.recibo[0] : p.recibo;
                  const met = Array.isArray(p.metodo) ? p.metodo[0] : p.metodo;
                  return (
                    <tr key={p.id} className="border-t">
                      <td className="py-1">{fecha(p.fecha_hora)}</td><td>{met?.nombre}</td>
                      <td>{rec ? `${rec.serie}-${String(rec.numero).padStart(6, "0")}` : "—"}</td>
                      <td>{ESTADO_PAGO[p.estado] ?? p.estado}</td><td className="text-right">{dinero(p.monto, p.moneda)}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          )}
        </div>
      </div>
    </div>
  );
}
