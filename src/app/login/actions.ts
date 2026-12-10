"use server";

import { headers } from "next/headers";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export type EstadoLogin = { error?: string; aviso?: string };

export async function ingresar(_: EstadoLogin, form: FormData): Promise<EstadoLogin> {
  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({
    email: String(form.get("correo") ?? "").trim(),
    password: String(form.get("clave") ?? ""),
  });
  if (error) return { error: "Correo o contraseña incorrectos, o el correo aún no está confirmado." };
  redirect("/reservas");
}

export async function crearCuenta(_: EstadoLogin, form: FormData): Promise<EstadoLogin> {
  const clave = String(form.get("clave") ?? "");
  if (clave.length < 8) return { error: "La contraseña debe tener al menos 8 caracteres." };

  const origen = (await headers()).get("origin") ?? "";
  const supabase = await createClient();
  const { data, error } = await supabase.auth.signUp({
    email: String(form.get("correo") ?? "").trim(),
    password: clave,
    options: { emailRedirectTo: `${origen}/auth/callback` },
  });
  if (error) return { error: error.message };
  if (data.session) redirect("/registro");
  return { aviso: "Te enviamos un correo. Abre el enlace para confirmar tu cuenta y luego ingresa." };
}

export async function salir() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  redirect("/login");
}
