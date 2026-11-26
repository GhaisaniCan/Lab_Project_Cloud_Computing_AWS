# AWS Evidence Checklist

Take these in the same sandbox session as the deployment (resources are wiped at session end).

- [ ] `01-sts-identity.png`: `aws sts get-caller-identity` output
- [ ] `02-security-groups.png`: both SGs; RDS SG inbound 3306 sourced from the EC2 SG
- [ ] `03-rds-instance.png`: RDS console, `loans-db` Available, Publicly accessible = No
- [ ] `04-ec2-instance.png`: EC2 console, `loans-app` running, public IP, IAM profile
- [ ] `05-test-output.txt`: output of `scripts/test-api.sh` (health + all CRUD)
- [ ] `06-browser-health.png`: browser showing `http://<ec2-ip>/health` (MySQL version)
