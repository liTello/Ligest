"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export type EstadoRegistro = { error?: string };

export async function registrarAgencia(_: EstadoRegistro, form: FormData): Promise<EstadoRegistro> {
  const v = (k: string) => String(form.get(k) ?? "").trim();
  const ruc = v("ruc");
  if (!/^(10|15|17|20)\d{9}$/.test(ruc)) return { error: "El RUC debe tener 11 dígitos y empezar con 10, 15, 17 o 20." };

  const supabase = await createClient();
  const { error } = await supabase.rpc("registrar_organizacion", {
    p_nombre_usuario: v("nombre"),
    p_organizacion: v("organizacion") || v("razon_social"),
    p_ruc: ruc,
    p_razon_social: v("razon_social"),
    p_nombre_comercial: v("nombre_comercial"),
    p_direccion_fiscal: v("direccion"),
    p_sede: v("sede"),
    p_ciudad: v("ciudad"),
  });
  if (error) {
    if (error.message.includes("agencia_ruc_key")) return { error: "Ese RUC ya está registrado en LiGEST." };
    return { error: error.message };
  }
  redirect("/reservas");
}
