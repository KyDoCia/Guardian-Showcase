"""Render only observed JSON results; no fabricated data or production claims."""
import csv, html, json, pathlib, sys
out = pathlib.Path("evidence-output")
data = json.loads((out / "results.json").read_text(encoding="utf-8"))
esc = lambda x: html.escape(str(x), quote=True)
assert len(data["tests"]) == 19 and data["failed"] == 0 and len(data["benchmarks"]) == 3
with (out / "samples.csv").open("w", newline="", encoding="utf-8") as f:
    writer = csv.writer(f)
    writer.writerow(["workload", "batch", "mean_us_per_operation"])
    for b in data["benchmarks"]:
        for i, value in enumerate(b["samples_us_per_op"], 1):
            writer.writerow([b["name"], i, value])
rows = "".join(f'<tr><td>{esc(t["suite"])}</td><td>{esc(t["name"])}</td><td>{"PASS" if t["passed"] else "FAIL"}</td></tr>' for t in data["tests"])
benches = "".join(f'<tr><td>{esc(b["name"])}</td><td>{b["p50_batch_mean_us"]:.3f}</td><td>{b["p95_batch_mean_us"]:.3f}</td><td>{b["p99_batch_mean_us"]:.3f}</td><td>{b["operations_per_second"]:,.0f}</td></tr>' for b in data["benchmarks"])
doc = f"""<!doctype html><html lang="en"><meta charset="utf-8"><title>Guardian — runtime evidence</title><style>
*{{box-sizing:border-box}}body{{margin:0;background:#10151b;color:#e8edf3;font:16px system-ui}}main{{max-width:1420px;margin:auto;padding:42px}}h1{{font-size:48px;margin:12px 0}}h2{{margin:28px 0 12px}}p{{color:#b0becd;line-height:1.5}}strong{{color:#70e4b0}}table{{width:100%;border-collapse:collapse;background:#171f29}}td,th{{padding:8px 12px;text-align:left;border-bottom:1px solid #2b3643;font-size:14px}}small{{color:#aab7c6}}code{{overflow-wrap:anywhere}}</style>
<main><small>GUARDIAN / PUBLIC ENGINEERING SAMPLE / STANDALONE RUNTIME</small><h1>Runtime evidence</h1>
<p><strong>{data["passed"]} passed / {data["failed"]} failed</strong> · {esc(data["platform"])} / {esc(data["architecture"])} · <code>{esc(data["commit"])}</code></p>
<p>{esc(data["scope"])}</p><h2>Observed benchmarks</h2><table><tr><th>Workload</th><th>P50 µs/op</th><th>P95 µs/op</th><th>P99 µs/op</th><th>Operations/s</th></tr>{benches}</table>
<p>{esc(data["methodology"])}</p><h2>Executed test cases</h2><table><tr><th>Suite</th><th>Case</th><th>Result</th></tr>{rows}</table></main></html>"""
(out / "report.html").write_text(doc, encoding="utf-8")
print("Rendered report.html and samples.csv from runtime output.")
