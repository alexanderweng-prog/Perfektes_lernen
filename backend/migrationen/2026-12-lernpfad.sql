-- Migration «Lernpfad» (Stationen, Fortschritt pro Station, Freischalten pro Klasse, Feedback)
-- Voraussetzung: 2026-11-absichern.sql, migrationen/2026-11-protokoll-pilot.sql, 2026-11-stufen.sql, 2026-11-klassen-kapitel.sql.
-- Einspielen VOR der Veröffentlichung der App: Supabase → SQL Editor → alles einfügen → Run. Kann mehrfach ausgeführt werden.

/* ---------- Tabellen ---------- */

-- Lernpfad-Einstellung pro Klasse: {"frei": true} = alle Stationen offen, {"offen": ["<station>", …]} = zusätzlich geöffnet.
-- Leer ({}) = Standard: Stationen schalten sich nacheinander frei.
alter table lernmotor.klassen add column if not exists lernpfad jsonb not null default '{}'::jsonb;

-- Stufe pro Kind und angefangener Station (wie lernziel_status; «neu» ergibt sich aus dem Fehlen)
create table if not exists lernmotor.station_status (
  lernende uuid not null references lernmotor.lernende(id) on delete cascade,
  paket text not null,
  station text not null,
  stufe text not null check (stufe in ('wackelt', 'sitzt')),
  primary key (lernende, paket, station)
);
alter table lernmotor.station_status enable row level security;

-- Feedback der Lehrperson an einer Station: an die ganze Klasse (lernende null) oder an ein Kind
create table if not exists lernmotor.feedback (
  id bigint generated always as identity primary key,
  klasse uuid not null references lernmotor.klassen(id) on delete cascade,
  paket text not null,
  station text not null,
  lernende uuid references lernmotor.lernende(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 500),
  geaendert timestamptz not null default now()
);
create unique index if not exists feedback_eindeutig on lernmotor.feedback (klasse, paket, station, coalesce(lernende, '00000000-0000-0000-0000-000000000000'::uuid));
alter table lernmotor.feedback enable row level security;

/* ---------- Kind ---------- */

