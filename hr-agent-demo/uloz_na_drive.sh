#!/bin/bash
# Uloží prehľad ako Word dokument do zdieľaného priečinka na Google Drive.
# Použitie: ./uloz_na_drive.sh prehlad_pre_vedenie.md   (alebo hotový .docx)
# Markdown sa prevedie na .docx (pandoc). Zapisuje len do podpriečinka ukazka_claude_code.
set -euo pipefail
# Desktop aplikácia Claude nemusí zdediť PATH z terminálu (rclone a pandoc sú v Homebrew).
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

SUBOR="${1:?Použitie: ./uloz_na_drive.sh <subor.md|subor.docx>}"
CIEL="pouzitia:8_HR_asociacia_CZ/AI pre HR - webinár (shared)/ukazka_claude_code"

if [ ! -f "$SUBOR" ]; then
  echo "CHYBA: súbor $SUBOR neexistuje." >&2
  exit 1
fi

ZAKLAD="$(basename "$SUBOR")"
MENO="${ZAKLAD%.*}"
case "$SUBOR" in
  *.md)
    DOCX="$(dirname "$SUBOR")/${MENO}.docx"
    pandoc "$SUBOR" -f markdown -t docx -o "$DOCX"
    ;;
  *.docx)
    DOCX="$SUBOR"
    ;;
  *)
    echo "CHYBA: očakávam súbor .md alebo .docx" >&2
    exit 1
    ;;
esac

rclone copyto "$DOCX" "${CIEL}/${MENO}.docx"

echo "Hotovo. Obsah priečinka na Google Drive (ukazka_claude_code):"
rclone lsf --format "tsp" "$CIEL"
