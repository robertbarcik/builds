#!/usr/bin/env bash
# Remove the opencode box from AWS completely: instance and its disk (with everything coded
# on it), Elastic IP, security group, DNS record. Keeps the shared `localdesk` key pair.
# Only touches things tagged or named `code-box`. Safe to re-run.
set -uo pipefail

TAG=code-box
NAME=${NAME:-code.barcik.training}
ZONE=${ZONE:-Z03933173SC9BZRSZEHBP}
DNS_PROFILE=${DNS_PROFILE:-barcik-demos}
ec2() { aws ec2 --profile "${PROFILE:-mim-lab}" --region eu-central-1 "$@"; }

for id in $(ec2 describe-instances --filters "Name=tag:Name,Values=$TAG" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
            --query 'Reservations[].Instances[].InstanceId' --output text); do
    echo "== terminating $id"
    ec2 terminate-instances --instance-ids "$id" >/dev/null
    ec2 wait instance-terminated --instance-ids "$id"
done

for a in $(ec2 describe-addresses --filters "Name=tag:Name,Values=$TAG" --query 'Addresses[].AllocationId' --output text); do
    echo "== releasing $a"
    ec2 release-address --allocation-id "$a"
done

SG=$(ec2 describe-security-groups --filters "Name=group-name,Values=$TAG" --query 'SecurityGroups[0].GroupId' --output text)
if [ -n "$SG" ] && [ "$SG" != "None" ]; then
    echo "== deleting security group $SG"
    for _ in 1 2 3 4 5 6; do
        ec2 delete-security-group --group-id "$SG" >/dev/null 2>&1 && break
        sleep 5
    done
fi

REC=$(aws route53 list-resource-record-sets --profile "$DNS_PROFILE" --hosted-zone-id "$ZONE" \
      --query "ResourceRecordSets[?Name=='$NAME.' && Type=='A'] | [0]" --output json)
if [ -n "$REC" ] && [ "$REC" != "null" ]; then
    echo "== deleting DNS record $NAME"
    aws route53 change-resource-record-sets --profile "$DNS_PROFILE" --hosted-zone-id "$ZONE" \
        --change-batch "$(printf '{"Changes":[{"Action":"DELETE","ResourceRecordSet":%s}]}' "$REC")" \
        --query 'ChangeInfo.Status' --output text
fi

echo "== what is left (should be empty)"
ec2 describe-instances --filters "Name=tag:Name,Values=$TAG" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text
ec2 describe-addresses --filters "Name=tag:Name,Values=$TAG" --query 'Addresses[].PublicIp' --output text
ec2 describe-security-groups --filters "Name=group-name,Values=$TAG" --query 'SecurityGroups[].GroupId' --output text
