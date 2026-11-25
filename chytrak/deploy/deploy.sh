#!/usr/bin/env bash
# Deploy (or update) Chytrák: one Lambda + a public function URL. Idempotent.
# Usage: bash deploy/deploy.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$HERE/.env"
BUILD="$HERE/build"
PROFILE="${AWS_PROFILE_NAME:-mim-lab}"
REGION="eu-central-1"
FN="mim-chytrak"
ROLE_NAME="mim-lambda-exec"
PY="/usr/bin/python3"

[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE (copy .env.example)"; exit 1; }
set -a; . "$ENV_FILE"; set +a
: "${OPENROUTER_API_KEY:?set in .env}"
: "${ACCESS_CODE:?set in .env}"
BUDGET_USD="${BUDGET_USD:-8}"

# The spend guard counts from the key's usage at FIRST deploy; keep that number in .env.
if [ -z "${USAGE_BASELINE:-}" ]; then
  USAGE_BASELINE="$(curl -fsS https://openrouter.ai/api/v1/key -H "Authorization: Bearer $OPENROUTER_API_KEY" \
    | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["data"]["usage"])')"
  printf '\nUSAGE_BASELINE=%s\n' "$USAGE_BASELINE" >> "$ENV_FILE"
  echo "Recorded USAGE_BASELINE=$USAGE_BASELINE"
fi

mkdir -p "$BUILD"
ZIP="$BUILD/chytrak.zip"
[ ! -f "$ZIP" ] || rm "$ZIP"
zip -j -q "$ZIP" "$HERE/lambda/index.mjs" "$HERE/web/index.html"

ENV_JSON="$BUILD/env.json"
OPENROUTER_API_KEY="$OPENROUTER_API_KEY" ACCESS_CODE="$ACCESS_CODE" BUDGET_USD="$BUDGET_USD" USAGE_BASELINE="$USAGE_BASELINE" \
  "$PY" -c 'import json,os; print(json.dumps({"Variables": {k: os.environ[k] for k in ("OPENROUTER_API_KEY","ACCESS_CODE","BUDGET_USD","USAGE_BASELINE")}}))' > "$ENV_JSON"
trap '[ ! -f "$ENV_JSON" ] || rm "$ENV_JSON"' EXIT

aws_() { aws --profile "$PROFILE" --region "$REGION" "$@"; }
ROLE_ARN="$(aws --profile "$PROFILE" iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)"

if aws_ lambda get-function --function-name "$FN" >/dev/null 2>&1; then
  aws_ lambda update-function-code --function-name "$FN" --zip-file "fileb://$ZIP" >/dev/null
  aws_ lambda wait function-updated --function-name "$FN"
  aws_ lambda update-function-configuration --function-name "$FN" --environment "file://$ENV_JSON" \
    --timeout 180 --memory-size 256 >/dev/null
  aws_ lambda wait function-updated --function-name "$FN"
  echo "Updated $FN"
else
  aws_ lambda create-function --function-name "$FN" --runtime nodejs22.x --architectures arm64 \
    --handler index.handler --role "$ROLE_ARN" --zip-file "fileb://$ZIP" \
    --timeout 180 --memory-size 256 --environment "file://$ENV_JSON" \
    --tags project=chytrak >/dev/null
  aws_ lambda wait function-active --function-name "$FN"
  echo "Created $FN"
fi

if ! aws_ lambda get-function-url-config --function-name "$FN" >/dev/null 2>&1; then
  aws_ lambda create-function-url-config --function-name "$FN" --auth-type NONE --invoke-mode RESPONSE_STREAM >/dev/null
  aws_ lambda add-permission --function-name "$FN" --statement-id public-url \
    --action lambda:InvokeFunctionUrl --principal '*' --function-url-auth-type NONE >/dev/null
  # Function URLs created since late 2025 also need plain InvokeFunction for the URL.
  aws_ lambda add-permission --function-name "$FN" --statement-id public-url-invoke \
    --action lambda:InvokeFunction --principal '*' --invoked-via-function-url >/dev/null 2>&1 || true
fi

# At most 5 parallel chats: a cap on runaway use, on top of the access code and the budget.
aws_ lambda put-function-concurrency --function-name "$FN" --reserved-concurrent-executions 5 >/dev/null

URL="$(aws_ lambda get-function-url-config --function-name "$FN" --query FunctionUrl --output text)"
echo "Chytrák: $URL"
echo "Access code: $ACCESS_CODE   Budget: \$$BUDGET_USD above baseline $USAGE_BASELINE"