-- lm_sync mit neuem, optionalem Parameter p_stationen. Die alte Fassung mit 6 Parametern wird ersetzt;
-- ältere App-Versionen rufen ohne p_stationen auf und funktionieren weiter.
drop function if exists public.lm_sync(text, text, jsonb, jsonb, jsonb, jsonb);
create or replace function public.lm_sync(p_code text, p_paket text, p_daten jsonb, p_status jsonb, p_antworten jsonb, p_sitzungen jsonb, p_stationen jsonb default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r lernmotor.lernende := lernmotor.kind(p_code); v int;
begin
  if char_length(p_paket) > 40 or pg_column_size(p_daten) > 500000 then raise exception 'Daten zu gross'; end if;
  if jsonb_array_length(coalesce(p_antworten, '[]')) > 500 or jsonb_array_length(coalesce(p_sitzungen, '[]')) > 50 then
    raise exception 'Zu viele Einträge auf einmal';
  end if;
  insert into lernmotor.aktive_tage (lernende, tag) values (r.id, (now() at time zone 'Europe/Zurich')::date)
  on conflict do nothing;

  insert into lernmotor.lernstand (lernende, paket, daten, version) values (r.id, p_paket, p_daten, 1)
  on conflict (lernende, paket) do update set daten = excluded.daten, version = lernmotor.lernstand.version + 1, aktualisiert = now()
  returning version into v;

  if p_status is not null then
    delete from lernmotor.lernziel_status where lernende = r.id and paket = p_paket;
    insert into lernmotor.lernziel_status (lernende, paket, lernziel, status)
    select r.id, p_paket, left(key, 120), value #>> '{}' from jsonb_each(p_status)
    where value #>> '{}' in ('wackelt', 'sitzt');
  end if;

  -- Lernpfad: Stufe pro angefangener Station (von der App berechnet, wie der Lernziel-Status)
  if p_stationen is not null and jsonb_typeof(p_stationen) = 'object' then
    delete from lernmotor.station_status where lernende = r.id and paket = p_paket;
    insert into lernmotor.station_status (lernende, paket, station, stufe)
    select r.id, p_paket, left(key, 120), value #>> '{}' from jsonb_each(p_stationen)
    where value #>> '{}' in ('wackelt', 'sitzt');
  end if;

  insert into lernmotor.antworten (lernende, klasse, paket, sitzung, aufgabe, lernziel, typ, phase, richtig, punkte, gewaehlt, sicherheit, nach_pause, zeit, dauer_ms,
                                   p_vorher, kontrolle, kontrolle_ist, versuch, hilfsstufe, richtig_am_ende, app_version, einstellungen, stufe)
  select r.id, r.klasse, p_paket, left(a ->> 'sitzung', 40), left(a ->> 'aufgabe', 120), left(a ->> 'lernziel', 120), left(a ->> 'typ', 20),
         left(a ->> 'phase', 20), coalesce((a ->> 'richtig')::boolean, false), (a ->> 'punkte')::real, left(a ->> 'gewaehlt', 200),
         nullif(a ->> 'sicherheit', ''), coalesce((a ->> 'nachPause')::boolean, false),
         least(coalesce((a ->> 'zeit')::timestamptz, now()), now()), least(greatest((a ->> 'dauerMs')::bigint, 0), 3600000)::int,
         lernmotor.begrenzt((a ->> 'pVorher')::numeric, 0, 1)::real, lernmotor.begrenzt((a ->> 'kontrolle')::numeric, 0, 1000)::smallint,
         lernmotor.begrenzt((a ->> 'kontrolleIst')::numeric, 0, 1000)::real, lernmotor.begrenzt((a ->> 'versuch')::numeric, 1, 20)::smallint,
         lernmotor.begrenzt((a ->> 'hilfsstufe')::numeric, 0, 3)::smallint, (a ->> 'richtigAmEnde')::boolean,
         left(a ->> 'app', 40), left(a ->> 'einstellungen', 40), lernmotor.begrenzt((a ->> 'stufe')::numeric, 1, 6)::smallint
  from jsonb_array_elements(coalesce(p_antworten, '[]')) a
  where coalesce(a ->> 'phase', '') <> 'beispiel'
    and (a ->> 'sicherheit' is null or a ->> 'sicherheit' in ('sicher', 'unsicher', 'geraten'));

  insert into lernmotor.beispiele (lernende, klasse, paket, sitzung, aufgabe, lernziel, zeit, dauer_ms, app_version, einstellungen)
  select r.id, r.klasse, p_paket, left(a ->> 'sitzung', 40), left(a ->> 'aufgabe', 120), left(coalesce(a ->> 'lernziel', ''), 120),
         least(coalesce((a ->> 'zeit')::timestamptz, now()), now()), least(greatest((a ->> 'dauerMs')::bigint, 0), 3600000)::int,
         left(a ->> 'app', 40), left(a ->> 'einstellungen', 40)
  from jsonb_array_elements(coalesce(p_antworten, '[]')) a
  where a ->> 'phase' = 'beispiel';

  insert into lernmotor.sitzungen (lernende, id, klasse, paket, art, start, ende, aufgaben, abrufe, richtig, pause_nach, abgebrochen, app_version, einstellungen)
  select r.id, left(s ->> 'id', 40), r.klasse, p_paket, s ->> 'art', (s ->> 'start')::timestamptz, least((s ->> 'ende')::timestamptz, now()),
         (s ->> 'aufgaben')::int, (s ->> 'abrufe')::int, (s ->> 'richtig')::int, (s ->> 'pauseHinweisNach')::int, coalesce((s ->> 'abgebrochenNachPause')::boolean, false),
         left(s ->> 'app', 40), left(s ->> 'einstellungen', 40)
  from jsonb_array_elements(coalesce(p_sitzungen, '[]')) s
  where s ->> 'art' in ('block', 'zusatz')
  on conflict (lernende, id) do nothing;

  return jsonb_build_object('version', v);
end $$;

-- Einstellungen der Klasse und Feedback für ein Paket (bei jedem Öffnen der App)
create or replace function public.lm_kind_klasse(p_code text, p_paket text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r lernmotor.lernende := lernmotor.kind(p_code); k lernmotor.klassen;
begin
  select * into k from lernmotor.klassen where id = r.klasse;
  return jsonb_build_object('kapitel', to_jsonb(k.kapitel), 'lernpfad', k.lernpfad,
    'feedback', coalesce((select jsonb_agg(jsonb_build_object('station', f.station, 'text', f.text, 'persoenlich', f.lernende is not null, 'geaendert', f.geaendert)
                                           order by f.station, f.lernende nulls first)
                          from lernmotor.feedback f where f.klasse = r.klasse and f.paket = p_paket and (f.lernende is null or f.lernende = r.id)), '[]'::jsonb));
end $$;

create or replace function public.lm_anmelden(p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r lernmotor.lernende := lernmotor.kind(p_code);
begin
  return jsonb_build_object(
    'pseudonym', r.pseudonym,
    'team', (select teamname from lernmotor.klassen where id = r.klasse),
    'kapitel', (select to_jsonb(kapitel) from lernmotor.klassen where id = r.klasse),
    'lernpfad', (select lernpfad from lernmotor.klassen where id = r.klasse),
    'lernstand', coalesce((select jsonb_object_agg(paket, jsonb_build_object('daten', daten, 'version', version))
                            from lernmotor.lernstand where lernende = r.id), '{}'::jsonb));
end $$;

/* ---------- Lehrperson ---------- */

create or replace function public.lm_meine_klassen() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare lp uuid := lernmotor.lehrperson();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'teamname', k.teamname, 'klassencode', k.klassencode,
      'loeschen_ab', k.loeschen_ab, 'kapitel', to_jsonb(k.kapitel), 'lernpfad', k.lernpfad,
      'mitglieder', (select count(*) from lernmotor.lernende l where l.klasse = k.id)) order by k.erstellt)
    from lernmotor.klassen k where k.lehrperson = lp), '[]'::jsonb);
