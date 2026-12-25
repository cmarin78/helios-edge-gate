#!/usr/bin/env python3
"""Equivalent Python 3 baseline for EdgeGate (100k route/auth/rate-limit/JSON evaluations)."""
import hashlib
import hmac
import json
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), "..")
with open(os.path.join(ROOT, "config", "policy.json")) as f:
    cfg = json.load(f)

tenant = cfg["tenant"]
cap = int(cfg["rate_capacity"])
max_bytes = int(cfg["max_payload_bytes"])

api_secret = "edge-gate-secret-v4"
expected_digest = hashlib.sha256(api_secret.encode()).digest()
route_re = re.compile(r"^/api/v1/ingest$")
sample_body = '{"node":"edge-01","ok":true}'

tokens = float(cap)
last_ms = 0
allowed = 0
denied = 0

for i in range(100_000):
    key = "invalid-key" if i % 100 == 0 else api_secret
    presented = hashlib.sha256(key.encode()).digest()
    auth_ok = hmac.compare_digest(presented, expected_digest)
    route_ok = route_re.match("/api/v1/ingest") is not None
    dt = max(0, i - last_ms)
    tokens = min(float(cap), tokens + dt * 500.0)
    last_ms = i
    rate_ok = tokens >= 1.0
    if rate_ok:
        tokens -= 1.0
    _parsed = json.loads(sample_body)
    if auth_ok and route_ok and rate_ok and 128 <= max_bytes:
        allowed += 1
    else:
        denied += 1

summary = f"requests=100000|allowed={allowed}|denied={denied}|tenant={tenant}"
receipt = hashlib.sha256(summary.encode()).hexdigest()
print(f"PYTHON_SUMMARY:{summary}|receipt={receipt[:16]}")
