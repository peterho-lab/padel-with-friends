-- Padel With Friends – Kalender direkt aus der Datenbank (ICS)
-- Im Supabase SQL-Editor ausführen. Kann mehrfach ausgeführt werden.
--
-- Danach liefern zwei Adressen fertige Kalenderdateien (Publishable Key als apikey-Parameter):
--   .../rest/v1/rpc/slot_ics?slot_id=<uuid>&apikey=<key>     ein Termin (Link in der Einladungs-Mail)
--   .../rest/v1/rpc/team_ics?team_slug=kite&apikey=<key>     alle Termine eines Teams, zum Abonnieren
--     (als webcal://... in Apple Kalender / Outlook, als https://... in Google Kalender "Per URL")
-- Abgesagte Termine fehlen im Feed, Änderungen (Zeit, Spieler) kommen beim nächsten Abgleich automatisch.

-- PostgREST: Funktionen mit diesem Rückgabetyp dürfen einen eigenen Medientyp liefern (hier text/calendar)
do $$ begin
  if not exists (select 1 from pg_type where typname = '*/*') then execute 'create domain "*/*" as bytea'; end if;
end $$;

create or replace function public.ics_escape(t text) returns text
language sql immutable as $$
  select replace(replace(replace(replace(coalesce(t, ''), '\', '\\'), ';', '\;'), ',', '\,'), E'\n', '\n');
$$;

-- Zeitstempel in UTC (Termine sind Wiener Ortszeit)
create or replace function public.ics_utc(d date, t text, add_min int default 0) returns text
language sql stable as $$
  select to_char(((d + t::time) at time zone 'Europe/Vienna' + make_interval(mins => add_min)) at time zone 'UTC', 'YYYYMMDD"T"HH24MISS"Z"');
$$;

-- Ein Termin als VEVENT
create or replace function public.ics_event(s slots) returns text
language plpgsql stable as $$
declare
  g groups; h halls; who text; n int; cap int; status text; title text; loc text; link text;
begin
  select * into g from groups where id = s.group_id;
  if s.hall_id is not null then select * into h from halls where id = s.hall_id; end if;
  select string_agg(coalesce(p.short, left(p.name, 2)), ', ' order by sg.created_at), count(*) into who, n
    from signups sg join players p on p.id = sg.player_id where sg.slot_id = s.id and sg.kind = 'player';
  cap := case when s.kind = 'tournament' then s.max_players else case when h.singles is not null and s.court_idx is not null and s.court_idx = any(h.singles) then 2 else 4 end end;
  status := case when coalesce(n, 0) >= cap then (case when s.kind = 'tournament' then 'Team komplett' else 'Match steht' end)
                 else 'Noch ' || (cap - coalesce(n, 0)) || ' frei' end;
  title := 'Padel · ' || g.name || ' · ' || s.court || case when s.kind = 'tournament' and s.title is not null then ' · ' || s.title else '' end;
  loc := case when h.id is not null then h.name || coalesce(', ' || h.address, '') else s.court end;
  link := 'https://padelwithfriends.at/#' || g.slug || '/' || to_char(date_trunc('week', s.date::timestamp), 'YYYY-MM-DD') || '/' || s.id;
  return concat_ws(E'\r\n',
    'BEGIN:VEVENT',
    'UID:' || s.id || '@padelwithfriends.at',
    'DTSTAMP:' || to_char(now() at time zone 'UTC', 'YYYYMMDD"T"HH24MISS"Z"'),
    'SEQUENCE:' || floor(extract(epoch from now()) / 60)::bigint,
    'DTSTART:' || ics_utc(s.date, s.time),
    'DTEND:' || ics_utc(s.date, s.time, s.dur),
    'SUMMARY:' || ics_escape(title),
    'LOCATION:' || ics_escape(loc),
    'DESCRIPTION:' || ics_escape(coalesce('Dabei: ' || who, 'Noch niemand eingetragen') || E'\n' || status || E'\n' || link),
    'URL:' || link,
    'BEGIN:VALARM', 'TRIGGER:-PT3H', 'ACTION:DISPLAY', 'DESCRIPTION:Padel in 3 Stunden', 'END:VALARM',
    'END:VEVENT');
end $$;

create or replace function public.ics_wrap(name text, body text) returns "*/*"
language plpgsql stable as $$
begin
  perform set_config('response.headers', '[{"Content-Type":"text/calendar; charset=utf-8"},{"Content-Disposition":"inline; filename=\"padel.ics\""},{"Cache-Control":"no-cache"}]', true);
  return convert_to(concat_ws(E'\r\n', 'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Padel With Friends//DE', 'CALSCALE:GREGORIAN', 'METHOD:PUBLISH',
    'X-WR-CALNAME:' || ics_escape(name), 'X-WR-TIMEZONE:Europe/Vienna', 'X-PUBLISHED-TTL:PT1H', body, 'END:VCALENDAR') || E'\r\n', 'UTF8');
end $$;

-- Ein Termin
create or replace function public.slot_ics(slot_id uuid) returns "*/*"
language plpgsql stable as $$
declare s slots;
begin
  select * into s from slots where id = slot_id;
  if s.id is null then raise exception 'Termin nicht gefunden'; end if;
  return ics_wrap('Padel', ics_event(s));
end $$;

-- Alle Termine eines Teams (ab 30 Tage zurück), ohne abgesagte
create or replace function public.team_ics(team_slug text) returns "*/*"
language plpgsql stable as $$
declare g groups; body text;
begin
  select * into g from groups where slug = team_slug;
  if g.id is null then raise exception 'Team nicht gefunden'; end if;
  select string_agg(ics_event(s), E'\r\n' order by s.date, s.time) into body
    from slots s where s.group_id = g.id and s.cancelled_at is null and s.date >= current_date - 30;
  return ics_wrap('Padel ' || g.name, coalesce(body, ''));
end $$;

grant execute on function public.slot_ics(uuid), public.team_ics(text) to anon, authenticated;
