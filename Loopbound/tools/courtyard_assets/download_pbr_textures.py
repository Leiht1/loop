import os
import json
import ssl
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed

OUT_ROOT = r"D:\codex项目\3D\Loopbound\assets\environments\courtyard\textures"
TIMEOUT = 15

# 每类材质配置主选与备选 Poly Haven 资产 ID
TEXTURE_PLAN = {
    "01_flagstone": ["slate_floor_02", "stone_tiles_02", "stone_floor"],
    "02_granite_moss": ["lichen_rock", "mossy_stone_wall", "cliff_side"],
    "03_ancient_brick": ["castle_brick_01", "castle_brick_07", "stone_brick_wall_001"],
    "04_weathered_plaster": ["concrete_wall_008", "concrete_wall_006", "cracked_concrete_wall"],
    "05_dark_wood": ["dark_wood", "wood_planks", "black_painted_planks"],
    "06_roof_tiles": ["grey_roof_tiles", "roof_tiles_14", "ceramic_roof_01"],
    "07_rusted_iron": ["rusty_metal_03", "rusty_metal_04", "metal_plate_02"],
}

# 需要提取的贴图通道及其标准命名
MAP_KEYS = [
    ("Diffuse", "albedo"),
    ("nor_gl", "normal_gl"),
    ("Rough", "roughness"),
    ("AO", "ao"),
    ("arm", "arm"),
    ("Displacement", "displacement"),
]

ctx = ssl.create_default_context()
HEADERS = {"User-Agent": "LoopboundCourtyardPBR/1.0"}


def fetch_json(url, timeout=TIMEOUT):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download_file(url, dest_path, timeout=TIMEOUT):
    if os.path.exists(dest_path) and os.path.getsize(dest_path) > 1024:
        return True, "cached"
    req = urllib.request.Request(url, headers=HEADERS)
    tmp_path = dest_path + ".part"
    with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
        data = resp.read()
    if len(data) < 1024:
        raise RuntimeError(f"File too small: {len(data)} bytes")
    with open(tmp_path, "wb") as f:
        f.write(data)
    os.replace(tmp_path, dest_path)
    return True, f"{len(data)//1024} KB"


def process_category(cat_name, candidates):
    cat_dir = os.path.join(OUT_ROOT, cat_name)
    os.makedirs(cat_dir, exist_ok=True)
    for asset_id in candidates:
        try:
            files_data = fetch_json(f"https://api.polyhaven.com/files/{asset_id}", timeout=TIMEOUT)
            downloaded = []
            # 检查 2k 分辨率（优先 jpg，nor_gl/displacement 支持 jpg 或 png）
            for ph_key, std_name in MAP_KEYS:
                if ph_key not in files_data:
                    continue
                res_dict = files_data[ph_key].get("2k") or files_data[ph_key].get("1k")
                if not res_dict:
                    continue
                # 优先 jpg，其次 png（避开超大 exr）
                fmt = "jpg" if "jpg" in res_dict else ("png" if "png" in res_dict else None)
                if not fmt:
                    continue
                url = res_dict[fmt]["url"]
                out_file = os.path.join(cat_dir, f"{asset_id}_{std_name}_2k.{fmt}")
                ok, info = download_file(url, out_file, timeout=TIMEOUT)
                if ok:
                    downloaded.append((std_name, os.path.basename(out_file), info))
            # 验证至少包含 albedo、normal_gl，以及 roughness 或 arm 之一
            got_keys = {d[0] for d in downloaded}
            if "albedo" in got_keys and "normal_gl" in got_keys and ("roughness" in got_keys or "arm" in got_keys):
                return cat_name, asset_id, downloaded, None
            else:
                print(f"[WARN] {cat_name}/{asset_id} missing essential maps: {got_keys}, trying fallback...")
        except Exception as e:
            print(f"[WARN] {cat_name}/{asset_id} failed ({e}), trying fallback...")
    return cat_name, None, [], "All candidates failed"


def main():
    os.makedirs(OUT_ROOT, exist_ok=True)
    manifest = {}
    with ThreadPoolExecutor(max_workers=4) as ex:
        futs = {ex.submit(process_category, cat, cands): cat for cat, cands in TEXTURE_PLAN.items()}
        for fut in as_completed(futs):
            cat_name, asset_id, downloaded, err = fut.result()
            if err:
                print(f"[FAIL] {cat_name}: {err}")
            else:
                print(f"[OK]   {cat_name} -> {asset_id}")
                for std_name, fname, info in downloaded:
                    print(f"       - {std_name:12s}: {fname} ({info})")
                manifest[cat_name] = {
                    "asset_id": asset_id,
                    "source": f"https://polyhaven.com/a/{asset_id}",
                    "license": "CC0",
                    "files": {std_name: fname for std_name, fname, _ in downloaded},
                }

    manifest_path = os.path.join(OUT_ROOT, "manifest.json")
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)
    print(f"\nManifest saved to {manifest_path} ({len(manifest)}/7 categories)")


if __name__ == "__main__":
    main()
