"""
Run N benchmark questions against the deployed MultiFormat RAG AWS API.

Features:
1. Reads `documents_bucket`, `region`, and `http_api_endpoint` from Terraform outputs
   (or explicit CLI flags).
2. Loads the first N questions from a questions JSON file.
3. Checks S3 (`raw/<doc_id>/<filename>`) for each related document and uploads ONLY
   if the object does not already exist in S3.
4. Waits for any newly uploaded/processing documents to reach COMPLETED via `GET /jobs/{doc_id}`.
5. Sends SigV4-signed `POST /query` requests for all N questions.
6. Saves the questions, answers, and telemetry to a JSON file (`cloud_eval/results_<N>_questions.json`).
"""

import argparse
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import boto3
from botocore.auth import SigV4Auth
from botocore.awsrequest import AWSRequest
from botocore.exceptions import ClientError

ROOT_DIR = Path(__file__).resolve().parent.parent
DEFAULT_TF_DIR = ROOT_DIR / "infra" / "terraform" / "foundation"
DEFAULT_QUESTIONS_FILE = ROOT_DIR / "data" / "finance" / "metadata" / "selected_questions_5.json"


def ensure_aws_credentials() -> None:
    """Populate AWS env vars from `aws configure export-credentials` if needed (e.g. aws login)."""
    if os.environ.get("AWS_ACCESS_KEY_ID"):
        return
    try:
        out = subprocess.check_output(
            ["aws", "configure", "export-credentials", "--format", "process"],
            stderr=subprocess.DEVNULL,
            text=True,
        )
        creds = json.loads(out)
    except (subprocess.CalledProcessError, FileNotFoundError, ValueError):
        return
    if creds.get("AccessKeyId") and creds.get("SecretAccessKey"):
        os.environ["AWS_ACCESS_KEY_ID"] = creds["AccessKeyId"]
        os.environ["AWS_SECRET_ACCESS_KEY"] = creds["SecretAccessKey"]
        if creds.get("SessionToken"):
            os.environ["AWS_SESSION_TOKEN"] = creds["SessionToken"]


def tf_output(tf_dir: Path, name: str) -> str:
    """Read a raw Terraform output value from the foundation stack."""
    try:
        out = subprocess.check_output(
            ["terraform", f"-chdir={tf_dir}", "output", "-raw", name],
            stderr=subprocess.PIPE,
            text=True,
        )
        return out.strip()
    except (subprocess.CalledProcessError, FileNotFoundError) as exc:
        err = exc.stderr.strip() if isinstance(exc, subprocess.CalledProcessError) else str(exc)
        raise RuntimeError(f"Failed to read Terraform output '{name}' from {tf_dir}: {err}") from exc


def resolve_cloud_config(args: argparse.Namespace) -> Tuple[str, str, str]:
    """Resolve (bucket, region, api_url) from CLI args or Terraform outputs."""
    tf_dir = Path(args.tf_dir)
    bucket = args.bucket or tf_output(tf_dir, "documents_bucket")
    region = args.region or tf_output(tf_dir, "region")
    api_url = (args.api_url or tf_output(tf_dir, "http_api_endpoint")).rstrip("/")
    return bucket, region, api_url


