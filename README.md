# Padel With Friends

Kleine Web-App, mit der sich eine Gruppe von Padel-Freunden zum Spielen verabredet.
Wochenansicht, Slots mit 4 Plätzen, "die ersten 4 reservieren", Warteliste, Login nur per E-Mail.
Der Organisator importiert die Platzbelegung der EUROPAHALLE per Screenshot, die App erkennt freie Stunden selbst.

## Aufbau

| Teil | Technik |
|---|---|
| Oberfläche | eine statische Seite, `index.html` (kein Build-Schritt) |
| Daten | Supabase (Postgres + Realtime), Schema in `supabase/schema.sql` |
| Hosting | GitHub Pages, eigene Domain über `CNAME` |

## Einrichten

1. Supabase-Projekt anlegen (kostenlos): https://supabase.com → New project.
2. Im Supabase SQL-Editor zuerst `supabase/schema.sql` ausführen, dann die lokale `supabase/seed.sql` (Spieler).
3. In `config.js` die Project URL und den anon-Key eintragen (Project Settings → API).
4. Seite veröffentlichen: GitHub Pages aus dem `main`-Branch, Ordner `/` (root).
4b. Teams: danach `supabase/migration-groups.sql` ausführen (legt TEAM KITE mit den bestehenden Daten und TEAM 123 an). Jedes Team hat einen eigenen Link, z. B. `padelwithfriends.at/#kite`.
4c. Hallen: danach `supabase/migration-halls.sql` ausführen. Hallen (Name, Plätze, Einzelplätze, Adresse) legt der Organisator in der App an; sie gelten für alle Teams. Jeder Import (Screenshot oder Eversports) und das Anzeige-Zeitfenster werden für alle Teams gleichzeitig gespeichert. Die Tabelle `group_halls` wird seit 28.11.2026 nicht mehr verwendet.
4d. Weitere Erweiterungen, jeweils einmal ausführen: `migration-cancel.sql` (Absagen), `migration-comments.sql` (Kommentare), `migration-avail-part.sql` (Vormittag/Nachmittag), `migration-tournament.sql` (Turniere), `migration-reserved.sql` (Haken „Platz ist fix reserviert“), `migration-singles.sql` (Einzelplätze mit 2 Spielern, pro Halle im Hallen-Dialog markierbar), `migration-address.sql` (Adresse pro Halle, Karten-Link), `migration-ics.sql` (Kalender aus der Datenbank: Einladungs-Mail mit Kalender-Link, Team-Kalender zum Abonnieren).
5. Domain `padelwithfriends.at`: A-Records auf 185.199.108.153, 185.199.109.153, 185.199.110.153, 185.199.111.153 und CNAME `www` → `peterho-lab.github.io`; die Datei `CNAME` im Repository trägt die Domain bei GitHub Pages ein.

## Sicherheit

Es gibt bewusst kein Passwort. Wer eine eingetragene E-Mail-Adresse kennt, kann sich als diese Person eintragen.
Die Datenbank ist für den öffentlichen anon-Key les- und schreibbar. Das passt für einen Freundeskreis, nicht für mehr.
Persönliche Daten (E-Mail-Adressen) liegen nur in der Datenbank, nicht im Repository (`supabase/seed.sql` ist in `.gitignore`).

## Dateien

- `index.html` – die App
- `config.js` – Verbindung zur Datenbank
- `assets/` – Logos und Bälle
- `supabase/schema.sql` – Tabellen, Trigger (4-Spieler-Regel, Warteliste rückt nach), Zugriffsregeln
- `design/padel-mockup.html` – klickbarer Entwurf ohne Datenbank (Demo-Daten im Browser)

## Kalender

Jeder Termin hat „📅 Kalender“ (Google, Outlook.com, .ics-Datei oder Team-Abo) und „✉️ Einladung“ (E-Mail an alle Mitspieler mit Termin, Ort, Kalender-Link und App-Link). Die Kalenderdateien liefert die Datenbank über `supabase/migration-ics.sql`: `rpc/slot_ics?slot_id=…` für einen Termin, `rpc/team_ics?team_slug=…` als Abo-Feed pro Team (webcal für Apple/Outlook, https für Google „Per URL“). Der Feed enthält keine abgesagten Termine und aktualisiert sich beim nächsten Abgleich des Kalenders.

## Belegung von Eversports holen (Lesezeichen)

Eversports (PADELZONE Wienerberg, PADELZONE Vösendorf) liefert den Buchungsplan nur an echte Browser. Deshalb holt der Browser des Organisators die Daten selbst:

1. In der App im Organisator-Modus **Eversports-Import** öffnen und den grünen Knopf **Padel-Import** in die Lesezeichenleiste ziehen (einmalig).
2. Buchungsplan einer Halle auf eversports.at öffnen und dort auf das Lesezeichen klicken.
3. Das Lesezeichen lädt die Pläne aller Eversports-Hallen (laufende Woche + 4 Wochen) auf der Eversports-Seite und reicht sie per `postMessage` an das App-Fenster weiter. Die App rechnet sie ins Raster um und speichert `court_grid` für alle Teams, die die Halle nutzen.

Die Zuordnung Halle → Eversports-Anlage steht in `index.html` in der Konstante `EV.halls` (Hallenname wie unter "Hallen", `facilityId`, `slug`). Das Lesezeichen enthält nichts Geheimes, es nutzt nur die eigene Browser-Sitzung.

`scripts/import-eversports.mjs` enthält denselben Parser für einen Lauf ohne Browser (`node scripts/import-eversports.mjs --dry`). Er funktioniert erst, wenn Eversports oder die Halle einen Zugang freigibt, da Aufrufe aus Node derzeit mit 403 abgewiesen werden.
