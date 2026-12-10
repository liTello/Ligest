import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "LiGEST",
  description: "Gestión de reservas, pagos y cajas para agencias de viajes",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="es" className="h-full antialiased">
      <body className="min-h-full flex flex-col bg-slate-50 text-slate-900">{children}</body>
    </html>
  );
}
