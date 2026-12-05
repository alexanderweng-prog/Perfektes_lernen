# Lernpfad: Bestand und Vorschlag

> **Umgesetzt (Schritte 1–5), Stand 5.12.2026.** Entscheide von Alex: Station sitzt ab 80 % der Lernziele; Stationen schalten sich fest nacheinander frei, die Lehrperson kann pro Klasse alles oder einzelne Stationen öffnen; Feedback an die ganze Klasse und an einzelne Kinder. Code: `motor/lernpfad.js`, `app/app.js`, `app/lehrer.js`, Migration `backend/migrationen/2026-12-lernpfad.sql`. Schritt 6 (Kassenbuch MuI) offen.

Stand 5.12.2026. Grundlage: `docs/lernpfad-auftrag.md`, Branch `claude/inspiring-hawking-lbp6dn` (Commit `ba000a6`). Gebaut wurde nichts.
Kennzeichnung: **[gesehen]** = im Code nachgeprüft, **[Vermutung]** = Einschätzung ohne Beleg, **[unklar]** = weiss ich nicht.

## Kurzfassung

- **Stationen gibt es schon.** Im Lern-Motor heissen sie «Kompetenzen»: Jedes der 22 Pakete hat genau 6 davon, darunter je 20–29 Lernziele.
- **Den Stand pro Lernziel gibt es auch:** neu / wackelt / sitzt, auf dem Gerät und auf dem Server.
- **Die Startseite zeigt beides heute schon als Liste** mit Balken pro Station.
- **Was fehlt:** eine Stufe pro Station, die Darstellung als Strecke, eine Stationsansicht für die Lehrperson, ein Freischalten der Stationen nacheinander, Zusatzstationen und Feedback.
- **Einschätzung:** Lernpfad und Fortschritt fürs Kind sind ein kleiner Aufsatz. Tempo und Feedback sind mittelgross. Ein Umbau ist nirgends nötig.
- **Grösster Brocken:** der Inhalt für das Excel-Kassenbuch. Ein MuI-Paket gibt es noch nicht.

## (a) Befunde zu den offenen Fragen

### 1. Wie sind Oberfläche und Datenstruktur aufgebaut?

- **Paket → Kompetenz → Lernziel → Aufgabe [gesehen].**
  - Ein Paket ist ein Kapitel. Liste in `pakete/katalog.js:2`, Format in `docs/aufgabenformat.md`.
  - Der Naturalia-Adapter macht aus jeder Naturalia-Station eine Kompetenz (`pakete/naturalia-adapter.js:19-21`) und aus jeder Lernkarte ein Lernziel (`:28-32`).
  - Zählung über alle 22 Pakete: je **6 Kompetenzen** und 20–29 Lernziele.
- **Motor ohne Oberfläche [gesehen].**
  - Der Lernstand eines Kindes ist ein Modell pro Paket mit einem Eintrag pro Lernziel (FSRS-Karte, Zähler; `motor/schuelermodell.js:16-18`, `:60-74`).
  - Die Sitzung plant aus fälligen und neuen Lernzielen (`motor/sitzung.js:84-125`).
- **App der Kinder: eine Datei, die HTML als Text erzeugt (`app/app.js`) [gesehen].**
  - Die Startseite (`startHtml`, ab `app/app.js:82`) zeigt Kennzahlen, den Knopf «Wiederholungsblock» und **pro Kompetenz eine aufklappbare Karte** mit Balken sitzt/wackelt/neu und der Liste der Lernziele (`app/app.js:98-107`).
- **Lehreransicht: `app/lehrer.js` [gesehen].**
  - Auswertung pro Klasse und Paket aus `lm_dashboard`.
  - Die Übersicht ist **pro Lernziel** (`app/lehrer.js:77-81`), nicht pro Station.
- **Klassen sind modular [gesehen].**
  - Pro Klasse wählt die Lehrperson die Kapitel (`backend/migrationen/2026-11-klassen-kapitel.sql:6`).
  - Klassen werden am `loeschen_ab`-Datum automatisch gelöscht (`backend/schema.sql:20`, nächtlicher Job `aufraeumen`).
  - Klassen hinzufügen und herausnehmen ist damit schon gelöst.

### 2. Gibt es Stationen schon als Struktur? Wo steht der Lernstand pro Station und Stufe?

- **Naturalia: ja, mit Freischalten [gesehen].**
  - Im Naturalia-Code (Repo `Claude_test`, `fantasy-lernapp/src/engine.js:176-180`) ist Station 1 immer offen.
  - Jede weitere Station öffnet sich, sobald die vorherige mindestens 1 Stern hat.
  - Die Angabe in `docs/bestandsaufnahme.md` stimmt also.
