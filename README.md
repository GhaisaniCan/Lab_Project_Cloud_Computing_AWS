# Equipment Loans API (AWS Track A: EC2 + RDS MySQL)

REST API for tracking loaned equipment: Flask on EC2, data in RDS MySQL. Built in the AWS Academy Cloud Foundations Sandbox.

- Design brief: [docs/design-brief.md](docs/design-brief.md)
- Architecture diagram: [docs/architecture.md](docs/architecture.md)
- AWS evidence (screenshots and test output): [evidence/](evidence/)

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
scripts/provision.sh  Security groups, RDS, EC2 
scripts/test-api.sh   Connectivity + CRUD smoke test
scripts/teardown.sh   Delete everything
docs/                 Design brief + architecture
evidence/             Screenshots and test outputs
```

## Deployment
Run from AWS CloudShell in `us-east-1`:

1. Clone this repo.
2. `DB_PASSWORD='<password>' bash scripts/provision.sh`
   - Creates two security groups (the DB accepts port 3306 only from the app's group).
   - Creates a private RDS MySQL instance (about 10 minutes).
   - Launches an EC2 instance whose user-data installs the app as a systemd service.
   - Saves the API URL to `.deploy-state`.
3. `bash scripts/test-api.sh` checks `/health` (EC2 → RDS) and runs every CRUD endpoint.
4. `bash scripts/teardown.sh` removes all resources.

