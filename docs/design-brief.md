# Design Brief: Equipment Loans API

**Course:** AWS Cloud Computing, Individual Project, Week 12
**Track:** A (Cloud VM: EC2 + RDS MySQL)

## 1. Use case
Campus labs and student organizations lend out equipment (cameras, projectors, microcontroller kits). Records are usually kept in spreadsheets, so it is hard to see what is available, who has an item, and when it is due. This project provides a small REST API backed by a relational database to track equipment and its loan status.

## 2. Data entity: `equipment`
| Column | Type | Notes |
|---|---|---|
| `id` | INT, PK, auto-increment | |
| `name` | VARCHAR(100) | required |
| `category` | VARCHAR(50) | e.g. camera, laptop |
| `status` | VARCHAR(20) | `available` / `borrowed` / `maintenance` |
| `borrower` | VARCHAR(100) | empty if available |
| `due_date` | DATE | null if available |
| `created_at` | TIMESTAMP | default now |

Database `loans`, table created automatically on app start.

## 3. CRUD endpoints
| Operation | Method & path | Success | Errors |
|---|---|---|---|
| Create | `POST /equipment` | 201 + item | 400 missing name / bad status |
| Read | `GET /equipment`, `GET /equipment/{id}` | 200 | 404 unknown id |
| Update | `PUT /equipment/{id}` | 200 + item | 400 invalid, 404 unknown id |
| Delete | `DELETE /equipment/{id}` | 200 | 404 unknown id |
| (Check) | `GET /health` | 200 + MySQL version | 500 if RDS unreachable |

## 4. Components
- **EC2 t3.micro:** Amazon Linux 2023, Flask app under gunicorn as a systemd service, installed through user-data.
- **RDS MySQL db.t3.micro:** private, single-AZ, 20 GB gp2.
- **Security groups:** EC2 SG (80/22 public); RDS SG (3306 only from EC2 SG).
- **IAM:** `LabInstanceProfile` on EC2.

See `docs/architecture.md` for the diagram and security table.