end $$;

-- Lernpfad der Klasse: {"frei": bool, "offen": [Stations-IDs]}
create or replace function public.lm_klasse_lernpfad_setzen(p_klasse uuid, p_lernpfad jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare k lernmotor.klassen := lernmotor.meine_klasse(p_klasse); offen jsonb := coalesce(p_lernpfad -> 'offen', '[]'::jsonb); neu jsonb;
begin
  if jsonb_typeof(p_lernpfad) is distinct from 'object' or jsonb_typeof(offen) <> 'array' or jsonb_array_length(offen) > 300
     or exists (select 1 from jsonb_array_elements(offen) x where jsonb_typeof(x) <> 'string' or char_length(x #>> '{}') not between 1 and 120) then
    raise exception 'Lernpfad-Einstellung ungültig';
  end if;
  neu := jsonb_build_object('frei', coalesce((p_lernpfad ->> 'frei')::boolean, false), 'offen', offen);
  update lernmotor.klassen set lernpfad = neu where id = k.id;
  return neu;
end $$;

-- Pseudonyme der Klasse, nur zum Adressieren von Feedback (keine Lerndaten)
create or replace function public.lm_klasse_pseudonyme(p_klasse uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare k lernmotor.klassen := lernmotor.meine_klasse(p_klasse);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'pseudonym', l.pseudonym) order by l.pseudonym)
                   from lernmotor.lernende l where l.klasse = k.id), '[]'::jsonb);
