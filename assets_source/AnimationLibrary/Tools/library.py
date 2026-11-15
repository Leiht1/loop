
"""Loopbound animation library CLI."""
import argparse
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import tempfile
import sys
from pathlib import Path

LIB = Path(__file__).resolve().parents[1]
ROOT = LIB.parents[1]
CAT = LIB / "Catalog"
FORMATS = {".fbx", ".glb", ".gltf", ".blend", ".bvh", ".dae"}
GODOT = ROOT / "Loopbound/assets/animations"
IGNORE = {".git", ".godot", "snapshots", "local_previews", "Previews", "Incoming", "__pycache__"}


def read(path, default=None):
    return json.loads(path.read_text(encoding="utf-8-sig")) if path.exists() else default


def write(path, data):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as fp:
        json.dump(data, fp, ensure_ascii=False, indent=2)
        fp.write("\n")
    os.replace(fp.name, path)


def rel(path):
    return path.relative_to(ROOT).as_posix()


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def files_under(directory):
    for parent, children, files in os.walk(directory):
        children[:] = sorted(name for name in children if name not in IGNORE)
        for name in sorted(files):
            yield Path(parent) / name


def worker(blender, job):
    with tempfile.TemporaryDirectory(prefix="loopbound-animation-") as folder:
        folder = Path(folder)
        job["result"] = str(folder / "result.json")
        script = folder / "job.json"
        write(script, job)
        command = [blender, "-b", "-t", "4", "--factory-startup", "--disable-autoexec",
                   "--python-exit-code", "1", "--python", str(LIB / "Tools/blender_worker.py"), "--", str(script)]
        with (folder / "blender.log").open("wb") as log:
            result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, cwd=ROOT)
        if result.returncode or not Path(job["result"]).exists():
            raise RuntimeError((folder / "blender.log").read_text(encoding="utf-8", errors="replace")[-6000:])
        return read(Path(job["result"]))


def pack_for(path):
    value = rel(path).lower()
    if LIB / "Sources" in path.parents:
        return path.relative_to(LIB / "Sources").parts[0]
    if value.startswith("loopbound/assets/enemies/skeleton/"):
        return "kaykit-skeletons"
    if value.startswith("loopbound/assets/environment/ruins/"):
        return "kenney-fantasy-town"
    if "kinemiq" in value:
        return "kinemiq-ual2" if re.match(r"(turn180_|walk_[lrb])", path.name) else "kinemiq-free"
    if "universal animation library 2" in value:
        return "quaternius-ual2"
    if "universal animation library" in value:
        return "quaternius-ual1"
    if path.name.startswith("tripo_") or "motion_reference" in value:
        return "tripo"
    if "ranger" in value or path.parent == GODOT:
        return "ranger"
    return "unclassified"


def classification(name):
    terms = re.sub(r"([a-z])([A-Z])", r"\1 \2", name).replace("_", " ").lower()
    tags = []
    rules = {
        "Locomotion/Idle": r"idle|stance", "Locomotion/Walk": r"walk",
        "Locomotion/Run": r"run|sprint|jog", "Locomotion/Strafe": r"strafe|walk [lr]\b",
        "Locomotion/Backward": r"walk.*(bwd|back)", "Locomotion/Turn": r"turn",
        "Locomotion/Jump": r"jump", "Locomotion/Fall": r"fall|in the air",
        "Locomotion/Land": r"land", "Combat/Light Attack": r"light cut|light attack|attack 01|jab",
        "Combat/Heavy Attack": r"heavy", "Combat/Combo": r"combo",
        "Combat/Thrust": r"thrust|stab", "Combat/Slash": r"slash|sword.*(swing|attack|combo|cut)|attack 01",
        "Combat/Spin Attack": r"spin.*attack", "Combat/Aerial Attack": r"(air|jump).*attack",
        "Combat/Hit Reaction": r"hit to|hit react|receive hit", "Combat/Block": r"block",
        "Combat/Parry": r"parry", "Combat/Knockback": r"knockback",
        "Dodge/Roll": r"roll", "Dodge/Dash": r"dash",
        "Skills/Casting": r"cast", "Skills/Charge": r"charge", "Skills/Release": r"release",
        "Skills/Special Attack": r"special.*attack", "Skills/Elemental Attack": r"elemental",
        "Boss/Roar": r"roar", "Interaction/Pick Up": r"pick up|pickup", "Interaction/Push": r"push",
        "Interaction/Pull": r"pull", "Interaction/Open": r"open", "Interaction/Climb": r"climb",
        "Death/Death": r"death|dead", "Death/Knockdown": r"knock.?down", "Death/Get Up": r"get up|getup"
    }
    for tag, pattern in rules.items():
        if re.search(pattern, terms):
            tags.append(tag)
    direction = next((label for label, pattern in [
        ("left", r"\bleft\b|\bl\b"), ("right", r"\bright\b|\br\b"),
        ("backward", r"\bbwd\b|\bback\b|backward"), ("forward", r"forward|\bfront\b|\bfwd\b")
    ] if re.search(pattern, terms)), None)
    if "dodge" in terms or "evade" in terms or "Dodge/Roll" in tags:
        tags.append("Dodge/" + direction.title() if direction else "Dodge")
    weapon = next((word for word in ["sword", "shield", "axe", "bow", "gun", "staff"] if word in terms), None)
    return {"tags": tags, "weapon": weapon, "hands": 2 if re.search(r"2h|two hand", terms) else None,
            "direction": direction, "attack_direction": None,
            "space": "air" if re.search(r"airborne|in the air|aerial", terms) else None,
            "target_contact": None}


