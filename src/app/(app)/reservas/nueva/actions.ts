"use server";

import { redirect } from "next/navigation";
import { getContexto } from "@/lib/contexto";

export type EstadoReserva = { error?: string };

export async function crearReserva(_: EstadoReserva, form: FormData): Promise<EstadoReserva> {
  const { supabase, perfil, sede } = await getContexto();
  const v = (k: string) => String(form.get(k) ?? "").trim();

  // Cliente: se busca por documento dentro de la organización; si no existe, se crea.
  const tipoDoc = v("tipo_doc");
  const numDoc = v("num_doc");
  if (!numDoc || !v("cliente_nombre")) return { error: "Ingresa el documento y el nombre del cliente." };

  const { data: existente } = await supabase
    .from("cliente").select("id")
    .eq("organizacion_id", perfil.organizacion_id).eq("tipo_doc", tipoDoc).eq("num_doc", numDoc)
    .maybeSingle();

  let clienteId = existente?.id as string | undefined;
  if (!clienteId) {
    const esEmpresa = tipoDoc === "RUC";
    const { data: nuevo, error } = await supabase.from("cliente").insert({
      organizacion_id: perfil.organizacion_id,
      tipo_doc: tipoDoc,
      num_doc: numDoc,
      nombres: esEmpresa ? null : v("cliente_nombre"),
      razon_social: esEmpresa ? v("cliente_nombre") : null,
      telefono: v("telefono") || null,
      correo: v("correo") || null,
    }).select("id").single();
    if (error) return { error: "No se pudo guardar el cliente: " + error.message };
    clienteId = nuevo.id;
  }

  let items: unknown;
  try {
    items = JSON.parse(v("items") || "[]");
  } catch {
    return { error: "Revisa los servicios de la reserva." };
  }

  const { data: reservaId, error } = await supabase.rpc("crear_reserva", {
    p_sede: sede.sede_id,
    p_cliente_id: clienteId,
    p_num_pax: Number(v("num_pax") || 1),
    p_fecha_inicio: v("fecha_inicio") || null,
    p_fecha_fin: v("fecha_fin") || null,
    p_canal_venta_id: v("canal_venta_id") || null,
    p_categoria: v("categoria") || "paquete",
    p_moneda: v("moneda") || "PEN",
    p_observaciones: v("observaciones"),
    p_items: items,
  });
  if (error) return { error: error.message };
  redirect(`/reservas/${reservaId}`);
}
