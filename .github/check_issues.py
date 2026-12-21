"""Check implementation tickets before dispatch and on pull requests."""

import argparse
import json
import os
import re
import subprocess
import sys

REPO = os.environ.get("GH_REPO", "jasonwun/Reborn-Zune-Apple")
ISSUE = rf"(?:#|https://github\.com/{re.escape(REPO)}/issues/)([1-9][0-9]*)"
TICKET = r"(?:Implements:|Closes|Fixes|Resolves)"


def api(path, pages=False):
    command = ["gh", "api", f"repos/{REPO}/{path}"]
    if pages:
        command.extend(["--paginate", "--slurp"])
    data = json.loads(subprocess.check_output(command, timeout=60))
    return [entry for page in data for entry in page] if pages else data


def reference(value):
    match = re.fullmatch(ISSUE + r"\.?", value.strip(), re.I)
    if not match:
        raise ValueError("Use one local issue number or full issue URL per line.")
    return int(match[1])


def declarations(body):
    specs, tickets = [], []
    text = re.sub(r"<!--.*?(?:-->|\Z)", "", body, flags=re.S)
    fence = None
    for line in text.splitlines():
        if fence:
            if re.fullmatch(rf"{fence[0]}{{{len(fence)},}}", line.strip()):
                fence = None
            continue
        opening = re.match(r"^ {0,3}(`{3,}|~{3,})", line)
        if opening:
            fence = opening[1]
            continue
        field = re.match(rf"^ {{0,3}}(Spec:|{TICKET})\s+(.+)$", line, re.I)
        if field:
            target = specs if field[1].lower() == "spec:" else tickets
            target.append(reference(field[2]))
    if len(specs) != 1 or not tickets:
        raise ValueError("Provide one 'Spec: #<parent>' and at least one 'Closes #<child>' line.")
    return specs[0], sorted(set(tickets))


def product_path(path):
    return (path.startswith(("Sources/", "Tests/", "Apps/", "Plugins/"))
            or path.endswith((".swift", ".entitlements", ".xcodeproj/project.pbxproj"))
            or path in ("project.yml", "Package.resolved"))


def pull_request(number):
    pr = api(f"pulls/{number}")
    if os.getenv("PR_HEAD") and pr["head"]["sha"] != os.environ["PR_HEAD"]:
        raise ValueError("Pull request head changed. Check the latest run.")
    files = api(f"pulls/{number}/files?per_page=100", pages=True)
    if not files or len(files) != pr["changed_files"]:
        raise ValueError("Incomplete pull request file list.")
    if not any(product_path(path) for file in files
               for path in (file["filename"], file.get("previous_filename", ""))):
        print("No app, package or test changes.")
        return None
    return declarations(pr["body"] or "")


def open_issue(number):
    issue = api(f"issues/{number}")
    if "pull_request" in issue or issue["state"] != "open":
        raise ValueError(f"#{number} must be an open issue.")
    return issue


def check_ticket(spec, number):
    ticket = open_issue(number)
    body = ticket["body"] or ""
    parent = ticket.get("parent_issue_url")
    fallback = re.search(r"^Part of\s+(.+)$", body, re.I | re.M)
    if number == spec or (parent and parent != f"https://api.github.com/repos/{REPO}/issues/{spec}"):
        raise ValueError(f"#{number} does not belong to spec #{spec}.")
    if not parent and not fallback:
        raise ValueError(f"#{number} has no parent.")
    if fallback and reference(fallback[1]) != spec:
        raise ValueError(f"Conflicting parent for #{number}.")
    if not re.search(r"^#+ +Acceptance criteria[ \t]*\r?\n\s*[^#\s]", body, re.I | re.M):
        raise ValueError(f"#{number} needs acceptance criteria.")
    dependencies = api(f"issues/{number}/dependencies/blocked_by?per_page=100", pages=True)
    blockers = {item["number"] for item in dependencies if item["state"] != "closed"}
    for line in re.findall(r"^Blocked by:[ \t]*(.+)$", body, re.I | re.M):
        for value in line.split(","):
            blocker = reference(value)
            item = api(f"issues/{blocker}")
            if "pull_request" in item or item["state"] != "closed":
                blockers.add(blocker)
    return [f"#{number} blocked by #{blocker}" for blocker in sorted(blockers)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--pr", type=int)
    mode.add_argument("--spec", type=int)
    parser.add_argument("tickets", nargs="*", type=int)
    args = parser.parse_args()
    if args.pr is not None:
        if args.tickets:
            parser.error("--pr reads tickets from the pull request")
        links = pull_request(args.pr)
        if not links:
            return
        spec, tickets = links
    else:
        if not args.tickets:
            parser.error("Supply at least one child issue after the spec number")
        spec, tickets = args.spec, args.tickets

    parent = open_issue(spec)
    if not re.match(r"^Spec:\s+\S", parent["title"], re.I) and not re.search(
        r"^## Problem Statement\s*$", parent["body"] or "", re.M | re.I
    ):
        raise ValueError(f"#{spec} needs a spec title or Problem Statement heading.")
    errors = []
    for number in tickets:
        try:
            errors.extend(check_ticket(spec, number))
        except ValueError as error:
            errors.append(str(error))
    if errors:
        raise ValueError("\n".join(errors))
    print(f"Spec #{spec}, unblocked tickets {tickets}")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.SubprocessError) as error:
        sys.exit(f"Cannot verify implementation tickets: {error}")
