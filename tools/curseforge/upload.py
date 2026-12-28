"""Upload Gulli releases to CurseForge.

    CF_API_TOKEN=... GH_TOKEN=... python3 tools/curseforge/upload.py owner/repo <tag | all | toolkit>

The projects are in tools/curseforge/projects.json. A module in "separate" has its own
CurseForge project and gets its own release zip. Every other folder (the core and the small
modules) ships in the "toolkit" project as one zip, rebuilt from the newest release of each.
A module that moves out of the toolkit has "toolkit": true until CurseForge approved its own
project: it stays in the toolkit's zip meanwhile, so nobody loses it before the new page is there.
Each project gets at most one file an hour (owner's request of 2026-12-16): after a release,
Release starts CurseForge, which waits until an hour has passed since that project's last upload
(`--wait`; a newer release of the same project cancels the wait, see curseforge.yml) and then
uploads the newest release, only when something of that project was released since its last
upload, so a batch of releases makes one file and an unchanged zip is never sent twice
(CurseForge rejects it as a duplicate). The versions in between are skipped on CurseForge.
"toolkit" does the same at once; another tag given by hand uploads that project at once; "all"
uploads every project once. Without a token, or for a project without an id, it says so and does nothing.
Standard library only.
"""

import io
import json
import os
import sys
import urllib.error
import urllib.request
import uuid
import zipfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bundle"))
import build_bundle as B  # noqa: E402

CF = "https://wow.curseforge.com"
CONFIG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "projects.json")


def targets(tag, config):
    """What a release uploads: ["toolkit"] or [<separate module>]; "all" gives every project."""
    sep = config["separate"]
    if tag == "all":
        return ["toolkit"] + sorted(sep)
    if tag == "toolkit":
        return ["toolkit"]
    m = B.TAG.match(tag or "")
    if not m:
        raise SystemExit("%r is not a release tag" % tag)
    group = m.group(1)
    if group not in sep or (sep[group].get("toolkit") and not sep[group].get("id")):
        return ["toolkit"]
    return [group]


def outside(separate):
    """The tag groups the toolkit's zip leaves out: all but those still on their way out of it."""
    return {g for g, project in separate.items() if not project.get("toolkit")}


def changed_groups(groups, separate, since):
    """The toolkit's tag groups whose newest release came out after `since` (ISO time or None)."""
    out = outside(separate)
    return sorted((g for g, r in groups.items() if g not in out and (since is None or (r.get("published_at") or "") > since)),
                  key=lambda g: (g != "Core", g))


def toolkit_display(core, changed, groups, most=3):
    """'Gulli Toolkit 1.33.0', or with the modules that changed: '... (XP 1.15.0, Mail 1.10.3 +2)'."""
    mods = ["%s %s" % (g, B.TAG.match(groups[g]["tag_name"]).group(2)) for g in changed if g != "Core"]
    display = "Gulli Toolkit %s" % core
    if mods:
        display += " (%s%s)" % (", ".join(mods[:most]), " +%d" % (len(mods) - most) if len(mods) > most else "")
    return display


# The last toolkit upload before jobs were named "upload toolkit" (Gulli Toolkit 1.33.0).
FIRST_SINCE = "2026-11-18T16:53:37Z"
HOUR = 3600
# The step of curseforge.yml that runs only when a file went to CurseForge.
UPLOADED_STEP = "Uploaded to CurseForge"


def uploaded_by(job, project):
    """Whether this job put a file of `project` on CurseForge."""
    name = job.get("name") or ""
    if job.get("conclusion") != "success" or not (name.endswith("upload " + project) or name.endswith("upload all")):
        return False
    steps = [st for st in job.get("steps") or [] if st.get("name") == UPLOADED_STEP]
    # A job from before that step counts as an upload, as it did then.
    return not steps or steps[0].get("conclusion") == "success"


def tag_of_run(run):
    """The tag a CurseForge run was started with: its run-name is 'CurseForge <tag>'."""
    title = run.get("display_title") or ""
    return title[len("CurseForge "):] if title.startswith("CurseForge ") else None


