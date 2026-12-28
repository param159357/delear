-- Designs backed up from the app. Each user can reach only their own rows.
create table public.designs (
  user_id  uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id       text not null check (length(id) <= 40),
  saved_at timestamptz not null,
  data     jsonb check (pg_column_size(data) <= 200000), -- null once deleted
  primary key (user_id, id)
);

-- Properties opened with the free allowance, so it follows the account.
create table public.homes (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  key     text not null check (length(key) <= 80),
  opened  timestamptz not null default now(),
  primary key (user_id, key)
);

alter table public.designs enable row level security;
alter table public.homes enable row level security;

create policy "own designs" on public.designs for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "read own homes" on public.homes for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "add own homes" on public.homes for insert to authenticated
  with check ((select auth.uid()) = user_id);

revoke all on public.designs, public.homes from anon, authenticated;
grant select, insert, update on public.designs to authenticated;
grant select, insert on public.homes to authenticated;

-- Google Play requires that an account can be deleted from inside the app.
create function public.delete_account() returns void
  language sql security definer set search_path = ''
  as $$ delete from auth.users where id = (select auth.uid()) $$;
revoke all on function public.delete_account() from public, anon;
grant execute on function public.delete_account() to authenticated;
