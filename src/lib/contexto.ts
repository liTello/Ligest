import "server-only";
import { cache } from "react";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export const COOKIE_SEDE = "ligest_sede";

export type Sede = {
  agencia_id: string;
  agencia: string;
  ruc: string;
  sede_id: string;
  sede: string;
};

export type Perfil = {
  usuario_id: string;
  nombre: string;
  correo: string;
  organizacion_id: string;
  organizacion: string;
};

/** Usuario, organización, sedes permitidas y sede elegida. Redirige si falta algo. */
export const getContexto = cache(async () => {
  const supabase = await createClient();
  const { data: auth } = await supabase.auth.getUser();
  if (!auth.user) redirect("/login");

  const { data: perfiles } = await supabase.rpc("mi_perfil");
  const perfil = (perfiles as Perfil[] | null)?.[0];
  if (!perfil) redirect("/registro");

  const { data: sedesData } = await supabase.rpc("mis_sedes");
  const sedes = (sedesData as Sede[] | null) ?? [];
  if (sedes.length === 0) redirect("/registro");

  const elegida = (await cookies()).get(COOKIE_SEDE)?.value;
  const sede = sedes.find((s) => s.sede_id === elegida) ?? sedes[0];

  return { supabase, perfil, sedes, sede };
});
