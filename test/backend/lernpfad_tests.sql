-- SQL-Tests für backend/migrationen/2026-12-lernpfad.sql: Stufen pro Station, Lernpfad pro Klasse, Feedback, Stationsansicht.
-- Eine Transaktion, wird am Ende zurückgerollt. Nur gegen eine TESTdatenbank.
--   psql "<Verbindungsstring der Testdatenbank>" -v ON_ERROR_STOP=1 -f test/backend/lernpfad_tests.sql

begin;

create temp table t_ok (nr serial primary key, test text not null);
create temp table t_wert (k text primary key, v text);
grant all on t_ok, t_wert to public;
grant usage on sequence t_ok_nr_seq to public;

create function pg_temp.pruefe(bedingung boolean, test text) returns void language plpgsql as $$
begin
  if bedingung is not true then raise exception 'FEHLGESCHLAGEN: %', test; end if;
  insert into pg_temp.t_ok (test) values (test);
end $$;
create function pg_temp.fehler(befehl text) returns text language plpgsql as $$
begin execute befehl; return null; exception when others then return sqlstate; end $$;
create function pg_temp.wert(schluessel text) returns text language sql as $$ select v from pg_temp.t_wert where k = schluessel $$;
create function pg_temp.setze(schluessel text, wert text) returns void language sql as $$
  insert into pg_temp.t_wert (k, v) values (schluessel, wert) on conflict (k) do update set v = excluded.v
