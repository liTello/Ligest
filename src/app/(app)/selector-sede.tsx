"use client";

import { elegirSede } from "./actions";
import type { Sede } from "@/lib/contexto";

export function SelectorSede({ sedes, actual }: { sedes: Sede[]; actual: string }) {
  return (
    <form action={elegirSede}>
      <select name="sede" defaultValue={actual} className="campo !w-auto !py-1"
        onChange={(e) => e.currentTarget.form?.requestSubmit()} aria-label="Agencia y sede">
        {sedes.map((s) => (
          <option key={s.sede_id} value={s.sede_id}>{s.agencia} · {s.sede}</option>
        ))}
      </select>
    </form>
  );
}
