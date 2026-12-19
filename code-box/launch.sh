#!/usr/bin/env bash
# From nothing to https://code.barcik.training: opencode in the browser on a t3.small.
# The box installs itself at first boot (EC2 user-data), so no SSH, key pair or open port 22
# is involved. If the box exists but is stopped, this starts it again. Counterpart: teardown.sh.
#
# Needs: AWS profiles mim-lab (EC2) and barcik-demos (Route 53), and OPENROUTER_API_KEY in
# .env here. The login password is generated into the same .env on the first launch.
set -euo pipefail

TAG=code-box
NAME=${NAME:-code.barcik.training}
ZONE=${ZONE:-Z03933173SC9BZRSZEHBP}
DNS_PROFILE=${DNS_PROFILE:-barcik-demos}
DIR=$(cd "$(dirname "$0")" && pwd)
ec2() { aws ec2 --profile "${PROFILE:-mim-lab}" --region eu-central-1 "$@"; }

grep -q '^OPENROUTER_API_KEY=.' "$DIR/.env" || { echo "OPENROUTER_API_KEY missing in $DIR/.env"; exit 1; }
grep -q '^OPENCODE_PASSWORD=.' "$DIR/.env" || echo "OPENCODE_PASSWORD=$(openssl rand -hex 12)" >> "$DIR/.env"
chmod 600 "$DIR/.env"

echo "== security group (80/443 only)"
SG=$(ec2 describe-security-groups --filters "Name=group-name,Values=$TAG" --query 'SecurityGroups[0].GroupId' --output text)
if [ "$SG" = "None" ]; then
    VPC=$(ec2 describe-vpcs --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text)
    SG=$(ec2 create-security-group --group-name "$TAG" --description "opencode demo box" --vpc-id "$VPC" --query GroupId --output text)
    ec2 authorize-security-group-ingress --group-id "$SG" --ip-permissions \
        'IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0}]' \
        'IpProtocol=tcp,FromPort=443,ToPort=443,IpRanges=[{CidrIp=0.0.0.0/0}]' >/dev/null
fi

ID=$(ec2 describe-instances --filters "Name=tag:Name,Values=$TAG" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
     --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -z "$ID" ]; then
    echo "== new instance (Ubuntu 24.04, t3.small, 20 GB)"
    UD=$(mktemp)
    trap 'rm -f "$UD"' EXIT
    {
        echo '#!/bin/bash'
        echo 'set -e; umask 077; mkdir -p /opt/code-box'
        echo "echo '$(COPYFILE_DISABLE=1 tar -C "$DIR" -czf - setup.sh opencode.json opencode.service Caddyfile | base64 | tr -d '\n')' | base64 -d | tar -xzf - -C /opt/code-box"
        echo "echo '$(grep -E '^(OPENROUTER_API_KEY|OPENCODE_PASSWORD)=' "$DIR/.env" | base64 | tr -d '\n')' | base64 -d > /etc/code-box.env"
        echo 'umask 022'
        echo "HOST='$NAME' bash /opt/code-box/setup.sh"
    } > "$UD"
    AMI=$(ec2 describe-images --owners 099720109477 \
          --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*" \
          --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
    ID=$(ec2 run-instances --image-id "$AMI" --instance-type t3.small --user-data "file://$UD" \
         --security-group-ids "$SG" --metadata-options HttpTokens=required \
         --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=20,VolumeType=gp3,DeleteOnTermination=true}' \
         --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$TAG}]" \
         --query 'Instances[0].InstanceId' --output text)
else
    echo "== box exists, making sure it runs"
    ec2 start-instances --instance-ids "$ID" >/dev/null
fi
ec2 wait instance-running --instance-ids "$ID"

ALLOC=$(ec2 describe-addresses --filters "Name=tag:Name,Values=$TAG" --query 'Addresses[0].AllocationId' --output text)
if [ "$ALLOC" = "None" ]; then
    ALLOC=$(ec2 allocate-address --domain vpc --query AllocationId --output text \
            --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=$TAG}]")
fi
ec2 associate-address --instance-id "$ID" --allocation-id "$ALLOC" >/dev/null
IP=$(ec2 describe-addresses --allocation-ids "$ALLOC" --query 'Addresses[0].PublicIp' --output text)
echo "   $ID  $IP"

echo "== DNS $NAME"
aws route53 change-resource-record-sets --profile "$DNS_PROFILE" --hosted-zone-id "$ZONE" --change-batch \
    "{\"Changes\":[{\"Action\":\"UPSERT\",\"ResourceRecordSet\":{\"Name\":\"$NAME\",\"Type\":\"A\",\"TTL\":60,\"ResourceRecords\":[{\"Value\":\"$IP\"}]}}]}" \
    --query 'ChangeInfo.Status' --output text

echo "== waiting for the box to install itself and get its certificate"
CODE=000
for _ in $(seq 1 60); do
    CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 "https://$NAME/" || true)
    [ "$CODE" = "200" ] && break
    sleep 5
done
echo
echo "   https://$NAME  (HTTP $CODE)"
echo "   'Use password' -> OPENCODE_PASSWORD in $DIR/.env"
[ "$CODE" = "200" ] || { echo "   not up: aws ec2 get-console-output --latest --instance-id $ID --profile mim-lab"; exit 1; }
