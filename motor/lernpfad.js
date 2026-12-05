// Lernpfad: Die Stationen eines Pakets (= Kompetenzen) als Strecke, mit Stufe und Freischaltung.
// - Stufe pro Station: «neu» (noch nicht gefragt), «wackelt», «sitzt» (mind. E.lernpfad.sitztAnteil der Lernziele sitzen).
// - Freischalten (fest): Pflichtstationen nacheinander; die nächste öffnet, sobald alle Lernziele der vorherigen eingeführt sind.
//   Zusatzstationen (Feld «zusatz» an der Kompetenz) öffnen, wenn alle Pflichtstationen sitzen.
//   Die Lehrperson kann pro Klasse alles öffnen (frei) oder einzelne Stationen zusätzlich öffnen (offen).
// - Eine angefangene Station bleibt immer offen.

import { EINSTELLUNGEN as E } from './einstellungen.js';
import { status, istFaellig } from './schuelermodell.js';
import { freigegebeneLernziele } from './sitzung.js';

export function stationsStufe(lernziele, modell, jetzt) {
  const s = lernziele.map(l => status(modell, l.id, jetzt));
  if (!s.length || s.every(x => x === 'neu')) return 'neu';
  return s.filter(x => x === 'sitzt').length >= E.lernpfad.sitztAnteil * s.length ? 'sitzt' : 'wackelt';
}

export function lernpfad(paket, modell, { jetzt = new Date(), freigabe = null, frei = !E.lernpfad.nacheinander, offen = [] } = {}) {
  const lz = freigegebeneLernziele(paket, freigabe);
  const stationen = paket.kompetenzen.map(k => {
    const lernziele = lz.filter(l => l.kompetenz === k.id);
    const zaehlung = { neu: 0, wackelt: 0, sitzt: 0 };
    lernziele.forEach(l => zaehlung[status(modell, l.id, jetzt)]++);
    return { id: k.id, titel: k.titel, zusatz: !!k.zusatz, lernziele, zaehlung,
      stufe: stationsStufe(lernziele, modell, jetzt), faellig: lernziele.filter(l => istFaellig(modell, l.id, jetzt)).length };
  }).filter(s => s.lernziele.length);
  const angefangen = s => s.zaehlung.neu < s.lernziele.length;
  let vorherFertig = true;
  for (const s of stationen.filter(s => !s.zusatz)) {
    s.offen = frei || vorherFertig || offen.includes(s.id) || angefangen(s);
    vorherFertig = s.offen && s.zaehlung.neu === 0;
  }
  const pflichtSitzt = stationen.filter(s => !s.zusatz).every(s => s.stufe === 'sitzt');
  for (const s of stationen.filter(s => s.zusatz)) s.offen = frei || pflichtSitzt || offen.includes(s.id) || angefangen(s);
  return stationen;
}

// Stufe pro Station für den Server (nur angefangene Stationen; «neu» ergibt sich aus dem Fehlen)
export function stationsStatus(paket, modell, jetzt = new Date()) {
  const st = {};
  for (const s of lernpfad(paket, modell, { jetzt, frei: true })) if (s.stufe !== 'neu') st[s.id] = s.stufe;
  return st;
}
