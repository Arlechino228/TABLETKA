"""Resolve a successful build's immutable artifacts from the TABLETKA release workflow."""
import argparse
import json
import re
import subprocess

REPOSITORY = "Arlechino228/TABLETKA"
WORKFLOW_ID = 444556836
WORKFLOW_PATH = ".github/workflows/linux-update-package.yml"


def resolve(run, jobs, artifacts, platform):
    if (run["repository"]["full_name"], run["head_repository"]["full_name"],
        run["workflow_id"], run["path"], run["head_branch"], run["event"],
        run["status"]) != (
            REPOSITORY, REPOSITORY, WORKFLOW_ID, WORKFLOW_PATH, "main", "workflow_dispatch", "completed"
        ):
        raise ValueError("Source run must be a completed dispatch of the authorized main workflow")
    if run["conclusion"] not in ("success", "cancelled"):
        raise ValueError("Invalid source run conclusion")
    if run["conclusion"] == "cancelled":
        signing = [job["conclusion"] for job in jobs if job["name"] == "sign"]
        publishing = [job["conclusion"] for job in jobs if job["name"] == "publish"]
        if signing != ["cancelled"] or publishing not in (["cancelled"], ["skipped"]):
            raise ValueError("Cancelled source must have been interrupted at signing before publication")
        if any(job["conclusion"] not in ("success", "skipped")
               for job in jobs if job["name"] not in ("sign", "publish")):
            raise ValueError("Cancelled source contains incomplete or failed jobs")
    if not re.fullmatch(r"[a-f0-9]{40}", run["head_sha"]):
        raise ValueError("Invalid source workflow commit")
    successful = {job["name"]: job["id"] for job in jobs if job["conclusion"] == "success"}
    if not {"plan", "prepare"} <= successful.keys():
        raise ValueError("Source plan and candidate preparation must have succeeded")
    outputs = {"source": run["head_sha"], "linux_artifact": "", "windows_artifact": ""}
    attempt = run["run_attempt"]

    def artifact(name):
        matches = [item for item in artifacts if item["name"] == name and not item["expired"]]
        if len(matches) != 1 or not re.fullmatch(r"sha256:[a-f0-9]{64}", matches[0].get("digest") or ""):
            raise ValueError(f"Missing, expired, ambiguous or unhashed artifact: {name}")
        return str(matches[0]["id"])

    if platform != "windows":
        for distro in ("arch", "manjaro"):
            if not any(name.startswith(f"linux ({distro}, ") for name in successful):
                raise ValueError(f"Source Linux build/test job missing or unsuccessful: {distro}")
        outputs["linux_artifact"] = artifact(f"linux-manjaro-{attempt}")
    if platform != "linux":
        if "windows" not in successful:
            raise ValueError("Source Windows build/test job missing or unsuccessful")
        outputs["windows_artifact"] = artifact(f"windows-{attempt}")
    outputs["candidate_artifact"] = artifact(f"unsigned-candidate-{attempt}")
    return outputs, successful.get("windows")


def gh(endpoint, *options):
    return subprocess.check_output(["gh", "api", *options, f"repos/{REPOSITORY}/actions/{endpoint}"], text=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_id")
    parser.add_argument("platform", choices=("linux", "windows", "both"))
    args = parser.parse_args()
    if not re.fullmatch(r"[1-9][0-9]{0,19}", args.run_id):
        parser.error("Expected a numeric source run ID")
    try:
        run = json.loads(gh(f"runs/{args.run_id}"))
        if str(run["id"]) != args.run_id:
            raise ValueError("Source run ID mismatch")
        jobs = json.loads(gh(f"runs/{args.run_id}/attempts/{run['run_attempt']}/jobs?per_page=100"))["jobs"]
        artifacts = json.loads(gh(f"runs/{args.run_id}/artifacts?per_page=100"))["artifacts"]
        outputs, windows_job = resolve(run, jobs, artifacts, args.platform)
        if args.platform != "linux":
            log = gh(f"jobs/{windows_job}/logs", "--allow-escape-sequences")
            shas = set(re.findall(r"^\S+Z +WINDOWS_SOURCE: ([a-f0-9]{40})\s*$", log, re.MULTILINE))
            if len(shas) != 1:
                raise ValueError("Could not verify the Windows source SHA in the original build log")
            outputs["windows"] = shas.pop()
        for key, value in outputs.items():
            print(f"{key}={value}")
    except (ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Source run validation failed: {error}\n")


if __name__ == "__main__":
    main()
