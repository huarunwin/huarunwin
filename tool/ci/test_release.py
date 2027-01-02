import copy
import hashlib
import io
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
import unittest
from unittest.mock import Mock, patch
from urllib.error import URLError
from urllib.parse import parse_qs, urlsplit
import zipfile

from release import (ABIS, ABI_VERSION_OFFSETS, APPLICATION_ID, HUB_UPDATES_URL, check_tag,
                     current_commit, main, metadata, public_asset, publish, release_notes, validate_channel,
                     validate_hub_changelog, verify_client_source, verify_packages, verify_public)


SHA = "a" * 40
PUBSPEC = "name: example\nversion: 0.1.0+1\n"
UPDATES = {
    "release": {
        "publishedVersion": "0.1.0",
        "releases": [
            {"version": version, "changes": [f"Changes for {version}"]}
            for version in ("0.1.0", "2.3.4")
        ],
    },
    "debug": {
        "publishedVersion": None,
        "releases": [{"version": "0.1.0-pre.42", "changes": ["Preview changes"]}],
    },
}


def identity(ref="refs/heads/pre", *, updates=None, **extra):
    return metadata({"GITHUB_REF": ref, "GITHUB_SHA": SHA, "GITHUB_RUN_NUMBER": "42", **extra},
                    PUBSPEC, UPDATES if updates is None else updates)


class MetadataTests(unittest.TestCase):
    def test_preview_is_fixed_pre_with_android_linux_macos_and_windows_packages(self):
        info = identity()
        self.assertEqual((info["tag"], info["prerelease"], info["version"]), ("pre", True, "v0.1.0"))
        self.assertEqual(info["build_name"], "0.1.0")
        self.assertEqual(info["update_channel"], "release")
        formal = identity("refs/tags/v0.1.0")
        self.assertEqual(info, dict(formal, tag="pre", prerelease=True))
        later = identity(GITHUB_RUN_NUMBER="43")
        self.assertEqual(later, dict(info, build_number="43"))
        self.assertEqual(len(info["assets"]), 13)
        self.assertEqual([Path(name).suffix for name in info["assets"]],
                         [".dmg", ".dmg", ".exe", ".zip", ".exe", ".zip",
                          ".apk", ".apk", ".apk", ".json", ".gz", ".gz", ".sha256"])
        for architecture in ("amd64", "arm64"):
            for suffix in ("-setup.exe", ".zip"):
                self.assertIn(f'HuarunWin-0.1.0-windows-{architecture}{suffix}', info["assets"])
        self.assertIn("HuarunWin-0.1.0-linux-amd64.tar.gz", info["assets"])
        self.assertIn("HuarunWin-0.1.0-proxy-source.tar.gz", info["assets"])

    def test_semantic_tag_overrides_pubspec_version(self):
        info = identity("refs/tags/v2.3.4")
        self.assertEqual((info["tag"], info["build_name"], info["prerelease"]), ("v2.3.4", "2.3.4", False))
        self.assertEqual(info["update_channel"], "release")
        self.assertEqual(info["app_version"], "2.3.4")
        self.assertNotIn("changelog.json", info["assets"])
        self.assertEqual(info["changes"], ["Changes for 2.3.4"])

    def test_tag_requires_matching_changelog_and_canonical_name(self):
        for ref in ("refs/tags/v9.9.9", "refs/tags/release/october", "refs/tags/2.3.4",
                    "refs/tags/v2.3.4-rc.1", "refs/tags/v2.3.4+1", "refs/tags/v02.3.4",
                    "refs/tags/V2.3.4", "refs/tags/v2.3", "refs/tags/v2.3.4.5"):
            with self.subTest(ref=ref), self.assertRaises(ValueError):
                identity(ref)

    def test_future_notes_do_not_change_published_version(self):
        updates = copy.deepcopy(UPDATES)
        info = identity("refs/tags/v2.3.4", updates=updates)
        self.assertEqual(info["app_version"], "2.3.4")
        self.assertEqual(updates, UPDATES)
        self.assertNotIn("changelog", info)

    def test_preview_build_does_not_publish_update_metadata(self):
        info = identity()
        self.assertNotIn("changelog.json", info["assets"])
        self.assertEqual(info["app_version"], "0.1.0")
        self.assertEqual(info["changes"], ["Changes for 0.1.0"])

    def test_preview_without_release_notes_ignores_debug_notes(self):
        updates = copy.deepcopy(UPDATES)
        updates["release"] = {"publishedVersion": None, "releases": []}
        updates["debug"]["releases"] = [{"version": "0.1.0", "changes": ["Different version"]}]
        self.assertEqual(identity(updates=updates)["changes"], [])

    def test_disallow_other_branches_and_reserved_tag(self):
        for ref in ("refs/heads/main", "refs/heads/dev", "refs/heads/feature", "refs/heads/ci/hosted-packaging", "refs/tags/pre"):
            with self.assertRaises(ValueError):
                identity(ref)

    def test_reruns_keep_the_build_identity(self):
        self.assertEqual(identity(GITHUB_RUN_ATTEMPT="1"), identity(GITHUB_RUN_ATTEMPT="2"))

    def test_previous_platform_environment_cannot_enable_other_builds(self):
        self.assertEqual(identity(), identity(BUILD_PLATFORMS="macos,ios,android,windows,linux"))

    def test_reject_invalid_build_identity(self):
        for values in ({"GITHUB_SHA": "bad"}, {"GITHUB_RUN_NUMBER": "0"}):
            with self.assertRaises(ValueError):
                identity(**values)


