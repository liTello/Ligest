"use client";

import { useActionState, useState } from "react";
import { crearCuenta, ingresar, type EstadoLogin } from "./actions";

export function FormularioLogin() {
  const [modo, setModo] = useState<"ingresar" | "crear">("ingresar");
  const [estado, accion, enviando] = useActionState<EstadoLogin, FormData>(
    modo === "ingresar" ? ingresar : crearCuenta,
    {},
  );

  return (
    <form action={accion} className="space-y-4">
      <div>
        <label className="etiqueta" htmlFor="correo">Correo</label>
        <input id="correo" name="correo" type="email" required className="campo" autoComplete="email" />
      </div>
      <div>
        <label className="etiqueta" htmlFor="clave">Contraseña</label>
        <input id="clave" name="clave" type="password" required className="campo"
          autoComplete={modo === "ingresar" ? "current-password" : "new-password"} />
      </div>
      {estado.error && <p className="rounded bg-red-50 p-2 text-sm text-red-700">{estado.error}</p>}
      {estado.aviso && <p className="rounded bg-emerald-50 p-2 text-sm text-emerald-800">{estado.aviso}</p>}
      <button className="boton w-full" disabled={enviando}>
        {modo === "ingresar" ? "Ingresar" : "Crear cuenta"}
      </button>
      <button type="button" className="w-full text-sm text-sky-700 hover:underline"
        onClick={() => setModo(modo === "ingresar" ? "crear" : "ingresar")}>
        {modo === "ingresar" ? "¿Agencia nueva? Crea tu cuenta" : "Ya tengo cuenta, quiero ingresar"}
      </button>
    </form>
  );
}
