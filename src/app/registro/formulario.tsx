"use client";

import { useActionState } from "react";
import { registrarAgencia, type EstadoRegistro } from "./actions";

function Campo({ nombre, etiqueta, ...props }: { nombre: string; etiqueta: string } & React.InputHTMLAttributes<HTMLInputElement>) {
  return (
    <div>
      <label className="etiqueta" htmlFor={nombre}>{etiqueta}</label>
      <input id={nombre} name={nombre} className="campo" {...props} />
    </div>
  );
}

export function FormularioRegistro() {
  const [estado, accion, enviando] = useActionState<EstadoRegistro, FormData>(registrarAgencia, {});
  return (
    <form action={accion} className="space-y-4">
      <Campo nombre="nombre" etiqueta="Tu nombre" required />
      <div className="grid gap-4 sm:grid-cols-2">
        <Campo nombre="ruc" etiqueta="RUC de la agencia" required inputMode="numeric" maxLength={11} />
        <Campo nombre="razon_social" etiqueta="Razón social" required />
      </div>
      <div className="grid gap-4 sm:grid-cols-2">
        <Campo nombre="nombre_comercial" etiqueta="Nombre comercial" />
        <Campo nombre="organizacion" etiqueta="Nombre de tu empresa o grupo" placeholder="Si lo dejas vacío, usamos la razón social" />
      </div>
      <Campo nombre="direccion" etiqueta="Dirección fiscal" required />
      <div className="grid gap-4 sm:grid-cols-2">
        <Campo nombre="sede" etiqueta="Nombre de tu primera sede" required placeholder="Oficina principal" />
        <Campo nombre="ciudad" etiqueta="Ciudad" required />
      </div>
      {estado.error && <p className="rounded bg-red-50 p-2 text-sm text-red-700">{estado.error}</p>}
      <button className="boton w-full" disabled={enviando}>Registrar mi agencia</button>
    </form>
  );
}
