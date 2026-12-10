import { getContexto } from "@/lib/contexto";
import { FormularioReserva } from "./formulario";

export default async function NuevaReservaPage() {
  const { supabase, sede } = await getContexto();
  const { data: canales } = await supabase
    .from("canal_venta").select("id, nombre").eq("agencia_id", sede.agencia_id).eq("activo", true).order("nombre");
  return (
    <div className="space-y-4">
      <h1 className="text-xl font-bold">Nueva reserva · {sede.agencia} · {sede.sede}</h1>
      <FormularioReserva canales={canales ?? []} />
    </div>
  );
}
