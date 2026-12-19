# Stage 06: Zero-Trust Security Groups (Micro-Segmentation)

This stage is organized into two distinct parts:

```text
stage_06_security_groups/
|-- independent/   # RECOMMENDED: Minimal VPC + 7 Security Groups & Ingress/Egress matrix
`-- cumulative/    # INTEGRATED: Combined with S3, KMS, DynamoDB, SQS, and VPC from stages 1-5
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) |
|---|---|---|
| AWS Security Groups (all 7 groups) | Always Free | **$0.00 / hour** |
| Ingress & Egress Rules | Always Free | **$0.00 / hour** |
| Minimal VPC (to anchor groups) | Always Free | **$0.00 / hour** |
| **Total Independent Idle Cost** | | **$0.00 / hour** |

> [!TIP]
> AWS never charges for Security Groups or firewall rule definitions. You can test and inspect this stage with **$0.00** cost.

---

## 2. Part 1: Independent Mode (Recommended)
Deploy and learn AWS Security Group micro-segmentation in **complete isolation**!
To learn Security Groups, you only need a VPC. You do **not** need S3 buckets, DynamoDB tables, KMS keys, or SQS queues. Deploys in ~10 seconds!

```bash
cd infra/stages/stage_06_security_groups/independent
terraform init
terraform apply
```

### What It Deploys:
- Minimal VPC to anchor the Security Groups
- `aws_security_group.all`: 7 zero-trust security groups (`vpc_link`, `alb`, `api`, `worker`, `opensearch`, `redis`, `ops`)
- `aws_vpc_security_group_egress_rule.flows` & `ingress_rule.flows`: Granular point-to-point firewall rules
- Task outbound HTTPS rules (port 443) to AWS APIs

### What to Check in AWS Console:
- Open **EC2** -> **Security Groups**.
- Filter by `mfrag-dev`: inspect `mfrag-dev-opensearch-standalone` and see that inbound port 443 is strictly limited to the `api` and `worker` security groups.

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
If you want to see how Security Groups integrate into the entire infrastructure stack:

```bash
cd infra/stages/stage_06_security_groups/cumulative
terraform init
terraform apply
```
