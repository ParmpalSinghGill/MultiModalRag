# Stage 10: The Full Multi-Stack Production Architecture

Congratulations on progressing through Stages 1 through 9! 

In Stage 10, all components evolve into the complete, decoupled production system located in `infra/terraform/` (`bootstrap` -> `foundation` -> `runtime`).

---

## 1. Production Cost Analysis: Running vs Stopped

Understanding this cost breakdown is the key reason why the architecture is split into two halves:

### Hourly-Billed Components in the Runtime Stack:
| Component | Specifications | Hourly Cost (Estimated) | Monthly Cost (if 24/7) |
|---|---|---|---|
| **OpenSearch Service** | `t3.small.search` instance | **~$0.048 / hour** | ~$35.00 / month |
| **OpenSearch EBS Storage** | 20 GB gp3 volume | **~$0.003 / hour** | ~$2.40 / month |
| **NAT Gateway** | 1 NAT Gateway in Public Subnet | **~$0.059 / hour** | ~$42.50 / month |
| **Elastic IP** | Attached to active NAT Gateway | **$0.00 / hour** | $0.00 |
| **Application Load Balancer** | Internal ALB | **~$0.027 / hour** | ~$20.00 / month |
| **ECS API Service (FastAPI)** | 1 Task (1 vCPU, 3 GB RAM Fargate) | **~$0.062 / hour** | ~$45.00 / month |
| **ElastiCache Redis** *(Optional)* | `cache.t4g.micro` (if enabled) | **~$0.019 / hour** | ~$14.00 / month |
| **Total Running Hourly Cost** | **While actively running** | **~$0.20 / hour** | **~$145.00 / month** |
| **Total Stopped Hourly Cost** | **After `ragctl stop`** | **~$0.0014 / hour** | **~$1.00 / month** |

> [!IMPORTANT]
> **Why `ragctl stop` saves 99% of costs:**
> When you run `infra/bin/ragctl stop`, it takes a snapshot of your OpenSearch index to S3, verifies the backup integrity, and destroys the hourly billed resources above. Your hourly cost drops from **~$0.20/hour down to ~$0.0014/hour (only the KMS key and storage)**!

---

## 2. Check Real-Time Costs With Infracost

You can inspect the exact costs of the production stacks directly from your terminal:

```bash
# Foundation stack (persistent base)
infracost breakdown --path infra/terraform/foundation

# Runtime stack (hourly billed compute)
infracost breakdown --path infra/terraform/runtime
```

---

## 3. How to Deploy the Complete Production System

The entire production system is controlled by `infra/bin/ragctl`.

### Step 1: Deploy Stack 0 (Bootstrap State Bucket)
```bash
terraform -chdir=infra/terraform/bootstrap init
terraform -chdir=infra/terraform/bootstrap apply
terraform -chdir=infra/terraform/bootstrap output -raw backend_config > infra/terraform/backend.hcl
```

### Step 2: Deploy Stack 1 (Foundation)
```bash
cp infra/terraform/foundation/terraform.tfvars.example infra/terraform/foundation/terraform.tfvars
# (Edit terraform.tfvars to insert your state_bucket name from Step 1)

terraform -chdir=infra/terraform/foundation init -backend-config=../backend.hcl
terraform -chdir=infra/terraform/foundation apply
```

### Step 3: Build & Push Docker Images
```bash
infra/bin/build-images 2026-11-18-1
```

### Step 4: Start the Runtime Stack via `ragctl`
```bash
infra/bin/ragctl start
```
`ragctl` will:
1. Verify existing OpenSearch snapshots in S3.
2. Run `terraform apply` on `infra/terraform/runtime`.
3. Wait for OpenSearch domain to reach `ACTIVE` state.
4. Restore indices from backup snapshot.
5. Scale the ECS API service to 1+ tasks.
6. Enable the EventBridge ingestion pipe.

### Step 5: Check Status
```bash
infra/bin/ragctl status
```

### Step 6: Daily Shutdown (Stop Hourly Charges)
When you finish your work for the day:
```bash
infra/bin/ragctl stop
```
`ragctl` safely snapshots OpenSearch to S3, verifies backup integrity, and runs `terraform destroy` on the runtime stack, stopping all hourly charges while keeping all your documents and data safe in Foundation!
