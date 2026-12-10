import type { Gestante } from "@/lib/types";

// Semanas de gestação hoje = semanas informadas no cadastro + semanas passadas desde o cadastro.
export function semanasAtuais(r: Pick<Gestante, "semanas_gestacao" | "criado_em">): number | null {
  if (r.semanas_gestacao == null) return null;
  const passadas = Math.floor((Date.now() - new Date(r.criado_em).getTime()) / (7 * 24 * 60 * 60 * 1000));
  return r.semanas_gestacao + Math.max(0, passadas);
}

export function cpfValido(valor: string): boolean {
  const d = valor.replace(/\D/g, "");
  if (d.length !== 11 || /^(\d)\1{10}$/.test(d)) return false;
  for (const t of [9, 10]) {
    let soma = 0;
    for (let i = 0; i < t; i++) soma += Number(d[i]) * (t + 1 - i);
    const dv = ((soma * 10) % 11) % 10;
    if (dv !== Number(d[t])) return false;
  }
  return true;
}

export function telefoneValido(valor: string): boolean {
  let d = valor.replace(/\D/g, "");
  if ((d.length === 12 || d.length === 13) && d.startsWith("55")) d = d.slice(2);
  return d.length === 10 || d.length === 11;
}
