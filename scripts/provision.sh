#!/usr/bin/env bash
# Provisions Track A in the AWS Academy sandbox (us-east-1):
#   default VPC -> 2 security groups -> RDS MySQL (private) -> EC2 running the Flask app.
# Run from the Lab IDE terminal or CloudShell (credentials are preconfigured there).
# Usage: DB_PASSWORD='ChangeMe12345' bash scripts/provision.sh
set -euo pipefail
export AWS_DEFAULT_REGION=us-east-1
: "${DB_PASSWORD:?set DB_PASSWORD (8+ chars, no / @ \" or spaces)}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DB_ID=loans-db; DB_USER=admin; DB_NAME=loans

VPC=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
echo "Default VPC: $VPC"

# --- Security groups -------------------------------------------------------
EC2_SG=$(aws ec2 create-security-group --group-name loans-ec2-sg --description "Loans app" --vpc-id "$VPC" --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id "$EC2_SG" --protocol tcp --port 80 --cidr 0.0.0.0/0 >/dev/null
aws ec2 authorize-security-group-ingress --group-id "$EC2_SG" --protocol tcp --port 22 --cidr 0.0.0.0/0 >/dev/null

RDS_SG=$(aws ec2 create-security-group --group-name loans-rds-sg --description "Loans MySQL" --vpc-id "$VPC" --query GroupId --output text)
# Only the app's security group may reach MySQL.
aws ec2 authorize-security-group-ingress --group-id "$RDS_SG" --protocol tcp --port 3306 --source-group "$EC2_SG" >/dev/null

# --- RDS MySQL (private, single-AZ, free-tier-sized) ---------------------------
aws rds create-db-instance --db-instance-identifier "$DB_ID" \
  --engine mysql --db-instance-class db.t3.micro --allocated-storage 20 --storage-type gp2 \
  --master-username "$DB_USER" --master-user-password "$DB_PASSWORD" --db-name "$DB_NAME" \
  --vpc-security-group-ids "$RDS_SG" --no-publicly-accessible --no-multi-az \
  --monitoring-interval 0 --backup-retention-period 0 >/dev/null
echo "Waiting for RDS (about 5-10 min)..."
aws rds wait db-instance-available --db-instance-identifier "$DB_ID"
DB_HOST=$(aws rds describe-db-instances --db-instance-identifier "$DB_ID" --query 'DBInstances[0].Endpoint.Address' --output text)
echo "RDS endpoint: $DB_HOST"

# --- EC2 with user-data that installs and starts the app -----------------------
AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
APP_B64=$(base64 -w0 "$ROOT/app/app.py")
REQ_B64=$(base64 -w0 "$ROOT/app/requirements.txt")
USERDATA=$(mktemp)
cat > "$USERDATA" <<EOF
#!/bin/bash
dnf install -y python3-pip
mkdir -p /opt/loans && cd /opt/loans
echo $APP_B64 | base64 -d > app.py
echo $REQ_B64 | base64 -d > requirements.txt
pip3 install -r requirements.txt
cat > /etc/systemd/system/loans.service <<UNIT
[Unit]
Description=Equipment Loans API
After=network-online.target
[Service]
WorkingDirectory=/opt/loans
Environment=DB_HOST=$DB_HOST
Environment=DB_USER=$DB_USER
Environment=DB_PASSWORD=$DB_PASSWORD
Environment=DB_NAME=$DB_NAME
ExecStart=/usr/local/bin/gunicorn -b 0.0.0.0:80 -w 2 app:app
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload && systemctl enable --now loans
EOF

INSTANCE=$(aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro --key-name vockey \
  --security-group-ids "$EC2_SG" --iam-instance-profile Name=LabInstanceProfile \
  --user-data "file://$USERDATA" \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=loans-app}]' \
  --query 'Instances[0].InstanceId' --output text)
aws ec2 wait instance-running --instance-ids "$INSTANCE"
IP=$(aws ec2 describe-instances --instance-ids "$INSTANCE" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
rm -f "$USERDATA"

cat > "$ROOT/.deploy-state" <<EOF
EC2_SG=$EC2_SG
RDS_SG=$RDS_SG
INSTANCE=$INSTANCE
DB_ID=$DB_ID
API_URL=http://$IP
EOF
echo "Done. API URL: http://$IP  (give the instance ~2 min to install, then check /health)"
