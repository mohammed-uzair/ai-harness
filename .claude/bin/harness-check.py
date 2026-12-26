#!/usr/bin/env python3
"""Checks the harness itself, so that no page sends an agent off track.

- every skill: frontmatter, length, links, named agents, its row in the skill register
- every agent: the model and effort that .claude/config.sh asks for, and that the skills it preloads exist
- every page: files it names exist, and code samples still match the file they were taken from
- every page in .claude/docs is named by another page

Usage: harness-check.py [skill-name ...]      exit 1 if anything fails
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HOME = ROOT / ".claude"
SKILLS = HOME / "skills"
REGISTER = HOME / "docs/skills-register.md"
MAX_LINES = 120            # skills are loaded next to a ticket, so they stay short
MAX_REFERENCE_LINES = 300
# Names the agent tool uses for its own commands.
BUILT_IN = {"status", "review", "init", "help", "clear", "model", "config", "agents", "skills", "run", "loop",
            "simplify", "code-review", "security-review", "ship", "steward", "schedule"}
# Untracked by design, so they may be absent.
LOCAL = (".claude/local", ".claude/secrets", ".claude/settings.local.json")


def setting(name):
    match = re.search(rf'^{name}="([^"]*)"', (HOME / "config.sh").read_text(), re.M)
    return match.group(1) if match else ""


def frontmatter(text):
    match = re.match(r"---\n(.*?)\n---\n(.*)", text, re.S)
    if not match:
        return {}, text
    return dict(re.findall(r"^([\w-]+): *(.*)$", match.group(1), re.M)), match.group(2)


def check_skill(folder):
    file = folder / "SKILL.md"
    if not file.exists():
        return ["no SKILL.md"]
    bad = []
    meta, body = frontmatter(file.read_text())
    name, description = meta.get("name", ""), meta.get("description", "")
    if name != folder.name:
        bad.append(f"name '{name}' differs from the folder")
    if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", name) or len(name) > 64:
        bad.append("name format")
    if name in BUILT_IN:
        bad.append("name collides with a built-in command")
    if "disable-model-invocation" in meta:
        bad.append("'disable-model-invocation' hides the skill from agents; remove it")
    if not description or len(description) > 1024 or "<" in description:
        bad.append("description missing, too long, or has tags")
    if "Use when" not in description:
        bad.append("description doesn't say when to use it ('Use when ...')")
    if re.match(r"(I |You |We )", description):
        bad.append("description must be in third person")
    lines = body.count("\n")
    if lines > MAX_LINES:
        bad.append(f"body has {lines} lines, limit {MAX_LINES}")
    if re.search(r"\b(TODO|TBD|FIXME)\b", body):
        bad.append("placeholder text")
    for link in re.findall(r"\]\(([^)#:]+)\)", body):
        if not (folder / link).exists():
            bad.append(f"broken link {link}")
    for agent in set(re.findall(r"`([\w-]+)` agent", body)):
        if not (HOME / f"agents/{agent}.md").exists():
            bad.append(f"unknown agent {agent}")
    for file in folder.rglob("*.md"):
        if file.name == "SKILL.md":
            continue
        rel, text = file.relative_to(folder).as_posix(), file.read_text()
        count = text.count("\n")
        if rel not in body:
            bad.append(f"{rel} is not linked from SKILL.md")
        if count > MAX_REFERENCE_LINES:
            bad.append(f"{rel} has {count} lines, limit {MAX_REFERENCE_LINES}")
        if re.search(r"\]\([^):]+\.md\)", text):
            bad.append(f"{rel} links to further files; keep references one level deep")
    if f"| `{name}` |" not in (REGISTER.read_text() if REGISTER.exists() else ""):
        bad.append("not justified in .claude/docs/skills-register.md")
    return bad


def check_agent(file):
    meta = frontmatter(file.read_text())[0]
    bad = [f"frontmatter '{key}' must be '{wanted}'"
           for key, wanted in (("model", setting("AGENT_MODEL")), ("effort", setting("AGENT_EFFORT")))
           if wanted and meta.get(key, "").strip() != wanted]
    if meta.get("name") != file.stem:
        bad.append("name differs from the file")
    bad += [f"preloads the skill '{skill}', which doesn't exist"
            for skill in re.findall(r"[\w-]+", meta.get("skills", "")) if not (SKILLS / skill / "SKILL.md").exists()]
    return bad


def check_page(text):
    """A path in backticks must exist. A sample is such a path with a code block right under it: each line must still be in the file."""
    folders = sorted(p.name for p in ROOT.iterdir() if p.is_dir() and p.name != ".git")
    known = "|".join(map(re.escape, folders))
    for path in sorted(set(re.findall(rf"`(?:\$H/)?((?:{known})/[\w./-]+)(?=[`\s,:])", text))):
        if "..." not in path and not path.startswith(LOCAL) and not (ROOT / path).exists():
            yield f"missing file {path}"
    for path, code in re.findall(r"`([\w./-]+\.\w+)`\n```\w*\n(.*?)```", text, re.S):
        file = ROOT / path
        source = {re.sub(r"\s+", "", line) for line in file.read_text().splitlines()} if file.is_file() else set()
        for line in code.splitlines():
            squeezed = re.sub(r"\s+", "", line)
            if squeezed and not re.fullmatch(r"(//|#|--)?\.\.\.", squeezed) and squeezed not in source:
                yield f"sample differs from {path}: {line.strip()[:80]}"
                break


def report(label, problems):
    print(f"{'FAIL' if problems else 'ok  '} {label}" + "".join(f"\n       - {p}" for p in problems))
    return bool(problems)


chosen = sys.argv[1:]
failed = False
for skill in chosen or sorted(p.name for p in SKILLS.iterdir() if p.is_dir()):
    failed |= report(f"skill {skill}", check_skill(SKILLS / skill))
if not chosen:
    for agent in sorted((HOME / "agents").glob("*.md")):
        failed |= report(f"agent {agent.stem}", check_agent(agent))
    pages = {page: page.read_text() for page in [ROOT / "CLAUDE.md", *sorted(HOME.rglob("*.md"))]
             if page.exists() and not {"local", "secrets"} & set(page.relative_to(ROOT).parts)}
    for page, text in pages.items():
        problems = list(check_page(text))
        if page.parent == HOME / "docs" and not any(page.name in other for key, other in pages.items() if key != page):
            problems.append("no other page names it, so nobody finds it")
        failed |= report(page.relative_to(ROOT).as_posix(), problems)
sys.exit(failed)
