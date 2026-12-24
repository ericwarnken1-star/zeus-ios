// Füllt die Anbieterangaben aus der gemeinsamen Verwaltung (Fluselo › Verwaltung › Gewerbe). Der Schlüssel ist öffentlich (publishable).
(async () => {
  let c = {}, failed = false;
  try {
    const r = await fetch('https://lysvcbekyxsykoyhclse.supabase.co/rest/v1/fokus_settings?key=eq.company&select=value',
      { headers: { apikey: 'sb_publishable_-tNJBQok5I9hst-mBbW3EQ_SLPAlgwG' } });
    if (!r.ok) throw new Error(r.status);
    c = (await r.json())[0]?.value || {};
  } catch { failed = true; }
  const t = k => String(c[k] ?? '').trim();
  const val = { name: t('name'), owner: t('owner'), street: t('street'), zipcity: `${t('zip')} ${t('city')}`.trim(),
    country: t('country') || 'Deutschland', email: t('email'), phone: t('phone'), vat: t('vat_id') };
  // Ohne eingetragene Firma: zuerst die Person, der Name des Angebots nur als Zusatz
  val.person = val.owner || val.name; val.brand = val.owner && val.name && val.name !== val.owner ? val.name : '';
  const label = { person: 'Name', name: 'Name oder Firma', owner: 'Inhaber/in', street: 'Straße und Hausnummer', zipcity: 'PLZ und Ort', email: 'E-Mail-Adresse' };
  document.querySelectorAll('[data-c]').forEach(e => {
    const k = e.dataset.c;
    if (!val[k]) { e.textContent = failed ? '[gerade nicht ladbar, bitte Seite neu laden]' : `[${label[k] || k} fehlt noch]`; e.classList.add('miss'); return; }
    if (k === 'email') { const a = document.createElement('a'); a.href = 'mailto:' + val.email; a.textContent = val.email; e.replaceChildren(a); }
    else e.textContent = val[k];
  });
  const show = { phone: !!val.phone, vat: !!val.vat, small: !failed && c.small_business !== false, owner: !val.owner || val.owner !== val.name, brand: !!val.brand };
  document.querySelectorAll('[data-if]').forEach(e => { e.hidden = !show[e.dataset.if]; });
})();
