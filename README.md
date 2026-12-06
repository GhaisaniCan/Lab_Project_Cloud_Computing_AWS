# Equipment Loans API (AWS Track A: EC2 + RDS MySQL)

REST API for tracking loaned equipment: Flask on EC2, data in RDS MySQL. Built in the AWS Academy Cloud Foundations Sandbox (us-east-1).

- Design brief: [docs/design-brief.md](docs/design-brief.md)
- Architecture detail: [docs/architecture.md](docs/architecture.md)
- Testing evidence (final): [evidence/Assignment_14/](evidence/Assignment_14/); Week 12 setup evidence: [evidence/Assignment_12/](evidence/Assignment_12/)
- Demo video: https://youtu.be/_5qCCOfh3UY

## As-built architecture

![Architecture](docs/architecture.png)

Client → HTTP :80 → EC2 (Flask + gunicorn) → MySQL :3306 → RDS (private). The database accepts connections only from the app's security group.

## AWS services used
| Service | Role |
|---|---|
| EC2 (t3.micro, Amazon Linux 2023) | Runs the Flask app under gunicorn as a systemd service (auto-restarts on crash) |
| RDS MySQL 8 (db.t3.micro, single-AZ, private) | Persistent storage |
| VPC (default) + Security Groups | `loans-ec2-sg` (80 public, no SSH); `loans-rds-sg` (3306 from EC2 SG only) |
| IAM (`LabInstanceProfile` / `LabRole`) | Instance profile for SSM access (sandbox forbids creating roles) |
| Systems Manager | Used by the failure test to run a command on the instance |
| CloudShell | Used to run the provisioning scripts |

### Design trade-offs
EC2 for compute and RDS MySQL for the database are fixed by Track A, so the trade-offs below are the choices made within that setup.

| Choice | Alternative | Why this one | What it costs |
|---|---|---|---|
| t3.micro / db.t3.micro | Larger instance classes | Enough for a small CRUD API; lowest cost | Burstable CPU; would need resizing under real load |
| Single EC2 + single-AZ RDS | ALB + Auto Scaling group, Multi-AZ RDS | Simple and cheap; one place to look when debugging | No high availability: one instance or AZ failure takes the API down |
| systemd + gunicorn on the instance | Docker container on EC2 | Fewer moving parts; systemd restarts the app automatically | Less portable; no image-based deploys or rollbacks |
| User-data install at boot | Custom AMI | No image to build or maintain; the script is the documentation | Slower boot; depends on package mirrors being reachable |
| SSM Session Manager | SSH on port 22 | No open admin port and no key files; access controlled by IAM | Depends on the SSM agent and instance role |
| SG-to-SG rule for 3306 | CIDR range | Database access follows the app's security group, not IP addresses | Only works for sources inside the VPC |
| DB password in systemd environment | Secrets Manager | Works in the sandbox with no extra service | Password is readable on the instance; no rotation |

## API endpoints
| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | EC2 → RDS connectivity check |
| POST | `/equipment` | create |
| GET | `/equipment` | list |
| GET | `/equipment/{id}` | read one |
| PUT | `/equipment/{id}` | update (status, borrower, due_date, ...) |
| DELETE | `/equipment/{id}` | delete |

## Repo layout
```
app/app.py                Flask app (CRUD + /health)
app/requirements.txt      Dependencies
scripts/provision.sh      Security groups, RDS, EC2 (user-data installs the app)
scripts/test-api.sh       Connectivity + CRUD smoke test
scripts/test-resilience.sh  Persistence, security, failure/recovery tests
scripts/teardown.sh       Delete everything
docs/                     Design brief + architecture
evidence/Assignment_12/   Week 12 setup evidence
evidence/Assignment_14/   Final evidence: screenshots and test outputs
```

## Deployment
Run from AWS CloudShell (or the Lab IDE terminal) in `us-east-1`:

1. `git clone <this repo> && cd <repo>`
2. `DB_PASSWORD='<password>' bash scripts/provision.sh`
   - Creates two security groups (the DB accepts port 3306 only from the app's group).
   - Creates a private RDS MySQL instance (about 10 minutes).
   - Launches an EC2 instance whose user-data installs the app as a systemd service.
   - Saves the API URL to `.deploy-state` (git-ignored).
3. Wait ~2 minutes, then open `http://<EC2 public IP>/health`.

## Testing
```bash
bash scripts/test-api.sh | tee evidence/Assignment_14/05-test-output.txt            # CRUD + connectivity
bash scripts/test-resilience.sh all | tee evidence/Assignment_14/07-resilience-output.txt
```
| Test | What it proves |
|---|---|
| Persistence | A record created before an EC2 reboot is still returned afterwards (data lives in RDS, not on the instance). |
| Security | RDS is not public; its SG allows 3306 only from the EC2 SG; direct MySQL access from outside is blocked; SQL-injection payload is stored as plain text; malformed/invalid input returns 404/400. |
| Failure/recovery 1 | Killing the app process: systemd restarts it and `/health` returns 200 without manual action. |
| Failure/recovery 2 | Rebooting RDS: API returns 500 while it is down, then recovers by itself once the DB is available. |

## Cleanup
```bash
bash scripts/teardown.sh
```
Terminates the EC2 instance, deletes the RDS instance (no final snapshot) and both security groups. Confirm in the EC2 and RDS consoles that nothing remains running. The sandbox also deletes everything when the session timer reaches 0:00.
