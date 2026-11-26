# Equipment Loans API (AWS Track A: EC2 + RDS MySQL)

REST API for tracking borrowable equipment: **Flask on EC2**, data in **RDS MySQL**. Individual project for AWS Cloud Computing (Week 12), built for the AWS Academy Cloud Foundations Sandbox (us-east-1).

- Design brief: [docs/design-brief.md](docs/design-brief.md)
- Architecture diagram: [docs/architecture.md](docs/architecture.md)
- Evidence checklist: [evidence/README.md](evidence/README.md)

## Endpoints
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
app/app.py            Flask app (CRUD + /health)
app/requirements.txt
scripts/provision.sh  Security groups, RDS, EC2 (user-data installs the app)
scripts/test-api.sh   Connectivity + CRUD smoke test
scripts/teardown.sh   Delete everything
docs/                 Design brief + architecture
evidence/             Screenshots and test outputs
```

## Deployment plan
1. Start the lab, open the **Lab IDE** (LabIDEURL under Details → Show). Its terminal has AWS credentials preconfigured.
2. Get the code into the IDE (`git clone <your repo>` or upload the folder).
3. `aws sts get-caller-identity` (screenshot).
4. `DB_PASSWORD='YourPass12345' bash scripts/provision.sh`. This takes about 10 minutes, mostly RDS. It writes `.deploy-state` with the API URL.
5. Wait ~2 min after it finishes, then `bash scripts/test-api.sh | tee evidence/test-output.txt`.
6. Take the console screenshots from the evidence checklist.
7. `bash scripts/teardown.sh` (optional; the sandbox also wipes everything when the timer hits 0:00).

## Sandbox notes
- Only `us-east-1`. Instance types limited to t2/t3 nano to medium; RDS Multi-AZ and enhanced monitoring are unsupported (the script disables both).
- The sandbox **deletes everything at session end**, so re-run `provision.sh` for each session and take your evidence in the same session.
- Troubleshooting: on the instance, `sudo journalctl -u loans -n 50` and `sudo cat /var/log/cloud-init-output.log` (connect via EC2 console → Connect → Session Manager).
