# Auftrag: Lernpfad, Fortschrittsübersicht, Tempo, Station-Feedback

Stand 4.12.2026. Idee, noch nichts entschieden. Anlass: Blick auf LearningView (Schweizer Lernplattform der PH Schwyz). Direkt integrieren lässt sich LearningView vermutlich nicht, es ist nur keine Schnittstelle bekannt. Die Ideen werden im Lern-Motor selbst nachgebaut.

## Vier Elemente

1. **Visueller Lernpfad.** Statt einer Fragenliste sieht das Kind eine Strecke aus Stationen (z. B. Word-Grundlagen, Tabellen, Formeln). Jede Station färbt sich nach den drei Stufen: noch nicht gefragt, wackelt, sitzt.
2. **Fortschrittsübersicht in zwei Ansichten.** Eine fürs Kind, eine für die Lehrperson pro Klasse (nur Gruppenergebnisse, keine Einzeldaten). Zeigt, welche Stationen bei 1Ea und 1Eb wackeln.
3. **Eigenes Tempo.** Schnelle gehen auf Zusatzstationen, wer Mühe hat, bekommt mehr Wiederholung.
4. **Feedback pro Station.** Die Lehrperson hinterlässt direkt an einer Station eine Rückmeldung.

Bewusst nicht übernehmen: Push-Nachrichten (Datenschutz, bei LearningView laufen sie über Google und Apple).

## Vorgehen

Zuerst nur ansehen, nichts bauen. Offen ist:

- Wie sind Oberfläche und Datenstruktur aufgebaut?
- Gibt es Stationen schon als Struktur (laut `docs/bestandsaufnahme.md` hat Naturalia pro Kapitel 6 Stationen und schaltet sie nacheinander frei) oder nur einzelne Fragen mit den drei Stufen?
- Davon hängt ab, ob der Lernpfad ein kleiner Aufsatz oder ein Umbau ist.

Danach Vorschlag an Alex, dann erst bauen.

## Rahmen

- Gruppenauswertung bleibt anonym (siehe Datenschutz in `docs/backend.md`).
- Modular nach Klassen: Klassen lassen sich ergänzen und am Schuljahresende herausnehmen.
- Passt zum Excel-Kassenbuch in MuI 7. Klasse (2. Semester ab 8.2.2027) als möglicher erster Inhalt.
