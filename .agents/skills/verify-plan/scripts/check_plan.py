#!/usr/bin/env python3
"""Deterministic checks for a task plan produced by the `create-plan` skill.

Covers checklist conditions 1 (well formed), 2 (resolvable references) and
9 (dependency validity and cycles). Paths in the plan are resolved against the
git repository root, or the current directory outside a git repository.

Usage: check_plan.py <path to plan>
Exit codes: 0 all checks pass, 1 findings reported, 2 plan cannot be read.
"""

import json
import os
import re
import subprocess
import sys
from pathlib import Path

TOP_LEVEL = {
    "specification_document": str,
    "design_document": str,
    "context_documents": list,
    "tasks": list,
}
TASK_FIELDS = {
    "id": str,
    "objective": str,
    "status": str,
    "stories_enabled": list,
    "acceptance_criteria_addressed": list,
    "completion_criteria": list,
    "constraints": list,
    "dependencies": list,
}
STATUSES = {"pending", "in_progress", "blocked", "completed"}


def repo_root():
    try:
        out = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            capture_output=True, text=True, check=True,
        )
        return Path(out.stdout.strip())
    except (OSError, subprocess.CalledProcessError):
        return Path.cwd()


def is_blank(value):
    return not isinstance(value, str) or not value.strip()


def check_structure(plan, findings):
    """Condition 1. Returns the tasks that are well formed enough to inspect further."""
    if not isinstance(plan, dict):
        findings.append("[1] plan root must be a JSON object")
        return []

    for key, kind in TOP_LEVEL.items():
        if key not in plan:
            findings.append(f"[1] missing top-level field '{key}'")
        elif not isinstance(plan[key], kind):
            findings.append(f"[1] '{key}' must be a {kind.__name__}")
        elif kind is str and is_blank(plan[key]):
            findings.append(f"[1] '{key}' must not be empty")

    for i, doc in enumerate(plan.get("context_documents") or []):
        if not isinstance(doc, dict):
            findings.append(f"[1] context_documents[{i}] must be an object")
            continue
        for key in ("path", "purpose"):
            if is_blank(doc.get(key)):
                findings.append(f"[1] context_documents[{i}].{key} must be a non-empty string")

    tasks = plan.get("tasks") if isinstance(plan.get("tasks"), list) else []
    if isinstance(plan.get("tasks"), list) and not tasks:
        findings.append("[1] 'tasks' must not be empty")

    valid = []
    for i, task in enumerate(tasks):
        if not isinstance(task, dict):
            findings.append(f"[1] tasks[{i}] must be an object")
            continue
        label = task.get("id") if isinstance(task.get("id"), str) else f"tasks[{i}]"
        ok = True
        for key, kind in TASK_FIELDS.items():
            if key not in task:
                findings.append(f"[1] {label}: missing field '{key}'")
                ok = False
            elif not isinstance(task[key], kind):
                findings.append(f"[1] {label}: '{key}' must be a {kind.__name__}")
                ok = False
            elif kind is list and not all(isinstance(v, str) for v in task[key]):
                findings.append(f"[1] {label}: '{key}' must contain only strings")
                ok = False
        if not ok:
            continue
        if is_blank(task["id"]) or is_blank(task["objective"]):
            findings.append(f"[1] {label}: 'id' and 'objective' must not be empty")
        if task["status"] not in STATUSES:
            findings.append(f"[1] {label}: status '{task['status']}' is not one of {sorted(STATUSES)}")
        if not task["completion_criteria"]:
            findings.append(f"[1] {label}: 'completion_criteria' must not be empty")
        if not task["stories_enabled"] and not task["acceptance_criteria_addressed"]:
            findings.append(f"[1] {label}: enables no story and addresses no acceptance criterion")
        valid.append(task)

    seen = set()
    for task in tasks:
        task_id = task.get("id") if isinstance(task, dict) else None
        if isinstance(task_id, str) and task_id in seen:
            findings.append(f"[1] duplicate task id '{task_id}'")
        seen.add(task_id)
    return valid


def check_references(plan, tasks, root, findings):
    """Condition 2."""
    paths = [("specification_document", plan.get("specification_document"))]
    paths.append(("design_document", plan.get("design_document")))
    for i, doc in enumerate(plan.get("context_documents") or []):
        if isinstance(doc, dict):
            paths.append((f"context_documents[{i}].path", doc.get("path")))

    for label, path in paths:
        if is_blank(path):
            continue  # already reported by the structure check
        if Path(path).is_absolute():
            findings.append(f"[2] {label} '{path}' must be relative to the repository root")
            continue
        file = root / path
        if not file.is_file() or not os.access(file, os.R_OK):
            findings.append(f"[2] {label} '{path}' does not resolve to a readable file")

    spec = plan.get("specification_document")
    if is_blank(spec) or not (root / spec).is_file():
        return
    text = (root / spec).read_text(encoding="utf-8", errors="replace")
    for task in tasks:
        for key in ("stories_enabled", "acceptance_criteria_addressed"):
            for ref in task[key]:
                if not re.search(rf"(?<![\w-]){re.escape(ref)}(?![\w-])", text):
                    findings.append(f"[2] {task['id']}: {key} '{ref}' not found in {spec}")


def check_dependencies(tasks, findings):
    """Condition 9: valid ids and no cycles."""
    ids = {t["id"] for t in tasks}
    graph = {}
    for task in tasks:
        deps = []
        for dep in task["dependencies"]:
            if dep == task["id"]:
                findings.append(f"[9] {task['id']}: depends on itself")
            elif dep not in ids:
                findings.append(f"[9] {task['id']}: dependency '{dep}' is not a task id")
            else:
                deps.append(dep)
        graph[task["id"]] = deps

    state = {}  # id -> "visiting" | "done"

    def visit(node, path):
        state[node] = "visiting"
        for dep in graph[node]:
            if state.get(dep) == "visiting":
                cycle = path[path.index(dep):] + [dep]
                findings.append(f"[9] circular dependency: {' -> '.join(cycle)}")
            elif dep not in state:
                visit(dep, path + [dep])
        state[node] = "done"

    for node in graph:
        if node not in state:
            visit(node, [node])


def main():
    if len(sys.argv) != 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        plan = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    except (OSError, ValueError) as err:
        print(f"BLOCKED: cannot read plan as JSON: {err}")
        return 2

    findings = []
    tasks = check_structure(plan, findings)
    if isinstance(plan, dict):
        check_references(plan, tasks, repo_root(), findings)
    check_dependencies(tasks, findings)

    for finding in findings:
        print(finding)
    print(f"{'FAIL' if findings else 'PASS'}: {len(findings)} finding(s) for conditions 1, 2 and 9")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
