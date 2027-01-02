import io
import json
import os
import sys
import unittest
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import upload as U  # noqa: E402

CONFIG = {"game_version": "1.60.1", "toolkit": {"id": 1, "slug": "gulli-toolkit"},
          "separate": {"CraftProfit": {"id": 2}, "Legacy": {"id": None}}}


class Targets(unittest.TestCase):
    def test_a_separate_module_goes_to_its_own_project(self):
        self.assertEqual(U.targets("CraftProfit-v1.9.0", CONFIG), ["CraftProfit"])

    def test_the_core_and_small_modules_go_to_the_toolkit(self):
        self.assertEqual(U.targets("Core-v1.17.0", CONFIG), ["toolkit"])
        self.assertEqual(U.targets("QuickChat-v2.0.2", CONFIG), ["toolkit"])

    def test_each_project_has_its_own_upload_queue(self):
        self.assertEqual(U.route("CraftProfit-v1.9.0", CONFIG), "CraftProfit")
        self.assertEqual(U.route("Core-v1.17.0", CONFIG), "toolkit")
        self.assertEqual(U.route("XP-v1.2.0", CONFIG), "toolkit")
        self.assertEqual(U.route("all", CONFIG), "all")

    def test_a_module_on_its_way_out_goes_to_the_toolkit_until_it_has_a_project(self):
        def config(**project):
            return dict(CONFIG, separate={"Gathering": dict(project, toolkit=True)})
        self.assertEqual(U.targets("Gathering-v1.2.0", config(id=None)), ["toolkit"])
        self.assertEqual(U.targets("Gathering-v1.2.0", config(id=5)), ["Gathering"])
        groups = {"Gathering": {"tag_name": "Gathering-v1.2.0", "published_at": "2026-12-27T10:00:00Z"}}
        self.assertEqual(U.changed_groups(groups, config(id=5)["separate"], None), ["Gathering"])
        self.assertEqual(U.changed_groups(groups, {"Gathering": {"id": 5}}, None), [])

    def test_toolkit_uploads_the_toolkit(self):
        self.assertEqual(U.targets("toolkit", CONFIG), ["toolkit"])
        self.assertEqual(U.route("toolkit", CONFIG), "toolkit")

    def test_only_toolkit_releases_after_the_last_toolkit_upload_count(self):
        groups = {"Core": {"tag_name": "Core-v1.33.0", "published_at": "2026-11-18T16:52:35Z"},
                  "XP": {"tag_name": "XP-v1.15.0", "published_at": "2026-11-18T16:42:52Z"},
                  "Mail": {"tag_name": "Mail-v1.10.3", "published_at": "2026-11-18T00:34:32Z"},
                  "CraftProfit": {"tag_name": "CraftProfit-v1.15.0", "published_at": "2026-11-18T17:00:00Z"}}
        self.assertEqual(U.changed_groups(groups, CONFIG["separate"], "2026-11-18T16:00:00Z"), ["Core", "XP"])
        self.assertEqual(U.changed_groups(groups, CONFIG["separate"], "2026-11-18T17:00:00Z"), [])
        self.assertEqual(U.changed_groups(groups, CONFIG["separate"], None), ["Core", "Mail", "XP"])
        self.assertEqual(U.toolkit_display("1.33.0", ["Core", "XP"], groups), "Gulli Toolkit 1.33.0 (XP 1.15.0)")
        self.assertEqual(U.toolkit_display("1.33.0", ["Core"], groups), "Gulli Toolkit 1.33.0")
        self.assertEqual(U.toolkit_display("1.33.0", ["Mail", "XP"], groups, most=1),
                         "Gulli Toolkit 1.33.0 (Mail 1.10.3 +1)")

    def test_all_is_every_project(self):
        self.assertEqual(U.targets("all", CONFIG), ["toolkit", "CraftProfit", "Legacy"])

    def test_a_tag_that_is_no_release_stops(self):
        with self.assertRaises(SystemExit):
            U.targets("bundle", CONFIG)

    def test_the_real_config_reads_and_has_the_separate_projects(self):
        with open(U.CONFIG) as f:
            config = json.load(f)
        self.assertEqual(sorted(config["separate"]), ["BuffAdvisor", "Combat", "CraftProfit", "CraftsmansWrit", "Crates", "DungeonPrep", "Gathering", "GatheringGround", "GroupBuffs", "MyBisList", "SimpleMacros", "Treasury", "VendorFlip", "WorthIt"])
        for name in config["separate"]:
            self.assertTrue(os.path.isdir("Gulli-" + name) or name in U.B.DATA_GROUPS, name)

    def test_the_ground_data_never_joins_a_shared_zip(self):
        with open(U.CONFIG) as f:
            config = json.load(f)
        for group in U.B.DATA_GROUPS:
            self.assertEqual(U.targets(group + "-v1.0.0", config), [group])  # so never the toolkit's zip


