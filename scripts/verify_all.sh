#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
mkdir -p build assets

echo "[1/4] Running deterministic property tests (--cases 500 --seed 42 & --replay 42)..."
helios test --cases 500 --seed 42 src/edge_gate_test.hl
helios test --replay 42 src/edge_gate_test.hl >/dev/null

echo "[2/4] Building sealed EdgeGate binary (--opt-speed --seal --capabilities)..."
cat <<EOF > build/capabilities.json
{
  "effects": ["fs"],
  "max_arena_mb": 64,
  "landlock_paths": [
    "$ROOT/config"
  ]
}
EOF
helios build --opt-speed --seal --capabilities build/capabilities.json src/edge_gate.hl -o build/edge_gate

echo "[3/4] Checking dynamic library dependencies (zero OpenSSL/C libs)..."
if ldd build/edge_gate | grep -qiE "ssl|crypto"; then
  echo "ERROR: OpenSSL dependency detected" >&2
  exit 1
fi
LDD_COUNT=$(ldd build/edge_gate | wc -l)
echo "OK: Zero OpenSSL deps ($LDD_COUNT standard libc/ld entries)."

echo "[4/4] Running 100k-request empirical benchmarks (Helios vs Python 3)..."
python3 - <<'PYEOF'
import json, os, re, subprocess

def measure(cmd):
    proc = subprocess.run(["/usr/bin/time", "-v"] + cmd, capture_output=True, text=True, check=True)
    combined = proc.stdout + "\n" + proc.stderr
    m_time = re.search(r"Elapsed \(wall clock\) time.*:\s*(?:(\d+):)?(\d+):([\d.]+)", combined)
    if m_time:
        groups = [g for g in m_time.groups() if g is not None]
        wall_s = float(groups[-2]) * 60.0 + float(groups[-1]) if len(groups) == 2 else float(groups[0]) * 3600 + float(groups[1]) * 60 + float(groups[2])
    else:
        wall_s = 0.0
    m_rss = re.search(r"Maximum resident set size \(kbytes\):\s*(\d+)", combined)
    rss_kb = int(m_rss.group(1)) if m_rss else 0
    return wall_s, rss_kb, proc.stdout.strip()

h_wall, h_rss_kb, h_out = measure(["./build/edge_gate"])
p_wall, p_rss_kb, p_out = measure(["python3", "benchmarks/bench_python.py"])
bin_kb = os.path.getsize("build/edge_gate") / 1024.0

results = {
    "helios": {"wall_s": round(h_wall, 3), "max_rss_mb": round(h_rss_kb / 1024.0, 2), "binary_kb": round(bin_kb, 1), "output": h_out},
    "python": {"wall_s": round(p_wall, 3), "max_rss_mb": round(p_rss_kb / 1024.0, 2), "output": p_out},
}
with open("build/bench_results.json", "w") as f:
    json.dump(results, f, indent=2)
print(json.dumps(results, indent=2))
PYEOF

python3 scripts/render_visuals.py
echo "ALL GATES PASSED."
