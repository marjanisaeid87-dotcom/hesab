-- =====================================================================
--  حساب شخصی سعید — به‌روزرسانی ۳
--  عملیات‌های دومرحله‌ای (چک ↔ تراکنش، قسط ↔ تراکنش) در یک تراکنش پایگاه‌داده
--  یک بار در Supabase → SQL Editor اجرا کنید (اجرای دوباره هم ضرری ندارد).
-- =====================================================================

-- وصول/پاس شدن چک: در صورت درخواست، تراکنش هزینه/درآمد ساخته می‌شود و وضعیت چک
-- در همان تراکنش به‌روز می‌شود؛ اگر یکی شکست بخورد هیچ‌کدام اعمال نمی‌شود.
create or replace function public.clear_cheque(
  p_cheque_id   bigint,
  p_date        date,
  p_account_id  bigint,
  p_make_tx     boolean,
  p_category_id bigint default null
) returns bigint language plpgsql security invoker as $$
declare
  v      public.cheques;
  v_kind text;
  v_cat  bigint;
  v_tx   bigint;
  v_name text;
begin
  select * into v from public.cheques where id = p_cheque_id and user_id = auth.uid();
  if not found then raise exception 'cheque not found'; end if;

  v_kind := case when v.direction = 'issued' then 'expense' else 'income' end;
  if p_make_tx then
    v_name := case when v.direction = 'issued' then 'پرداخت چک' else 'وصول چک' end;
    v_cat := coalesce(p_category_id, (select id from public.categories where user_id = auth.uid() and kind = v_kind and name = v_name limit 1));
    if v_cat is null then
      insert into public.categories (user_id, name, kind, color)
      values (auth.uid(), v_name, v_kind, case when v_kind = 'income' then '#0d9488' else '#64748b' end)
      returning id into v_cat;
    end if;
    insert into public.transactions (user_id, kind, amount, account_id, category_id, tx_date, note)
    values (auth.uid(), v_kind, v.amount, p_account_id, v_cat, p_date,
            'چک ' || case when v.direction = 'issued' then 'به' else 'از' end || ' ' || v.person || coalesce(' — ' || v.serial, ''))
    returning id into v_tx;
  end if;

  update public.cheques
     set status = 'cleared', cleared_date = p_date, tx_id = v_tx, account_id = coalesce(p_account_id, account_id)
   where id = p_cheque_id;
  return v_tx;
end $$;

-- برگرداندن چک به «در انتظار»: تراکنش وصل‌شده‌اش (در صورت وجود) حذف می‌شود
create or replace function public.reopen_cheque(p_cheque_id bigint)
returns void language plpgsql security invoker as $$
declare v public.cheques;
begin
  select * into v from public.cheques where id = p_cheque_id and user_id = auth.uid();
  if not found then raise exception 'cheque not found'; end if;
  if v.tx_id is not null then
    delete from public.transactions where id = v.tx_id and user_id = auth.uid();
  end if;
  update public.cheques set status = 'pending', cleared_date = null, tx_id = null where id = p_cheque_id;
end $$;

-- پرداخت/دریافت قسط: تراکنش، وضعیت قسط و تسویه خودکار بدهی در یک تراکنش
create or replace function public.pay_installment(
  p_inst_id     bigint,
  p_date        date,
  p_account_id  bigint,
  p_make_tx     boolean
) returns void language plpgsql security invoker as $$
declare
  v     public.installments;
  d     public.debts;
  v_borrow boolean;
  v_cat  bigint;
  v_name text;
  v_kind text;
begin
  select * into v from public.installments where id = p_inst_id and user_id = auth.uid();
  if not found then raise exception 'installment not found'; end if;
  select * into d from public.debts where id = v.debt_id and user_id = auth.uid();
  if not found then raise exception 'debt not found'; end if;
  v_borrow := d.direction = 'borrow';
  v_kind   := case when v_borrow then 'expense' else 'income' end;

  if p_make_tx then
    v_name := case when v_borrow then 'اقساط و بدهی' else 'وصول طلب' end;
    v_cat := (select id from public.categories where user_id = auth.uid() and kind = v_kind and name = v_name limit 1);
    if v_cat is null then
      insert into public.categories (user_id, name, kind, color)
      values (auth.uid(), v_name, v_kind, case when v_kind = 'income' then '#0d9488' else '#64748b' end)
      returning id into v_cat;
    end if;
    insert into public.transactions (user_id, kind, amount, account_id, category_id, installment_id, tx_date, note)
    values (auth.uid(), v_kind, v.amount, p_account_id, v_cat, v.id, p_date, 'قسط ' || d.person);
  end if;

  update public.installments set paid = true, paid_date = p_date where id = v.id;

  if not exists (select 1 from public.installments where debt_id = d.id and not paid)
     and (select coalesce(sum(amount), 0) from public.installments where debt_id = d.id) >= d.total_amount then
    update public.debts set settled = true where id = d.id;
  end if;
end $$;

-- لغو پرداخت قسط: تراکنش‌های وصل‌شده حذف و بدهی از حالت تسویه خارج می‌شود
create or replace function public.unpay_installment(p_inst_id bigint)
returns void language plpgsql security invoker as $$
declare v public.installments;
begin
  select * into v from public.installments where id = p_inst_id and user_id = auth.uid();
  if not found then raise exception 'installment not found'; end if;
  delete from public.transactions where installment_id = v.id and user_id = auth.uid();
  update public.installments set paid = false, paid_date = null where id = v.id;
  update public.debts set settled = false where id = v.debt_id;
end $$;

-- ---------- دسترسی ----------
revoke all on function public.clear_cheque(bigint, date, bigint, boolean, bigint) from anon, public;
revoke all on function public.reopen_cheque(bigint) from anon, public;
revoke all on function public.pay_installment(bigint, date, bigint, boolean) from anon, public;
revoke all on function public.unpay_installment(bigint) from anon, public;
grant execute on function public.clear_cheque(bigint, date, bigint, boolean, bigint) to authenticated;
grant execute on function public.reopen_cheque(bigint) to authenticated;
grant execute on function public.pay_installment(bigint, date, bigint, boolean) to authenticated;
grant execute on function public.unpay_installment(bigint) to authenticated;

-- ---------- سخت‌گیری کوچک: تراکنش فقط به قسط خود کاربر وصل شود ----------
create or replace function public.check_tx_ownership() returns trigger
language plpgsql security invoker as $$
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
