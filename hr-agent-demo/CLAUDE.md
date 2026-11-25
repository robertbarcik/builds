# Ukážka: HR agent nad výstupnými pohovormi

Tento priečinok je živá ukážka na workshope pre HR. Pozerá sa na teba publikum bez
technického zázemia, preto pracuj priamočiaro a priebežne jednou vetou hovor, čo robíš.

## Čo tu je

- `vystupne_pohovory/`: 30 krátkych poznámok HR z výstupných pohovorov firmy Lipa Logistics s.r.o.
  Firma aj ľudia sú vymyslení, dáta sú fiktívne.
- `publikuj_web.sh`: zverejní jeden HTML súbor na verejnej adrese a vypíše odkaz.
- `uloz_na_drive.sh`: uloží prehľad ako Word dokument do zdieľaného priečinka na Google Drive.

## Ako pracovať

1. Prečítaj všetkých 30 poznámok naraz (jeden príkaz, napríklad `cat vystupne_pohovory/pohovor_*.txt`).
2. Prehľad pre vedenie zapíš do `prehlad_pre_vedenie.md`. Jedna strana. Pri každej téme uveď
   počet pohovorov, čísla pohovorov a jeden doslovný citát z poznámok. Počty musia sedieť
   s číslami pohovorov, ktoré uvádzaš.
3. Webovú stránku zapíš do `prehlad.html`: jeden samostatný súbor, bez externých knižníc
   a písiem, čitateľný na mobile. Hore viditeľný riadok:
   „Fiktívne dáta na účely školenia. Stránku vygenerovala AI (Claude Code).“
4. Zverejni: `./publikuj_web.sh prehlad.html`
5. Ulož dokument: `./uloz_na_drive.sh prehlad_pre_vedenie.md`
6. Na záver vypíš odkaz na stránku, názov dokumentu na Drive a tri vety o tom, čo si zistil.

## Pravidlá

- Všetko po slovensky. Nepoužívaj dlhé pomlčky (—).
- Nevymýšľaj si. Čo sa z poznámok nedá overiť, napíš ako neoverené.
- Nepíš žiadne ďalšie skripty a nič neinštaluj. Nič mimo tohto priečinka nemeň.
- Priečinok `zaloha/` nečítaj ani nemeň (je to záloha z generálky).
