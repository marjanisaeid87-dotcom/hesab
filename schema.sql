
begin
  if not exists (select 1 from public.accounts where id = new.account_id and user_id = new.user_id) then
    raise exception 'invalid account';
  end if;
  if new.to_account_id is not null and not exists
     (select 1 from public.accounts where id = new.to_account_id and user_id = new.user_id) then
    raise exception 'invalid target account';
  end if;
  if new.category_id is not null and not exists
     (select 1 from public.categories where id = new.category_id and user_id = new.user_id) then
    raise exception 'invalid category';
  end if;
  if new.installment_id is not null and not exists
     (select 1 from public.installments i join public.debts d on d.id = i.debt_id
      where i.id = new.installment_id and i.user_id = new.user_id and d.user_id = new.user_id) then
    raise exception 'invalid installment';
  end if;
  return new;
end $$;

drop trigger if exists tx_ownership on public.transactions;
create trigger tx_ownership before insert or update on public.transactions
  for each row execute function public.check_tx_ownership();

create or replace function public.check_inst_ownership() returns trigger
language plpgsql security invoker as $$
begin
  if not exists (select 1 from public.debts where id = new.debt_id and user_id = new.user_id) then
    raise exception 'invalid debt';
