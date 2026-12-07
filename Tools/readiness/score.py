#!/usr/bin/env python3
"""Pin and total reviewed decompilation scores without calling them readiness."""

import argparse
import csv
import hashlib
import importlib.util
import json
from pathlib import Path


AXES = ("ghidra_interface", "ghidra_body", "swiftdc_interface", "swiftdc_body")
GRADES = ("correct", "partial", "wrong", "declined")


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def tally_module(repo):
    path = repo / "Tools/ghidra-compare/tally.py"
    spec = importlib.util.spec_from_file_location("ghidra_tally", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run_manifest(path):
    entries = {}
    for line in path.read_text().splitlines():
        cells = line.split("\t")
        if cells[0] in ("swiftdc", "revision"):
            if len(cells) != 2 or cells[0] in entries:
                raise ValueError(f"invalid or duplicate {cells[0]} in {path}")
            entries[cells[0]] = cells[1]
        elif cells[0] == "input":
            if len(cells) != 3 or not cells[1] or len(cells[2]) != 64:
                raise ValueError(f"invalid input in {path}: {line}")
            entries.setdefault("inputs", {})[cells[1]] = cells[2]
        elif line.strip():
            raise ValueError(f"unknown RUN.tsv row: {line}")
    if not entries.get("revision") or not entries.get("swiftdc") or not entries.get("inputs"):
        raise ValueError(f"incomplete RUN.tsv: {path}")
    return entries


def snapshot(repo, date):
    directory = repo / "Tools/ghidra-compare/scores" / date
    run = directory / "RUN.tsv"
    rubric = directory / "RUBRIC.md"
    if not run.is_file() or not rubric.is_file():
        raise ValueError(f"missing score provenance in {directory}")
    manifest = run_manifest(run)
    tally = tally_module(repo)
    areas = {}
    files = {}
    for path in sorted(directory.glob("*.md")):
        files[path.name] = sha256(path)
        if path.stem in ("SUMMARY", "RUBRIC"):
            continue
        rows, columns = tally.tally(path)
        if rows == 0:
            raise ValueError(f"no scored rows in {path}")
        normalized = {axis: dict(column) for axis, column in zip(AXES, columns)}
        for axis, column in normalized.items():
            if sum(column.values()) != rows:
                raise ValueError(f"incomplete {axis} total in {path}")
        areas[path.stem] = {"rows": rows, "grades": normalized}
    if not areas:
        raise ValueError(f"no scored areas in {directory}")
    total_rows = sum(a["rows"] for a in areas.values())
    totals = {axis: {grade: sum(a["grades"][axis][grade] for a in areas.values())
                     for grade in GRADES} for axis in AXES}
    return {
        "schema": "swiftdc-reviewed-corpus/1",
        "score_date": date,
        "evidence": "reviewed compiler-generated fixture corpus; unreviewed rows carried forward",
        "revision": manifest["revision"],
        "binary_sha256": manifest["swiftdc"],
        "input_count": len(manifest["inputs"]),
        "run_sha256": sha256(run),
        "score_files_sha256": files,
        "rows": total_rows,
        "grades": totals,
        "areas": areas,
    }


def validate_assessment(path):
    data = json.loads(path.read_text())
    if data.get("schema") != "swiftdc-engineering-assessment/1":
        raise ValueError("unsupported assessment schema")
    weights = data["overall"]["weights"]
    components = data["overall"]["components"]
    if set(weights) != set(components) or abs(sum(weights.values()) - 1) > 1e-9:
        raise ValueError("assessment weights must cover all components and sum to one")
    values = list(components.values()) + list(data["capabilities"].values())
    if any(type(value) not in (int, float) or not 0 <= value <= 100 for value in values):
        raise ValueError("assessment percentages must be in [0, 100]")
    data["overall"]["computed_percent"] = round(
        sum(weights[key] * components[key] for key in weights), 2)
    return data


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def trend(inputs, output):
    snapshots = [json.loads(path.read_text()) for path in sorted(inputs)]
    if any(s.get("schema") != "swiftdc-reviewed-corpus/1" for s in snapshots):
        raise ValueError("trend expects reviewed corpus snapshots")
    if len({s["score_date"] for s in snapshots}) != len(snapshots):
        raise ValueError("duplicate score dates")
    with output.open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("date", "revision", "scope", "rows", "axis", *GRADES))
        for s in sorted(snapshots, key=lambda item: item["score_date"]):
            for scope, item in (("all", s), *sorted(s["areas"].items())):
                for axis in ("swiftdc_interface", "swiftdc_body"):
                    counts = item["grades"][axis]
                    writer.writerow((s["score_date"], s["revision"], scope,
                                     item["rows"], axis, *(counts[g] for g in GRADES)))


def assessment_trend(inputs, output):
    assessments = [validate_assessment(path) for path in inputs]
    if len({a["date"] for a in assessments}) != len(assessments):
        raise ValueError("duplicate assessment dates")
    with output.open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("date", "category", "percent", "evidence"))
        for assessment in sorted(assessments, key=lambda item: item["date"]):
            date, evidence = assessment["date"], assessment["evidence"]
            writer.writerow((date, "weighted_overall", assessment["overall"]["computed_percent"], evidence))
            for category, value in sorted(assessment["overall"]["components"].items()):
                writer.writerow((date, category, value, evidence))
            for category, value in sorted(assessment["capabilities"].items()):
                writer.writerow((date, category, value, evidence))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    snap = sub.add_parser("snapshot")
    snap.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[2])
    snap.add_argument("--date", required=True)
    snap.add_argument("--output", required=True, type=Path)
    assess = sub.add_parser("assessment")
    assess.add_argument("input", type=Path)
    assess.add_argument("--output", required=True, type=Path)
    series = sub.add_parser("trend")
    series.add_argument("inputs", nargs="+", type=Path)
    series.add_argument("--output", required=True, type=Path)
    estimates = sub.add_parser("assessment-trend")
    estimates.add_argument("inputs", nargs="+", type=Path)
    estimates.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if args.command == "snapshot":
        write_json(args.output, snapshot(args.repo, args.date))
    elif args.command == "assessment":
        write_json(args.output, validate_assessment(args.input))
    elif args.command == "trend":
        args.output.parent.mkdir(parents=True, exist_ok=True)
        trend(args.inputs, args.output)
    else:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        assessment_trend(args.inputs, args.output)


if __name__ == "__main__":
    main()