def asset_hash(path):
    raw = digest(path)
    if path.suffix.lower() != ".gltf":
        return raw
    from urllib.parse import unquote, urlsplit
    payload = read(path)
    dependencies = {}
    for item in payload.get("buffers", []) + payload.get("images", []):
        uri = item.get("uri", "")
        if uri and not uri.startswith("data:"):
            parsed = urlsplit(uri)
            resource = (path.parent / unquote(parsed.path)).resolve()
            if parsed.scheme or parsed.netloc or not resource.is_relative_to(ROOT):
                raise ValueError(f"Unsupported glTF dependency: {uri}")
            dependencies[uri] = digest(resource)
    return hashlib.sha256(json.dumps([raw, dependencies], sort_keys=True).encode()).hexdigest() if dependencies else raw


def engine_clip(path, cache):
    text = path.read_text(encoding="utf-8")
    if 'type="Animation"' not in text[:100] or not re.search(r'Skeleton3D:[^"]+', text):
        return {}
    target = ROOT / "assets_source/characters/ranger/locomotion_v3.blend"
    rigs = cache.get(asset_hash(target), {}).get("rigs", {})
    rig = next(((name, data) for name, data in rigs.items() if len(data["bones"]) == 71), None)
    length = re.search(r"^length = ([0-9.]+)", text, re.M)
    if not rig or not length:
        return {"error": "Missing Ranger skeleton evidence or resource length"}
    name, data = rig
    root_channels = []
    has_root = False
    for track in re.split(r'^tracks/\d+/type = ', text, flags=re.M)[1:]:
        if ':Root")' not in track:
            continue
        dimensions = 3 if track.startswith('"position_3d"') else 4 if track.startswith('"rotation_3d"') else 0
        if not dimensions:
            continue
        has_root = True
        keys = re.search(r'keys = PackedFloat32Array\(([^)]*)\)', track)
        if keys:
            values = [float(value.strip()) for value in keys[1].split(",")]
            stride = dimensions + 2
            if any(max(values[index::stride]) - min(values[index::stride]) > 0.0001
                   for index in range(2, stride)):
                root_channels.append(track.splitlines()[0].strip('"'))
    timestamps = re.search(r'keys = PackedFloat32Array\(([\d., -]+)\)', text)
    fps = None
    if timestamps:
        values = [float(value.strip()) for value in timestamps[1].split(",")]
        stride = 6 if 'tracks/0/type = "rotation_3d"' in text else 5
        times = values[::stride]
        if len(times) > 2 and all(abs(t - i / 30.0) < 0.0001 for i, t in enumerate(times)):
            fps = 30
    return {"rigs": {name: data}, "clips": [{"clip": path.stem, "slot": None, "rig": name,
            "duration": float(length[1]), "sample_fps": fps, "frame_range": None,
            "root_motion": bool(root_channels) if has_root else None, "root_channels": root_channels}]}


