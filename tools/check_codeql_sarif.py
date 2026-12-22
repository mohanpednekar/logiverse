"""Fail closed on CodeQL errors or high/critical security findings."""
import json
import math
import sys
from pathlib import Path


def blocked(document):
    if document.get("version") != "2.1.0" or not document.get("runs"):
        raise ValueError("Missing SARIF 2.1.0 runs")
    findings = []
    for run in document["runs"]:
        components = [run["tool"]["driver"], *run["tool"].get("extensions", [])]
        rules = {}
        for component in components:
            for rule in component.get("rules", []):
                rules.setdefault(rule["id"], []).append(rule)
        for result in run["results"]:
            rule_id = result.get("ruleId") or result.get("rule", {}).get("id")
            if not rule_id or rule_id not in rules:
                raise ValueError("Unresolved result rule: " + str(rule_id))
            for rule in rules[rule_id]:
                props = rule.get("properties", {})
                level = result.get("level", rule.get("defaultConfiguration", {}).get("level", "warning"))
                severity = props.get("problem.severity", level)
                score = props.get("security-severity")
                if score is not None:
                    score = float(score)
                    if not math.isfinite(score) or not 0 <= score <= 10:
                        raise ValueError("Invalid security severity")
                if severity == "error" or level == "error" or (score is not None and score >= 7):
                    findings.append(rule_id)
                    break
    return findings


def main(directory):
    files = sorted(Path(directory).rglob("*.sarif"))
    if not files:
        raise ValueError("No CodeQL SARIF files found")
    findings = []
    for path in files:
        findings.extend(blocked(json.loads(path.read_text(encoding="utf-8"))))
    if findings:
        for rule in sorted(set(findings)):
            print("::error::CodeQL blocking finding: " + rule)
        return 1
    print(f"Checked {len(files)} SARIF files; no high/critical security findings or errors.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1]))
    except (ValueError, KeyError, TypeError, OSError, IndexError) as error:
        print("::error::Invalid or missing CodeQL results: " + str(error))
        sys.exit(1)
