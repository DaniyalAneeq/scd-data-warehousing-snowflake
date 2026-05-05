# SCD Data Warehousing with Snowflake

A near-real-time data pipeline that captures customer changes via Apache NiFi, stages them in Amazon S3, and applies **Slowly Changing Dimensions (SCD Type 1 & Type 2)** in Snowflake using **Streams**, **Tasks**, and **Snowpipe**.

---

## Table of Contents

1. [Architecture](#architecture)
2. [Tech Stack](#tech-stack)
3. [Repository Layout](#repository-layout)
4. [Prerequisites](#prerequisites)
5. [Setup & Deployment](#setup--deployment)
6. [Pipeline Walkthrough](#pipeline-walkthrough)
7. [SCD Concepts](#scd-concepts)
8. [Operating the Pipeline](#operating-the-pipeline)
9. [Troubleshooting](#troubleshooting)
10. [Cleanup](#cleanup)

---

## Architecture

![architecture-diagram](architecture.jpg)

### Data flow

```
Faker (Python)  ─►  Local folder on EC2  ─►  Apache NiFi  ─►  Amazon S3
                                                                  │
                                                          (auto-ingest)
                                                                  ▼
                                  customer_raw  ◄──  Snowpipe  ──┘
                                       │
                                  MERGE (Task: tsk_scd_raw, every 1 min)
                                       ▼
                                   customer  ──── Stream: customer_table_changes
                                                          │
                                                  MERGE (Task: tsk_scd_hist, every 1 min)
                                                          ▼
                                                  customer_history (SCD Type 2)
```

---

## Tech Stack

| Layer            | Technology                                |
| ---------------- | ----------------------------------------- |
| Languages        | Python 3, JavaScript (Snowflake SP), SQL  |
| Data generation  | `faker` (Python)                          |
| Orchestration    | Apache NiFi 1.14, Snowflake Tasks         |
| Compute          | Amazon EC2 (Amazon Linux 2, `t2.large`)   |
| Storage          | Amazon S3                                 |
| Data warehouse   | Snowflake (Snowpipe, Streams, Tasks)      |
| Containerization | Docker, Docker Compose                    |
| IaC              | Terraform (AWS provider `~> 6.0`)         |

---

## Repository Layout

```
.
├── README.md
├── faker.ipynb                  # Customer data generator (Python + Faker)
├── convention.txt               # Quick command reference
├── note.txt                     # NiFi image fallback versions
├── .gitignore
│
├── sqls/                        # Snowflake SQL, run in numeric order
│   ├── 01 table_creation.sql    #   tables + stream
│   ├── 02 data_ingestion.sql    #   external stage + Snowpipe
│   ├── 03 scd_type-1.sql        #   MERGE, stored procedure, task
│   └── 04 scd_type-2.sql        #   change-data view, history task
│
├── docker_exp/
│   └── docker-compose.yml       # JupyterLab + Zookeeper + NiFi
│
├── terraform/
│   ├── providers.tf             # AWS provider, region: us-west-2
│   ├── main.tf                  # S3, IAM, SG, key-pair, EC2
│   └── outputs.tf               # IPs, ARNs, SSH command
│
└── notes/
    ├── commands.sh              # EC2 setup + Docker bring-up
    ├── ec2connect.bat           # Windows SSH helper
    ├── portforwarding.bat       # Windows SSH tunnel helper
    ├── presentation.ipynb       # Walkthrough notebook
    └── images/                  # Architecture diagrams
```

---

## Prerequisites

- AWS account with permissions for EC2, S3, IAM, VPC.
- A Snowflake account (any edition supporting Snowpipe + Streams).
- Local tools: **Terraform ≥ 1.5**, **AWS CLI v2**, **SSH client**, **Python 3.9+** (for the Faker notebook).
- Docker / Docker Compose are installed *on the EC2 host* by `notes/commands.sh`; you do not need them locally.

---

## Setup & Deployment

### 1. Provision AWS infrastructure

```powershell
cd terraform
terraform init
terraform plan
terraform apply
```

Outputs include the public DNS, key-pair path, and a ready-to-paste `ssh_connection_command`.

> The Terraform configuration creates the S3 bucket, an EC2 instance (`t2.large`, 16 GB gp3), an IAM role with `AmazonS3FullAccess`, a security group exposing SSH (22) and the tunnelled UI ports (4000–38888), and a fresh RSA key-pair saved as `terraform/ec2-scd-warehousing-us-west-2-tf.pem`.

### 2. Connect to EC2 and bootstrap Docker

Open a session with port-forwarding so you can reach NiFi and JupyterLab from your laptop:

```bash
ssh -i ./terraform/ec2-scd-warehousing-us-west-2-tf.pem \
    ec2-user@<ec2_public_dns> \
    -L 2080:localhost:2080 \
    -L 4888:localhost:4888 \
    -L 8050:localhost:8050
```

Copy the Compose file and bring up the stack (commands also live in `notes/commands.sh`):

```bash
scp -i ./terraform/ec2-scd-warehousing-us-west-2-tf.pem \
    -r docker_exp ec2-user@<ec2_public_dns>:/home/ec2-user/

# On the EC2 host
sudo yum update -y
sudo yum install -y docker libxcrypt-compat
sudo curl -L "https://github.com/docker/compose/releases/download/1.29.1/docker-compose-$(uname -s)-$(uname -m)" \
    -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose
sudo gpasswd -a $USER docker && newgrp docker
sudo systemctl start docker

cd ~/docker_exp
cp .env.example .env        # then edit .env and set NIFI_SENSITIVE_PROPS_KEY
docker-compose up -d
```

UIs are now reachable at:

- **NiFi:** http://localhost:2080/nifi/
- **JupyterLab:** http://localhost:4888/lab

### 3. Generate sample data

In JupyterLab (or locally), run `faker.ipynb` to produce `FakeDataset/customer_<timestamp>.csv`. Place the CSVs in the directory NiFi watches (`/opt/workspace/nifi/data/` inside the container).

### 4. Build the NiFi flow

Create a flow with:

1. **GetFile / ListFile + FetchFile** — read CSVs from the watch directory.
2. **PutS3Object** — upload to the bucket created by Terraform; supply credentials via `AWSCredentialsProviderControllerService`.

### 5. Configure Snowflake

Run the SQL files **in order**:

```sql
-- 1. Warehouse, database, tables, and the change stream
@sqls/01 table_creation.sql

-- 2. External stage + Snowpipe (replace <access-key>, <secret-key>, bucket name)
@sqls/02 data_ingestion.sql

-- 3. SCD Type 1 — stored procedure + scheduled task
@sqls/03 scd_type-1.sql

-- 4. SCD Type 2 — change-data view + history-merging task
@sqls/04 scd_type-2.sql
```

> **Security note:** `02 data_ingestion.sql` uses inline AWS keys for brevity. For production, swap the `credentials=(...)` block for a [Snowflake Storage Integration](https://docs.snowflake.com/en/user-guide/data-load-s3-config-storage-integration) that assumes the EC2 IAM role.

### 6. Wire Snowpipe to S3 events

After `create pipe customer_s3_pipe`, copy the pipe’s notification channel ARN (`select system$pipe_status('customer_s3_pipe')`) and add it as an **S3 event notification** (PUT events) on the bucket so new files auto-load.

---

## Pipeline Walkthrough

| Stage                 | Component                     | What happens                                                                 |
| --------------------- | ----------------------------- | ---------------------------------------------------------------------------- |
| Generation            | `faker.ipynb` on EC2          | Writes timestamped CSVs                                                      |
| Movement              | NiFi `GetFile → PutS3Object`  | Pushes new files to S3                                                       |
| Ingestion             | Snowpipe `customer_s3_pipe`   | Auto-loads CSV → `customer_raw`                                              |
| SCD Type 1            | Task `tsk_scd_raw` (1 min)    | `MERGE customer_raw → customer`, then truncates `customer_raw`               |
| Change capture        | Stream `customer_table_changes` | Tracks INSERT/UPDATE/DELETE on `customer`                                  |
| SCD Type 2            | View `v_customer_change_data` | Materialises insert/update/delete intent for history                         |
| History merge         | Task `tsk_scd_hist` (1 min)   | `MERGE` into `customer_history`, closing old rows and inserting new versions |

---

## SCD Concepts

| Type   | Behaviour                                                               | Implemented? |
| ------ | ----------------------------------------------------------------------- | ------------ |
| Type 0 | Passive — values never change                                           | —            |
| Type 1 | Overwrite; no history retained                                          | ✔ `customer` |
| Type 2 | Full history via `start_time`, `end_time`, `is_current`                 | ✔ `customer_history` |
| Type 3 | Limited history — current + previous value columns on the same row     | —            |

`customer_history` exposes the active row via `is_current = TRUE`; closed rows carry the timestamp at which they were superseded or deleted.

---

## Operating the Pipeline

```sql
-- See scheduled tasks and their next run
select timestampdiff(second, current_timestamp, scheduled_time) as next_run_secs,
       scheduled_time, name, state
from   table(information_schema.task_history())
where  state = 'SCHEDULED'
order  by completed_time desc;

-- Pause / resume
alter task tsk_scd_raw  suspend;   alter task tsk_scd_raw  resume;
alter task tsk_scd_hist suspend;   alter task tsk_scd_hist resume;

-- Inspect change feed
select * from customer_table_changes;

-- Pipe health
select system$pipe_status('customer_s3_pipe');
```

---

## Troubleshooting

| Symptom                                  | Likely cause / fix                                                                                       |
| ---------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| NiFi container restarts in a loop        | NiFi 1.14 image incompatible with host glibc. Try `apache/nifi:1.12.0` or `pavansrivathsa/nifi` (see `note.txt`). |
| `NIFI_SENSITIVE_PROPS_KEY` error         | Already set in `docker-compose.yml`; ensure the variable survives `docker-compose down/up`.              |
| Snowpipe shows files but `customer_raw` is empty | Verify the CSV header matches table columns and the file has no BOM.                              |
| Task `tsk_scd_raw` errors with `NONDETERMINISTIC_MERGE` | Already disabled via `ERROR_ON_NONDETERMINISTIC_MERGE=FALSE`; ensure incoming data has unique `customer_id` per batch. |
| Cannot reach NiFi UI on `localhost:2080` | The SSH tunnel dropped. Re-run the `ssh -L` command.                                                     |
| Terraform `pem` permissions warning      | Terraform writes the file with `0600`; on Windows you may need to `icacls` the file or run from WSL.     |

---

## Cleanup

```powershell
# Snowflake
alter task tsk_scd_raw  suspend;
alter task tsk_scd_hist suspend;
drop database if exists scd_demo;

# AWS
cd terraform
terraform destroy
```

> `terraform destroy` will delete the S3 bucket only if it is empty. Empty it via the AWS console or `aws s3 rm s3://<bucket> --recursive` first.

---

## Key Takeaways

- End-to-end CDC on Snowflake using **Streams + Tasks** without third-party CDC tooling.
- A reproducible AWS environment (EC2 + S3 + IAM) provisioned from Terraform.
- Containerised NiFi + JupyterLab via Docker Compose for easy bring-up/tear-down.
- Clear separation of concerns: SCD Type 1 logic in `03_scd_type-1.sql`, Type 2 in `04_scd_type-2.sql`.
