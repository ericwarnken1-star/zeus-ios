# Pro über Apple In-App-Kauf (iOS, Store-Version)

Entscheidung von Eric (22.12.2026): In der App-Store-Version wird Pro per Apple In-App-Kauf verkauft. Die Website mit Stripe bleibt zusätzlich.

## App Store Connect (Eric bzw. per API, sobald der Schlüssel da ist)
- Abo-Gruppe **DigiFit Pro**
- `de.zeushud.app.pro.monat`: 4,99 €/Monat, Einführungsangebot 1 Woche gratis
- `de.zeushud.app.pro.jahr`: 34,99 €/Jahr, Einführungsangebot 1 Woche gratis
- Small Business Program beantragen (15 % statt 30 %)
- Server-Benachrichtigungen V2 (Produktion und Sandbox): `https://lysvcbekyxsykoyhclse.supabase.co/functions/v1/apple-notify`

## Was die iOS-App macht (fertig, `ZeusHUD/Cloud/Store.swift`)
- StoreKit 2. Kauf nur angemeldet, mit `appAccountToken` = Supabase-User-ID (UUID).
- Nach jedem Kauf, beim Start und nach „Käufe wiederherstellen“: `POST /functions/v1/apple-iap` **mit** Anmelde-Token, Inhalt `{"jws": "<transaction.jwsRepresentation>"}`. Danach `my_plan()` neu.
- Lokal zählt ein von StoreKit geprüftes Abo sofort als Pro (auch ohne Server). Für Coach-Limit, andere Geräte und Android muss `my_plan()` es kennen.

## Was der Server braucht (Server-Thread)
1. **Tabelle** `apple_subscriptions`: `original_transaction_id` (PK), `user_id`, `product_id`, `expires_at`, `environment` (`Sandbox`/`Production`), `revoked_at`, `auto_renew` (bool), `in_trial` (bool), `updated_at`. RLS: Nutzer liest eigene, schreiben nur Server.
2. **Edge Function `apple-iap`** (mit JWT): JWS prüfen (x5c-Kette bis Apple Root CA G3, ES256), dann `bundleId` = `de.zeushud.app`, `productId` aus der Liste oben, `appAccountToken` = User-ID aus dem JWT (fehlt er, User-ID aus dem JWT nehmen). Upsert per `originalTransactionId`. Fremde Token ablehnen (403).
3. **Edge Function `apple-notify`** (ohne JWT, öffentlich): `signedPayload` prüfen wie oben, `signedTransactionInfo` und `signedRenewalInfo` lesen, Zeile per `originalTransactionId` aktualisieren (DID_RENEW, EXPIRED, DID_CHANGE_RENEWAL_STATUS, REFUND/REVOKE, …). Unbekannte `originalTransactionId`: über `appAccountToken` zuordnen.
4. **`plan_of(u)` / `my_plan()`**: Pro auch bei Apple-Zeile mit `expires_at > now()` und ohne `revoked_at`. Antwort wie bisher, plus `"source": "apple" | "stripe"`. `interval` aus der Produkt-ID, `status` = `trialing` bei `in_trial`, `cancel_at_period_end` = `not auto_renew`, `test` = Sandbox.
   **Wichtig:** Sandbox-Käufe müssen immer als Pro zählen (auch nach Stripe-live), denn Apples Prüfer kaufen in der fertigen App mit Sandbox-Konten.
5. **`delete_account()`**: Apple-Abos kann der Server nicht kündigen, nur die Zeilen löschen. Die App sagt dem Nutzer, dass er vorher in den Apple-Einstellungen kündigen soll.

Hinweis Android: Google Play verlangt für digitale Abos ebenso Play Billing (in der EU gibt es Ausnahmen mit Gebühr). Das gleiche Muster gilt dort.