- **Lern-Motor: Stationen ja, Freischalten nein [gesehen].**
  - Die Stationen sind die Kompetenzen (siehe oben).
  - Es gibt **kein** Freischalten nacheinander.
  - Neue Lernziele kommen einfach in der Reihenfolge des Pakets (`motor/sitzung.js:102`): zuerst die der ersten Station, aber ohne Bedingung.
  - Eine Auswahl der Stationen gibt es nur lokal unter «Einstellungen → Im Unterricht schon behandelt» (`app/app.js:109`, `:476-478`) oder per Link `?freigabe=s1,s2` (`app/app.js:53`).
  - Diese Auswahl gilt pro Gerät und nicht pro Klasse.
- **Lernstand pro Station: gibt es nicht als gespeicherten Wert [gesehen].**
  - Gespeichert ist nur der Stand **pro Lernziel**.
  - Auf dem Gerät steht er im Modell, die Stufe wird jedes Mal neu berechnet (`motor/schuelermodell.js:86-92`).
  - Auf dem Server steht er in der Tabelle `lernziel_status` (`backend/schema.sql:43-49`). Die App schickt bei jedem Sync nur «wackelt» und «sitzt»; «neu» fehlt und ergibt sich aus dem Fehlen (`app/konto.js:71-72`).
  - Die Station ist daraus jederzeit ableitbar, weil jedes Lernziel sein Feld `kompetenz` hat.

### 3. Wie lassen sich die drei Stufen pro Station ableiten?

Heutige Regel pro Lernziel [gesehen] (`motor/schuelermodell.js:86-92`):
- **neu:** noch keine Planer-Karte.
- **sitzt:** FSRS-Stabilität mindestens 7 Tage (`motor/einstellungen.js:48`) und noch nicht fällig.
- **wackelt:** sonst.

Vorschlag pro Station, **[Vermutung]** dass das didaktisch passt:

| Stufe der Station | Regel |
| --- | --- |
| noch nicht gefragt | alle Lernziele der Station «neu» |
| sitzt | alle Lernziele «sitzt» (Alternative: mindestens 80 %, als Stellschraube) |
| wackelt | sonst |

Folgen, die Alex kennen sollte [gesehen, aus der Regel oben]:
- **Eine Station wird nicht sofort grün.** Nach dem ersten Lernen ist sie mindestens eine Woche «wackelt», weil «sitzt» eine Stabilität von 7 Tagen verlangt.
- **Eine grüne Station kann wieder auf «wackelt» springen**, sobald ein Lernziel fällig wird. Das ist so gewollt (Vergessen), kann Kinder aber verunsichern. Ein Zusatz wie «2 fällig» an der Station würde das erklären.
- **Abgewählte Stationen** (lokale Auswahl, siehe 2.) sollten auf dem Pfad grau als «noch nicht im Unterricht» erscheinen. Sonst sehen sie aus wie «noch nicht gefragt».

### 4. Wie müsste die anonyme Klassenauswertung aufgebaut sein?

Heute [gesehen]:
- `lm_dashboard` liefert in `uebersicht` pro Lernziel die Anzahl Kinder mit «sitzt» und «wackelt» und berechnet «neu» als Rest (`backend/2026-11-absichern.sql:139-143`).
- Gezählt werden nur Kinder mit mindestens 3 aktiven Tagen (`backend/2026-11-absichern.sql:63-68`).
- Gesperrt ist die Übersicht, solange weniger als 5 Kinder das Thema geübt haben.
- Grenzen aus `docs/backend.md`: Mindestgruppe 5, keine Einzeldaten, CSV nur Summen.

Vorschlag pro Station:
- **Rechnen auf dem Server, nicht in der App:**
  1. Für jedes Kind die Stufe jeder Station bestimmen (Regel aus 3.).
  2. Dann pro Station zählen, wie viele Kinder auf welcher Stufe stehen.
  - So verlässt nie ein Einzelwert die Datenbank.
- **Zuordnung Lernziel → Station:** Der Server kennt nur die IDs der Lernziele. In allen 22 Paketen beginnt die Lernziel-ID mit der Kompetenz-ID (geprüft: 515 von 515) [gesehen]. Die Station lässt sich also aus der ID ablesen.
  - Bei Handpaketen wie `pakete/demo-formate.js` gilt das nicht.
  - Für neue Pakete (z. B. das Kassenbuch) müsste das Format die Regel festschreiben. Alternativ übergibt die Lehreransicht die Zuordnung beim Aufruf. **[unklar]**, was Alex lieber ist.
- **Mindestgruppe:**
  - Wie heute: nichts unter 5 aktiven Kindern.
  - Zusätzlich empfehle ich, Stufen-Zellen mit 1–4 Kindern als «unter 5» statt als genaue Zahl zu zeigen. Heute sieht die Lehrperson bei Lernzielen auch «1 wackelt». Das ist eine bekannte, offene Lücke aus Auftrag 1.
  - Pro Station ist sie stärker, weil eine Station ein grosses Lernpaket ist.