class HubChannelTests(unittest.TestCase):
    def test_validation_accepts_pr_context_without_local_files(self):
        script = Path(__file__).with_name("release.py").resolve()
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            env = {key: value for key, value in os.environ.items()
                   if not key.startswith("GITHUB_")}
            env["GITHUB_REF"] = "refs/pull/7/merge"
            result = subprocess.run([sys.executable, str(script), "validate"],
                                    cwd=root, env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertFalse((root / "build").exists())

    def test_reject_missing_published_notes_duplicate_versions_and_empty_changes(self):
        for failure in ("missing", "duplicate", "empty", "blank", "invalid_version"):
            data = copy.deepcopy(UPDATES["release"])
            if failure == "missing":
                data["publishedVersion"] = "8.0.0"
            elif failure == "duplicate":
                data["releases"].append(data["releases"][0])
            elif failure == "invalid_version":
                data["releases"][0]["version"] = "0.01.0"
            else:
                data["releases"][0]["changes"] = [] if failure == "empty" else [" "]
            with self.subTest(failure=failure), self.assertRaises(ValueError):
                validate_channel(data)


class HubChangelogTests(unittest.TestCase):
    def setUp(self):
        self.feed = copy.deepcopy(UPDATES)
        self.feed["release"]["publishedVersion"] = None

    def test_prepared_notes_allow_null_or_previous_published_version_without_download_url(self):
        for published in (None, "0.1.0"):
            self.feed["release"]["publishedVersion"] = published
            before = copy.deepcopy(self.feed)
            validate_hub_changelog(self.feed, "2.3.4")
            self.assertEqual(self.feed, before)

    def test_reject_missing_version_wrong_channel_duplicate_notes_and_invalid_changes(self):
        invalid = [None, {}, {"debug": self.feed["release"]},
                   {"release": {"publishedVersion": None, "releases": []}}]
        for changes in (None, [], [" "], [7], "Notes"):
            feed = copy.deepcopy(self.feed)
            feed["release"]["releases"][0]["changes"] = changes
            invalid.append(feed)
        duplicate = copy.deepcopy(self.feed)
        duplicate["release"]["releases"].append(duplicate["release"]["releases"][0])
        invalid.append(duplicate)
        missing_pointer = copy.deepcopy(self.feed)
        del missing_pointer["release"]["publishedVersion"]
        invalid.append(missing_pointer)
        for feed in invalid:
            with self.subTest(feed=feed), self.assertRaises(ValueError):
                validate_hub_changelog(feed, "0.1.0")
        with self.assertRaisesRegex(ValueError, "Missing Hub changelog"):
            validate_hub_changelog(self.feed, "9.9.9")

    def test_preflight_reads_the_public_feed_without_authentication(self):
        with (patch("release.urlopen", return_value=io.BytesIO(json.dumps(self.feed).encode())) as fetch,
              patch("release.Path.read_text", side_effect=AssertionError("Local files must not be read"))):
            self.assertEqual(check_tag("v0.1.0"), "0.1.0")
        request = fetch.call_args.args[0]
        self.assertEqual(request.full_url, HUB_UPDATES_URL)
        self.assertIsNone(request.get_header("Authorization"))
        self.assertEqual(fetch.call_args.kwargs["timeout"], 30)

    def test_network_or_json_failure_does_not_fall_back_to_local_notes(self):
        for error in (URLError("offline"), TimeoutError("timed out")):
            with (patch("release.urlopen", side_effect=error),
                  self.assertRaisesRegex(ValueError, "Cannot validate Hub")):
                check_tag("v0.1.0")
        with (patch("release.urlopen", return_value=io.BytesIO(b"not json")),
              self.assertRaisesRegex(ValueError, "Cannot validate Hub")):
            check_tag("v0.1.0")

    def test_ci_formal_tags_require_hub_notes_but_preview_and_pull_requests_do_not(self):
        for ref in ("refs/tags/v0.1.0", "refs/heads/pre", "refs/pull/7/merge"):
            with (patch("sys.argv", ["release.py", "validate"]),
                  patch.dict(os.environ, {"GITHUB_REF": ref}),
                  patch("release.Path.read_text", side_effect=AssertionError("Local files must not be read")),
                  patch("release.urlopen", return_value=io.BytesIO(b"{}")) as fetch,
                  patch("builtins.print")):
                if ref.startswith("refs/tags/"):
                    with self.assertRaisesRegex(ValueError, "Invalid Hub"):
                        main()
                    fetch.assert_called_once()
                else:
                    main()
                    fetch.assert_not_called()


class PublicationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name)
        self.info = identity()
        for name in self.info["assets"]:
            (self.directory / name).write_bytes(b"package")

    def test_missing_package_prevents_any_release_write(self):
        (self.directory / self.info["assets"][0]).unlink()
        api = Mock()
        with self.assertRaises(ValueError):
            publish(api, self.info, self.directory, "https://example.test/run")
        api.request.assert_not_called()

    def test_missing_windows_package_prevents_any_release_write(self):
        (self.directory / f'{self.info["asset_stem"]}-windows-arm64-setup.exe').unlink()
        api = Mock()
        with self.assertRaises(ValueError):
            publish(api, self.info, self.directory, "https://example.test/run")
        api.request.assert_not_called()

    def test_download_badges_link_to_each_package_in_the_exact_release(self):
        for ref, tag in (("refs/heads/pre", "pre"), ("refs/tags/v2.3.4", "v2.3.4")):
            with self.subTest(tag=tag):
                info = identity(ref)
                notes = release_notes(info, "https://github.com/example/app/actions/runs/42")
                for name in info["assets"]:
                    if Path(name).suffix in (".exe", ".zip", ".apk", ".dmg"):
                        self.assertIn(f"https://github.com/example/app/releases/download/{tag}/{name}", notes)
                self.assertIn(f"/tree/{info['sha']}", notes)
                self.assertIn(f"/archive/{info['sha']}.zip", notes)
                self.assertIn(f"/download/{tag}/{info['asset_stem']}-proxy-source.tar.gz", notes)
                self.assertIn(f"/blob/{info['sha']}/LICENSE", notes)
                self.assertIn("logo=github", notes)
                self.assertIn("logo=android", notes)
                self.assertIn("logo=apple", notes)
                self.assertIn("| Windows |", notes)
                self.assertNotIn("/releases/latest/download/", notes)

    def test_old_preview_run_does_not_overwrite_pre(self):
        api = Mock()
        api.request.return_value = {"object": {"type": "commit", "sha": "b" * 40}}
        self.assertFalse(publish(api, self.info, self.directory, "https://example.test/run"))
        api.request.assert_called_once_with("GET", "/git/ref/heads/pre")

    def test_annotated_tags_resolve_to_commit(self):
        api = Mock()
        api.request.side_effect = [{"object": {"type": "tag", "sha": "b" * 40}},
                                   {"object": {"type": "commit", "sha": SHA}}]
        self.assertEqual(current_commit(api, "v1.0.0"), SHA)

    def fake_api(self, fail_upload=False, tag="pre", published=False, wrong_digest=False,
                 missing_digest=False, advanced=False, retry_url=None):
        calls = []
        counter = 100

        def request(method, path, data=None, **kwargs):
            nonlocal counter
            calls.append((method, path, data))
            if path.startswith("/git/ref/"):
                sha = "b" * 40 if advanced and len(calls) > 1 else SHA
                return {"object": {"type": "commit", "sha": sha}}
            if path == "/releases/tags/" + tag:
                assets = [{"id": 5, "name": "previous.zip"}]
                if published or retry_url:
                    if not retry_url:
                        assets.clear()
                    assets.extend({"id": i + 10, "name": name} for i, name in enumerate(self.info["assets"]))
                return {"id": 1, "draft": tag != "pre" and not published,
                        "upload_url": "https://uploads.github.com/test{?name}",
                        "body": f"{SHA} {retry_url}" if retry_url else SHA if published else "",
                        "assets": assets}
            if method == "POST" and path.startswith("https://uploads"):
                counter += 1
                if fail_upload and counter == 102:
                    raise RuntimeError("upload interrupted")
                name = parse_qs(urlsplit(path).query)["name"][0]
                path = kwargs["asset"]
                sha = "0" * 64 if wrong_digest else hashlib.sha256(path.read_bytes()).hexdigest()
                return {"id": counter, "name": name, "state": "uploaded", "size": path.stat().st_size,
                        "digest": None if missing_digest else "sha256:" + sha}
            return {}

        return Mock(request=request), calls

    def test_upload_failure_keeps_previous_release_and_tag(self):
        api, calls = self.fake_api(fail_upload=True)
        with self.assertRaises(RuntimeError):
            publish(api, self.info, self.directory, "https://example.test/run")
        self.assertIn(("DELETE", "/releases/assets/101", None), calls)
        self.assertFalse(any(method == "PATCH" for method, _, _ in calls))
        self.assertNotIn(("DELETE", "/releases/assets/5", None), calls)

    def test_upload_with_incorrect_digest_is_removed_before_changing_pre(self):
        for option in ("wrong_digest", "missing_digest"):
            api, calls = self.fake_api(**{option: True})
            with self.subTest(option=option), self.assertRaisesRegex(ValueError, "upload digest mismatch"):
                publish(api, self.info, self.directory, "https://example.test/run")
            self.assertIn(("DELETE", "/releases/assets/101", None), calls)
            self.assertFalse(any(method == "PATCH" for method, _, _ in calls))
            self.assertNotIn(("DELETE", "/releases/assets/5", None), calls)

    def test_bad_anonymous_preview_download_removes_new_files_only(self):
        digest = hashlib.sha256(b"package").hexdigest()
        for error in (ValueError("Unavailable"), "0" * 64):
            api, calls = self.fake_api()
            downloads = [digest] * (len(self.info["assets"]) - 1) + [error]
            with patch("release.public_asset", side_effect=downloads), self.assertRaises(ValueError):
                publish(api, self.info, self.directory, "https://example.test/actions/runs/1")
            deleted = [path for method, path, _ in calls if method == "DELETE"]
            self.assertCountEqual(deleted, [f"/releases/assets/{101+i}" for i in range(len(downloads))])
            self.assertFalse(any(method == "PATCH" for method, _, _ in calls))

    def test_repeated_version_swaps_verified_files_and_preserves_release_name(self):
        api, calls = self.fake_api(published=True)
        names = self.info["assets"]
        with patch("release.public_asset", return_value=hashlib.sha256(b"package").hexdigest()) as fetch:
            self.assertTrue(publish(api, self.info, self.directory, "https://example.test/actions/runs/2"))
        urls = [call.args[0].split("/")[-1] for call in fetch.call_args_list]
        self.assertTrue(all(name.startswith("upload-") for name in urls[:len(names)]))
        self.assertEqual(urls[len(names):], names)
        update = next(i for i, c in enumerate(calls) if c[:2] == ("PATCH", "/releases/1"))
        self.assertEqual(calls[update][2]["name"], "v0.1.0")
        for i, name in enumerate(names):
            swap = calls.index(("PATCH", f"/releases/assets/{101+i}", {"name": name}))
            self.assertLess(swap, update)
            self.assertGreater(calls.index(("DELETE", f"/releases/assets/{10+i}", None)), update)

    def test_failed_same_version_swap_restores_old_names_and_tag(self):
        api, calls = self.fake_api(published=True)
        digest = hashlib.sha256(b"package").hexdigest()
        with patch("release.public_asset", side_effect=[digest] * len(self.info["assets"]) + ["0" * 64]), \
                self.assertRaisesRegex(ValueError, "digest mismatch"):
            publish(api, self.info, self.directory, "https://example.test/actions/runs/2")
        for i, name in enumerate(self.info["assets"]):
            self.assertIn(("PATCH", f"/releases/assets/{10+i}", {"name": name}), calls)
            self.assertNotIn(("DELETE", f"/releases/assets/{10+i}", None), calls)
            self.assertIn(("DELETE", f"/releases/assets/{101+i}", None), calls)
        self.assertFalse(any(m == "PATCH" and p == "/git/refs/tags/pre" for m, p, _ in calls))

    def test_advanced_preview_keeps_previous_preview_after_checking_downloads(self):
        api, calls = self.fake_api(advanced=True)
        with patch("release.public_asset", return_value=hashlib.sha256(b"package").hexdigest()), \
                self.assertRaisesRegex(ValueError, "Source changed"):
            publish(api, self.info, self.directory, "https://example.test/actions/runs/1")
        self.assertFalse(any(method == "PATCH" for method, _, _ in calls))
        self.assertNotIn(("DELETE", "/releases/assets/5", None), calls)

    def test_interrupted_preview_cleanup_rechecks_downloads_before_deleting_old_files(self):
        url = "https://example.test/actions/runs/1"
        api, calls = self.fake_api(retry_url=url)
        with patch("release.public_asset", return_value="0" * 64), self.assertRaises(ValueError):
            publish(api, self.info, self.directory, url)
        self.assertTrue(all(method == "GET" for method, _, _ in calls))
        with patch("release.public_asset", return_value=hashlib.sha256(b"package").hexdigest()):
            self.assertTrue(publish(api, self.info, self.directory, url))
        self.assertEqual([call for call in calls if call[0] != "GET"], [("DELETE", "/releases/assets/5", None)])

    def public_build(self, info):
        stem, tag = info["asset_stem"], info["tag"]
        url = "https://github.com/example/app/actions/runs/456"
        payloads = {name: name.encode() for name in info["assets"][:-1]}
        local_checksums = self.directory / f"{stem}.sha256"

        def digest(data):
            return hashlib.sha256(data).hexdigest()

        records = []
        for abi, arch in ABIS.items():
            name = f"{stem}-android-{abi}.apk"
            records.append({"file": name, "applicationId": APPLICATION_ID, "arch": arch,
                            "platform": "Android", "version": info["app_version"],
                            "sha256": digest(payloads[name]), "versionCode": ABI_VERSION_OFFSETS[abi] + 42,
                            "certificateSha256": "1" * 64})

        replies = {
            f"/git/ref/tags/{tag}": {"object": {"type": "commit", "sha": SHA}},
            "/actions/runs/456": {"head_sha": SHA, "run_number": 42},
        }

        def manifests():
            payloads[f"{stem}-android-signing.json"] = json.dumps({
                "channel": info["update_channel"], "packages": records,
            }).encode()
            payloads[local_checksums.name] = "".join(
                f"{digest(payloads[name])}  {name}\n" for name in info["assets"][:-1]
            ).encode()
            local_checksums.write_bytes(payloads[local_checksums.name])
            replies[f"/releases/tags/{tag}"] = {
                "tag_name": tag, "draft": False, "prerelease": info["prerelease"],
                "body": release_notes(info, url),
                "assets": [{"name": name, "state": "uploaded", "size": len(data),
                            "digest": "sha256:" + digest(data)} for name, data in payloads.items()],
            }

        def download(request, **kwargs):
            self.assertFalse(request.has_header("Authorization"))
            self.assertTrue(request.full_url.startswith(f"https://github.com/example/app/releases/download/{tag}/"))
            return io.BytesIO(payloads[request.full_url.split("/")[-1]])

        api = Mock()
        api.request.side_effect = lambda method, path: replies[path]

        def check(run_url=url):
            with patch("release.urlopen", side_effect=download) as fetched, patch("builtins.print"):
                verify_public(api, "example/app", info, run_url, local_checksums)
                self.assertEqual(fetched.call_count, len(info["assets"]))

        manifests()
        return check, replies, payloads, records, manifests

    def test_source_zip_compares_every_file_with_the_commit_without_credentials(self):
        def bundle(files):
            output = io.BytesIO()
            with zipfile.ZipFile(output, "w") as archive:
                for name, value in files.items():
                    archive.writestr(f"app-{SHA}/" + name, value)
            return output.getvalue()

        original = {"LICENSE": b"GPL", "lib/main.dart": b"main() {}"}
        with patch("release.subprocess.check_output", return_value=bundle(original)) as git:
            for files in [original, {"LICENSE": b"GPL"}, dict(original, LICENSE=b"MIT"),
                          dict(original, extra=b"unexpected")]:
                with self.subTest(files=files), \
                        patch("release.urlopen", return_value=io.BytesIO(bundle(files))) as fetch:
                    if files == original:
                        verify_client_source("example/app", SHA)
                    else:
                        with self.assertRaisesRegex(ValueError, "Public source ZIP"):
                            verify_client_source("example/app", SHA)
                    request = fetch.call_args.args[0]
                    self.assertFalse(request.has_header("Authorization"))
                    self.assertEqual(request.full_url, f"https://github.com/example/app/archive/{SHA}.zip")
                    self.assertEqual(git.call_args.args[0][-1], SHA)

    def test_reject_invalid_packages_before_any_release_api_call(self):
        for ref in ("refs/heads/pre", "refs/tags/v2.3.4"):
            env = {"GITHUB_REF": ref, "GITHUB_SHA": SHA, "GITHUB_RUN_NUMBER": "42",
                   "GITHUB_REPOSITORY": "example/app", "GITHUB_RUN_ID": "456"}
            with (self.subTest(ref=ref), tempfile.TemporaryDirectory() as tmp,
                  patch("release.OUTPUT", Path(tmp)), patch("release.read_hub_updates", return_value=UPDATES),
                  patch.dict(os.environ, env), patch("release.GitHub") as api,
                  patch("sys.argv", ["release.py", "publish"]), patch("builtins.print")):
                pubspec = Path("pubspec.yaml").read_text()
                info = metadata(env, pubspec, UPDATES)
                (Path(tmp) / "metadata.json").write_text(json.dumps(info))
                _, _, files, _, _ = self.public_build(info)
                packages = Path(tmp) / "packages"
                packages.mkdir()
                for name in info["assets"][:-1]:
                    (packages / name).write_bytes(files[name])
                verify_packages(info, packages)
                checksums = packages / info["assets"][-1]
                self.assertEqual(checksums.read_text(), files[checksums.name].decode())
                checksums.unlink()
                (packages / f'{info["asset_stem"]}-android-arm64-v8a.apk').write_bytes(b"wrong APK")
                with self.assertRaisesRegex(ValueError, "signing record"):
                    main()
                (packages / info["assets"][0]).unlink()
                with self.assertRaisesRegex(ValueError, "Missing"):
                    main()
                api.assert_not_called()

    def test_public_downloads_have_matching_hashes_and_android_identities(self):
        check, replies, payloads, records, manifests = self.public_build(self.info)
        check()
        payloads[self.info["asset_stem"] + "-proxy-source.tar.gz"] = b"truncated"
        with self.assertRaisesRegex(ValueError, "download digest mismatch"):
            check()
        records[0]["certificateSha256"] = "2" * 64
        manifests()
        with self.assertRaisesRegex(ValueError, "same signing identity"):
            check()
        replies["/releases/tags/pre"]["assets"].pop()
        with self.assertRaisesRegex(ValueError, "attachment list"):
            check()

    def test_public_preview_requires_the_expected_tag_run_links_and_manifest(self):
        check, replies, _, _, manifests = self.public_build(self.info)
        with self.assertRaisesRegex(ValueError, "different run"):
            check("https://github.com/example/app/actions/runs/444")
        (self.directory / self.info["assets"][-1]).write_bytes(b"other file")
        with self.assertRaisesRegex(ValueError, "locally verified"):
            check()
        for broken in ("-proxy-source.tar.gz", "/LICENSE", "-android-arm64-v8a.apk", "/archive/"):
            manifests()
            release = replies["/releases/tags/pre"]
            release["body"] = release["body"].replace(broken, "missing")
            with self.subTest(broken=broken), self.assertRaisesRegex(ValueError, "download link"):
                check()
        manifests()
        replies["/git/ref/tags/pre"]["object"]["sha"] = "b" * 40
        with self.assertRaisesRegex(ValueError, "release identity"):
            check()

    def test_public_formal_dispatch_uses_original_version_codes_and_source(self):
        info = identity("refs/tags/v2.3.4", GITHUB_RUN_NUMBER="43")
        check, replies, _, records, manifests = self.public_build(info)
        rerun = "https://github.com/example/app/actions/runs/678"
        (self.directory / info["assets"][-1]).write_bytes(b"newer local build")
        check(rerun)
        records[0]["versionCode"] += 1
        manifests()
        with self.assertRaisesRegex(ValueError, "signing record"):
            check(rerun)
        replies["/actions/runs/456"]["head_sha"] = "b" * 40
        with self.assertRaisesRegex(ValueError, "different source"):
            check(rerun)

    def test_public_redirect_errors_do_not_print_temporary_download_parameters(self):
        with patch("release.urlopen", side_effect=URLError("temporary-redirect")), patch("release.time.sleep"):
            with self.assertRaisesRegex(ValueError, "Cannot download package.apk") as error:
                public_asset("https://example.test/package.apk")
            self.assertTrue(error.exception.__suppress_context__)

    def test_replaces_old_assets_only_after_publication(self):
        api, calls = self.fake_api()
        def download(request, **kwargs):
            self.assertFalse(request.has_header("Authorization"))
            self.assertFalse(any(method in ("PATCH", "DELETE") for method, _, _ in calls))
            return io.BytesIO(b"package")
        with patch("release.urlopen", side_effect=download) as fetched:
            self.assertTrue(publish(api, self.info, self.directory, "https://example.test/actions/runs/1"))
            self.assertEqual([call.args[0].full_url for call in fetched.call_args_list],
                             ["https://example.test/releases/download/pre/" + name for name in self.info["assets"]])
        update = next(i for i, call in enumerate(calls) if call[0:2] == ("PATCH", "/releases/1"))
        delete = calls.index(("DELETE", "/releases/assets/5", None))
        self.assertGreater(delete, update)
        self.assertEqual(calls[update][2]["prerelease"], True)
        self.assertEqual(calls[update][2]["make_latest"], "false")
        self.assertIn("Changes for 0.1.0", calls[update][2]["body"])

    def test_tag_uses_hub_notes_without_uploading_a_changelog_snapshot(self):
        self.info = identity("refs/tags/v2.3.4")
        for name in self.info["assets"]:
            (self.directory / name).write_bytes(b"package")
        api, calls = self.fake_api(tag="v2.3.4")
        self.assertTrue(publish(api, self.info, self.directory, "https://example.test/run"))
        uploads = [(i, path) for i, (method, path, _) in enumerate(calls)
                   if method == "POST" and path.startswith("https://uploads")]
        patch = next(i for i, call in enumerate(calls) if call[0:2] == ("PATCH", "/releases/1"))
        self.assertEqual(len(uploads), len(self.info["assets"]))
        self.assertTrue(all(i < patch and "changelog.json" not in path for i, path in uploads))
        self.assertIn("Changes for 2.3.4", calls[patch][2]["body"])

    def test_repeat_tag_publication_preserves_published_notes_and_packages(self):
        self.info = identity("refs/tags/v2.3.4")
        for name in self.info["assets"]:
            (self.directory / name).write_bytes(b"package")
        api, calls = self.fake_api(tag="v2.3.4", published=True)
        self.assertTrue(publish(api, self.info, self.directory, "https://example.test/new-run"))
        self.assertTrue(all(method == "GET" for method, _, _ in calls))

    def test_published_tag_with_other_source_or_incomplete_assets_is_not_modified(self):
        self.info = identity("refs/tags/v2.3.4")
        for name in self.info["assets"]:
            (self.directory / name).write_bytes(b"package")
        for body, assets in (("b" * 40, self.info["assets"]), (SHA, self.info["assets"][:-1])):
            api = Mock()
            api.request.side_effect = [
                {"object": {"type": "commit", "sha": SHA}},
                {"id": 1, "draft": False, "body": body, "assets": [{"name": name} for name in assets]},
            ]
            with self.assertRaises(ValueError):
                publish(api, self.info, self.directory, "https://example.test/new-run")
            self.assertTrue(all(call.args[0] == "GET" for call in api.request.call_args_list))


if __name__ == "__main__":
    unittest.main()