def scan(blender, refresh=False):
    packs = read(CAT / "packs.json")
    reviews = read(CAT / "reviews.json", {})
    cache = read(CAT / "scan_cache.json", {})
    groups, errors = {}, {}
    for path in files_under(ROOT):
        suffix = path.suffix.lower()
        if suffix not in FORMATS and not (suffix == ".tres" and path.parent == GODOT):
            continue
        try:
            groups.setdefault(asset_hash(path), []).append(path)
        except (ValueError, OSError) as error:
            errors[rel(path)] = str(error)
    todo = {}
    for sha, paths in groups.items():
        paths.sort(key=lambda p: (pack_for(p) not in packs, LIB / "Sources" in p.parents, len(rel(p)), rel(p)))
        if paths[0].suffix.lower() in FORMATS and (refresh or sha not in cache or "error" in cache[sha]):
            todo[sha] = str(paths[0])
    print(f"{len(groups)} unique files; Blender scanning {len(todo)}", flush=True)
    if todo:
        cache.update(worker(blender, {"mode": "scan", "assets": todo}))
    rows, assets, rigs = [], [], {}
    derivatives = {}
    for record in (LIB / "Retargeted").glob("*.json"):
        data = read(record)
        if record.with_suffix(".blend").is_file():
            derivatives[rel(record.with_suffix(".blend"))] = data
    for sha, paths in groups.items():
        path = paths[0]
        pack = pack_for(path)
        derivative = derivatives.get(rel(path))
        details = packs.get(pack, {})
        result = engine_clip(path, cache) if path.suffix.lower() == ".tres" else cache.get(sha, {})
        status = "scan_error" if "error" in result else "animated" if result.get("clips") else "no_skeletal_clips"
        assets.append({"sha256": sha, "paths": [rel(p) for p in paths], "state": status,
                       "pack": pack, "error": result.get("error"), "clips": len(result.get("clips", []))})
        for clip in result.get("clips", []):
            metadata = classification(f"{path.stem} {clip['clip']}")
            rig = result["rigs"][clip["rig"]]
            signature = hashlib.sha256(json.dumps(rig["bones"], sort_keys=True).encode()).hexdigest()[:20]
            rigs[signature] = rig["bones"]
            name = clip["clip"]
            key = "anim-" + hashlib.sha256(f"{sha}\n{name}\n{clip['slot']}".encode()).hexdigest()[:24]
            rights = {field: details.get(field) for field in ("author", "url", "license", "commercial", "attribution", "evidence")}
            rights["status"] = "confirmed" if (rights["license"] and rights["evidence"]
                                               and type(rights["commercial"]) is bool
                                               and type(rights["attribution"]) is bool) else "pending"
            row = dict(clip, **metadata, id=key, name=name, pack=pack, path=rel(path),
                       sha256=sha, skeleton=signature, bone_count=len(rig["bones"]),
                       rights=rights, retarget="needed", reuse="B", quality="metadata_only",
                       preview=None, preview_status="queued", notes="", fps=None, fps_basis="import sampling")
            if name in {"Armature", "Animation"}:
                row["name"] = path.stem
            if path.suffix.lower() in {".blend", ".fbx", ".bvh", ".tres"}:
                row.update(fps=clip["sample_fps"], fps_basis="file/scene rate" if clip["sample_fps"] else None)
            if pack == "kinemiq-free":
                row.update(fps=30, fps_basis="pack README")
            for rule in reviews.get("rules", []):
                if (pack in rule.get("packs", [pack])
                        and re.search(rule.get("path", "."), rel(path), re.I)
                        and re.search(rule.get("clip", "."), clip["clip"], re.I)):
                    row.update(rule["set"])
            row.update(reviews.get("clips", {}).get(key, {}))
            if derivative:
                record = next((item for item in derivative.get("clips", []) if item["clip"] == name), derivative)
                row.update(retarget="adapted", source_id=record["source"], retarget_profile=derivative["profile"])
            preview = LIB / "Previews" / key / "index.html"
            if preview.is_file():
                row.update(preview=rel(preview), preview_status="generated")
            rows.append(row)
    by_id = {row["id"]: row for row in rows}
    for row in rows:
        if source := by_id.get(row.get("source_id")):
            row.update(motion_source_rights=source["rights"], tags=source["tags"], weapon=source["weapon"],
                       hands=source["hands"], direction=source["direction"])
            source.setdefault("retargeted_assets", []).append(row["id"])
    for row in rows:
        if alternative := by_id.get(row.get("preview_from")):
            if not row["preview"] and alternative["preview"]:
                row.update(preview=alternative["preview"], preview_status="counterpart")
    rows.sort(key=lambda row: (row["pack"], row["name"].casefold(), row["path"]))
    write(CAT / "animations.json", {"schema": 1, "packs": packs, "assets": assets, "animations": rows,
                                    "skeletons": rigs, "read_errors": errors, "references": reviews.get("references", [])})
    write(CAT / "scan_cache.json", {sha: cache[sha] for sha in groups if sha in cache})
    print(f"{len(rows)} clips, {sum(a['state']=='animated' for a in assets)} animated files, "
          f"{sum(len(a['paths'])-1 for a in assets)} duplicate paths")
    print(f"{sum(a['state']=='scan_error' for a in assets) + len(errors)} scan errors")
    return rows


