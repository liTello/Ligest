export function dinero(monto: number | string | null | undefined, moneda = "PEN") {
  const n = Number(monto ?? 0);
  return new Intl.NumberFormat("es-PE", { style: "currency", currency: moneda }).format(n);
}

export function fecha(valor: string | null | undefined) {
  if (!valor) return "—";
  const d = valor.length === 10 ? new Date(valor + "T12:00:00") : new Date(valor);
  return new Intl.DateTimeFormat("es-PE", { dateStyle: "medium", timeZone: "America/Lima" }).format(d);
}

export const ESTADO_RESERVA: Record<string, string> = {
  cotizacion: "Cotización",
  confirmada: "Confirmada",
  en_curso: "En curso",
  finalizada: "Finalizada",
  anulada: "Anulada",
};
