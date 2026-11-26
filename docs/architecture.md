# Architecture Diagram: Equipment Loans API (Track A, EC2 + RDS MySQL)

```mermaid
flowchart LR
    U["Client"] -->|"HTTP :80"| EC2

    subgraph VPC["AWS us-east-1 / Default VPC"]
        EC2["EC2 t3.micro<br/>Flask app<br/>IAM: LabRole"]
        RDS[("RDS MySQL<br/>private")]
        EC2 -->|"MySQL :3306"| RDS
    end
```

## Request / data flow
1. Client sends HTTP request to the EC2 public IP on port 80.
2. gunicorn hands it to the Flask app, which validates input.
3. Flask opens a MySQL connection to the RDS endpoint (private DNS) and runs a parameterized SQL query.
4. Result is returned as JSON. `GET /health` runs `SELECT VERSION()` and is the EC2→RDS connectivity test.

## IAM / security
| Item | Setting |
|---|---|
| EC2 security group | Inbound 80 and 22 from anywhere (lab demo; restrict 22 to your IP in production). |
| RDS security group | Inbound 3306 **only from the EC2 security group**. |
| RDS exposure | `--no-publicly-accessible`, single-AZ (Multi-AZ not allowed in sandbox). |
| IAM | `LabInstanceProfile` (LabRole) attached to EC2; sandbox forbids creating roles. |
| Secrets | DB password passed via systemd environment (lab only). Production: Secrets Manager / SSM Parameter Store. |
| Transport | HTTP only in this demo; production would put an ALB with HTTPS in front. |
| SQL safety | Parameterized queries; update columns come from a fixed whitelist. |

> For submission, screenshot the rendered diagram (GitHub renders Mermaid) or redraw it in draw.io with AWS icons.