def last_upload(repo, token, project, config, pages=3):
    """When `project` last got a file on CurseForge (ISO time)."""
    newest = FIRST_SINCE
    # Release called the upload itself until 2026-12-16; its jobs are 'curseforge / upload <project>'.
    runs = json.loads(B.get("%s/repos/%s/actions/workflows/release.yml/runs?per_page=30" % (B.API, repo), token))
    for run in runs.get("workflow_runs", []):
        if (run.get("updated_at") or "") <= newest:
            continue
        newest = max([newest] + [j.get("completed_at") or "" for j in jobs_of(repo, token, run) if uploaded_by(j, project)])
    for page in range(1, pages + 1):
        runs = json.loads(B.get("%s/repos/%s/actions/workflows/curseforge.yml/runs?status=success&per_page=100&page=%d"
                                % (B.API, repo, page), token)).get("workflow_runs", [])
        for run in runs:
            tag = tag_of_run(run)
            try:
                hit = tag is None or route(tag, config) in (project, "all")
            except SystemExit:
                hit = False
            if not hit or (run.get("updated_at") or "") <= newest:
                continue
            done = [j.get("completed_at") or "" for j in jobs_of(repo, token, run) if uploaded_by(j, project)]
            if done:
                return max([newest] + done)  # runs come newest first
        if len(runs) < 100:
            break
    return newest


def jobs_of(repo, token, run):
    return json.loads(B.get("%s/repos/%s/actions/runs/%d/jobs?per_page=100" % (B.API, repo, run["id"]), token)).get("jobs", [])


def iso_seconds(iso):
    import calendar
    import time
    return calendar.timegm(time.strptime(iso, "%Y-%m-%dT%H:%M:%SZ"))


def wait_seconds(last, now, hour=HOUR):
    """How long an upload waits so that a project gets at most one file an hour."""
    return max(0, int(iso_seconds(last) + hour - now))


def route(tag, config):
    """The concurrency key of an upload: one queue per project, so a batch of releases never
    drops a module's upload, and toolkit uploads that wait fold into the newest one."""
    t = targets(tag, config)
    return "all" if len(t) > 1 else t[0]


def project_of(target, config):
    return config["toolkit"] if target == "toolkit" else config["separate"][target]


def pick_version(versions, name, fixed=None):
    """The game version id for the Forever build: the fixed id, else the one version so named."""
    if fixed:
        return int(fixed)
    hits = [v for v in versions if v.get("name") == name]
    if len(hits) != 1:
        near = sorted({"%s (id %s, type %s)" % (v.get("name"), v.get("id"), v.get("gameVersionTypeID"))
                       for v in versions if str(v.get("name", "")).startswith(name.rsplit(".", 1)[0])})
        raise SystemExit("%d game versions are named %s; set game_version_id in projects.json. Near: %s"
                         % (len(hits), name, ", ".join(near) or "none"))
    return hits[0]["id"]


def metadata(display, changelog, version_id, toolkit_slug=None, optional=(), required=()):
    meta = {"changelog": changelog, "changelogType": "markdown", "displayName": display,
            "gameVersions": [version_id], "releaseType": "release"}
    links = [(s, "requiredDependency") for s in required]
    links += [(s, "optionalDependency") for s in ([toolkit_slug] if toolkit_slug else []) + list(optional)]
    if links:
        meta["relations"] = {"projects": [{"slug": s, "type": kind} for s, kind in links]}
    return meta


def multipart(fields, file_name, file_bytes):
    boundary = uuid.uuid4().hex
    out = io.BytesIO()
    for k, v in fields.items():
        out.write(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % (boundary, k, v)).encode())
    out.write(("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%s\"\r\n"
               "Content-Type: application/zip\r\n\r\n" % (boundary, file_name)).encode())
    out.write(file_bytes)
    out.write(("\r\n--%s--\r\n" % boundary).encode())
    return out.getvalue(), "multipart/form-data; boundary=" + boundary


def cf(path, token, data=None, ctype=None):
    req = urllib.request.Request(CF + path, data=data, headers={"X-Api-Token": token, "User-Agent": "gulli-toolkit"})
    if ctype:
        req.add_header("Content-Type", ctype)
    if data is None:
        return json.loads(B.read(req, 120))
    # An upload is sent once: CurseForge may have taken it before the error came back.
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        # The reason (a wrong relation, a duplicate file) is only in the body.
        reason = " ".join(e.read(2000).decode("utf-8", "replace").split())
        raise SystemExit("::error::CurseForge refused %s with %d: %s" % (path, e.code, reason or "no reason given"))


def toolkit_zip(groups, separate, token):
    """One zip of the core and every module without its own project, and the lines of versions."""
    buf, lines, out_of_it = io.BytesIO(), [], outside(separate)
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as out:
        for group in sorted(groups, key=lambda g: (g != "Core", g.lower())):
            if group in out_of_it:
                continue
            rel = groups[group]
            name, raw = B.zip_of(rel, token)
            with zipfile.ZipFile(io.BytesIO(raw)) as z:
                for info in z.infolist():
                    top = info.filename.split("/", 1)[0]
                    if ".." in info.filename.split("/") or info.filename.startswith("/"):
                        raise SystemExit("%s has an unsafe path %s" % (name, info.filename))
                    if top in separate_folders(separate):
                        raise SystemExit("%s holds %s, which has its own project" % (name, top))
                    if not info.is_dir():
                        out.writestr(info, z.read(info))
            lines.append("- %s %s" % (B.folder_of(group), B.TAG.match(rel["tag_name"]).group(2)))
    return buf.getvalue(), lines