$$;
create function pg_temp.als_lehrer(id uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', id, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;
create function pg_temp.als_kind() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  perform set_config('role', 'anon', true);
end $$;

insert into auth.users (id, email) values
  ('a0000000-0000-4000-8000-00000000000a', 'test-a@example.invalid'),
  ('b0000000-0000-4000-8000-00000000000b', 'test-b@example.invalid');

select pg_temp.als_lehrer('a0000000-0000-4000-8000-00000000000a');
select pg_temp.setze('k', public.lm_klasse_erstellen('Testklasse')::text);
select pg_temp.setze('k2', public.lm_klasse_erstellen('Andere Klasse')::text);
reset role;

/* ---------- 12 Kinder mit Stufen pro Station ---------- */
-- Station leistung.s1: Kinder 1–6 sitzt, 7–8 wackelt, 9–12 noch nicht → sitzt 6 sichtbar, wackelt 2 und neu 4 verdeckt
-- Station leistung.s2: Kinder 1–5 sitzt, 6–10 wackelt, 11–12 noch nicht → nur neu < 5; damit es sich nicht zurückrechnen lässt,
--   wird auch die kleinste sichtbare Zahl (sitzt 5) verdeckt
select pg_temp.als_kind();
do $$
declare n int; code text; st jsonb;
begin
  for n in 1..12 loop
    code := public.lm_registrieren(pg_temp.wert('k')::jsonb ->> 'klassencode') ->> 'lerncode';
    perform pg_temp.setze('kind' || n, code);
    st := '{}'::jsonb;
    if n <= 6 then st := st || '{"leistung.s1":"sitzt"}'; elsif n <= 8 then st := st || '{"leistung.s1":"wackelt"}'; end if;
    if n <= 5 then st := st || '{"leistung.s2":"sitzt"}'; elsif n <= 10 then st := st || '{"leistung.s2":"wackelt"}'; end if;
    perform public.lm_sync(code, 'leistung', '{}', null, '[]', '[]', st || '{"x":"egal"}');
  end loop;
  perform pg_temp.setze('andere', public.lm_registrieren(pg_temp.wert('k2')::jsonb ->> 'klassencode') ->> 'lerncode');
end $$;
select pg_temp.pruefe(pg_temp.fehler($q$ select public.lm_sync(pg_temp.wert('kind1'), 'leistung', '{}', null, '[]', '[]') $q$) is null,
  'LP1 lm_sync funktioniert weiterhin ohne p_stationen (ältere App)');
select pg_temp.pruefe(pg_temp.fehler(format('select public.lm_klasse_lernpfad_setzen(%L, %L)', pg_temp.wert('k')::jsonb ->> 'id', '{"frei":true}')) = '42501',
  'LP2 Kind kann den Lernpfad nicht ändern');
select pg_temp.pruefe(public.lm_kind_klasse(pg_temp.wert('kind1'), 'leistung') -> 'lernpfad' = '{}'::jsonb, 'LP3 Standard: kein Eintrag = nacheinander');
reset role;
select pg_temp.pruefe((select count(*) from lernmotor.station_status where paket = 'leistung') = 18 and
  not exists (select 1 from lernmotor.station_status where station = 'x'), 'LP4 Stufen pro Station gespeichert, ungültige Werte verworfen');
-- drei aktive Tage, damit die Kinder im Dashboard zählen
insert into lernmotor.aktive_tage (lernende, tag)
select l.id, current_date - d from lernmotor.lernende l, generate_series(1, 2) d where l.klasse = (pg_temp.wert('k')::jsonb ->> 'id')::uuid;

select pg_temp.setze('id1', (select id::text from lernmotor.lernende where code_hash = lernmotor.hash(pg_temp.wert('kind1'))));
select pg_temp.setze('idAndere', (select id::text from lernmotor.lernende where code_hash = lernmotor.hash(pg_temp.wert('andere'))));

/* ---------- Lehrperson: Lernpfad, Pseudonyme, Feedback ---------- */
select pg_temp.als_lehrer('b0000000-0000-4000-8000-00000000000b');
select pg_temp.pruefe(pg_temp.fehler(format('select public.lm_klasse_lernpfad_setzen(%L, %L)', pg_temp.wert('k')::jsonb ->> 'id', '{"frei":true}')) = 'P0002',
  'LP5 fremde Lehrperson kann den Lernpfad nicht ändern');
select pg_temp.pruefe(pg_temp.fehler(format('select public.lm_klasse_pseudonyme(%L)', pg_temp.wert('k')::jsonb ->> 'id')) = 'P0002',
  'LP6 fremde Lehrperson sieht keine Pseudonyme');
reset role;

select pg_temp.als_lehrer('a0000000-0000-4000-8000-00000000000a');
select pg_temp.pruefe(public.lm_klasse_lernpfad_setzen((pg_temp.wert('k')::jsonb ->> 'id')::uuid, '{"offen":["leistung.s3"]}')
  = '{"frei": false, "offen": ["leistung.s3"]}'::jsonb, 'LP7 Lehrperson öffnet eine Station');
select pg_temp.pruefe(pg_temp.fehler(format('select public.lm_klasse_lernpfad_setzen(%L, %L)', pg_temp.wert('k')::jsonb ->> 'id', '{"offen":[1,2]}')) is not null,
  'LP8 ungültige Einstellung wird abgelehnt');
select pg_temp.pruefe(jsonb_array_length(public.lm_klasse_pseudonyme((pg_temp.wert('k')::jsonb ->> 'id')::uuid)) = 12, 'LP9 Pseudonyme der eigenen Klasse');
select public.lm_feedback_setzen((pg_temp.wert('k')::jsonb ->> 'id')::uuid, 'leistung', 'leistung.s1', null, 'Super gemacht, Klasse!');
select public.lm_feedback_setzen((pg_temp.wert('k')::jsonb ->> 'id')::uuid, 'leistung', 'leistung.s1', pg_temp.wert('id1')::uuid, 'Schau dir die Einheiten nochmals an.');
select pg_temp.pruefe(pg_temp.fehler(format('select public.lm_feedback_setzen(%L, %L, %L, %L, %L)', pg_temp.wert('k')::jsonb ->> 'id', 'leistung', 'leistung.s1',
  pg_temp.wert('idAndere'), 'x')) = 'P0002', 'LP10 kein Feedback an Kinder einer anderen Klasse');
select pg_temp.pruefe(jsonb_array_length(public.lm_feedback_liste((pg_temp.wert('k')::jsonb ->> 'id')::uuid, 'leistung')) = 2, 'LP11 Lehrperson sieht ihr Feedback');
select public.lm_feedback_setzen((pg_temp.wert('k')::jsonb ->> 'id')::uuid, 'leistung', 'leistung.s1', null, 'Weiter so!');

/* ---------- Stationsansicht ---------- */
select pg_temp.setze('st', (public.lm_dashboard((pg_temp.wert('k')::jsonb ->> 'id')::uuid, 'leistung') -> 'stationen')::text);
select pg_temp.pruefe((select e from jsonb_array_elements(pg_temp.wert('st')::jsonb) e where e ->> 'station' = 'leistung.s1')
  = '{"station": "leistung.s1", "sitzt": 6, "wackelt": null, "neu": null}'::jsonb, 'LP13 Station 1: Zahlen unter 5 verdeckt');
select pg_temp.pruefe((select e from jsonb_array_elements(pg_temp.wert('st')::jsonb) e where e ->> 'station' = 'leistung.s2')
  = '{"station": "leistung.s2", "sitzt": null, "wackelt": 5, "neu": null}'::jsonb, 'LP14 Station 2: einzelne verdeckte Zahl lässt sich nicht zurückrechnen');
reset role;

select pg_temp.pruefe((select count(*) from lernmotor.feedback where station = 'leistung.s1' and lernende is null) = 1
  and (select text from lernmotor.feedback where station = 'leistung.s1' and lernende is null) = 'Weiter so!', 'LP12 Feedback an die Klasse wird ersetzt, nicht verdoppelt');

/* ---------- Kind: sieht Feedback der Klasse und nur sein eigenes ---------- */
select pg_temp.als_kind();
select pg_temp.pruefe(jsonb_array_length(public.lm_kind_klasse(pg_temp.wert('kind1'), 'leistung') -> 'feedback') = 2, 'LP15 Kind 1: Klasse und eigenes Feedback');
select pg_temp.pruefe(jsonb_array_length(public.lm_kind_klasse(pg_temp.wert('kind2'), 'leistung') -> 'feedback') = 1
  and not (public.lm_kind_klasse(pg_temp.wert('kind2'), 'leistung') -> 'feedback' -> 0 ->> 'persoenlich')::boolean,
  'LP16 Kind 2 sieht das persönliche Feedback von Kind 1 nicht');
select pg_temp.pruefe(public.lm_kind_klasse(pg_temp.wert('kind1'), 'leistung') -> 'lernpfad' = '{"frei": false, "offen": ["leistung.s3"]}'::jsonb, 'LP17 Kind bekommt den Lernpfad der Klasse');
select public.lm_daten_loeschen(pg_temp.wert('kind1'));
reset role;
select pg_temp.pruefe(not exists (select 1 from lernmotor.feedback where lernende = pg_temp.wert('id1')::uuid)
  and not exists (select 1 from lernmotor.station_status where lernende = pg_temp.wert('id1')::uuid), 'LP18 Kind löscht seine Daten: auch Feedback und Stationsstufen');

select nr, 'ok' as ergebnis, test from t_ok order by nr;
rollback;