def import_assets(args):
    incoming = LIB / "Incoming" / args.folder
    if (not args.folder or Path(args.folder).name != args.folder
            or not re.fullmatch(r"[a-z0-9][a-z0-9-]*", args.pack)):
        raise ValueError("Use a single Incoming folder name and a lowercase pack slug")
    if not incoming.is_dir() or incoming.is_symlink() or incoming.resolve().parent != (LIB / "Incoming").resolve():
        raise ValueError("Incoming pack folder not found")
    inputs = list(files_under(incoming))
    if any(path.is_symlink() or not path.resolve().is_relative_to(incoming.resolve()) for path in inputs):
        raise ValueError("Incoming packs must use local files")
    assets = [path for path in inputs if path.suffix.lower() in FORMATS]
    if not assets:
        raise ValueError("Incoming folder has no supported assets")
    dest = LIB / "Sources" / args.pack / incoming.name
    packs = read(CAT / "packs.json")
    metadata = read(incoming / "pack.json", {})
    fields = {"name", "author", "url", "license", "commercial", "attribution", "evidence"}
    if extras := metadata.keys() - fields:
        raise ValueError(f"Unknown pack fields: {sorted(extras)}")
    if any(metadata.get(field) is not None and type(metadata[field]) is not bool for field in ("commercial", "attribution")):
        raise ValueError("commercial and attribution must be true, false or null")
    if args.pack in packs and metadata and any(packs[args.pack].get(k) != v for k, v in metadata.items()):
        raise ValueError("Pack metadata differs from Catalog/packs.json")
    existing = {a["sha256"]: a["paths"][0] for a in read(CAT / "animations.json", {}).get("assets", [])}
    for path in assets:
        if path.suffix.lower() == ".gltf":
            # glTF companions must remain available after the pack is archived.
            from urllib.parse import unquote, urlsplit
            document = read(path)
            for item in document.get("buffers", []) + document.get("images", []):
                uri = item.get("uri", "")
                if uri and not uri.startswith("data:"):
                    parsed = urlsplit(uri)
                    companion = (path.parent / unquote(parsed.path)).resolve()
                    if not companion.is_relative_to(incoming.resolve()):
                        raise ValueError(f"glTF companion must be inside the Incoming pack: {uri}")
        sha = asset_hash(path)
        if sha in existing:
            print(f"Duplicate: {path.name} -> {existing[sha]}")
        existing.setdefault(sha, rel(path))
    expected = {path.relative_to(incoming): digest(path) for path in inputs}
    if dest.exists():
        actual = {path.relative_to(dest): digest(path) for path in files_under(dest)}
        if actual != expected:
            raise ValueError(f"Source archive differs; existing files left intact: {rel(dest)}")
    else:
        dest.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=dest.parent) as temporary:
            stage = Path(temporary) / "archive"
            for part, sha in expected.items():
                copy = stage / part
                copy.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(incoming / part, copy)
                if digest(copy) != sha:
                    raise ValueError(f"Copy checksum mismatch: {part}")
            stage.rename(dest)
    packs.setdefault(args.pack, {"name": args.pack, **metadata})
    write(CAT / "packs.json", packs)
    scan(args.blender)


