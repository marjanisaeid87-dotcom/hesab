
      ? `<button class="btn sm" data-act="clearchq" data-id="${c.id}">${out ? 'پاس شد' : 'وصول شد'}</button><button class="icon-btn" data-act="bouncechq" data-id="${c.id}" title="برگشت خورد">⤺</button>`
      : `<button class="icon-btn" data-act="reopenchq" data-id="${c.id}" title="بازگشت به حالت در انتظار">↺</button>`;
    return `<div class="rem ${od ? 'overdue' : c.status !== 'pending' ? 'done' : ''}">
      <span class="pill ${out ? 'red' : 'green'}">${out ? 'پرداختی' : 'دریافتی'}</span>
      <span class="who"><b>${esc(c.person)}</b> <span class="pill ${CHQ_STATUS[c.status][1]}">${CHQ_STATUS[c.status][0]}</span><br>
        <small class="when muted">${fmtJ(c.due_date)}${c.status === 'pending' ? ` · ${relDays(c.due_date)}` : c.cleared_date ? ` · ${fmtJ(c.cleared_date)}` : ''}${info ? ' · ' + info : ''}</small></span>
      ${money(c.amount, out ? 'exp' : 'inc')}
      <span class="row" style="gap:2px">${acts}<button class="icon-btn" data-act="editchq" data-id="${c.id}" title="ویرایش">✎</button><button class="icon-btn" data-act="delchq" data-id="${c.id}" title="حذف">🗑</button></span></div>`;
  };
  const done = chqs.filter((c) => c.status !== 'pending').reverse();
  return `
  <div class="grid g3 mb">
    <div class="card stat"><div class="label">چک‌های دریافتی در انتظار</div><div class="value inc">${fmt(recv)}</div><div class="hint">${faNum(pend.filter((c) => c.direction === 'received').length)} فقره</div></div>
    <div class="card stat"><div class="label">چک‌های پرداختی در انتظار</div><div class="value exp">${fmt(iss)}</div><div class="hint">${faNum(pend.filter((c) => c.direction === 'issued').length)} فقره</div></div>
    <div class="card stat"><div class="label">سررسید تا ۷ روز آینده</div><div class="value ${soon.length ? 'wrn' : ''}">${faNum(soon.length)} <small class="muted" style="font-size:13px">فقره</small></div><div class="hint">${soon.some((c) => c.due_date < today) ? '<span class="exp">شامل چک معوق</span>' : '&nbsp;'}</div></div>
    ${statCard('چک‌های دریافتی در انتظار', fmt(recv), 'tint-inc', `${faNum(pend.filter((c) => c.direction === 'received').length)} فقره`, '↗')}
    ${statCard('چک‌های پرداختی در انتظار', fmt(iss), 'tint-exp', `${faNum(pend.filter((c) => c.direction === 'issued').length)} فقره`, '↘')}
    ${statCard('سررسید تا ۷ روز آینده', `${faNum(soon.length)} <small class="muted" style="font-size:13px">فقره</small>`, 'tint-warn', soon.some((c) => c.due_date < today) ? '<span class="exp">شامل چک معوق</span>' : '', '!')}
  </div>
  <div class="card mb"><div class="row between" style="margin-bottom:6px"><h3 style="margin:0">در انتظار</h3><button class="btn primary sm" data-act="newchq">+ چک جدید</button></div>
    ${pend.map(row).join('') || '<p class="empty">چک در انتظاری ندارید.</p>'}</div>
  ${done.length ? `<details class="card"><summary><b>انجام‌شده / برگشتی</b> <span class="small muted">(${faNum(done.length)})</span></summary><div style="margin-top:8px">${done.map(row).join('')}</div></details>` : ''}`;
}

function chqModal(c = null) {
  let dir = c?.direction || 'received';
  const v = { ...(c || {}) };
  const html = () => `
    <h3>${c ? 'ویرایش چک' : 'چک جدید'}</h3>
    <div class="seg two"><button type="button" data-dir="received" class="${dir === 'received' ? 'on' : ''}">دریافتی (از دیگران)</button><button type="button" data-dir="issued" class="${dir === 'issued' ? 'on' : ''}">پرداختی (صادره من)</button></div>
  openModal(`
    <h3>${out ? 'پاس شدن چک' : 'وصول چک'} — ${esc(c.person)}</h3>
    <p class="muted small" style="margin:0">سررسید ${fmtJ(c.due_date)} · مبلغ ${money(c.amount)}</p>
    ${dateField('date', c.due_date <= todayIso() ? c.due_date : todayIso(), out ? 'تاریخ پاس شدن' : 'تاریخ وصول')}
    <label class="check"><input type="checkbox" name="mk" checked> ثبت به‌عنوان ${out ? 'هزینه' : 'درآمد'} در حساب</label>
    <div class="two-col">
      <label>${out ? 'از حساب' : 'به حساب'}<select name="account_id">${accountOptions(c.account_id || store.get('lastAcc', null) || S.accounts.find((a) => !a.archived)?.id)}</select></label>
      <label>دسته<select name="category_id">${catOptions(kind, null)}</select></label>
    </div>
    <p class="small muted" style="margin:0">اگر این چک بابت بدهی یا طلبی است که قبلاً ثبت کرده‌اید، تیک بالا را بردارید تا دوبار حساب نشود.</p>
    <div class="actions">${cancelBtn}<button class="btn primary">ثبت</button></div>`, async (fd) => {
    const date = parseJ(fd.get('date')); if (!date) { toast('تاریخ نامعتبر است.'); return false; }
    let tx_id = null;
    if (fd.get('mk')) {
      const category_id = fd.get('category_id') ? +fd.get('category_id') : await getOrCreateCat(out ? 'پرداخت چک' : 'وصول چک', kind);
      tx_id = (await S.db.insert('transactions', { kind, amount: c.amount, account_id: +fd.get('account_id'), category_id, tx_date: date, note: `چک ${out ? 'به' : 'از'} ${c.person}${c.serial ? ' — ' + c.serial : ''}` })).id;
    }
    await S.db.update('cheques', c.id, { status: 'cleared', cleared_date: date, tx_id, account_id: +fd.get('account_id') || c.account_id });
    await S.db.rpc('clear_cheque', { p_cheque_id: c.id, p_date: date, p_account_id: +fd.get('account_id') || null, p_make_tx: !!fd.get('mk'), p_category_id: fd.get('category_id') ? +fd.get('category_id') : null });
    if (fd.get('mk') && !fd.get('category_id')) await loadRefs();   // دسته «پرداخت/وصول چک» ممکن است ساخته شده باشدv
