#!/bin/bash
# Publikuje JEDEN samostatný HTML súbor na verejnú adresu.
# Použitie: ./publikuj_web.sh prehlad.html
# Nahrá presne jeden objekt (hr-prehlad.html) a zneplatní cache len pre túto cestu.
# Ničoho iného na webe sa nedotkne.
set -euo pipefail
# Desktop aplikácia Claude nemusí zdediť PATH z terminálu (aws je v Homebrew).
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

SUBOR="${1:?Použitie: ./publikuj_web.sh <subor.html>}"
BUCKET="barcik-training-demos"
KLUC="hr-prehlad.html"
DISTRIBUCIA="E322CGNL1PIL76"
PROFIL="barcik-demos"
REGION="eu-central-1"
URL="https://demos.barcik.training/${KLUC}"

if [ ! -f "$SUBOR" ]; then
  echo "CHYBA: súbor $SUBOR neexistuje." >&2
  exit 1
fi
case "$SUBOR" in
  *.html) ;;
  *) echo "CHYBA: očakávam súbor .html" >&2; exit 1 ;;
esac

aws s3 cp "$SUBOR" "s3://${BUCKET}/${KLUC}" \
  --content-type "text/html; charset=utf-8" \
  --cache-control "no-cache" \
  --profile "$PROFIL" --region "$REGION" --only-show-errors

aws cloudfront create-invalidation --distribution-id "$DISTRIBUCIA" \
  --paths "/${KLUC}" --profile "$PROFIL" \
  --query "Invalidation.Status" --output text >/dev/null

echo "Hotovo. Stránka je zverejnená:"
echo "$URL"
