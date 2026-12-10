import Link from "next/link";
import { getContexto } from "@/lib/contexto";
import { dinero, fecha, ESTADO_RESERVA } from "@/lib/formato";

type Fila = {
  id: string; codigo: string; fecha_registro: string; num_pax: number; fecha_inicio: string | null;
  moneda: string; total: number; pagado: number; saldo: number; estado: string;
  cliente: { nombres: string | null; razon_social: string | null; num_doc: string } | null;
};

export default async function ReservasPage({ searchParams }: PageProps<"/reservas">) {
  const { supabase, sede } = await getContexto();
  const q = String((await searchParams).q ?? "").trim();

  let consulta = supabase
    .from("reserva")
    .select("id, codigo, fecha_registro, num_pax, fecha_inicio, moneda, total, pagado, saldo, estado, cliente:cliente_id(nombres, razon_social, num_doc)")
    .eq("agencia_id", sede.agencia_id)
    .order("fecha_registro", { ascending: false })
    .limit(100);
  if (q) consulta = consulta.ilike("codigo", `%${q}%`);
  const { data, error } = await consulta;
  const reservas = (data ?? []) as unknown as Fila[];

  const porCobrar = reservas.filter((r) => r.estado !== "anulada").reduce((s, r) => s + Number(r.saldo), 0);

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-xl font-bold">Reservas · {sede.agencia}</h1>
        <form className="ml-auto"><input name="q" defaultValue={q} placeholder="Buscar código" className="campo !w-44" /></form>
        <Link href="/reservas/nueva" className="boton">Nueva reserva</Link>
      </div>
      <p className="text-sm text-slate-600">Saldo por cobrar en estas reservas: <b>{dinero(porCobrar)}</b></p>
      {error && <p className="text-sm text-red-700">{error.message}</p>}
      <div className="overflow-x-auto rounded-lg border border-slate-200 bg-white">
        <table className="w-full text-sm">
          <thead className="bg-slate-100 text-left text-slate-600">
            <tr>
              <th className="p-2">Código</th><th className="p-2">Registro</th><th className="p-2">Cliente</th>
              <th className="p-2">Pax</th><th className="p-2">Inicio</th><th className="p-2">Estado</th>
              <th className="p-2 text-right">Total</th><th className="p-2 text-right">Pagado</th><th className="p-2 text-right">Saldo</th>
            </tr>
          </thead>
          <tbody>
            {reservas.map((r) => (
              <tr key={r.id} className="border-t border-slate-100 hover:bg-sky-50">
                <td className="p-2 font-medium"><Link href={`/reservas/${r.id}`} className="text-sky-700 hover:underline">{r.codigo}</Link></td>
                <td className="p-2">{fecha(r.fecha_registro)}</td>
                <td className="p-2">{r.cliente?.nombres ?? r.cliente?.razon_social} <span className="text-slate-400">{r.cliente?.num_doc}</span></td>
                <td className="p-2">{r.num_pax}</td>
                <td className="p-2">{fecha(r.fecha_inicio)}</td>
                <td className="p-2">{ESTADO_RESERVA[r.estado] ?? r.estado}</td>
                <td className="p-2 text-right">{dinero(r.total, r.moneda)}</td>
                <td className="p-2 text-right">{dinero(r.pagado, r.moneda)}</td>
                <td className={`p-2 text-right font-semibold ${Number(r.saldo) > 0 ? "text-amber-700" : "text-emerald-700"}`}>{dinero(r.saldo, r.moneda)}</td>
              </tr>
            ))}
            {reservas.length === 0 && (
              <tr><td colSpan={9} className="p-6 text-center text-slate-500">Aún no hay reservas. Crea la primera con “Nueva reserva”.</td></tr>
            )}
          </tbody>
        </table>
      </div>
    </div>
  );
}
