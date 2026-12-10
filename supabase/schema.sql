-- Execute este script no SQL Editor do seu projeto Supabase
-- (Supabase Dashboard > SQL Editor > New query > colar e rodar)
--
-- ATENÇÃO: se você JÁ rodou uma versão anterior deste schema e a tabela
-- "gestantes" já existe, NÃO rode o "create table" abaixo de novo.
-- Rode só este bloco de migração e pule para a seção de POLÍTICAS mais abaixo:
--
--   alter table public.gestantes add column if not exists rg text;
--   alter table public.gestantes add column if not exists cep text;
--   alter table public.gestantes alter column cpf drop not null;
--   alter table public.gestantes alter column sus drop not null;
--   alter table public.gestantes alter column posto drop not null;
--   alter table public.gestantes add constraint cpf_ou_rg check (cpf is not null or rg is not null);
--   alter table public.gestantes add column if not exists sexo_bebe text;

create table if not exists public.gestantes (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  nascimento date,
  cpf text,
  rg text,
  endereco text,
  cep text,
  regiao text not null,
  email text,
  tel1 text not null,
  tel2 text,
  tel3 text,
  sus text,
  posto text,
  semanas_gestacao int,
  gestacao_risco text,
  sexo_bebe text,
  observacoes text,
  quer_kit boolean default true,
  consentimento boolean not null default false,
  consentimento_em timestamptz,
  kit_agendado boolean not null default false,
  kit_agendado_em timestamptz,
  kit_entregue boolean not null default false,
  kit_entregue_em timestamptz,
  criado_em timestamptz not null default now(),
  constraint cpf_ou_rg check (cpf is not null or rg is not null)
);

-- Índice para acelerar a busca por nome no painel admin
create index if not exists gestantes_nome_idx on public.gestantes using gin (to_tsvector('portuguese', nome));
create index if not exists gestantes_regiao_idx on public.gestantes (regiao);
create index if not exists gestantes_kit_entregue_idx on public.gestantes (kit_entregue);

-- Ativa Row Level Security (obrigatório)
alter table public.gestantes enable row level security;

-- Qualquer visitante (não autenticado) pode CADASTRAR, desde que tenha marcado o consentimento
drop policy if exists "Cadastro publico" on public.gestantes;
create policy "Cadastro publico"
  on public.gestantes
  for insert
  to anon
  with check (consentimento = true);

-- Só usuários autenticados (equipe/admin) podem VISUALIZAR os cadastros
drop policy if exists "Admin visualiza" on public.gestantes;
create policy "Admin visualiza"
  on public.gestantes
  for select
  to authenticated
  using (true);

-- Só usuários autenticados (equipe/admin) podem ATUALIZAR (ex.: marcar kit entregue)
drop policy if exists "Admin atualiza" on public.gestantes;
create policy "Admin atualiza"
  on public.gestantes
  for update
  to authenticated
  using (true);

-- Observação: o cadastro público NÃO consegue ler os próprios dados de volta
-- nem ver dados de outras pessoas — isso é proposital, para proteger a privacidade.

-- IMPORTANTE: por uma particularidade do Postgres, o INSERT direto via API acima
-- falha quando combinado com RETURNING (usado internamente pelo Supabase). Por isso,
-- o cadastro público é feito através desta função seguraque grava os dados sem
-- exigir permissão de leitura para o público:
create or replace function public.cadastrar_gestante(
  p_nome text, p_nascimento date, p_cpf text, p_rg text, p_endereco text, p_cep text,
  p_regiao text, p_email text, p_tel1 text, p_tel2 text, p_tel3 text, p_sus text, p_posto text,
  p_semanas_gestacao int, p_gestacao_risco text, p_sexo_bebe text, p_observacoes text,
  p_quer_kit boolean, p_consentimento boolean
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cpf text := nullif(regexp_replace(coalesce(p_cpf,''), '\D', '', 'g'), '');
  v_rg  text := nullif(regexp_replace(coalesce(p_rg,''),  '\D', '', 'g'), '');
  v_t1  text := regexp_replace(coalesce(p_tel1,''), '\D', '', 'g');
  v_t2  text := nullif(regexp_replace(coalesce(p_tel2,''), '\D', '', 'g'), '');
  v_t3  text := nullif(regexp_replace(coalesce(p_tel3,''), '\D', '', 'g'), '');
begin
  if not p_consentimento then raise exception 'Consentimento obrigatorio'; end if;
  if v_cpf is null and v_rg is null then raise exception 'Informe CPF ou RG'; end if;
  if v_cpf is not null and length(v_cpf) <> 11 then raise exception 'CPF_INVALIDO'; end if;

  if length(v_t1) in (12,13) and left(v_t1,2) = '55' then v_t1 := substr(v_t1,3); end if;
  if v_t2 is not null and length(v_t2) in (12,13) and left(v_t2,2) = '55' then v_t2 := substr(v_t2,3); end if;
  if v_t3 is not null and length(v_t3) in (12,13) and left(v_t3,2) = '55' then v_t3 := substr(v_t3,3); end if;
  if length(v_t1) not in (10,11)
     or (v_t2 is not null and length(v_t2) not in (10,11))
     or (v_t3 is not null and length(v_t3) not in (10,11)) then
    raise exception 'TELEFONE_INVALIDO';
  end if;

  -- bloqueia cadastro repetido (mesmo CPF, ou mesmo RG)
  if exists (
    select 1 from public.gestantes g
    where (v_cpf is not null and regexp_replace(coalesce(g.cpf,''), '\D', '', 'g') = v_cpf)
       or (v_rg  is not null and regexp_replace(coalesce(g.rg,''),  '\D', '', 'g') = v_rg)
  ) then
    raise exception 'CADASTRO_DUPLICADO';
  end if;

  insert into public.gestantes (
    nome, nascimento, cpf, rg, endereco, cep, regiao, email,
    tel1, tel2, tel3, sus, posto, semanas_gestacao, gestacao_risco,
    sexo_bebe, observacoes, quer_kit, consentimento, consentimento_em
  ) values (
    trim(p_nome), p_nascimento, v_cpf, v_rg, p_endereco, p_cep, trim(p_regiao), p_email,
    v_t1, v_t2, v_t3, p_sus, p_posto, p_semanas_gestacao, p_gestacao_risco,
    p_sexo_bebe, p_observacoes, p_quer_kit, true, now()
  );
end;
$$;

revoke all on function public.cadastrar_gestante from public;
grant execute on function public.cadastrar_gestante to anon;