- **Anzeige:** pro Station ein Balken sitzt/wackelt/noch nicht, wie auf der Startseite der Kinder. Die Daten des Lernziel-Balkens in `app/lehrer.js:78-81` lassen sich wiederverwenden.

### 5. Ist der Lernpfad ein kleiner Aufsatz oder ein Umbau?

Siehe (b).

## (b) Einschätzung: Aufsatz oder Umbau

**Aufsatz.** Die Einschätzung «kleiner Aufsatz» stimmt für den Lernpfad selbst. Für alle vier Elemente zusammen ist sie zu knapp: Zwei davon sind mittelgross.

| Element | Grösse | Warum |
| --- | --- | --- |
| 1 Lernpfad (Kind) | klein | Daten und Stufen liegen vor (`app/app.js:98-107`). Neu sind nur eine Funktion «Stufe der Station» im Motor und die Darstellung als Strecke statt Liste. |
| 2a Fortschritt Kind | klein | Gleich wie 1, Zusammenfassung oben auf der Startseite |
| 2b Fortschritt Lehrperson | klein bis mittel | Eine neue Dashboard-Ansicht mit Rechnung pro Kind und Station auf dem Server, dazu eine Migration und SQL-Tests |
| 3 Eigenes Tempo | mittel | Mehr Wiederholung für Schwächere macht FSRS schon [gesehen: Fehler verkürzen die Abstände, dazu «nochmals» und die Hinweisleiter]. Neu wären das Freischalten nacheinander und Zusatzstationen. Das ist ein Eingriff in die Planung (`motor/sitzung.js:102`), mit Tests. |
| 4 Feedback pro Station | mittel | Neue Tabelle (Klasse, Paket, Station, Text), eine Funktion zum Schreiben (Lehrperson) und eine zum Lesen (Kind), Anzeige an beiden Orten |
| Inhalt Excel-Kassenbuch | gross | Es gibt kein MuI-Paket [gesehen: alle Pakete sind NuT, `pakete/naturalia-adapter.js:82`]. Die Aufgaben müssen neu geschrieben werden. |

Zum Kassenbuch: Excel selbst kann die App nicht prüfen. Automatisch auswerten lassen sich aber Formeln als Lücke, Zahl oder Fehler finden. Der Typ «Fehler finden» (falsche Zeile in einer Formel) passt sehr gut **[Vermutung]**.

## (c) Vorschlag in Schritten (kleinster sinnvoller Anfang zuerst)

1. **Stufe pro Station im Motor** (eine Funktion in `motor/schuelermodell.js`, z. B. `stationsStufe(paket, modell, kompetenz, jetzt)`) mit Tests. Keine Änderung an Daten oder Server.
2. **Lernpfad fürs Kind:** Die Liste der Stationen auf der Startseite wird zur Strecke mit 6 farbigen Stationen. Antippen klappt die Lernziele auf wie heute. Fällige Lernziele werden angezeigt. Nur `app/app.js` und `app/app.css`. *Damit kann Alex den Pfad mit einem Naturalia-Kapitel ausprobieren.*
3. **Stationsansicht für die Lehrperson:** eine neue Ansicht in `lm_dashboard`, Mindestgruppe 5 und Zellen unter 5 nicht als genaue Zahl. Dazu Migration, SQL-Tests und die Anzeige in `app/lehrer.js`.
4. **Feedback pro Station:** Tabelle, zwei Funktionen, Anzeige an der Station. Vorher klären: Darf es nur Text an die ganze Klasse sein? Ich empfehle ja, keine Rückmeldung an einzelne Kinder, weil der Server sie nicht kennt.
5. **Eigenes Tempo:**
   - a) Freischalten nacheinander: Neue Lernziele einer Station kommen erst, wenn die vorherige mindestens «wackelt» ist. Stellschraube, standardmässig aus.
   - b) Zusatzstationen: ein Feld `zusatz: true` an der Kompetenz. Sie erscheinen erst, wenn alle Pflichtstationen «sitzt». Die bestehende Vertiefung (Aufgaben ab Stufe 4) ist schon eine Form davon und kann darin aufgehen.
6. **Inhalt Kassenbuch MuI 7:** neues Paket mit etwa 4–6 Stationen, Entwürfe zum Prüfen, Freigabe wie bisher. Kann parallel zu 2–5 entstehen. Vorher braucht es von Alex die Lernziele des Semesters (ab 8.2.2027).

## Offen / zu entscheiden

- **Ab wann gilt eine Station als «sitzt»:** alle Lernziele oder ein Anteil?
- **Freischalten nacheinander:** Soll es pro Klasse einstellbar sein (wie die Kapitel) oder fest im Paket stehen?
- **Feedback:** nur an die ganze Klasse? Und wie lange bleibt es sichtbar?
- **[unklar]** Ob LearningView eine Schnittstelle hat. Der Auftrag sagt «keine bekannt». Ich habe das nicht geprüft.
- **Push-Nachrichten:** keine, wie vorgegeben. Nichts im Vorschlag braucht sie.
