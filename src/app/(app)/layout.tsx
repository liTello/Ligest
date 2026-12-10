import Link from "next/link";
import { getContexto } from "@/lib/contexto";
import { salir } from "@/app/login/actions";
import { SelectorSede } from "./selector-sede";

export default async function AppLayout({ children }: LayoutProps<"/">) {
  const { perfil, sedes, sede } = await getContexto();
  return (
    <>
      <header className="border-b border-slate-200 bg-white">
        <div className="mx-auto flex max-w-6xl flex-wrap items-center gap-4 px-4 py-3">
          <Link href="/reservas" className="text-lg font-bold text-sky-800">LiGEST</Link>
          <nav className="flex gap-4 text-sm">
            <Link href="/reservas" className="hover:text-sky-700">Reservas</Link>
          </nav>
          <div className="ml-auto flex items-center gap-3 text-sm">
            <SelectorSede sedes={sedes} actual={sede.sede_id} />
            <span className="hidden text-slate-500 sm:inline">{perfil.nombre}</span>
            <form action={salir}><button className="text-slate-500 hover:text-red-700">Salir</button></form>
          </div>
        </div>
      </header>
      <main className="mx-auto w-full max-w-6xl flex-1 p-4">{children}</main>
    </>
  );
}
