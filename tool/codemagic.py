#!/usr/bin/env python3
"""Codemagic from a cloud session. The environment's network secret adds the API token to each request; it's never read here.

  CODEMAGIC_APP_ID=<id> tool/codemagic.py start <workflow id> <branch>   prints the build id
  tool/codemagic.py wait <build id>                                      until it ends; lists the failed steps
  tool/codemagic.py files <build id> <folder>                            downloads and unpacks the artifacts (pictures)
"""
import json
import os
import subprocess
import sys
import time
import zipfile

API = "https://api.codemagic.io/builds"
DONE = {"finished", "failed", "canceled", "timeout", "skipped", "warning"}


def curl(*args):
    run = subprocess.run(["curl", "-sS", "-m", "60", *args], capture_output=True, text=True, check=True)
    return json.loads(run.stdout)


def build(build_id):
    return curl(f"{API}/{build_id}")["build"]


def start(workflow, branch):
    body = {"appId": os.environ["CODEMAGIC_APP_ID"], "workflowId": workflow, "branch": branch}
    print(curl("-X", "POST", "-H", "Content-Type: application/json", "-d", json.dumps(body), API)["buildId"])


def wait(build_id):
    while True:
        try:
            b = build(build_id)
        except (subprocess.CalledProcessError, ValueError, KeyError) as error:
            print("asking again:", type(error).__name__, file=sys.stderr)
            time.sleep(60)
            continue
        if b["status"] in DONE:
            break
        time.sleep(60)
    print(b["status"], b.get("version"), b.get("index"), (b.get("commit") or {}).get("hash"), b.get("message"))
    for step in b.get("buildActions", []):
        if step.get("status") not in ("success", "skipped"):
            print(" ", step["name"], step.get("status"))
            for sub in step.get("subactions", []):
                print("   ", sub.get("status"), sub.get("logUrl"))
    sys.exit(b["status"] != "finished")


def files(build_id, folder):
    os.makedirs(folder, exist_ok=True)
    for artifact in build(build_id).get("artefacts", []):
        path = os.path.join(folder, os.path.basename(artifact["name"]))
        subprocess.run(["curl", "-sSL", "-m", "120", "-o", path, artifact["url"]], check=True)
        if zipfile.is_zipfile(path) and path.endswith(".zip"):
            zipfile.ZipFile(path).extractall(folder)
        print(path)


if __name__ == "__main__":
    commands = {"start": (start, 2), "wait": (wait, 1), "files": (files, 2)}
    name, args = (sys.argv[1] if len(sys.argv) > 1 else ""), sys.argv[2:]
    if name not in commands or len(args) != commands[name][1]:
        sys.exit(__doc__)
    commands[name][0](*args)
