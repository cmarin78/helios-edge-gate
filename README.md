<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="assets/hero-static.png">
    <img src="assets/hero.webp" width="100%" alt="Helios EdgeGate — Sealed 100k-request policy gateway with zero OpenSSL dependencies">
  </picture>
</p>

<h1 align="center">Helios EdgeGate</h1>

<p align="center">
  <strong>A single-binary, zero-OpenSSL policy &amp; auth gateway built with <a href="https://github.com/cmarin78/helios-lang">Helios v4.13.1</a>.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Helios-v4.13.1-0f172a?style=flat-square" alt="Helios v4.13.1">
  <img src="https://img.shields.io/badge/OpenSSL_deps-0-16a34a?style=flat-square" alt="0 OpenSSL deps">
  <img src="https://img.shields.io/badge/binary-649_KB_sealed-fbbf24?style=flat-square" alt="649 KB sealed binary">
  <img src="https://img.shields.io/badge/100k_requests-0.03_s_%C2%B7_11_MB_RSS-2563eb?style=flat-square" alt="0.03 s and 11 MB RSS">
  <img src="https://img.shields.io/badge/sandbox-Landlock_%2B_seccomp--BPF-7c3aed?style=flat-square" alt="Landlock and seccomp-BPF">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-334155?style=flat-square" alt="MIT License"></a>
</p>

**Helios EdgeGate** demonstrates replacing a traditional multi-library microservice (router + OpenSSL/crypto + rate limiter + container sandbox) with a single **`649 KB`** sealed Helios binary. It evaluates **100,000 policy, route, and BLAKE3 auth requests** in **`0.03 s`** at **`11.0 MB` Max RSS**, signs a deterministic **Ed25519 + BLAKE3** receipt, passes **500-case property-based fuzzing**, and enforces **Landlock + `seccomp-BPF`** confinement directly in the Linux kernel.

---

## The Idea in 30 Seconds

<p align="center">
  <img src="assets/explainer-30s.svg" width="100%" alt="The idea in 30 seconds: Policy and Auth -> Property Fuzz -> Sealed Binary -> Signed Proof">
</p>

---

## Empirical 100k-Request Benchmark (Same Host)

<p align="center">
  <img src="assets/bench-comparison.svg" width="100%" alt="100,000-Request Policy and Auth Evaluation: Helios v4.13.1 vs Python 3">
</p>

Measured on the same Linux host via `/usr/bin/time -v` in `./scripts/verify_all.sh` (`100,000` iterations of route matching, constant-time key verification, token-bucket rate limiting, and JSON validation):

| Metric | **Helios `v4.13.1` (Sealed)** | Python 3 Baseline | Notes |
|---|---:|---:|---|
| **Wall Time (100k reqs)** | **`0.03 s`** | `0.17 s` | `5.7×` faster end-to-end |
| **Max RSS** | **`11.0 MB`** | `16.1 MB` | Measured via `/usr/bin/time -v` |
| **Binary / Runtime** | **`648.8 KB`** (`0` OpenSSL deps) | Python + `libssl`/`libcrypto` | Verified via `ldd build/edge_gate` (`5` libc/ld entries) |
| **Kernel Confinement** | **Landlock + `seccomp-BPF`** | Unsandboxed | Read-only `config/`; unauthorized writes return `EPERM` |

---

## Core Policy &amp; Crypto Pipeline ([`src/edge_gate.hl`](src/edge_gate.hl))

```rust
let gw = std::gateway::create() ?? 0;
let _r = std::gateway::route_add(gw, "POST", "/api/v1/ingest", "ingest");
let _p = std::gateway::policy_add(
    gw, tenant, std::crypto::blake3(api_secret), cap, 500000, max_b, 1000
);

// Evaluate 100,000 requests (auth + radix route + token bucket + JSON check)
let res = std::gateway::policy_eval(
    gw, tenant, "POST", "/api/v1/ingest", key, i, 128, 4
);

// Sign deterministic summary with Ed25519 + BLAKE3
let digest = std::crypto::blake3(summary);
let sig = std::crypto::ed25519_sign(sk, digest) ?? "";
let sig_ok = std::crypto::ed25519_verify(pk, digest, sig);
```

> *(Code blocks use `rust` syntax highlighting on GitHub since GitHub Linguist does not yet ship a native `.hl` grammar.)*

---

## Property-Based Fuzzing &amp; Sealed Jail

- **Zero panics on malformed inputs ([`src/edge_gate_test.hl`](src/edge_gate_test.hl)):**
  ```bash
  helios test --cases 500 --seed 42 src/edge_gate_test.hl
  # ok: test_auth_rejects_wrong_key
  # ok: test_malformed_json_never_panics
  # ok: prop_blake3_deterministic (500 cases)
  # ok: prop_constant_time_eq_reflexive (500 cases)
  # 4 tests, 4 passed, 0 failed
  ```
- **Clean Landlock + `seccomp-BPF` denial (`--seal --capabilities`):** attempting to write `/tmp/edge_gate_escape.txt` outside `config/` fails cleanly without panicking:
  ```text
  SUMMARY:requests=100000|allowed=99000|denied=1000|tenant=prod-gateway|ed25519_ok=true|jail=DENIED_CLEANLY (cannot write file)
  RECEIPT_BLAKE3:91b577944304b668d009c8785e000083c2d8814906893b4d88fb816956589b39
  ```

---

## Reproduce Locally

Requires `helios v4.13.1` in `PATH` and `python3` with `pillow` and `ffmpeg` (to regenerate the charts and animated hero):

```bash
git clone https://github.com/cmarin78/helios-edge-gate.git
cd helios-edge-gate
./scripts/verify_all.sh
```
