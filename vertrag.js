// Kuendigungs- und Widerrufsformular: schickt die Erklaerung an den Server und zeigt die Eingangsbestaetigung.
(() => {
  const URL_ = 'https://lysvcbekyxsykoyhclse.supabase.co/functions/v1/contract-request';
  const form = document.getElementById('vform'), out = document.getElementById('vdone'), err = document.getElementById('verr');
  const btn = form.querySelector('button[type=submit]');
  const reasonBox = document.getElementById('reasonBox');
  form.querySelectorAll('input[name=cancel_type]').forEach(r => r.addEventListener('change', () => {
    const fristlos = form.cancel_type.value === 'ausserordentlich';
    if (reasonBox) { reasonBox.hidden = !fristlos; form.reason.required = fristlos; }
  }));
  form.addEventListener('submit', async (e) => {
    e.preventDefault(); err.textContent = '';
    const f = new FormData(form); const body = Object.fromEntries(f.entries()); body.kind = form.dataset.kind;
    btn.disabled = true; const old = btn.textContent; btn.textContent = 'Wird gesendet …';
    try {
      const r = await fetch(URL_, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || 'Senden fehlgeschlagen');
      form.hidden = true; out.hidden = false;
      out.querySelector('[data-o=when]').textContent = j.received_text;
      out.querySelector('[data-o=mail]').textContent = j.mail_sent
        ? `Eine Bestätigung haben wir zusätzlich an ${body.email} geschickt.`
        : 'Die Bestätigungs-Mail konnte gerade nicht verschickt werden. Bitte speichere oder drucke diese Seite. Deine Erklärung ist trotzdem bei uns eingegangen.';
      out.querySelector('pre').textContent = j.summary;
      out.scrollIntoView({ behavior: 'smooth' }); out.focus();
    } catch (x) { err.textContent = x.message + '. Du kannst auch per E-Mail an die Adresse im Impressum schreiben.'; }
    finally { btn.disabled = false; btn.textContent = old; }
  });
  document.getElementById('vprint')?.addEventListener('click', () => window.print());
  document.getElementById('vsave')?.addEventListener('click', () => {
    const t = out.querySelector('pre').textContent;
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([t], { type: 'text/plain;charset=utf-8' }));
    a.download = `digifit-${form.dataset.kind}-bestaetigung.txt`; a.click(); URL.revokeObjectURL(a.href);
  });
})();
