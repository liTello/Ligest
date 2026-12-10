import { FormularioLogin } from "./formulario";

export default function LoginPage() {
  return (
    <main className="flex flex-1 items-center justify-center p-6">
      <div className="tarjeta w-full max-w-sm">
        <h1 className="text-2xl font-bold text-sky-800">LiGEST</h1>
        <p className="mb-6 text-sm text-slate-500">Reservas, pagos y cajas de tu agencia</p>
        <FormularioLogin />
      </div>
    </main>
  );
}
