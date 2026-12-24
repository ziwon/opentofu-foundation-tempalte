"""Contexts let recipes take <group> <stack> and show what a command will touch before it runs."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

from test_preflight import CONFIGURED, FAKE_CLI, aws

ROOT = Path(__file__).resolve().parents[1]
AWS_DEPLOYMENTS = ("dev/aws/network/core", "stage/aws/network/core", "prod/aws/network/core",
                   "org/aws/identity/identity-center", "identity/aws/identity/identity-center")
DEPLOYMENTS = (*AWS_DEPLOYMENTS, "dev/gcp/network/core", "dev/local/foundation/catalog")
AWS_PROFILE_OVERRIDES = (
    "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN",
    "AWS_ACCESS_KEY", "AWS_SECRET_KEY", "AWS_SECURITY_TOKEN",
    "AWS_WEB_IDENTITY_TOKEN_FILE", "AWS_ROLE_ARN",
)
AWS_DEV = "DEPLOY_ENV=dev\nDEPLOY_CLOUD=aws\nAWS_PROFILE=sandbox\nAWS_REGION=us-east-1\n"
LOCAL_DEV = "DEPLOY_ENV=dev\nDEPLOY_CLOUD=local\n"


class ContextTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.temporary = Path(temporary.name)
        self.repository = self.temporary / "repository"
        shutil.copytree(ROOT / "tools", self.repository / "tools", ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copy(ROOT / "justfile", self.repository / "justfile")
        for example in ROOT.glob(".env.*.example"):
            shutil.copy(example, self.repository / example.name)
        for deployment in DEPLOYMENTS:
            source, target = ROOT / "live" / deployment, self.repository / "live" / deployment
            target.mkdir(parents=True)
            for name in ("terraform.tfvars.json", "backend.tf"):
                text = (source / name).read_text()
                for placeholder, value in CONFIGURED.items():
                    text = text.replace(placeholder, value)
                (target / name).write_text(re.sub(r"REPLACE_ME_\w+", "configuredstate", text))
        self.bin = self.temporary / "bin"
        self.bin.mkdir()
        (self.bin / "sh").symlink_to("/bin/sh")
        (self.bin / "python3").symlink_to(sys.executable)
        self.fake(aws())
        tofu = self.bin / "tofu"
        tofu.write_text('#!/bin/sh\necho "$AWS_PROFILE" "$@"\n')
        tofu.chmod(0o755)

    def context(self, name, text):
        (self.repository / f".env.{name}").write_text(text)

    def fake(self, clis):
        for name, responses in clis.items():
            fake = self.bin / name
            fake.write_text(FAKE_CLI.format(python=sys.executable, responses=responses))
            fake.chmod(0o755)

    def run_tool(self, *args, stdin="", **environment):
        result = subprocess.run([sys.executable, str(self.repository / "tools/context.py"), *args],
                                input=stdin, capture_output=True, text=True,
                                env={"PATH": str(self.bin), "HOME": str(self.temporary),
                                     "PREFLIGHT_TIMEOUT_SECONDS": "2", **environment})
        self.assertNotIn("Traceback", result.stderr)
        return result

    def just(self, *args, **environment):
        return subprocess.run([shutil.which("just"), *args], cwd=self.repository, capture_output=True, text=True,
                              env={"PATH": str(self.bin), "HOME": str(self.temporary), **environment})

    def assertFails(self, result, *fragments):
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(result.stdout, "")
        for fragment in fragments:
            self.assertIn(fragment, result.stderr)

    def rows(self, result):
        pairs = (line.split(" : ", 1) for line in result.stderr.splitlines() if " : " in line)
        return {label.strip(): value.strip() for label, value in pairs}

    def selected(self):
        link = self.repository / ".env"
        return os.readlink(link) if link.is_symlink() else None

    def test_use_selects_a_context_by_name_or_number(self):
        self.context("aws.dev", AWS_DEV)
        self.context("local.dev", LOCAL_DEV)
        result = self.run_tool("use", "local.dev")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.selected(), ".env.local.dev")
        result = self.run_tool("use", stdin="1\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("1) aws.dev", result.stdout)
        self.assertIn("2) local.dev", result.stdout)
        self.assertEqual(self.selected(), ".env.aws.dev")

    def test_use_names_the_available_contexts_or_an_example_to_copy(self):
        self.assertFails(self.run_tool("use", "aws.dev"), "cp .env.aws.dev.example .env.aws.dev")
        self.context("local.dev", LOCAL_DEV)
        self.assertFails(self.run_tool("use", "aws.prod"), "aws.prod", "local.dev")
        self.assertIsNone(self.selected())

    def test_use_keeps_a_hand_written_env_file(self):
        self.context("aws.dev", AWS_DEV)
        (self.repository / ".env").write_text("AWS_PROFILE=mine\n")
        self.assertFails(self.run_tool("use", "aws.dev"), ".env")
        self.assertEqual((self.repository / ".env").read_text(), "AWS_PROFILE=mine\n")

    def test_use_rejects_an_unedited_example(self):
        shutil.copy(self.repository / ".env.aws.dev.example", self.repository / ".env.aws.dev")
        self.assertFails(self.run_tool("use", "aws.dev"), "placeholder", "AWS_PROFILE")
        self.assertIsNone(self.selected())

    def test_aws_context_requires_a_profile_even_when_the_shell_sets_one(self):
        for setting in ("", "AWS_PROFILE=", 'AWS_PROFILE="  "'):
            with self.subTest(setting):
                self.context("aws.dev", AWS_DEV.replace("AWS_PROFILE=sandbox", setting))
                self.assertFails(self.run_tool("use", "aws.dev", AWS_PROFILE="inherited"), "AWS_PROFILE")
                self.assertIsNone(self.selected())

    def test_aws_context_rejects_profile_overrides_without_printing_them(self):
        for key in AWS_PROFILE_OVERRIDES:
            with self.subTest(key):
                self.context("aws.dev", AWS_DEV + f"{key}=file-secret\n")
                result = self.run_tool("use", "aws.dev")
                self.assertFails(result, key)
                self.assertNotIn("file-secret", result.stderr)
                self.assertIsNone(self.selected())

    def test_switching_to_aws_with_exported_keys_keeps_the_previous_context(self):
        self.context("local.dev", LOCAL_DEV)
        self.context("aws.dev", AWS_DEV)
        self.run_tool("use", "local.dev")
        result = self.run_tool("use", "aws.dev", AWS_ACCESS_KEY_ID="shell-key", AWS_SECRET_ACCESS_KEY="shell-secret")
        self.assertFails(result, "AWS_ACCESS_KEY_ID")
        self.assertNotIn("shell-key", result.stderr)
        self.assertNotIn("shell-secret", result.stderr)
        self.assertEqual(self.selected(), ".env.local.dev")

    def test_use_rejects_values_just_would_read_differently(self):
        for value in ("sandbox # mine", "$HOME/.aws", 'sand\\"box'):
            with self.subTest(value):
                self.context("aws.dev", AWS_DEV.replace("AWS_PROFILE=sandbox", f"AWS_PROFILE={value}"))
                self.assertFails(self.run_tool("use", "aws.dev"), "AWS_PROFILE", "plain value")
                self.assertIsNone(self.selected())

    def test_use_without_an_answer_selects_nothing(self):
        self.context("aws.dev", AWS_DEV)
        result = self.run_tool("use", stdin="")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("no context selected", result.stderr)
        self.assertIsNone(self.selected())

    def test_use_rejects_a_context_that_names_no_deployments(self):
        for text, fragment in (("DEPLOY_ENV=dev\n", "DEPLOY_CLOUD"), ("DEPLOY_ENV=qa\nDEPLOY_CLOUD=aws\n", "live/qa/aws")):
            with self.subTest(fragment):
                self.context("broken", text)
                self.assertFails(self.run_tool("use", "broken"), fragment)
                self.assertIsNone(self.selected())

    def test_short_target_resolves_through_the_selected_context(self):
        self.context("aws.dev", AWS_DEV)
        self.run_tool("use", "aws.dev")
        result = self.run_tool("root", "network", "core", AWS_PROFILE="sandbox", AWS_REGION="us-east-1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "live/dev/aws/network/core\n")
        for fragment in (".env.aws.dev", "dev", "aws", "AWS_PROFILE=sandbox", "stacks/aws/network/core",
                         "live/dev/aws/network/core/.terraform", "s3", "configuredstate",
                         "dev/aws/network/core/terraform.tfstate"):
            self.assertIn(fragment, result.stderr)

    def test_short_target_needs_a_context(self):
        self.assertFails(self.run_tool("root", "network", "core"), "just use")

    def test_a_deleted_context_stops_every_target(self):
        (self.repository / ".env").symlink_to(".env.gone")
        for target in (("network", "core"), ("dev/local/foundation/catalog",)):
            with self.subTest(target):
                self.assertFails(self.run_tool("root", *target), ".env.gone", "just use")

    def test_a_hand_written_env_file_is_not_a_context(self):
        (self.repository / ".env").write_text("AWS_PROFILE=mine\n")
        result = self.run_tool("root", "dev/local/foundation/catalog")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("not a context", self.rows(result)["Env file"])
        self.assertFails(self.run_tool("root", "network", "core"), "just use")

    def test_an_env_file_above_the_repository_stops_every_target(self):
        (self.temporary / ".env").write_text("AWS_PROFILE=elsewhere\n")
        self.assertFails(self.run_tool("root", "dev/local/foundation/catalog"), str(self.temporary / ".env"))

    def test_full_target_works_without_a_context_but_must_match_a_selected_one(self):
        result = self.run_tool("root", "dev/local/foundation/catalog")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "live/dev/local/foundation/catalog\n")
        self.assertEqual(self.rows(result)["State"], ".infra/state/dev/local/foundation/catalog/terraform.tfstate")
        self.assertEqual(self.rows(result)["Env file"], "none")
        result = self.run_tool("root", "dev/gcp/network/core")
        self.assertEqual(self.rows(result)["State"], "dev/gcp/network/core/default.tfstate")
        self.context("aws.dev", AWS_DEV)
        self.run_tool("use", "aws.dev")
        self.assertFails(self.run_tool("root", "prod/aws/network/core", AWS_PROFILE="sandbox",
                                       AWS_REGION="us-east-1"), "prod/aws", ".env.aws.dev")

    def test_unknown_or_malformed_targets_fail(self):
        self.context("aws.dev", AWS_DEV)
        self.run_tool("use", "aws.dev")
        environment = {"AWS_PROFILE": "sandbox", "AWS_REGION": "us-east-1"}
        for target in (("network", "missing"), ("dev/aws/network",), ("network",), ("../../etc", "core")):
            with self.subTest(target):
                self.assertFails(self.run_tool("root", *target, **environment))

    def test_stale_shell_credentials_fail(self):
        self.context("aws.dev", AWS_DEV)
        self.run_tool("use", "aws.dev")
        self.assertFails(self.run_tool("root", "network", "core", AWS_PROFILE="production",
                                       AWS_REGION="us-east-1"), "AWS_PROFILE", "direnv")
        self.context("aws.dev", AWS_DEV + "OTHER_TOKEN=file-secret\n")
        result = self.run_tool("root", "network", "core", OTHER_TOKEN="shell-secret")
        self.assertFails(result, "OTHER_TOKEN")
        self.assertNotIn("secret", result.stderr)

    def test_check_adds_the_active_identity_and_fails_on_a_mismatch(self):
        self.context("aws.dev", AWS_DEV)
        self.run_tool("use", "aws.dev")
        environment = {"AWS_PROFILE": "sandbox", "AWS_REGION": "us-east-1"}
        result = self.run_tool("root", "--check", "network", "core", **environment)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "live/dev/aws/network/core\n")
        self.assertIn("arn:aws:iam::111111111111:user/operator", result.stderr)
        self.fake(aws(account="222222222222"))
        self.assertFails(self.run_tool("root", "--check", "network", "core", **environment), "222222222222")

    @unittest.skipUnless(shutil.which("just"), "just is not installed")
    def test_recipes_take_group_and_stack_from_the_context(self):
        result = self.just("init", "foundation", "catalog")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("just use", result.stderr)
        self.assertEqual(result.stdout, "")
        self.context("local.dev", LOCAL_DEV)
        self.assertEqual(self.just("use", "local.dev").returncode, 0)
        result = self.just("preflight", "foundation", "catalog")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("live/dev/local/foundation/catalog", result.stderr)
        self.assertIn("nothing to check", result.stderr)

    @unittest.skipUnless(shutil.which("just"), "just is not installed")
    def test_aws_recipes_reject_profile_overrides_only_with_an_aws_context(self):
        result = self.just("preflight", "dev/aws/network/core", AWS_ACCESS_KEY_ID="shell-secret")
        self.assertEqual(result.returncode, 0, result.stderr)
        result = self.just("preflight", "dev/aws/network/core", AWS_WEB_IDENTITY_TOKEN_FILE="/token",
                           AWS_ROLE_ARN="arn:aws:iam::111111111111:role/ci")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.context("aws.dev", AWS_DEV)
        self.assertEqual(self.just("use", "aws.dev", AWS_PROFILE="old").returncode, 0)
        for key in AWS_PROFILE_OVERRIDES:
            with self.subTest(key):
                result = self.just("plan", "network", "core", **{key: "shell-secret"})
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(key, result.stderr)
                self.assertNotIn("shell-secret", result.stderr)
                self.assertEqual(result.stdout, "")
        self.context("local.dev", LOCAL_DEV)
        self.assertEqual(self.just("use", "local.dev", AWS_ACCESS_KEY_ID="shell-secret").returncode, 0)
        result = self.just("preflight", "foundation", "catalog", AWS_ACCESS_KEY_ID="shell-secret")
        self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(shutil.which("just"), "just is not installed")
    def test_full_apply_still_checks_context_and_account(self):
        self.context("aws.prod", AWS_DEV.replace("dev", "prod"))
        self.assertEqual(self.just("use", "aws.prod").returncode, 0)
        result = self.just("apply", "dev/aws/network/core")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(".env.aws.prod", result.stderr)
        self.assertEqual(result.stdout, "")
        self.fake(aws(account="222222222222"))
        result = self.just("apply", "prod/aws/network/core")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("222222222222", result.stderr)
        self.assertEqual(result.stdout, "")

    @unittest.skipUnless(shutil.which("just"), "just is not installed")
    def test_apply_requires_explicit_prod_org_and_identity_targets(self):
        for deployment in AWS_DEPLOYMENTS:
            environment, _, group, stack = deployment.split("/")
            with self.subTest(deployment):
                name = f"aws.{environment}"
                example = (self.repository / f".env.{name}.example").read_text()
                self.context(name, example.replace("REPLACE_ME_AWS_PROFILE", environment))
                result = self.just("use", name)
                self.assertEqual(result.returncode, 0, result.stderr)
                result = self.just("plan", group, stack)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"{environment} -chdir=live/{deployment} plan", result.stdout)
                result = self.just("apply", group, stack)
                if environment in ("prod", "org", "identity"):
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(f"just apply {deployment}", result.stderr)
                    self.assertEqual(result.stdout, "")
                    result = self.just("apply", deployment)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout, f"{environment} -chdir=live/{deployment} apply plan.tfplan\n")


if __name__ == "__main__":
    unittest.main()