class Hourly(unittest.TestCase):
    """Each project gets at most one file an hour (owner's request of 2026-12-16)."""

    def test_the_wait_runs_to_an_hour_after_the_last_upload(self):
        last = "2026-12-16T09:00:00Z"
        t = U.iso_seconds(last)
        self.assertEqual(U.wait_seconds(last, t + 600), 3000)
        self.assertEqual(U.wait_seconds(last, t + 3600), 0)
        self.assertEqual(U.wait_seconds(last, t + 7200), 0)

    def test_only_a_job_that_sent_a_file_counts(self):
        def job(name, step):
            steps = [{"name": "Upload", "conclusion": "success"}]
            if step:
                steps.append({"name": U.UPLOADED_STEP, "conclusion": step})
            return {"name": name, "conclusion": "success", "steps": steps}
        self.assertTrue(U.uploaded_by(job("upload toolkit", "success"), "toolkit"))
        self.assertFalse(U.uploaded_by(job("upload toolkit", "skipped"), "toolkit"))
        self.assertFalse(U.uploaded_by(job("upload CraftProfit", "success"), "toolkit"))
        self.assertTrue(U.uploaded_by(job("upload all", "success"), "CraftProfit"))
        # Jobs from before the step, called by Release, still count.
        self.assertTrue(U.uploaded_by(job("curseforge / upload CraftProfit", None), "CraftProfit"))
        self.assertFalse(U.uploaded_by(dict(job("upload toolkit", "success"), conclusion="cancelled"), "toolkit"))

    def test_the_last_upload_is_found_by_the_project_of_the_run(self):
        runs = {"release.yml": [], "curseforge.yml": [
            {"id": 3, "display_title": "CurseForge XP-v1.2.0", "updated_at": "2026-12-16T09:30:00Z"},
            {"id": 2, "display_title": "CurseForge CraftProfit-v1.40.0", "updated_at": "2026-12-16T09:20:00Z"},
            {"id": 1, "display_title": "CurseForge Core-v1.80.0", "updated_at": "2026-12-16T08:10:00Z"}]}
        jobs = {3: [{"name": "upload toolkit", "conclusion": "success", "completed_at": "2026-12-16T09:30:00Z",
                     "steps": [{"name": U.UPLOADED_STEP, "conclusion": "skipped"}]}],
                2: [{"name": "upload CraftProfit", "conclusion": "success", "completed_at": "2026-12-16T09:20:00Z",
                     "steps": [{"name": U.UPLOADED_STEP, "conclusion": "success"}]}],
                1: [{"name": "upload toolkit", "conclusion": "success", "completed_at": "2026-12-16T08:10:00Z",
                     "steps": [{"name": U.UPLOADED_STEP, "conclusion": "success"}]}]}

        def get(url, token):
            if "/jobs" in url:
                return json.dumps({"jobs": jobs[int(url.split("/runs/")[1].split("/")[0])]})
            wf = url.split("/workflows/")[1].split("/")[0]
            return json.dumps({"workflow_runs": runs[wf] if "page=1" in url or wf == "release.yml" else []})
        real = U.B.get
        U.B.get = get
        try:
            self.assertEqual(U.last_upload("o/r", None, "toolkit", CONFIG), "2026-12-16T08:10:00Z")
            self.assertEqual(U.last_upload("o/r", None, "CraftProfit", CONFIG), "2026-12-16T09:20:00Z")
            self.assertEqual(U.last_upload("o/r", None, "Legacy", CONFIG), U.FIRST_SINCE)
        finally:
            U.B.get = real


