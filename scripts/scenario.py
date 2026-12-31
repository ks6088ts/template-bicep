#!/usr/bin/env python3
"""Scaffold, document, and validate Bicep scenarios. Rules are described in AGENTS.md."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import date
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parent.parent
REPOSITORY = "ks6088ts/template-bicep"
SCENARIOS = Path("infra/scenarios")
SCAFFOLD_SOURCE = "resource_group"
SCENARIO_FILES = ("main.bicep", "main.bicepparam", "main.json", "README.md")
SECTIONS = ("FUNCTIONS", "TYPES", "PARAMETERS", "VARIABLES", "EXISTING RESOURCES", "RESOURCES", "OUTPUTS")
# Changes to these paths can alter the result of every scenario.
SHARED_PATHS = ("bicepconfig.json", "Makefile", "scripts/", ".github/workflows/test.yml")
MAX_DEFAULT_LENGTH = 120

README_TEMPLATE = """---
title: {title} Scenario
description: {description}
ms.date: {today}
---

# {title} Scenario

{description}

## Overview

This scenario targets the subscription scope and composes the reusable modules listed under [Architecture](#architecture).

## Parameters

<!-- BEGIN GENERATED: parameters -->
<!-- END GENERATED: parameters -->

## Outputs

<!-- BEGIN GENERATED: outputs -->
<!-- END GENERATED: outputs -->

## Usage

```bash
make deploy SCENARIO={name}
```

## Architecture

<!-- BEGIN GENERATED: architecture -->
<!-- END GENERATED: architecture -->
"""


class ScenarioError(Exception):
    pass


def scenario_names(root: Path) -> list[str]:
    return sorted(path.name for path in (root / SCENARIOS).iterdir() if path.is_dir())


# ---- dependency graph ----


def references(bicep_file: Path) -> set[Path]:
    """Return every local Bicep file that is used or imported, directly or transitively."""
    found: set[Path] = set()
    pending = [bicep_file.resolve()]
    while pending:
        current = pending.pop()
        for target in re.findall(r"'(\.{1,2}/[^'\n]+\.bicep)'", current.read_text()):
            path = (current.parent / target).resolve()
            if path not in found and path.is_file():
                found.add(path)
                pending.append(path)
    return found


def affected_scenarios(root: Path, changed: list[str]) -> list[str]:
    names = scenario_names(root)
    if any(path == shared or (shared.endswith("/") and path.startswith(shared)) for path in changed for shared in SHARED_PATHS):
        return names
    changed_paths = {(root / path).resolve() for path in changed}
    affected = []
    for name in names:
        directory = root / SCENARIOS / name
        inputs = {(directory / file).resolve() for file in SCENARIO_FILES if file != "README.md"}
        if changed_paths & (inputs | references(directory / "main.bicep")):
            affected.append(name)
    return affected


# ---- documentation ----


def literal(value: object) -> str:
    """Render an ARM default value in Bicep syntax."""
    if isinstance(value, bool):
        return str(value).lower()
    if value is None:
        return "null"
    if isinstance(value, str):
        if value.startswith("[") and not value.startswith("[[") and value.endswith("]"):
            parameter = re.fullmatch(r"\[parameters\('(\w+)'\)\]", value)
            return parameter.group(1) if parameter else value[1:-1]
        return "'" + value.replace("'", "\\'") + "'"
    if isinstance(value, list):
        return "[" + ", ".join(map(literal, value)) + "]"
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{key}: {literal(item)}" for key, item in value.items()) + " }" if value else "{}"
    return str(value)


def resolve(template: dict, node: dict) -> dict:
    while "$ref" in node:
        node = template["definitions"][node["$ref"].removeprefix("#/definitions/")]
    return node


def type_name(template: dict, node: dict) -> str:
    if "$ref" in node:
        name = node["$ref"].rsplit("/", 1)[-1].rsplit(".", 1)[-1]
    elif node["type"] == "array" and "items" in node:
        name = type_name(template, node["items"]) + "[]"
    else:
        name = node["type"]
    return name + ("?" if node.get("nullable") else "")


def describe(template: dict, node: dict) -> str:
    text = " ".join(node.get("metadata", {}).get("description", "").split())
    if text and not text.endswith("."):
        text += "."
    resolved = resolve(template, node)
    if "allowedValues" in resolved:
        text += " Allowed: " + ", ".join(f"`{literal(value)}`" for value in resolved["allowedValues"]) + "."
    element = resolve(template, resolved.get("items", resolved))
    if "properties" in element:
        fields = (f"`{key}{'?' if value.get('nullable') else ''}`" for key, value in element["properties"].items())
        text += " Fields: " + ", ".join(fields) + "."
    return text


def default(node: dict) -> str:
    if "defaultValue" not in node:
        return "_(optional)_" if node.get("nullable") else "_(required)_"
    text = literal(node["defaultValue"])
    return f"`{text}`" if len(text) <= MAX_DEFAULT_LENGTH else "_(see `main.bicep`)_"


def table(header: list[str], rows: list[list[str]]) -> str:
    if not rows:
        return "_None._"
    escaped = [[cell.replace("|", "\\|") for cell in row] for row in rows]
    return "\n".join("| " + " | ".join(row) + " |" for row in [header, ["---"] * len(header), *escaped])


def architecture(root: Path, name: str) -> str:
    modules = sorted(path.parent.name for path in references(root / SCENARIOS / name / "main.bicep"))
    lines = ["```text", "infra/"]
    if modules:
        lines.append("├── modules/")
        lines += [f"│   {'└' if module == modules[-1] else '├'}── {module}/main.bicep" for module in modules]
    lines += ["└── scenarios/", f"    └── {name}/"]
    lines += [f"        {'└' if file == SCENARIO_FILES[-1] else '├'}── {file}" for file in SCENARIO_FILES]
    return "\n".join([*lines, "```"])


def replace_block(text: str, block: str, content: str, source: str) -> str:
    begin, end = f"<!-- BEGIN GENERATED: {block} -->", f"<!-- END GENERATED: {block} -->"
    if text.count(begin) != 1 or text.count(end) != 1 or text.index(begin) > text.index(end):
        raise ScenarioError(f"{source}: expected exactly one '{begin}' ... '{end}' block")
    return text[: text.index(begin)] + f"{begin}\n{content}\n" + text[text.index(end) :]


def front_matter(text: str, key: str, source: str) -> str:
    match = re.match(r"---\n(.*?)\n---\n", text, re.S)
    value = re.search(rf"^{key}: *(\S.*)$", match.group(1), re.M) if match else None
    if not value:
        raise ScenarioError(f"{source}: front matter must define '{key}'")
    return value.group(1).strip().strip("\"'")


def scenario_readme(root: Path, name: str, template: dict) -> str:
    source = SCENARIOS / name / "README.md"
    text = (root / source).read_text()
    parameters = [
        [f"`{key}`", f"`{type_name(template, node)}`", default(node), describe(template, node)]
        for key, node in template.get("parameters", {}).items()
    ]
    outputs = [
        [f"`{key}`", f"`{type_name(template, node)}`", describe(template, node)]
        for key, node in template.get("outputs", {}).items()
    ]
    text = replace_block(text, "parameters", table(["Parameter", "Type", "Default", "Description"], parameters), str(source))
    text = replace_block(text, "outputs", table(["Output", "Type", "Description"], outputs), str(source))
    return replace_block(text, "architecture", architecture(root, name), str(source))


def root_readme(root: Path) -> str:
    rows = []
    for name in scenario_names(root):
        source = SCENARIOS / name / "README.md"
        raw = f"https://raw.githubusercontent.com/{REPOSITORY}/refs/heads/main/{SCENARIOS.as_posix()}/{name}/main.json"
        rows.append(
            [
                f"[{name}](./{source.as_posix()})",
                front_matter((root / source).read_text(), "description", str(source)),
                "[![Deploy to Azure](https://aka.ms/deploytoazurebutton)]"
                f"(https://portal.azure.com/#create/Microsoft.Template/uri/{quote(raw, safe='')})",
            ]
        )
    text = (root / "README.md").read_text()
    return replace_block(text, "scenarios", table(["Scenario", "Overview", "Deploy To Azure"], rows), "README.md")


def documents(root: Path, templates: dict[str, dict]) -> dict[Path, str]:
    result = {SCENARIOS / name / "README.md": scenario_readme(root, name, template) for name, template in templates.items()}
    result[Path("README.md")] = root_readme(root)
    return result


# ---- validation ----


def check_source(path: Path, text: str) -> list[str]:
    """Check rules that the Bicep compiler and linter do not cover."""
    errors = []
    sections = re.findall(r"^// -+\n//    (.+)\n// -+$", text, re.M)
    if [section for section in SECTIONS if section in sections] != sections:
        errors.append(f"{path}: sections must be unique and ordered as {', '.join(SECTIONS)}; found {', '.join(sections)}")
    if SCENARIOS not in path.parents:
        return errors
    if not text.startswith("targetScope = 'subscription'\n"):
        errors.append(f"{path}: scenarios must start with targetScope = 'subscription'")
    for symbol in re.findall(r"^resource (\w+) '[^']+' = ", text, re.M):
        errors.append(f"{path}: resource '{symbol}' must be created by a module under infra/modules")
    modules = re.split(r"^module ", text, flags=re.M)[1:]
    for block in modules:
        if not re.search(r"^ +name: naming\.deploymentName\(name, ", block, re.M):
            errors.append(f"{path}: module '{block.split()[0]}' must be named with naming.deploymentName(name, '<component>')")
    required = ["name", "location"] + (["tags"] if modules else [])
    for parameter in required:
        if not re.search(rf"^param {parameter} ", text, re.M):
            errors.append(f"{path}: parameter '{parameter}' is required")
    return errors


def check_descriptions(path: Path, template: dict) -> list[str]:
    return [
        f"{path}: {kind[:-1]} '{key}' needs @description"
        for kind in ("parameters", "outputs")
        for key, node in template.get(kind, {}).items()
        if not node.get("metadata", {}).get("description")
    ]


def run_bicep(root: Path, *arguments: str) -> list[str]:
    installed = Path.home() / ".azure/bin/bicep"
    bicep = os.environ.get("BICEP") or (str(installed) if installed.is_file() else "bicep")
    try:
        result = subprocess.run([bicep, *arguments], cwd=root, capture_output=True, text=True, check=False)
    except FileNotFoundError as error:
        raise ScenarioError("Bicep CLI not found. Run 'make install-bicep'.") from error
    output = (result.stdout + result.stderr).replace(f"{root}/", "")
    problems = [line for line in output.splitlines() if re.search(r" : (Error|Warning) ", line)]
    return problems or ([output.strip() or f"bicep {arguments[0]} failed"] if result.returncode else [])


def check(root: Path) -> list[str]:
    errors = []
    for name in scenario_names(root):
        if not re.fullmatch(r"[a-z][a-z0-9_]*", name):
            errors.append(f"{SCENARIOS / name}: use snake_case")
        errors += [
            f"{SCENARIOS / name / file}: file is missing"
            for file in SCENARIO_FILES
            if not (root / SCENARIOS / name / file).is_file()
        ]
    if errors:
        return errors

    sources = sorted(path.relative_to(root) for path in (root / "infra").rglob("*.bicep"))
    for path in sources:
        errors += check_source(path, (root / path).read_text())

    # Compile a copy so that the working tree stays untouched.
    with tempfile.TemporaryDirectory() as temporary:
        copy = Path(temporary).resolve()
        shutil.copytree(root / "infra", copy / "infra")
        shutil.copy(root / "bicepconfig.json", copy)
        problems = run_bicep(copy, "build", "--pattern", "infra/**/*.bicep")
        if problems:
            return errors + problems

        templates = {}
        for path in sources:
            compiled = copy / path.with_suffix(".json")
            template = json.loads(compiled.read_text())
            errors += check_descriptions(path, template)
            if SCENARIOS in path.parents:
                templates[path.parent.name] = template
                if compiled.read_bytes() != (root / path.with_suffix(".json")).read_bytes():
                    errors.append(f"{path.with_suffix('.json')}: out of date; run 'make docs'")

        for extension in ("bicep", "bicepparam"):
            errors += run_bicep(copy, "format", "--pattern", f"infra/**/*.{extension}")
            for path in sorted((root / "infra").rglob(f"*.{extension}")):
                relative = path.relative_to(root)
                if path.read_bytes() != (copy / relative).read_bytes():
                    errors.append(f"{relative}: not formatted; run 'make fix'")

        # Writes main.json next to main.bicepparam, so it must run after the templates are read.
        errors += run_bicep(copy, "build-params", "--pattern", "infra/scenarios/*/main.bicepparam")

    for path, expected in documents(root, templates).items():
        if (root / path).read_text() != expected:
            errors.append(f"{path}: generated blocks are out of date; run 'make docs'")
    return errors


# ---- commands ----


def new_scenario(root: Path, name: str, description: str) -> Path:
    if not re.fullmatch(r"[a-z][a-z0-9_]*", name):
        raise ScenarioError(f"'{name}' is not snake_case")
    target = root / SCENARIOS / name
    if target.exists():
        raise ScenarioError(f"{target.relative_to(root)} already exists")
    source = root / SCENARIOS / SCAFFOLD_SOURCE
    target.mkdir()
    shutil.copy(source / "main.bicep", target)
    parameters = (source / "main.bicepparam").read_text()
    parameters = re.sub(r"^param name = .*$", f"param name = '{name.replace('_', '')}'", parameters, flags=re.M)
    (target / "main.bicepparam").write_text(parameters)
    title = name.replace("_", " ").title()
    (target / "README.md").write_text(
        README_TEMPLATE.format(
            name=name,
            title=title,
            description=description or f"A Bicep scenario that provisions {title}",
            today=date.today().isoformat(),
        )
    )
    return target


def git_changes(root: Path, base: str) -> list[str]:
    command = ["git", "diff", "--name-only", "--no-renames", f"{base}...HEAD"]
    return subprocess.run(command, cwd=root, capture_output=True, text=True, check=True).stdout.splitlines()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    new = commands.add_parser("new", help="create a scenario skeleton")
    new.add_argument("name")
    new.add_argument("--description", default="")
    commands.add_parser("docs", help="regenerate README blocks from the compiled templates")
    commands.add_parser("check", help="validate conventions, formatting, and generated files")
    affected = commands.add_parser("affected", help="print scenarios to test as a JSON array")
    affected.add_argument("--base", help="only include scenarios affected since the merge base with this ref (all when empty)")
    arguments = parser.parse_args()

    try:
        if arguments.command == "new":
            print(f"Created {new_scenario(ROOT, arguments.name, arguments.description).relative_to(ROOT)}")
        elif arguments.command == "docs":
            templates = {
                name: json.loads((ROOT / SCENARIOS / name / "main.json").read_text()) for name in scenario_names(ROOT)
            }
            for path, text in documents(ROOT, templates).items():
                (ROOT / path).write_text(text)
        elif arguments.command == "affected":
            names = scenario_names(ROOT)
            print(json.dumps(affected_scenarios(ROOT, git_changes(ROOT, arguments.base)) if arguments.base else names))
        else:
            errors = check(ROOT)
            for error in errors:
                print(f"error: {error}", file=sys.stderr)
            if errors:
                return 1
            print(f"OK: {len(scenario_names(ROOT))} scenarios")
    except ScenarioError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