end $$;

create or replace function public.lm_feedback_liste(p_klasse uuid, p_paket text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare k lernmotor.klassen := lernmotor.meine_klasse(p_klasse);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('station', f.station, 'lernende', f.lernende, 'pseudonym', l.pseudonym, 'text', f.text, 'geaendert', f.geaendert)
                                    order by f.station, l.pseudonym nulls first)
                   from lernmotor.feedback f left join lernmotor.lernende l on l.id = f.lernende
                   where f.klasse = k.id and f.paket = p_paket), '[]'::jsonb);
end $$;

-- Feedback setzen (leerer Text löscht). p_lernende null = an die ganze Klasse.
create or replace function public.lm_feedback_setzen(p_klasse uuid, p_paket text, p_station text, p_lernende uuid, p_text text) returns void
language plpgsql security definer set search_path = '' as $$
declare k lernmotor.klassen := lernmotor.meine_klasse(p_klasse); t text := btrim(coalesce(p_text, ''));
begin
  if char_length(p_paket) not between 1 and 40 or char_length(p_station) not between 1 and 120 or char_length(t) > 500 then raise exception 'Feedback ungültig'; end if;
  if p_lernende is not null and not exists (select 1 from lernmotor.lernende where id = p_lernende and klasse = k.id) then
    raise exception 'Kind nicht in dieser Klasse' using errcode = 'P0002';
  end if;
  delete from lernmotor.feedback where klasse = k.id and paket = p_paket and station = p_station and lernende is not distinct from p_lernende;
  if t <> '' then insert into lernmotor.feedback (klasse, paket, station, lernende, text) values (k.id, p_paket, p_station, p_lernende, t); end if;
end $$;

-- Zelle der Stationsansicht: Zahlen unter m werden verdeckt (null). Ist nur eine Zahl verdeckt,
-- wird zusätzlich die kleinste sichtbare verdeckt, sonst liesse sie sich aus der Gesamtzahl zurückrechnen.
create or replace function lernmotor.stationszelle(p_station text, p_sitzt int, p_wackelt int, p_neu int, m int) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare z int[] := array[p_sitzt, p_wackelt, p_neu]; v boolean[] := array[p_sitzt < m, p_wackelt < m, p_neu < m]; kl int; i int;
begin
  if (v[1]::int + v[2]::int + v[3]::int) = 1 then
    for i in 1..3 loop if not v[i] and (kl is null or z[i] < z[kl]) then kl := i; end if; end loop;
    v[kl] := true;
  end if;
  return jsonb_build_object('station', p_station, 'sitzt', case when v[1] then null else p_sitzt end,
    'wackelt', case when v[2] then null else p_wackelt end, 'neu', case when v[3] then null else p_neu end);
end $$;

