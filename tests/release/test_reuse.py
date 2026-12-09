import copy
from pathlib import Path
import re
import sys
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/release"))
from reuse import resolve, REPOSITORY, WORKFLOW_ID, WORKFLOW_PATH


def condition(job, platform, linux, windows, *, reuse="", prepare="success",
              sign="success", plan="success", cancelled=False):
    workflow = (ROOT / WORKFLOW_PATH).read_text()
    block = re.search(rf"^  {job}:\n(.*?)(?=^  \w+:|\Z)", workflow, re.M | re.S)[1]
    expression = re.search(r"^    if: >-\n *\$\{\{\s*(.*?)\s*\}\}", block, re.M | re.S)[1]
    assert "!cancelled()" in expression
    expression = " ".join(expression.split()).replace("!cancelled()", "not cancelled").replace(
        "&&", "and").replace("||", "or")
    needs = {
        name: SimpleNamespace(result=result) for name, result in
        (("plan", plan), ("linux", linux), ("windows", windows), ("prepare", prepare), ("sign", sign))
    }
    needs["plan"].outputs = SimpleNamespace(platform=platform)
    return eval(expression, {"__builtins__": {}}, {
        "cancelled": cancelled, "needs": SimpleNamespace(**needs),
        "inputs": SimpleNamespace(reuse_run_id=reuse, mode="Publish release"),
        "github": SimpleNamespace(ref="refs/heads/main"),
    })


class ReleaseGates(unittest.TestCase):
    def test_platform_matrix_and_reuse(self):
        for platform, linux, windows, reuse in (
            ("linux", "success", "skipped", ""), ("windows", "skipped", "success", ""),
            ("both", "success", "success", ""), ("windows", "skipped", "skipped", "123")
        ):
            with self.subTest(platform=platform, reuse=reuse):
                for job in ("prepare", "sign", "publish"):
                    self.assertTrue(condition(job, platform, linux, windows, reuse=reuse))
                    self.assertFalse(condition(job, platform, linux, windows, reuse=reuse, cancelled=True))

    def test_failed_or_missing_dependencies(self):
        self.assertFalse(condition("prepare", "windows", "skipped", "failure"))
        self.assertFalse(condition("prepare", "both", "success", "skipped"))
        self.assertFalse(condition("prepare", "windows", "skipped", "success", reuse="123"))
        self.assertFalse(condition("sign", "windows", "skipped", "success", prepare="failure"))
        self.assertFalse(condition("publish", "windows", "skipped", "success", sign="skipped"))


class SourceRun(unittest.TestCase):
    def setUp(self):
        self.run = {
            "repository": {"full_name": REPOSITORY}, "head_repository": {"full_name": REPOSITORY},
            "head_branch": "main", "head_sha": "a" * 40, "workflow_id": WORKFLOW_ID,
            "path": WORKFLOW_PATH, "event": "workflow_dispatch", "status": "completed",
            "conclusion": "success", "run_attempt": 1,
        }
        self.jobs = [
            {"name": name, "id": index, "conclusion": "success"} for index, name in enumerate(
                ("plan", "prepare", "windows", "linux (arch, image)", "linux (manjaro, image)"), 1)
        ]
        self.artifacts = [
            {"id": index, "name": name, "expired": False, "digest": "sha256:" + "f" * 64}
            for index, name in enumerate(("windows-1", "linux-manjaro-1", "unsigned-candidate-1"), 1)
        ]

    def test_resolves_immutable_artifact_ids(self):
        for platform, linux, windows in (("linux", "2", ""), ("windows", "", "1"), ("both", "2", "1")):
            result, _ = resolve(self.run, self.jobs, self.artifacts, platform)
            self.assertEqual((result["linux_artifact"], result["windows_artifact"], result["candidate_artifact"]),
                             (linux, windows, "3"))

    def test_rejects_untrusted_or_unusable_runs(self):
        for changes in ({"head_repository": {"full_name": "fork/TABLETKA"}}, {"head_branch": "topic"},
                        {"workflow_id": 1}, {"conclusion": "failure"}, {"event": "pull_request"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                resolve({**self.run, **changes}, self.jobs, self.artifacts, "windows")
        self.jobs[2]["conclusion"] = "skipped"
        with self.assertRaises(ValueError):
            resolve(self.run, self.jobs, self.artifacts, "windows")
        self.jobs[2]["conclusion"] = "success"
        artifacts = copy.deepcopy(self.artifacts)
        artifacts[0]["expired"] = True
        with self.assertRaises(ValueError):
            resolve(self.run, self.jobs, artifacts, "windows")