class Version(unittest.TestCase):
    V = [{"id": 1, "name": "1.15.7", "gameVersionTypeID": 67}, {"id": 2, "name": "1.60.1", "gameVersionTypeID": 99}]

    def test_the_one_named_version(self):
        self.assertEqual(U.pick_version(self.V, "1.60.1"), 2)

    def test_a_fixed_id_wins(self):
        self.assertEqual(U.pick_version(self.V, "1.60.1", 7), 7)

    def test_none_or_two_named_stops(self):
        with self.assertRaises(SystemExit):
            U.pick_version(self.V, "1.60.2")
        with self.assertRaises(SystemExit):
            U.pick_version(self.V + [{"id": 3, "name": "1.60.1"}], "1.60.1")


class Upload(unittest.TestCase):
    def test_a_project_on_hold_or_without_an_id_is_not_uploaded(self):
        config = {"toolkit": {"id": 1}, "separate": {"A": {"id": 2}, "B": {"id": 3, "hold": True}, "C": {"id": None}}}
        self.assertEqual(U.uploadable(["toolkit", "A", "B", "C"], config), ["toolkit", "A"])

    def test_vendor_flip_uploads_to_its_own_project(self):
        # The owner lifted the hold of 2026-11-24 on 2026-11-25; it stays a project of its own.
        with open(U.CONFIG) as f:
            config = json.load(f)
        self.assertEqual(U.uploadable(["VendorFlip"], config), ["VendorFlip"])
        self.assertIn("VendorFlip", config["separate"])

    def test_metadata_links_a_separate_project_to_the_toolkit(self):
        m = U.metadata("Gulli-Legacy 1.3.0", "notes", 2, "gulli-toolkit")
        self.assertEqual(m["gameVersions"], [2])
        self.assertEqual(m["releaseType"], "release")
        self.assertEqual(m["relations"]["projects"][0], {"slug": "gulli-toolkit", "type": "optionalDependency"})
        self.assertNotIn("relations", U.metadata("Gulli Toolkit 1.17.0", "notes", 2))

    def test_metadata_adds_the_other_optional_projects(self):
        m = U.metadata("Gulli-Crates 1.0.0", "notes", 2, "gulli-toolkit", ["auctionator"])
        self.assertEqual([p["slug"] for p in m["relations"]["projects"]], ["gulli-toolkit", "auctionator"])

    def test_metadata_names_what_a_project_cannot_do_without(self):
        m = U.metadata("Gulli-GatheringGround 1.0.0", "notes", 2, None, [], ["gulli-gathering"])
        self.assertEqual(m["relations"]["projects"], [{"slug": "gulli-gathering", "type": "requiredDependency"}])

    def test_multipart_holds_the_metadata_and_the_file(self):
        body, ctype = U.multipart({"metadata": "{}"}, "a.zip", b"ZIPDATA")
        self.assertTrue(ctype.startswith("multipart/form-data; boundary="))
        self.assertIn(b'name="metadata"', body)
        self.assertIn(b'filename="a.zip"', body)
        self.assertIn(b"ZIPDATA", body)

    def test_the_toolkit_zip_leaves_out_the_separate_modules(self):
        def rel(tag):
            return {"tag_name": tag}
        zips = {}
        for tag, folder in [("Core-v1.0.0", "Gulli-Toolkit"), ("XP-v1.0.0", "Gulli-XP"), ("CraftProfit-v1.0.0", "Gulli-CraftProfit")]:
            buf = io.BytesIO()
            with zipfile.ZipFile(buf, "w") as z:
                z.writestr(folder + "/" + folder + ".toc", "## Interface: 16001\n")
            zips[tag] = buf.getvalue()
        real = U.B.zip_of
        U.B.zip_of = lambda r, t: (r["tag_name"] + ".zip", zips[r["tag_name"]])
        try:
            groups = {"Core": rel("Core-v1.0.0"), "XP": rel("XP-v1.0.0"), "CraftProfit": rel("CraftProfit-v1.0.0")}
            data, lines = U.toolkit_zip(groups, CONFIG["separate"], None)
            # A module on its way out stays in until its own page is approved.
            leaving, _ = U.toolkit_zip(groups, {"CraftProfit": {"id": None}, "XP": {"id": 5, "toolkit": True}}, None)
        finally:
            U.B.zip_of = real
        names = zipfile.ZipFile(io.BytesIO(data)).namelist()
        self.assertIn("Gulli-XP/Gulli-XP.toc", names)
        self.assertFalse(any(n.startswith("Gulli-CraftProfit/") for n in names))
        self.assertEqual(lines, ["- Gulli-Toolkit 1.0.0", "- Gulli-XP 1.0.0"])
        names = zipfile.ZipFile(io.BytesIO(leaving)).namelist()
        self.assertEqual(names, ["Gulli-Toolkit/Gulli-Toolkit.toc", "Gulli-XP/Gulli-XP.toc"])