create or replace function public.lm_dashboard(p_klasse uuid, p_paket text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  k lernmotor.klassen := lernmotor.meine_klasse(p_klasse);
  m int := lernmotor.min_gruppe();
  ids uuid[] := lernmotor.gezaehlte_kinder(k.id);
  registriert int; mitglieder int := cardinality(ids); aktiv int;
  woche timestamptz; t7 timestamptz := now() - interval '7 days'; t14 timestamptz := now() - interval '14 days';
  res jsonb;
begin
  select count(*) into registriert from lernmotor.lernende where klasse = k.id;
  if mitglieder < m then
    return jsonb_build_object('zuKlein', true, 'mitglieder', mitglieder, 'registriert', registriert, 'minGruppe', m, 'minTage', lernmotor.min_aktive_tage());
  end if;
  select count(*) into aktiv from lernmotor.lernstand s where s.lernende = any(ids) and s.paket = p_paket;
  woche := (date_trunc('week', now() at time zone 'Europe/Zurich')) at time zone 'Europe/Zurich';

  res := jsonb_build_object('mitglieder', mitglieder, 'registriert', registriert, 'aktiv', aktiv, 'minGruppe', m, 'minTage', lernmotor.min_aktive_tage());

  -- 1 Klassenübersicht: Anteil sitzt / wackelt / neu pro Lernziel
  res := res || jsonb_build_object('uebersicht', case when aktiv < m then null else coalesce((
    select jsonb_agg(jsonb_build_object('lernziel', lernziel, 'sitzt', sitzt, 'wackelt', wackelt, 'neu', aktiv - sitzt - wackelt) order by wackelt desc)
    from (select st.lernziel, count(*) filter (where st.status = 'sitzt') sitzt, count(*) filter (where st.status = 'wackelt') wackelt
          from lernmotor.lernziel_status st
          where st.lernende = any(ids) and st.paket = p_paket group by st.lernziel) x), '[]'::jsonb) end);

  -- 2 Problem-Lernziele: tiefste Trefferquote der letzten 7 Tage, mit Vorwoche
  res := res || jsonb_build_object('problemLernziele', coalesce((
    select jsonb_agg(jsonb_build_object('lernziel', lernziel, 'quote', quote, 'kinder', kinder, 'vorwoche', vorwoche) order by quote)
    from (
      select a.lernziel, round(avg(a.richtig::int), 2) quote, count(distinct a.lernende) kinder,
        (select round(avg(b.richtig::int), 2) from lernmotor.antworten b
          where b.klasse = k.id and b.lernende = any(ids) and b.paket = p_paket and b.lernziel = a.lernziel and b.zeit >= t14 and b.zeit < t7
            and b.phase in ('faellig', 'neu', 'nochmals')
          having count(distinct b.lernende) >= m) vorwoche
      from lernmotor.antworten a
      where a.klasse = k.id and a.lernende = any(ids) and a.paket = p_paket and a.zeit >= t7 and a.phase in ('faellig', 'neu', 'nochmals')
      group by a.lernziel having count(distinct a.lernende) >= m
      order by 2 limit 5) x), '[]'::jsonb));

  -- 3 Häufige Fehlvorstellungen: pro MC-Aufgabe die häufigste falsche Option (letzte 28 Tage),
  --   nur Optionen, die mindestens m verschiedene Kinder gewählt haben
  res := res || jsonb_build_object('fehlvorstellungen', coalesce((
    select jsonb_agg(jsonb_build_object('aufgabe', aufgabe, 'option', gewaehlt, 'anteil', anteil, 'sicherFalsch', sicher_falsch, 'kinder', kinder) order by anteil desc)
    from (
      select distinct on (a.aufgabe) a.aufgabe, a.gewaehlt,
        round(count(*)::numeric / t.n, 2) anteil,
        case when count(distinct a.lernende) filter (where a.sicherheit = 'sicher') >= m
             then count(*) filter (where a.sicherheit = 'sicher') end sicher_falsch,
        t.kinder
      from lernmotor.antworten a
      join (select aufgabe, count(*) n, count(distinct lernende) kinder from lernmotor.antworten
            where klasse = k.id and lernende = any(ids) and paket = p_paket and typ = 'mc' and zeit >= now() - interval '28 days' group by aufgabe
            having count(distinct lernende) >= m) t on t.aufgabe = a.aufgabe
      where a.klasse = k.id and a.lernende = any(ids) and a.paket = p_paket and a.typ = 'mc' and not a.richtig and a.zeit >= now() - interval '28 days'
      group by a.aufgabe, a.gewaehlt, t.n, t.kinder
      having count(distinct a.lernende) >= m
      order by a.aufgabe, count(*) desc) x
    where anteil >= 0.2), '[]'::jsonb));

  -- 4 Nutzung: Anteil der (gezählten) Klasse mit mindestens einem Wiederholungsblock diese Woche
  res := res || jsonb_build_object('nutzung', jsonb_build_object(
    'woche', round((select count(distinct lernende) from lernmotor.sitzungen where klasse = k.id and lernende = any(ids) and art = 'block' and ende >= woche)::numeric / mitglieder, 2),
    'vorwoche', round((select count(distinct lernende) from lernmotor.sitzungen where klasse = k.id and lernende = any(ids) and art = 'block'
                       and ende >= woche - interval '7 days' and ende < woche)::numeric / mitglieder, 2)));

  -- 5 Sitzungslänge: wie oft der Pausenhinweis kommt und nach wie vielen Aufgaben (28 Tage)
  res := res || jsonb_build_object('sitzungslaenge', (
    select case when count(distinct lernende) < m then null else jsonb_build_object(
      'bloecke', count(*), 'anteilPause', round(avg((pause_nach is not null)::int), 2),
      'pauseNachSchnitt', round(avg(pause_nach), 1), 'aufgabenSchnitt', round(avg(aufgaben), 1),
      'minutenSchnitt', round(avg(extract(epoch from (ende - start)) / 60)::numeric, 1)) end
    from lernmotor.sitzungen where klasse = k.id and lernende = any(ids) and paket = p_paket and art = 'block' and ende >= now() - interval '28 days'));

  -- 6 Aufgabenqualität: Aufgaben, die fast alle falsch haben (60 Tage)
  res := res || jsonb_build_object('aufgabenQualitaet', coalesce((
    select jsonb_agg(jsonb_build_object('aufgabe', aufgabe, 'quote', quote, 'kinder', kinder) order by quote)
    from (select aufgabe, round(avg(richtig::int), 2) quote, count(distinct lernende) kinder from lernmotor.antworten
          where klasse = k.id and lernende = any(ids) and paket = p_paket and zeit >= now() - interval '60 days' and phase <> 'mitHilfe'
          group by aufgabe having count(distinct lernende) >= m and avg(richtig::int) < 0.3) x), '[]'::jsonb));

  -- 7 Lernpfad: pro Station Anzahl Kinder «sitzt» / «wackelt» / «noch nicht» (gezählte Kinder, die das Thema geübt haben).
  --   Zahlen unter der Mindestgruppe erscheinen nicht (null); siehe lernmotor.stationszelle.
  res := res || jsonb_build_object('stationen', case when aktiv < m then null else coalesce((
    select jsonb_agg(lernmotor.stationszelle(station, sitzt::int, wackelt::int, (aktiv - sitzt - wackelt)::int, m) order by station)
    from (select ss.station, count(*) filter (where ss.stufe = 'sitzt') sitzt, count(*) filter (where ss.stufe = 'wackelt') wackelt
          from lernmotor.station_status ss where ss.lernende = any(ids) and ss.paket = p_paket group by ss.station) x), '[]'::jsonb) end);

  return res;
end $$;

/* ---------- Rechte ---------- */
revoke all on function lernmotor.stationszelle(text, int, int, int, int) from public, anon, authenticated;
revoke execute on function public.lm_sync(text, text, jsonb, jsonb, jsonb, jsonb, jsonb), public.lm_kind_klasse(text, text) from public;
grant execute on function public.lm_sync(text, text, jsonb, jsonb, jsonb, jsonb, jsonb), public.lm_kind_klasse(text, text) to anon, authenticated;
revoke execute on function public.lm_klasse_lernpfad_setzen(uuid, jsonb), public.lm_klasse_pseudonyme(uuid), public.lm_feedback_liste(uuid, text),
  public.lm_feedback_setzen(uuid, text, text, uuid, text), public.lm_dashboard(uuid, text) from public, anon;
grant execute on function public.lm_klasse_lernpfad_setzen(uuid, jsonb), public.lm_klasse_pseudonyme(uuid), public.lm_feedback_liste(uuid, text),
  public.lm_feedback_setzen(uuid, text, text, uuid, text), public.lm_dashboard(uuid, text) to authenticated;
