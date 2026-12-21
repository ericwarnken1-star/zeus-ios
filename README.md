# DigiFit Backoffice

Web-Backoffice für DigiFit (Nutzer, Statistik, Routen, Coach, App-Vorschau).
Läuft über GitHub Pages aus diesem Branch. Nur Admins (Tabelle `private.admins` in Supabase) sehen Daten.
Admin-Aktionen laufen über die Edge Function `admin`; der Service-Key liegt nur auf dem Server.