ALIASES = {"单手剑": "sword", "双手剑": "sword", "横斩": "horizontal", "轻攻击": "light attack",
           "走路": "walk", "奔跑": "run", "闪避": "dodge", "空中": "air", "重攻击": "heavy attack", "翻滚": "roll"}


def search(args, rows):
    terms = [ALIASES.get(term, term).lower().replace("_", " ") for term in args.query]
    categories = [item.lower() for item in args.category]
    desired = 1 if "单手剑" in args.query else 2 if "双手剑" in args.query else None
    matches = []
    for row in rows:
        rights = row["rights"]
        licenses = {rights["status"], rights["license"]}
        if rights["commercial"] is True and rights["status"] == "confirmed":
            licenses.add("commercial")
        if args.license and args.license not in licenses:
            continue
        if args.root_motion and row["root_motion"] is not {"yes": True, "no": False, "unknown": None}[args.root_motion]:
            continue
        if args.retarget == "ready" and row["retarget"] not in {"adapted", "in_game"}:
            continue
        if args.retarget and args.retarget != "ready" and args.retarget != row["retarget"]:
            continue
        if args.min_seconds is not None and row["duration"] < args.min_seconds:
            continue
        if args.max_seconds is not None and row["duration"] > args.max_seconds:
            continue
        tags = [tag.lower() for tag in row["tags"]]
        facets_requested = []
        if args.weapon:
            facets_requested.append(row["weapon"] == args.weapon.lower())
        if args.hands:
            facets_requested.append(row["hands"] == args.hands)
        if args.direction:
            facets_requested.append(args.direction.lower() in {row["direction"], row["attack_direction"]})
        facets_requested.extend(any(tag == category or tag.startswith(category + "/") for tag in tags)
                                for category in categories)
        facets = " ".join(tags + [str(row[k] or "") for k in
                          ("weapon", "direction", "attack_direction", "space")]).lower()
        name = row["name"].lower().replace("_", " ")
        hits = sum(term in facets or term in name for term in terms)
        if (terms or facets_requested) and not hits and not any(facets_requested):
            continue
        exact = hits == len(terms) and all(facets_requested) and (desired is None or desired == row["hands"])
        rank = (hits + sum(facets_requested)) * 10 + sum(term in facets for term in terms) * 3
        rank += 4 if row["quality"] == "preview_reviewed" else 0
        rank += 2 if row["preview"] else 0
        rank += 2 if desired is not None and desired == row["hands"] else 0
        matches.append((exact, rank, row))
    matches.sort(key=lambda item: (not item[0], -item[1], item[2]["name"].casefold(), item[2]["path"]))
    if any(exact for exact, _, _ in matches):
        matches = [match for match in matches if match[0]]
    for exact, _, row in matches[:args.limit]:
        rights = row["rights"]
        print(f"{'MATCH' if exact else 'RELATED'} {row['id']} {row['name']} | {row['duration']:.2f}s | "
              f"{row['reuse']} {row['retarget']} | {rights['status']} {rights['license'] or ''}")
        url = rights["url"] or row.get("motion_source_rights", {}).get("url") or row.get("motion_source", {}).get("url")
        print(f"  {row['path']} #{row['clip']} | {url or 'source pending'}")
        print(f"  {', '.join(row['tags']) or 'unclassified'} | {row['quality']} | "
              f"preview: {row['preview'] or row['preview_status']}")
    if not matches:
        print("No candidates under these filters. Try fewer constraints or broader category terms.")


