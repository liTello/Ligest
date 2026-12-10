"use server";

import { cookies } from "next/headers";
import { revalidatePath } from "next/cache";
import { COOKIE_SEDE } from "@/lib/contexto";

export async function elegirSede(form: FormData) {
  const sede = String(form.get("sede") ?? "");
  (await cookies()).set(COOKIE_SEDE, sede, { path: "/", maxAge: 60 * 60 * 24 * 365, sameSite: "lax" });
  revalidatePath("/", "layout");
}