class Retries(unittest.TestCase):
    """GitHub answers 502 now and then; one such answer failed a toolkit upload (#1020)."""

    def opener(self, answers):
        calls = []

        class Body:
            def __init__(self, data):
                self.data = data

            def __enter__(self):
                return self

            def __exit__(self, *a):
                return False

            def read(self):
                return self.data

        def open_(req, timeout):
            calls.append(req)
            a = answers.pop(0)
            if isinstance(a, Exception):
                raise a
            return Body(a)
        return open_, calls

    def err(self, code):
        import urllib.error
        return urllib.error.HTTPError("https://api.github.com/x", code, "x", {}, None)

    def test_a_server_error_is_tried_again(self):
        import urllib.error
        open_, calls = self.opener([self.err(502), urllib.error.URLError("reset"), b"ok"])
        waits = []
        self.assertEqual(U.B.read("req", 60, sleep=waits.append, opener=open_), b"ok")
        self.assertEqual(len(calls), 3)
        self.assertEqual(waits, [U.B.WAIT, U.B.WAIT * 2])

    def test_a_missing_release_is_an_answer(self):
        open_, calls = self.opener([self.err(404), b"never"])
        with self.assertRaises(Exception):
            U.B.read("req", 60, sleep=lambda s: None, opener=open_)
        self.assertEqual(len(calls), 1)

    def test_it_gives_up_after_the_retries(self):
        open_, calls = self.opener([self.err(503)] * (U.B.RETRIES + 1))
        with self.assertRaises(Exception):
            U.B.read("req", 60, sleep=lambda s: None, opener=open_)
        self.assertEqual(len(calls), U.B.RETRIES + 1)


class Refused(unittest.TestCase):
    def test_a_refused_upload_says_why(self):
        import urllib.error
        from unittest import mock
        body = io.BytesIO(b'{"errorCode": 1018,\n "errorMessage": "Invalid slug"}')
        err = urllib.error.HTTPError("https://wow.curseforge.com/x", 400, "Bad Request", {}, body)
        with mock.patch.object(U.urllib.request, "urlopen", side_effect=err):
            with self.assertRaises(SystemExit) as got:
                U.cf("/api/projects/5/upload-file", "secret-token", b"zip", "x")
        self.assertIn("400", str(got.exception))
        self.assertIn("Invalid slug", str(got.exception))
        self.assertNotIn("secret-token", str(got.exception))


if __name__ == "__main__":
    unittest.main()