def preview(args, row):
    if not row["slot"]:
        raise ValueError("Select a BLEND or GLB counterpart for this Godot resource")
    directory = LIB / "Previews" / row["id"]
    views = ["front", "side"] + (["back", "diagonal"] if args.extra_views else [])
    with tempfile.TemporaryDirectory(dir=LIB / "Previews") as temporary:
        stage = Path(temporary) / "frames"
        result = worker(args.blender, {"mode": "preview", "path": str(ROOT / row["path"]), "clip": row,
                                       "directory": str(stage), "views": views})
        template = (LIB / "Tools/preview.html").read_text(encoding="utf-8")
        config = json.dumps({**result, "duration": row["duration"]}).replace("<", r"\u003c")
        document = template.replace("__CONFIG__", config).replace("__TITLE__", html.escape(row["name"]))
        document = document.replace("__SOURCE__", html.escape(row["path"]))
        (stage / "index.html").write_text(document, encoding="utf-8")
        backup = Path(temporary) / "previous"
        if directory.exists():
            directory.rename(backup)
        try:
            stage.rename(directory)
        except OSError:
            if backup.exists():
                backup.rename(directory)
            raise
    catalog = read(CAT / "animations.json")
    for entry in catalog["animations"]:
        if entry["id"] == row["id"]:
            entry.update(preview=rel(directory / "index.html"), preview_status="generated")
        elif entry.get("preview_from") == row["id"]:
            entry.update(preview=rel(directory / "index.html"), preview_status="counterpart")
    write(CAT / "animations.json", catalog)
    print(rel(directory / "index.html"))


def retarget(args, rows):
    row = rows[0]
    if not re.fullmatch(r"[A-Za-z0-9_-]+", args.profile) or any(not item["slot"] for item in rows):
        raise ValueError("Select a source clip and a valid profile name")
    profile = read(LIB / "RetargetProfiles" / (args.profile + ".json"))
    if not profile:
        raise ValueError(f"Unknown profile: {args.profile}")
    if len({item["path"] for item in rows}) != 1:
        raise ValueError("Batch retarget expects one source file")
    name = row["id"] if len(rows) == 1 else f"{row['pack']}-{row['sha256'][:12]}"
    output = LIB / "Retargeted" / f"{name}-{args.profile}.blend"
    if output.exists():
        raise ValueError(f"Output already exists: {rel(output)}")
    with tempfile.TemporaryDirectory(dir=output.parent) as temporary:
        stage = Path(temporary) / output.name
        result = worker(args.blender, {"mode": "retarget", "path": str(ROOT / row["path"]), "clips": rows,
                                       "profile": profile, "root": str(ROOT), "output": str(stage)})
        stage.rename(output)
    write(output.with_suffix(".json"), {"source": row["id"], "profile": args.profile, **result})
    print(rel(output), f"{len(rows)} clips")
    scan(args.blender)


def main():
    if sys.stdout.encoding:
        sys.stdout.reconfigure(encoding="utf-8", errors="backslashreplace")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender", default=os.environ.get("BLENDER_BIN") or shutil.which("blender") or "blender")
    commands = parser.add_subparsers(dest="command", required=True)
    scanner = commands.add_parser("scan")
    scanner.add_argument("--refresh", action="store_true")
    query = commands.add_parser("search")
    query.add_argument("query", nargs="*")
    query.add_argument("--category", action="append", default=[])
    query.add_argument("--weapon")
    query.add_argument("--hands", type=int, choices=[1, 2])
    query.add_argument("--direction")
    query.add_argument("--min-seconds", type=float)
    query.add_argument("--max-seconds", type=float)
    query.add_argument("--root-motion", choices=["yes", "no", "unknown"])
    query.add_argument("--retarget", choices=["needed", "adapted", "in_game", "ready"])
    query.add_argument("--license")
    query.add_argument("--limit", default=15, type=int)
    importer = commands.add_parser("import")
    importer.add_argument("folder")
    importer.add_argument("--pack", required=True)
    for mode in ("preview", "retarget"):
        option = commands.add_parser(mode)
        option.add_argument("id", nargs="+")
        if mode == "preview":
            option.add_argument("--extra-views", action="store_true")
        else:
            option.add_argument("--profile", default="Ranger71")
    args = parser.parse_args()
    try:
        if args.command == "scan":
            scan(args.blender, args.refresh)
        elif args.command == "import":
            import_assets(args)
        else:
            rows = read(CAT / "animations.json", {}).get("animations", [])
            if args.command == "search":
                search(args, rows)
                return
            known = {row["id"]: row for row in rows}
            selected = []
            for key in args.id:
                if key not in known:
                    raise ValueError(f"Unknown clip ID: {key}")
                row = known[key]
                if asset_hash(ROOT / row["path"]) != row["sha256"]:
                    raise ValueError("The source has changed; run scan again")
                if args.command == "preview":
                    preview(args, row)
                else:
                    selected.append(row)
            if selected:
                retarget(args, selected)
    except (ValueError, OSError, RuntimeError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
