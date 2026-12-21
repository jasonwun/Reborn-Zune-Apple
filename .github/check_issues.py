"""Check implementation tickets before dispatch and on pull requests."""

import argparse
import json
import os
import re
import subprocess
import sys

REPO = os.environ.get("GH_REPO", "jasonwun/Reborn-Zune-Apple")
ISSUE = rf"(?:#|https://github\.com/{re.escape(REPO)}/issues/)([1-9][0-9]*)"
TICKET = r"(?:Implements:|Close[sd]?|Fix(?:es|ed)?|Resolve[sd]?)"


def api(path, pages=False):
    command = ["gh", "api", f"repos/{REPO}/{path}"]
    if pages:
        command.extend(["--paginate", "--slurp"])
    data = json.loads(subprocess.check_output(command, timeout=60))
    return [entry for page in data for entry in page] if pages else data


def parse_issue_number(value):
    match = re.fullmatch(ISSUE + r"\.?", value.strip(), re.I)
    if not match:
        raise ValueError("Use one local issue number or full issue URL per line.")
    return int(match[1])


def plain_lines(body):
    """Read top-level declarations, skipping template comments and code samples."""
    fence = None
    in_comment = False
    for line in (body or "").splitlines():
        if fence:
            if re.fullmatch(rf" {{0,3}}{fence[0]}{{{len(fence)},}}[ \t]*", line):
                fence = None
            continue
        if not in_comment:
            opening = re.match(r"^ {0,3}(`{3,}|~{3,})", line)
            if opening:
                fence = opening[1]
                continue
            if line.startswith(("    ", "\t")) or line.lstrip().startswith(">"):
                continue
        if in_comment:
            _, end, line = line.partition("-->")
            in_comment = not end
        while "<!--" in line:
            before, _, rest = line.partition("<!--")
            _, end, after = rest.partition("-->")
            in_comment = not end
            line = before + " " + after
        if line.strip():
            yield line.strip()
    if fence or in_comment:
        raise ValueError("Unclosed comment or code fence in ticket declarations.")


def has_section(lines, heading):
    inside = False
    for line in lines:
        if re.match(r"^#{1,2}(?:\s|$)", line):
            inside = line.lower() == "## " + heading
        elif inside and not re.match(r"^#{3,6}\s", line):
            content = re.sub(r"^(?:[-*+]|\d+[.)])(?:\s+|$)", "", line)
            content = re.sub(r"^\[[ xX]\]\s*", "", content)
            declaration = rf"(?:Part of|Blocked by:|Spec:|{TICKET})\s+{ISSUE}(?:,\s*{ISSUE})*\.?"
            if re.fullmatch(declaration, content, re.I):
                continue
            if re.search(r"\w", content):
                return True
    return False


def declarations(body):
    specs, tickets = [], []
    for line in plain_lines(body):
        field = re.match(rf"^(Spec:|{TICKET})\s+(#.*|https?://.*)$", line, re.I)
        if field:
            target = specs if field[1].lower() == "spec:" else tickets
            target.append(parse_issue_number(field[2]))
    if len(specs) != 1 or not tickets:
        raise ValueError("Provide one 'Spec: #<parent>' and at least one 'Closes #<child>' line.")
    return specs[0], sorted(set(tickets))


def product_path(path):
    return (path.startswith(("Sources/", "Tests/", "Apps/", "Plugins/"))
            or path.endswith((".swift", ".entitlements", ".xcodeproj/project.pbxproj"))
            or path in ("project.yml", "Package.resolved"))


def implementation_links_for_pr(number):
    pr = api(f"pulls/{number}")
    if os.getenv("PR_HEAD") and pr["head"]["sha"] != os.environ["PR_HEAD"]:
        raise ValueError("Pull request head changed. Check the latest run.")
    files = api(f"pulls/{number}/files?per_page=100", pages=True)
    latest = api(f"pulls/{number}")
    if (pr["head"]["sha"], pr["body"]) != (latest["head"]["sha"], latest["body"]):
        raise ValueError("Pull request changed while reading files. Retry on the latest revision.")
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


def check_parent(spec, ticket, lines):
    number = ticket["number"]
    parent = ticket.get("parent_issue_url")
    expected = f"https://api.github.com/repos/{REPO}/issues/{spec}"
    if number == spec or (parent and parent.lower() != expected.lower()):
        raise ValueError(f"#{number} does not belong to spec #{spec}.")
    written = [line for line in lines if line.lower().startswith(("part of #", "part of https://"))]
    if not parent and (not written or lines[0] != written[0]):
        raise ValueError(f"#{number} has no parent.")
    if written and (len(written) != 1 or parse_issue_number(written[0][8:]) != spec):
        raise ValueError(f"Conflicting parent for #{number}.")


def open_blockers(ticket, lines):
    number = ticket["number"]
    dependencies = api(f"issues/{number}/dependencies/blocked_by?per_page=100", pages=True)
    blockers = {item["number"] for item in dependencies if item["state"] != "closed"}
    summary = ticket.get("issue_dependencies_summary")
    if summary and (summary["blocked_by"] != len(blockers)
                    or summary["total_blocked_by"] != len(dependencies)):
        raise ValueError(f"Inconsistent dependency list for #{number}. Check issue access.")
    for line in lines:
        if line.lower().startswith("blocked by:"):
            for value in line.split(":", 1)[1].split(","):
                blocker = parse_issue_number(value)
                item = api(f"issues/{blocker}")
                if "pull_request" in item or item["state"] != "closed":
                    blockers.add(blocker)
    return sorted(blockers)


def check_ticket(spec, number):
    ticket = open_issue(number)
    lines = list(plain_lines(ticket["body"]))
    check_parent(spec, ticket, lines)
    if not has_section(lines, "acceptance criteria"):
        raise ValueError(f"#{number} needs acceptance criteria.")
    return [f"#{number} blocked by #{blocker}" for blocker in open_blockers(ticket, lines)]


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
        links = implementation_links_for_pr(args.pr)
        if not links:
            return
        spec, tickets = links
    else:
        if not args.tickets:
            parser.error("Supply at least one child issue after the spec number")
        spec, tickets = args.spec, args.tickets

    parent = open_issue(spec)
    if not re.match(r"^Spec:\s+\S", parent["title"], re.I) and not has_section(
        list(plain_lines(parent["body"])), "problem statement"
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
