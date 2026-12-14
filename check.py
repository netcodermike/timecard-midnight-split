from decimal import Decimal
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import subprocess
import sys

root = Path(__file__).resolve().parent
spec = json.loads((root / "check.json").read_text(encoding="utf-8"))
command = [sys.executable if item == "{python}" else item for item in spec["command"]]
result = subprocess.run([*command, "sample.json"], cwd=root, check=True, capture_output=True, text=True)
report = json.loads(result.stdout)
assert all(report[key] == value for key, value in spec["expected"].items()), report
invalid = subprocess.run([*command, "check.json"], cwd=root, capture_output=True, text=True)
assert invalid.returncode == 2 and invalid.stderr, "Malformed input was accepted"
with TemporaryDirectory() as folder:
    path = Path(folder) / "edge.json"
    for case in spec["edge_cases"]:
        path.write_text(json.dumps(case["input"]), encoding="utf-8")
        run = subprocess.run([*command, str(path)], cwd=root, capture_output=True, text=True, timeout=20)
        if "error" in case:
            assert run.returncode == 2 and case["error"] in run.stderr, run
        else:
            assert run.returncode == 0, run.stderr
            actual = json.loads(run.stdout, parse_float=Decimal)
            assert all(actual[key] == value for key, value in case["expected"].items()), actual
            assert all(key not in actual for key in case.get("absent", [])), actual
print("Sample, invalid input and edge checks passed.")
