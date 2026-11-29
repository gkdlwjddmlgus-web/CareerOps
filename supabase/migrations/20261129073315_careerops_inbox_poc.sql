create table public.careerops_inbox (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  request_id text not null check (request_id ~ '^[A-Za-z0-9_-]{1,80}$'),
  title text not null check (char_length(btrim(title)) between 1 and 200),
  category text not null check (category in ('GENERAL','STUDY','JOB')),
  priority integer not null default 1 check (priority between 0 and 2),
  scheduled_date date not null check (scheduled_date between date '2000-01-01' and date '2100-12-31'),
  due_at timestamptz check (due_at is null or (due_at >= timestamptz '2000-01-01 00:00:00+00' and due_at < timestamptz '2101-01-01 00:00:00+00')),
  created_at timestamptz not null default now(),
  unique (owner_id, request_id)
);
alter table public.careerops_inbox enable row level security;
revoke all on public.careerops_inbox from public, anon, authenticated;
grant select on public.careerops_inbox to authenticated;
create policy careerops_inbox_select_own on public.careerops_inbox for select to authenticated using ((select auth.uid()) = owner_id);
alter publication supabase_realtime add table public.careerops_inbox;
