# Stage 05: VPC Networking (Subnets, Routing & Gateway Endpoints)

This stage is organized into two distinct parts:

```text
stage_05_vpc_networking/
|-- independent/   # RECOMMENDED: Only VPC, Subnets, IGW, Route Tables, and Gateway Endpoints
`-- cumulative/    # INTEGRATED: Combined with S3, KMS, DynamoDB, and SQS from stages 1-4
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) |
|---|---|---|
| Amazon VPC | Always Free | **$0.00 / hour** |
| Subnets (Public & Private) | Always Free | **$0.00 / hour** |
| Internet Gateway (IGW) | Always Free | **$0.00 / hour** |
| Route Tables & Associations | Always Free | **$0.00 / hour** |
| S3 Gateway Endpoint | Always Free (AWS Gateway type) | **$0.00 / hour** |
| DynamoDB Gateway Endpoint | Always Free (AWS Gateway type) | **$0.00 / hour** |
| **Total Independent Idle Cost** | | **$0.00 / hour** |

> [!IMPORTANT]
> **Zero Hourly Charge:** AWS does not charge for VPCs, Subnets, Internet Gateways, Route Tables, or Gateway VPC Endpoints! The hourly billed NAT Gateway is intentionally kept out of this stage and isolated to Stage 10.

---

## 2. Part 1: Independent Mode (Recommended)
Deploy and learn AWS VPC networking in **complete isolation** without creating or waiting for S3 buckets, DynamoDB tables, KMS keys, or SQS queues. Deploys in ~10 seconds!

```bash
cd infra/stages/stage_05_vpc_networking/independent
terraform init
terraform apply
```

### What It Deploys:
- `aws_vpc`: Virtual Private Cloud (`10.0.0.0/16`)
- `aws_internet_gateway`: Internet gateway for public outbound access
- `aws_subnet.public` (2 subnets across 2 AZs)
- `aws_subnet.private` (2 subnets across 2 AZs)
- `aws_route_table.public` & `aws_route.public_internet`
- `aws_route_table.private`
- `aws_vpc_endpoint.s3` & `aws_vpc_endpoint.dynamodb` (Free AWS Gateway Endpoints)

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
If you want to see how the VPC connects into the full stateful pipeline alongside S3, KMS, DynamoDB, and SQS:

```bash
cd infra/stages/stage_05_vpc_networking/cumulative
terraform init
terraform apply
```
