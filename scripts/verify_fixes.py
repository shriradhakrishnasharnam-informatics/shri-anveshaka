#!/usr/bin/env python3
# Shriradhakrishnasharnam Informatics — Shriradhakrishna Software Ecosystem
# Copyright (C) 2026 Shriradhakrishnasharnam Informatics
# Founder: B. R. Shriradhakrishnasharnam
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Automated validation for Patch 06 (Add account crash fix) and
Patch 07 (Microsoft Edge Add-ons full compatibility)."""

import os
import pathlib
import subprocess
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parent.parent


def run(cmd, **kwargs):
    res = subprocess.run(cmd, text=True, capture_output=True, **kwargs)
    if res.returncode != 0:
        raise AssertionError(
            f"Command failed ({res.returncode}): {cmd}\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"
        )
    return res


def test_patch_application():
    print("[1/4] Testing clean --dry-run & forward patch application (03, 06, 07)...")
    with tempfile.TemporaryDirectory(prefix="anveshaka-patch-test-") as td:
        tree = pathlib.Path(td)
        # Copy exact upstream Chromium 159 baseline files from /tmp/cr-patch-work{,2}/a
        for work_dir in ("/tmp/cr-patch-work/a", "/tmp/cr-patch-work2/a"):
            wd = pathlib.Path(work_dir)
            if not wd.is_dir():
                raise AssertionError(f"Missing baseline dir: {wd}")
            for f in wd.rglob("*"):
                if f.is_file():
                    rel = f.relative_to(wd)
                    # Skip bridge files produced by Patch 03 (we apply Patch 03 first)
                    if str(rel).startswith("chrome/browser/extensions/shriradhakrishna_dual_store_bridge"):
                        continue
                    dst = tree / rel
                    dst.parent.mkdir(parents=True, exist_ok=True)
                    dst.write_bytes(f.read_bytes())

        for patch_name in (
            "03-dual-store-extensions.patch",
            "06-fix-add-account-crash.patch",
            "07-edge-addons-compatibility.patch",
        ):
            patch_path = REPO / "chromium/patches" / patch_name
            patch_text = patch_path.read_text(encoding="utf-8")
            run(
                ["patch", "-d", str(tree), "-p1", "--forward", "--batch", "--fuzz=0", "--dry-run"],
                input=patch_text,
            )
            run(
                ["patch", "-d", str(tree), "-p1", "--forward", "--batch", "--fuzz=0"],
                input=patch_text,
            )
            # Ensure reverse dry-run succeeds cleanly (matches apply.sh idempotency check)
            run(
                ["patch", "-d", str(tree), "-p1", "--reverse", "--dry-run", "--silent"],
                input=patch_text,
            )
            print(f"      [ok] {patch_name}: fuzz=0 forward + reverse-check clean")

        # Compile and execute pure C++ unit test against patched bridge source
        print("[2/4] Compiling & running C++ unit tests for shriradhakrishna_dual_store_bridge...")
        test_cc = tree / "bridge_test.cc"
        test_cc.write_text(
            r"""
#include <cassert>
#include <iostream>
#include <string>
#include "chrome/browser/extensions/shriradhakrishna_dual_store_bridge.h"

using namespace shriradhakrishna::extensions;

