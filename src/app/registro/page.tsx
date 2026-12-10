import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { FormularioRegistro } from "./formulario";

export default async function RegistroPage() {
  const supabase = await createClient();
  const { data: auth } = await supabase.auth.getUser();
  if (!auth.user) redirect("/login");
  const { data: perfil } = await supabase.rpc("mi_perfil");
  if (perfil && perfil.length > 0) redirect("/reservas");

  return (
    <main className="flex flex-1 items-center justify-center p-6">
      <div className="tarjeta w-full max-w-xl">
        <h1 className="text-xl font-bold text-sky-800">Registra tu agencia</h1>
        <p className="mb-6 text-sm text-slate-500">
          Quedarás como dueño. Creamos tu caja, los métodos de pago (efectivo, tarjeta, transferencia,
          Yape, Plin y link de pago) y los canales de venta. Luego podrás agregar más sedes y agencias.
        </p>
        <FormularioRegistro />
      </div>
    </main>
  );
}
