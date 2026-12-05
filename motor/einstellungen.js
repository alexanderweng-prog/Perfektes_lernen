// Alle Stellschrauben des Motors an einem Ort.
// Jeder Wert mit «Annahme» ist geschätzt und im Pilot anhand der Daten anzupassen.

export const EINSTELLUNGEN = Object.freeze({
  // Wiederholungsplaner (FSRS)
  zielBehalten: 0.9,          // gewünschte Abrufwahrscheinlichkeit bei Fälligkeit (FSRS-Standard)
  maxIntervallTage: 365,      // Annahme: länger als ein Schuljahr bringt im Unterricht nichts

  // Wiederholungsblock
  blockMaxAufgaben: 15,       // Annahme: 15–20 Aufgaben bzw. ca. 10 Minuten
  blockMaxMinuten: 10,        // Annahme
  blockMaxNeueLernziele: 2,   // Annahme: ein neues Lernziel kostet drei Schritte (Beispiel, mit Hilfe, ohne Hilfe)
  zusatzMaxNeueLernziele: 3,  // freiwilliger Zusatzblock: Neues …
  zusatzMaxSimulationen: 3,   // … und Simulationen mit Frage (nur im Zusatzblock, Annahme)

  // Fading und Fehler
  abstandFading: 2,           // mind. so viele andere Aufgaben zwischen den Fading-Schritten
  abstandNachFehler: 3,       // falsch gelöst: gleiches Lernziel kommt frühestens nach 3 anderen Aufgaben wieder

  // Schwierigkeit (Zielgenauigkeit ca. 80 %)
  zielGenauigkeit: 0.8,       // Annahme
  bandOben: 0.9,              // darüber: Schwierigkeit steigt
  bandUnten: 0.65,            // deutlich darunter: Schwierigkeit sinkt
  fensterNiveau: 8,           // so viele letzte Antworten zählen
  schrittNiveau: 0.5,
  startNiveau: 2,

  // Sicherheitsabfrage
  anteilSicherheitsfrage: 0.3, // Annahme: bei ca. jeder dritten Abrufaufgabe

  // Pausenhinweis (Vergleich mit dem eigenen Schnitt der Sitzung)
  pauseFenster: 5,            // Vorschlag: Fehlerquote der letzten 5 Aufgaben …
  pauseMinAufgaben: 8,        // … frühestens nach 8 Aufgaben
  pauseMinQuote: 0.6,         // … mindestens 3 von 5 falsch …
  pauseUeberSchnitt: 0.3,     // … und mindestens 30 Prozentpunkte über dem bisherigen Schnitt
  // Nach dem Hinweis zählen Fehler schwächer: «falsch» wird für FSRS als «schwer» gewertet (Annahme)

  // Kontrollfragen für die Pilot-Messung: Ein kleiner Teil der neu gelernten Lernziele wird zusätzlich
  // nach festem Abstand abgefragt (unabhängig von FSRS). Zählt nicht für Planer und Niveau.
  kontrolle: {
    anteil: 0.1,                // Annahme: jedes zehnte neue Lernziel; 0 = aus
    tage: [14, 28],             // Abstand ab dem ersten Abruf ohne Hilfe
    fensterTage: 7,             // so lange nach dem Stichtag gilt die Frage noch, danach verfällt sie
    maxProBlock: 2              // höchstens so viele Kontrollfragen pro Wiederholungsblock
  },

  // Lernstand-Anzeige
  sitztAbStabilitaetTage: 7,  // Annahme: «sitzt», wenn die Erinnerung mind. eine Woche hält

  // Lernpfad (Stationen = Kompetenzen eines Pakets)
  lernpfad: {
    sitztAnteil: 0.8,           // eine Station sitzt, wenn mind. 80 % ihrer Lernziele sitzen
    nacheinander: true          // Stationen schalten sich nacheinander frei (die Lehrperson kann das pro Klasse ändern)
  },

  // Hinweisleiter nach einem Fehler: so viele Versuche pro Aufgabentyp (fehlt = 1, danach Lösung).
  // Zahl: 1. Versuch → Denkanstoss → 2. Versuch → Hilfe → 3. Versuch → Lösung (Annahme). Für FSRS zählt nur der erste.
  maxVersuche: { zahl: 3, fehler: 2, daten: 2, vergleich: 2, versuch: 2 }, // höhere Stufen: ein zweiter Versuch nach der Rückmeldung pro Fehler (Annahme)

  // Höhere Taxonomiestufen (Bloom 4–6). Eine Aufgabe ab Stufe 4 ist «Vertiefung»: kommt erst, wenn das Lernziel
  // als gelernt gilt, zählt nicht für FSRS und Niveau und erscheint nie im Beispiel oder im Fading.
  hoehereStufen: {
    abStabilitaetTage: 7,       // gelernt = FSRS-Stabilität mind. so viele Tage (gleich wie «sitzt», Annahme)
    maxProBlock: 1,             // im Wiederholungsblock höchstens so viele (ohne Simulation)
    zusatzMax: 2                // im Zusatzblock höchstens so viele (auch mit Simulation, z. B. Vorhersage)
  },

  // Belohnungen
  xp: { faellig: 10, kontrolle: 10, vertiefung: 12, neu: 8, mitHilfe: 4, nochmals: 3, simulation: 5, nachHinweis: 2, blockFertig: 20 },
  bonusWahrscheinlichkeit: 0.25, // variable Belohnung nach einer Sitzung
  // Schalter für Belohnungen (Pilot): aus = für das Kind nirgends sichtbar
  schalter: {
    serie: true,                // Serie mit Schonfrist
    klassenwertung: false,      // Klassenduell (Rangfolge der Klassen der Schule)
    bonus: true                 // zufällige Bonus-Trophäe nach der Sitzung
  }
});

// Kennung der Einstellungen fürs Protokoll: ändert sich automatisch, sobald ein Wert oben geändert wird
export const EINSTELLUNGEN_VERSION = (() => {
  let h = 0;
  for (const c of JSON.stringify(EINSTELLUNGEN)) h = (Math.imul(h, 31) + c.charCodeAt(0)) >>> 0;
  return 'e' + h.toString(36);
})();