def separate_folders(separate):
    return {B.folder_of(g) for g in outside(separate)}


def uploadable(wanted, config):
    """The targets that go to CurseForge now: those with a project id that is not on hold."""
    want = []
    for t in wanted:
        project = project_of(t, config)
        if not project.get("id"):
            print("::notice::%s has no CurseForge project id in projects.json yet; nothing uploaded." % t)
        elif project.get("hold"):
            print("::notice::%s is on hold in projects.json (owner's decision); nothing uploaded." % t)
        else:
            want.append(t)
    return want


def main(repo, tag):
    with open(CONFIG) as f:
        config = json.load(f)
    cf_token = os.environ.get("CF_API_TOKEN")
    gh_token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    want = uploadable(targets(tag, config), config)
    if not want:
        return
    if not cf_token:
        print("::notice::No CF_API_TOKEN secret; nothing uploaded to CurseForge.")
        return
    version_id = pick_version(cf("/api/game/versions", cf_token), config["game_version"], config.get("game_version_id"))
    groups = B.newest_releases(repo, gh_token)
    uploaded = False
    for t in want:
        pid = project_of(t, config)["id"]
        if t == "toolkit":
            if "Core" not in groups:
                raise SystemExit("no Core-v release yet")
            core = B.TAG.match(groups["Core"]["tag_name"]).group(2)
            if tag == "toolkit" or os.environ.get("FROM_RELEASE") == "1":
                since = last_upload(repo, gh_token, "toolkit", config)
                changed = changed_groups(groups, config["separate"], since)
                if not changed:
                    print("::notice::Nothing in the toolkit was released since %s; nothing uploaded." % since)
                    continue
            else:
                m = B.TAG.match(tag) if tag != "all" else None
                changed = [m.group(1)] if m else []
            data, lines = toolkit_zip(groups, config["separate"], gh_token)
            display = toolkit_display(core, changed, groups)
            file_name = "Gulli-Toolkit-%s.zip" % display.split(" ", 2)[2].replace(", ", "-").replace(" ", "-") \
                .replace("(", "").replace(")", "").replace("+", "and")
            notes = "".join("## %s\n\n%s\n\n" % (groups[g]["tag_name"], groups[g].get("body") or "")
                            for g in changed if g in groups)
            changelog = notes + "## In this zip\n\n" + "\n".join(lines) + "\n"
            meta = metadata(display, changelog, version_id)
        else:
            rel = groups.get(t)
            if not rel:
                print("::warning::%s has no published release yet." % t)
                continue
            if os.environ.get("FROM_RELEASE") == "1":
                since = last_upload(repo, gh_token, t, config)
                if (rel.get("published_at") or "") <= since:
                    print("::notice::%s %s is on CurseForge already (last upload %s); nothing uploaded."
                          % (t, rel["tag_name"], since))
                    continue
            file_name, data = B.zip_of(rel, gh_token)
            ver = B.TAG.match(rel["tag_name"]).group(2)
            body = rel.get("body") or "Gulli-%s %s" % (t, ver)
            meta = metadata("Gulli-%s %s" % (t, ver), body, version_id, config["toolkit"].get("slug"),
                            config["separate"][t].get("optional", []), config["separate"][t].get("required", []))
        payload, ctype = multipart({"metadata": json.dumps(meta)}, file_name, data)
        res = cf("/api/projects/%s/upload-file" % pid, cf_token, payload, ctype)
        print("Uploaded %s to project %s as file %s (%s)" % (file_name, pid, res.get("id"), meta["displayName"]))
        uploaded = True
    out = os.environ.get("GITHUB_OUTPUT")
    if out and uploaded:
        with open(out, "a") as f:
            f.write("uploaded=1\n")


def wait_main(repo, tag):
    """Seconds to wait before this release's upload (printed for curseforge.yml)."""
    import time
    with open(CONFIG) as f:
        config = json.load(f)
    project = route(tag, config)
    if project == "all":
        print(0)
        return
    last = last_upload(repo, os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN"), project, config)
    secs = wait_seconds(last, time.time())
    print("%s was last uploaded at %s; waiting %d s." % (project, last, secs), file=sys.stderr)
    print(secs)


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--route":
        with open(CONFIG) as f:
            print(route(sys.argv[2], json.load(f)))
        sys.exit(0)
    if len(sys.argv) == 4 and sys.argv[1] == "--wait":
        wait_main(sys.argv[2], sys.argv[3])
        sys.exit(0)
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])
