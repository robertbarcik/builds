#!/usr/bin/env bash
# Remove everything deploy.sh created: the function URL, the Lambda and its log group.
# Usage: bash deploy/teardown.sh
set -euo pipefail

PROFILE="${AWS_PROFILE_NAME:-mim-lab}"
REGION="eu-central-1"
FN="mim-chytrak"
aws_() { aws --profile "$PROFILE" --region "$REGION" "$@"; }

aws_ lambda delete-function-url-config --function-name "$FN" 2>/dev/null || echo "no function URL"
aws_ lambda delete-function --function-name "$FN" 2>/dev/null || echo "no function"
aws_ logs delete-log-group --log-group-name "/aws/lambda/$FN" 2>/dev/null || echo "no log group"
echo "Chytrák is gone. The shared role mim-lambda-exec stays."