def sigv4_request(
    session: boto3.Session,
    region: str,
    method: str,
    url: str,
    payload: Optional[Dict[str, Any]] = None,
    timeout: int = 120,
) -> Tuple[int, Dict[str, Any]]:
    """Send an IAM SigV4-signed HTTP request to API Gateway execute-api."""
    credentials = session.get_credentials()
    if credentials is None:
        raise RuntimeError("No AWS credentials found. Configure AWS CLI or export credentials.")

    body = json.dumps(payload).encode("utf-8") if payload is not None else b""
    headers = {"content-type": "application/json"} if payload is not None else {}

    aws_req = AWSRequest(method=method, url=url, data=body or None, headers=headers)
    SigV4Auth(credentials.get_frozen_credentials(), "execute-api", region).add_auth(aws_req)

    req = urllib.request.Request(
        url=url,
        data=body if payload is not None else None,
        headers=dict(aws_req.headers),
        method=method,
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8")
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode("utf-8", errors="replace")
        try:
            err_body = json.loads(raw)
        except ValueError:
            err_body = {"raw": raw}
        return exc.code, err_body


def find_local_document(question_item: Dict[str, Any]) -> Path:
    """Locate the local document file for a question item."""
    doc_id = str(question_item["document_id"])
    candidates: List[Path] = []

    if question_item.get("local_pdf"):
        candidates.append(Path(question_item["local_pdf"]))
    for fpath in question_item.get("local_files") or []:
        candidates.append(Path(fpath))

    candidates.extend([
        ROOT_DIR / "data_ingestion" / "raw_documents" / doc_id / f"{doc_id}.pdf",
        ROOT_DIR / "data" / "finance" / "documents" / doc_id / f"{doc_id}.pdf",
    ])

    for path in candidates:
        if path.is_file():
            return path

    # Fallback: any supported file inside raw_documents/<doc_id>/
    doc_dir = ROOT_DIR / "data_ingestion" / "raw_documents" / doc_id
    if doc_dir.is_dir():
        for child in sorted(doc_dir.iterdir()):
            if child.is_file():
                return child

    raise FileNotFoundError(
        f"Could not find local file for document_id={doc_id}. Checked: {[str(c) for c in candidates]}"
    )


def s3_object_exists(s3_client: Any, bucket: str, key: str) -> bool:
    """Return True if the object already exists in S3."""
    try:
        s3_client.head_object(Bucket=bucket, Key=key)
        return True
    except ClientError as exc:
        code = exc.response.get("Error", {}).get("Code", "")
        if code in ("404", "NoSuchKey", "NotFound"):
            return False
        raise


def ensure_documents_in_s3(
    s3_client: Any,
    bucket: str,
    questions: List[Dict[str, Any]],
) -> List[Tuple[str, bool]]:
    """Upload related documents to S3 only if not already present.

    Returns a list of (doc_id, uploaded_now) tuples.
    """
    seen_docs: Dict[str, Path] = {}
    for q in questions:
        doc_id = str(q["document_id"])
        if doc_id not in seen_docs:
            seen_docs[doc_id] = find_local_document(q)

    results: List[Tuple[str, bool]] = []
    for doc_id, local_path in seen_docs.items():
        key = f"raw/{doc_id}/{local_path.name}"
        if s3_object_exists(s3_client, bucket, key):
            print(f"[S3 SKIP] Already exists: s3://{bucket}/{key}")
            results.append((doc_id, False))
        else:
            print(f"[S3 UPLOAD] Uploading {local_path} -> s3://{bucket}/{key} ...")
            s3_client.upload_file(str(local_path), bucket, key)
            print(f"[S3 UPLOADED] s3://{bucket}/{key}")
            results.append((doc_id, True))
    return results


def check_platform_running(session: boto3.Session, region: str, api_url: str) -> None:
    """Verify the AWS platform is resumed/running via GET /status."""
    status_code, body = sigv4_request(session, region, "GET", f"{api_url}/status")
    if status_code != 200 or not body.get("accepting_ingestion"):
        op = body.get("operation")
        phase = body.get("phase")
        raise RuntimeError(
            f"AWS platform is not in a running state (status={status_code}, "
            f"accepting_ingestion={body.get('accepting_ingestion')}, operation={op}, phase={phase}). "
            f"Please run './infra/bin/03_resume.sh' first."
        )


def wait_for_ingestion(
    session: boto3.Session,
    region: str,
    api_url: str,
    doc_ids: List[str],
    timeout_seconds: int = 600,
    poll_interval: int = 10,
) -> None:
    """Poll GET /jobs/{doc_id} until each document has a COMPLETED version."""
    pending = set(doc_ids)
    deadline = time.time() + timeout_seconds

    while pending:
        for doc_id in sorted(list(pending)):
            status_code, body = sigv4_request(session, region, "GET", f"{api_url}/jobs/{doc_id}")
            if status_code == 200:
                versions = body.get("versions", [])
                statuses = [v.get("status") for v in versions]
                if "COMPLETED" in statuses:
                    print(f"[INGEST READY] doc_id={doc_id} is COMPLETED")
                    pending.discard(doc_id)
                    continue
                if statuses and all(s == "FAILED" for s in statuses):
                    raise RuntimeError(f"Ingestion failed for doc_id={doc_id}: {versions}")
                print(f"[INGEST WAIT] doc_id={doc_id} status={statuses or ['PENDING']}")
            elif status_code == 404:
                print(f"[INGEST WAIT] doc_id={doc_id} job record not created yet (404)")
            else:
                print(f"[INGEST WAIT] doc_id={doc_id} GET /jobs returned {status_code}: {body}")

        if not pending:
            break
        if time.time() >= deadline:
            raise TimeoutError(
                f"Timed out after {timeout_seconds}s waiting for ingestion of: {sorted(pending)}"
            )
        time.sleep(poll_interval)


def load_questions(path: Path, n: Optional[int]) -> List[Dict[str, Any]]:
    """Load questions from JSON and return the first N items."""
    if not path.is_file():
        raise FileNotFoundError(f"Questions file not found: {path}")
    with path.open("r", encoding="utf-8") as f:
        data = json.load(f)
    questions = data.get("questions", data) if isinstance(data, dict) else data
    if not isinstance(questions, list):
        raise ValueError(f"Expected a list of questions in {path}")
    if n is not None and n > 0:
        return questions[:n]
    return questions


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Upload missing docs to S3, run N questions against AWS API, and save results to a file."
    )
    parser.add_argument(
        "-n", "--num-questions",
        type=int,
        default=5,
        help="Number of questions to run (default: 5; use 0 for all questions in the file).",
    )
    parser.add_argument(
        "--questions-file",
        default=str(DEFAULT_QUESTIONS_FILE),
        help="Path to the questions JSON file.",
    )
    parser.add_argument(
        "-o", "--output",
        default=None,
        help="Output JSON file path (default: cloud_eval/results_<N>_questions.json).",
    )
    parser.add_argument("--top-k", type=int, default=4, help="Top-K chunks to retrieve (default: 4).")
    parser.add_argument(
        "--search-mode",
        choices=["hybrid", "knn", "bm25"],
        default="hybrid",
        help="OpenSearch retrieval mode (default: hybrid).",
    )
    parser.add_argument("--model-id", default=None, help="Optional Bedrock model_id override.")
    parser.add_argument("--bypass-cache", action="store_true", help="Bypass Redis cache on /query.")
    parser.add_argument("--no-wait", action="store_true", help="Do not wait for GET /jobs/{doc_id} COMPLETED.")
    parser.add_argument("--wait-timeout", type=int, default=600, help="Max seconds to wait for ingestion.")
    parser.add_argument("--tf-dir", default=str(DEFAULT_TF_DIR), help="Terraform foundation directory.")
    parser.add_argument("--bucket", default=None, help="Override S3 documents bucket name.")
    parser.add_argument("--region", default=None, help="Override AWS region.")
    parser.add_argument("--api-url", default=None, help="Override HTTP API endpoint URL.")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    ensure_aws_credentials()
    questions_path = Path(args.questions_file)
    questions = load_questions(questions_path, args.num_questions)
    count = len(questions)

    output_path = (
        Path(args.output)
        if args.output
        else Path(__file__).resolve().parent / f"results_{count}_questions.json"
    )

    bucket, region, api_url = resolve_cloud_config(args)
    session = boto3.Session(region_name=region)
    s3_client = session.client("s3")

    print("=" * 72)
    print(f"Cloud N-Questions Runner | Questions: {count} | Region: {region}")
    print(f"S3 Bucket : {bucket}")
    print(f"API URL   : {api_url}")
    print(f"Output    : {output_path}")
    print("=" * 72)

    # 0. Verify AWS platform is resumed/running
    try:
        check_platform_running(session, region, api_url)
    except RuntimeError as exc:
        print(f"\n[ERROR] {exc}", file=sys.stderr)
        return 1

    # 1. Upload only missing documents to S3
    doc_status = ensure_documents_in_s3(s3_client, bucket, questions)
    doc_ids = [doc_id for doc_id, _ in doc_status]

    # 2. Ensure ingestion is COMPLETED before querying
    if not args.no_wait:
        wait_for_ingestion(session, region, api_url, doc_ids, timeout_seconds=args.wait_timeout)

    # 3. Query the deployed API for each of the N questions
    records: List[Dict[str, Any]] = []
    for idx, q in enumerate(questions, 1):
        doc_id = str(q["document_id"])
        q_text = q["question"]
        gt_answer = q.get("answer")

        payload: Dict[str, Any] = {
            "question": q_text,
            "doc_filter": doc_id,
            "top_k": args.top_k,
            "search_mode": args.search_mode,
            "bypass_cache": args.bypass_cache,
        }
        if args.model_id:
            payload["model_id"] = args.model_id

        print(f"\n[{idx}/{count}] Doc {doc_id}: {q_text}")
        t0 = time.time()
        status_code, resp = sigv4_request(session, region, "POST", f"{api_url}/query", payload=payload)
        elapsed_ms = round((time.time() - t0) * 1000, 2)

        if status_code != 200:
            print(f"  ERROR ({status_code}): {resp}")
        else:
            print(f"  Answer ({elapsed_ms} ms): {resp.get('answer', '')[:220]}")

        records.append({
            "question_number": idx,
            "question_idx": q.get("question_idx"),
            "document_id": doc_id,
            "question": q_text,
            "ground_truth_answer": gt_answer,
            "http_status": status_code,
            "client_elapsed_ms": elapsed_ms,
            "response": resp,
        })

    # 4. Store results in a file
    report = {
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "num_questions": count,
        "questions_file": str(questions_path),
        "s3_bucket": bucket,
        "api_url": api_url,
        "region": region,
        "results": records,
    }
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(f"\nSaved {count} question results to: {output_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
