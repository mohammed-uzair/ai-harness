"""Checks a sub-agent's shell call. Reads the PreToolUse input from stdin.

Exit 3: it would start a build. Exit 4: it would push, or open or merge a pull request.
What counts as a build comes from HARNESS_BUILDERS, one per line: a program, optionally followed
by words that must appear among its arguments in that order ("npm run"). verify.sh always counts.

It also prints the command, with continued lines joined, for the caller's own checks.
"""

import json
import os
import re
import shlex
import sys

BUILDERS = [["verify.sh"]] + [line.split() for line in os.environ.get("HARNESS_BUILDERS", "").splitlines() if line.split()]
SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "fish"}
# Words that may stand in front of the program that really runs.
PREFIXES = {
    "if", "then", "elif", "else", "while", "until", "do", "!", "{", "}",
    "env", "nohup", "time", "timeout", "exec", "command", "builtin", "xargs",
    "sudo", "nice", "caffeinate", "source", ".", "npx", "bunx", "pnpx", "setsid", "stdbuf", "watch",
}
# Options of these that take a value, so the word after them is not the program: "env -u NAME make".
PREFIX_VALUES = {
    "env": {"-u", "-C"}, "sudo": {"-u", "-g", "-p", "-h"}, "timeout": {"-s", "-k"}, "nice": {"-n"}, "watch": {"-n"},
    "xargs": {"-I", "-J", "-n", "-P", "-L", "-s", "-d", "-E", "-R"}, "caffeinate": {"-t", "-w"}, "npx": {"-p", "--package"},
}
# Programs that run another one: "uv run pytest" is pytest.
RUNNERS = {"uv": "run", "poetry": "run", "pipenv": "run", "hatch": "run", "bundle": "exec", "pnpm": "exec", "npm": "exec", "yarn": "exec"}
# git options that take a value, so the word after them is not the command.
GIT_VALUES = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"}

BUILD, PUBLISH = 3, 4


def builder(word, args=()):
    name = re.sub(r"^python[\d.]+$", "python", os.path.basename(word))
    for first, *rest in BUILDERS:
        left = iter(args)
        # N=npm; $N test. A variable in front hides the program, so its words decide.
        if (name == first or (rest and name.startswith("$"))) and all(part in left for part in rest):
            return True
    return False


def words_after_options(args, with_value):
    words, value_next = [], False
    for arg in args:
        if value_next:
            value_next = False
        elif arg in with_value:
            value_next = True
        elif not arg.startswith("-"):
            words.append(arg)
    return words


def publishes(name, args):
    """True for a git push, and for a gh call that opens or merges a pull request, also through its API."""
    hidden = name.startswith("$")
    if (name == "git" or hidden) and words_after_options(args, GIT_VALUES)[:1] == ["push"]:
        return True
    if name != "gh" and not hidden:
        return False
    words = words_after_options(args, {"-R", "--repo"})
    if words[:1] == ["pr"]:
        return words[1:2] in (["create"], ["new"], ["merge"])
    if words[:1] == ["api"]:
        text = " ".join(args)
        writes = re.search(r"(^|\s)(-[fFX]|--(raw-)?field|--method|--input)", text)
        target = (r"/pulls(/\d+/merge)?(\s|$)|/merges(\s|$)|/git/refs|/contents/"
                  r"|(create|merge)PullRequest|enablePullRequestAutoMerge|createCommitOnBranch|(create|update)Ref")
        return bool(writes and re.search(target, text))
    return False


def split_lines(text):
    """Turns unquoted newlines into ';', so each line is its own command."""
    out, quote, escaped = [], "", False
    for char in text:
        if escaped:
            escaped = False
            if char == "\n":
                out.pop()
                continue
        elif char == "\\" and quote != "'":
            escaped = True
        elif quote:
            if char == quote:
                quote = ""
        elif char in "'\"":
            quote = char
        elif char == "\n":
            char = ";"
        out.append(char)
    return "".join(out)


def refused(text, depth=0):
    """The exit code for a command line, 0 when it may run."""
    if depth > 4:
        return BUILD
    lexer = shlex.shlex(split_lines(text.replace("`", ";")), posix=True, punctuation_chars=True)
    lexer.whitespace_split = True
    lexer.commenters = ""
    try:
        tokens = list(lexer)
    except ValueError:
        # Not readable as shell words, for example an apostrophe in a heredoc: any mention counts.
        if any(re.search(r"\b.*\b".join(map(re.escape, words)) + r"(\W|$)", text) for words in BUILDERS):
            return BUILD
        published = r"\bgh\s[^\n;|&]*\bpr\s+(-\S+\s+\S+\s+)?(create|new|merge)\b|\bgit\s[^\n;|&]*\bpush\b"
        return PUBLISH if re.search(published, text) else 0
    commands = [[]]
    for token in tokens:
        if token and set(token) <= set(";&|()"):
            commands.append([])
            continue
        commands[-1].append(token)
        # Command substitution inside a quoted string.
        for inner in re.findall(r"\$\((.*)\)", token, re.S):
            if code := refused(inner, depth + 1):
                return code
    return next(filter(None, (command(words, depth) for words in commands)), 0)


def command(words, depth):
    index, wrapped, front = 0, False, ""
    while index < len(words):
        word, name = words[index], os.path.basename(words[index])
        assignment = re.match(r"[A-Za-z_]\w*=(.*)", word, re.S)
        if assignment:
            # V=path/verify.sh; "$V" quick
            if builder(assignment.group(1)):
                return BUILD
        elif builder(word, words[index + 1:]):
            return BUILD
        elif name in PREFIXES:
            wrapped, front = True, name
        elif word in PREFIX_VALUES.get(front, ()):
            index += 1
        elif RUNNERS.get(name) and words[index + 1:index + 2] == [RUNNERS[name]]:
            wrapped, front = True, name
            index += 1
        elif not (wrapped and re.match(r"-|\d+[smhd]?$", word)):
            break
        index += 1
    if index >= len(words):
        return 0
    program, args = words[index], words[index + 1:]
    name = os.path.basename(program)
    if publishes(name, args):
        return PUBLISH
    if name == "eval":
        return refused(" ".join(args), depth + 1)
    if name in SHELLS:
        for position, arg in enumerate(args):
            if re.match(r"-[a-z]*c[a-z]*$", arg):
                return refused(" ".join(args[position + 1:position + 2]), depth + 1)
        return BUILD if any(builder(arg) for arg in args) else 0
    if name == "find":
        for position, arg in enumerate(args):
            if arg in ("-exec", "-execdir", "-ok", "-okdir"):
                if code := command(args[position + 1:], depth):
                    return code
    return 0


call = json.load(sys.stdin)
line = call.get("tool_input", {}).get("command", "")
sys.stdout.write(line.replace("\\\n", " "))
# Only calls from inside a sub-agent carry agent_id.
if call.get("agent_id"):
    sys.exit(refused(line))