int main() {
  // 1. Strict Edge host scoping (must NOT match Chrome Web Store or Google or spoofs)
  assert(IsEdgeAddonsHost("microsoftedge.microsoft.com"));
  assert(IsEdgeAddonsHost("MICROSOFTEDGE.MICROSOFT.COM"));
  assert(IsEdgeAddonsHost("edge.microsoft.com"));
  assert(!IsEdgeAddonsHost("chromewebstore.google.com"));
  assert(!IsEdgeAddonsHost("chrome.google.com"));
  assert(!IsEdgeAddonsHost("accounts.google.com"));
  assert(!IsEdgeAddonsHost("www.google.com"));
  assert(!IsEdgeAddonsHost("microsoftedge.microsoft.com.evil.example"));
  assert(!IsEdgeAddonsHost("evil-edge.microsoft.com"));
  assert(!IsEdgeAddonsHost("bing.com"));

  // 2. Detail URL matching & 32-char extension ID extraction
  const std::string bw =
      "https://microsoftedge.microsoft.com/addons/detail/bitwarden-password-manage/jbkfoedolllekgbhcbcoahefnbanhhlh";
  const std::string gr =
      "https://microsoftedge.microsoft.com/addons/detail/grammarly-ai-writing-and/cnlefmmeadmemmdciolhbnfeacpdfbkd?hl=en-US";
  const std::string ub =
      "https://microsoftedge.microsoft.com/addons/detail/ublock-origin/odfafepnkmbhccpbejgmiehpchacaeak/";
  assert(IsEdgeAddonsDetailUrl(bw));
  assert(IsEdgeAddonsDetailUrl(gr));
  assert(!IsEdgeAddonsDetailUrl("https://chromewebstore.google.com/detail/ublock-origin/cjpalhdlnbpafiamejdnhcphjbkeiagm"));
  assert(!IsEdgeAddonsDetailUrl("https://microsoftedge.microsoft.com/addons/Microsoft-Edge-Extensions-Home"));

  assert(ExtractEdgeExtensionIdFromUrl(bw) == "jbkfoedolllekgbhcbcoahefnbanhhlh");
  assert(ExtractEdgeExtensionIdFromUrl(gr) == "cnlefmmeadmemmdciolhbnfeacpdfbkd");
  assert(ExtractEdgeExtensionIdFromUrl(ub) == "odfafepnkmbhccpbejgmiehpchacaeak");
  assert(ExtractEdgeExtensionIdFromUrl("https://chromewebstore.google.com/detail/x/cjpalhdlnbpafiamejdnhcphjbkeiagm").empty());

  // 3. Exact encoded CRX URL
  const std::string bw_crx = BuildDirectCrxUrl(ExtensionStore::kEdgeAddons, "jbkfoedolllekgbhcbcoahefnbanhhlh");
  assert(bw_crx ==
         "https://edge.microsoft.com/extensionwebstorebase/v1/crx"
         "?response=redirect&x=id%3Djbkfoedolllekgbhcbcoahefnbanhhlh%26installsource%3Dondemand%26uc");

  const std::string cws_crx = BuildDirectCrxUrl(ExtensionStore::kChromeWebStore, "cjpalhdlnbpafiamejdnhcphjbkeiagm");
  assert(cws_crx.find("https://clients2.google.com/service/update2/crx?") == 0);
  assert(cws_crx.find("id%3Dcjpalhdlnbpafiamejdnhcphjbkeiagm%26uc") != std::string::npos);

  // 4. Desktop Edge UA + Client Hints strictly tied to Chromium version
  const std::string ua = BuildEdgeDesktopUserAgent("159");
  assert(ua ==
         "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
         "(KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36 Edg/159.0.0.0");
  const std::string ch = BuildEdgeSecChUa("159");
  assert(ch.find("\"Microsoft Edge\";v=\"159\"") != std::string::npos);
  assert(ch.find("\"Chromium\";v=\"159\"") != std::string::npos);
  const std::string ch_full = BuildEdgeSecChUaFullVersionList("159.0.8154.112");
  assert(ch_full.find("\"Microsoft Edge\";v=\"159.0.8154.112\"") != std::string::npos);
  assert(ch_full.find("\"Chromium\";v=\"159.0.8154.112\"") != std::string::npos);

  // 5. ParseStoreInput preservation
  ExtensionStore store = ExtensionStore::kUnknown;
  std::string out_id;
  assert(ParseStoreInput(bw, &store, &out_id));
  assert(store == ExtensionStore::kEdgeAddons && out_id == "jbkfoedolllekgbhcbcoahefnbanhhlh");
  assert(ParseStoreInput("https://chromewebstore.google.com/detail/x/cjpalhdlnbpafiamejdnhcphjbkeiagm", &store, &out_id));
  assert(store == ExtensionStore::kChromeWebStore && out_id == "cjpalhdlnbpafiamejdnhcphjbkeiagm");

  std::cout << "      [ok] All C++ bridge assertions passed\n";
  return 0;
}
""",
            encoding="utf-8",
        )
        bin_path = tree / "bridge_test"
        run([
            "g++", "-std=c++20", "-Wall", "-Wextra", "-Werror",
            f"-I{tree}",
            str(tree / "chrome/browser/extensions/shriradhakrishna_dual_store_bridge.cc"),
            str(test_cc),
            "-o", str(bin_path),
        ])
        print(run([str(bin_path)]).stdout.strip())

        # Quick static checks on Patch 06 & Patch 07 contents
        null_del = (tree / "components/signin/public/android/java/src/org/chromium/components/signin/NullAccountManagerDelegate.java").read_text(encoding="utf-8")
        assert "throw new UnsupportedOperationException(\n                \"NullAccountManagerDelegate does not implement createAddAccountIntent\"" not in null_del
        assert "accountManager.addAccount(" in null_del
        assert "callback.onResult(null)" in null_del
        assert "return null;" in null_del  # getAccountGaiaId

        signin_utils = (tree / "chrome/browser/ui/android/signin/java/src/org/chromium/chrome/browser/ui/signin/SigninUtils.java").read_text(encoding="utf-8")
        assert "Settings.ACTION_ADD_ACCOUNT" in signin_utils
        assert "EXTRA_ACCOUNT_TYPES" in signin_utils
        assert "https://accounts.google.com/" in signin_utils

        iv = (tree / "extensions/browser/install_verifier.cc").read_text(encoding="utf-8")
        assert "IsEdgeAddonsUpdateUrl" in iv

        eu = (tree / "extensions/browser/extension_util.cc").read_text(encoding="utf-8")
        assert "IsEdgeAddonsCrxUrl" in eu


def test_shell_and_oauth_injection():
    print("[3/4] Validating bash syntax and stage.sh optional OAuth secret injection...")
    run(["bash", "-n", str(REPO / "chromium/apply.sh")])
    run(["bash", "-n", str(REPO / "chromium/ci/stage.sh")])

    with tempfile.TemporaryDirectory(prefix="anveshaka-args-test-") as td:
        out_empty = pathlib.Path(td) / "args_empty.gn"
        env_empty = {k: v for k, v in os.environ.items() if not k.startswith("GOOGLE_")}
        run(
            [
                "bash", "-c",
                f'set -euo pipefail; REPO_ROOT="{REPO}"; TARGET_CPU=arm64; '
                f'eval "$(sed -n \'/^write_effective_args_gn()/,/^}}/p\' "{REPO}/chromium/ci/stage.sh")"; '
                f'write_effective_args_gn "{out_empty}"',
            ],
            env=env_empty,
        )
        t_empty = out_empty.read_text(encoding="utf-8")
        assert 'google_api_key = ""' in t_empty
        assert 'google_default_client_id = ""' in t_empty
        assert 'google_default_client_secret = ""' in t_empty

        out_set = pathlib.Path(td) / "args_set.gn"
        env_set = dict(env_empty)
        env_set["GOOGLE_API_KEY"] = "test-api-key-123"
        env_set["GOOGLE_DEFAULT_CLIENT_ID"] = "test-id.apps.googleusercontent.com"
        env_set["GOOGLE_DEFAULT_CLIENT_SECRET"] = 'test-"secret"\\val'
        res = run(
            [
                "bash", "-c",
                f'set -euo pipefail; REPO_ROOT="{REPO}"; TARGET_CPU=arm64; '
                f'eval "$(sed -n \'/^write_effective_args_gn()/,/^}}/p\' "{REPO}/chromium/ci/stage.sh")"; '
                f'write_effective_args_gn "{out_set}"',
            ],
            env=env_set,
        )
        assert "test-api-key-123" not in res.stdout  # Never leak secret values to logs
        t_set = out_set.read_text(encoding="utf-8")
        assert 'google_api_key = "test-api-key-123"' in t_set
        assert 'google_default_client_id = "test-id.apps.googleusercontent.com"' in t_set
        assert 'google_default_client_secret = "test-\\"secret\\"\\\\val"' in t_set
    print("      [ok] stage.sh syntax + empty/populated OAuth injection passed")


def test_workflow_yaml_and_scope_guard():
    print("[4/4] Validating workflow YAML and confirming zero unintended diffs...")
    wf_path = REPO / ".github/workflows/chromium-android-build.yml"
    wf_text = wf_path.read_text(encoding="utf-8")
    try:
        import yaml  # type: ignore
        wf = yaml.safe_load(wf_text)
        on_block = wf.get("on", wf.get(True, {}))
        assert "publish_release" in on_block["workflow_dispatch"]["inputs"]
        env_fetch = next(
            s["env"] for s in wf["jobs"]["build"]["steps"]
            if "Fetch Chromium Desktop-Android" in s.get("name", "")
        )
        assert env_fetch["GOOGLE_API_KEY"] == "${{ secrets.GOOGLE_API_KEY }}"
        assert env_fetch["GOOGLE_DEFAULT_CLIENT_ID"] == "${{ secrets.GOOGLE_DEFAULT_CLIENT_ID }}"
        assert env_fetch["GOOGLE_DEFAULT_CLIENT_SECRET"] == "${{ secrets.GOOGLE_DEFAULT_CLIENT_SECRET }}"
    except ModuleNotFoundError:
        import shutil
        if shutil.which("ruby"):
            run(["ruby", "-ryaml", "-e", "YAML.load_file(ARGV[0])", str(wf_path)])
        assert "publish_release:" in wf_text
        assert "GOOGLE_API_KEY: ${{ secrets.GOOGLE_API_KEY }}" in wf_text
        assert "GOOGLE_DEFAULT_CLIENT_ID: ${{ secrets.GOOGLE_DEFAULT_CLIENT_ID }}" in wf_text
        assert "GOOGLE_DEFAULT_CLIENT_SECRET: ${{ secrets.GOOGLE_DEFAULT_CLIENT_SECRET }}" in wf_text

    # Verify patches 01-05, assets/, and apply.sh were NOT modified
    diff_files = run(["git", "-C", str(REPO), "diff", "--name-only"]).stdout.splitlines()
    for protected_prefix in ("assets/", "chromium/apply.sh", "chromium/patches/01-", "chromium/patches/02-", "chromium/patches/03-", "chromium/patches/04-", "chromium/patches/05-"):
        for f in diff_files:
            assert not f.startswith(protected_prefix), f"Scope guard violated! Modified: {f}"
    print("      [ok] Workflow YAML & strict scope guard passed")


if __name__ == "__main__":
    test_patch_application()
    test_shell_and_oauth_injection()
    test_workflow_yaml_and_scope_guard()
    print("ALL VERIFICATION CHECKS PASSED!")
