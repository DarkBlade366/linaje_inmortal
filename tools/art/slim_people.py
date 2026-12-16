#!/usr/bin/env python3
"""Slims the copy of the people's pack that ships in the game (assets/people),
never the source in art_bases/: every picture, loose (.webp, .png) or inside a
.glb, is brought down to at most MAX pixels a side. On a phone a person is a
few hundred pixels tall at most, even in a face's portrait, so a 2048 texture
only weighs.

    python3 tools/art/slim_people.py assets/people
"""
import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image

## The face and skin, inside each body's .glb: a face's portrait shows them
## up close.
MAX = 1024
## The loose pictures of the pieces (clothes, hair, shoes): on a phone a
## person is a few hundred pixels tall.
PIECE_MAX = 512
WEBP_QUALITY = 85


def _smaller(image: Image.Image, cap: int = MAX) -> Image.Image | None:
    width, height = image.size
    if max(width, height) <= cap:
        return None
    scale = cap / max(width, height)
    return image.resize((max(1, round(width * scale)), max(1, round(height * scale))), Image.LANCZOS)


def _encode(image: Image.Image, fmt: str) -> bytes:
    out = io.BytesIO()
    if fmt == "WEBP":
        image.save(out, "WEBP", quality=WEBP_QUALITY, method=6)
    else:
        image.save(out, "PNG", optimize=True)
    return out.getvalue()


def slim_picture(path: Path, body_pictures: frozenset[str] = frozenset()) -> bool:
    image = Image.open(path)
    image.load()
    piece = "textures" in path.parts and path.name not in body_pictures
    smaller = _smaller(image, PIECE_MAX if piece else MAX)
    if smaller is None:
        return False
    path.write_bytes(_encode(smaller, "WEBP" if path.suffix.lower() == ".webp" else "PNG"))
    return True


def _pad(data: bytes, filler: bytes) -> bytes:
    return data + filler * ((4 - len(data) % 4) % 4)


def slim_glb(path: Path) -> bool:
    """Shrinks the pictures a .glb carries inside and packs its binary again."""
    data = path.read_bytes()
    magic, version, _ = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67 or version != 2:
        return False
    json_length, json_type = struct.unpack_from("<II", data, 12)
    gltf = json.loads(data[20:20 + json_length])
    offset = 20 + json_length
    binary = b""
    if offset < len(data):
        bin_length, _bin_type = struct.unpack_from("<II", data, offset)
        binary = data[offset + 8:offset + 8 + bin_length]
    views = gltf.get("bufferViews", [])
    images = gltf.get("images", [])
    new_bytes: dict[int, bytes] = {}
    for image in images:
        index = image.get("bufferView")
        if index is None or index in new_bytes:
            continue
        view = views[index]
        start = view.get("byteOffset", 0)
        raw = binary[start:start + view["byteLength"]]
        picture = Image.open(io.BytesIO(raw))
        picture.load()
        smaller = _smaller(picture)
        if smaller is not None:
            mime = image.get("mimeType", "")
            new_bytes[index] = _encode(smaller, "WEBP" if mime == "image/webp" else "PNG")
    if not new_bytes:
        return False
    # Every view laid out again in order, each on a 4-byte boundary.
    packed = b""
    for index, view in enumerate(views):
        start = view.get("byteOffset", 0)
        chunk = new_bytes.get(index, binary[start:start + view["byteLength"]])
        packed = _pad(packed, b"\x00")
        view["byteOffset"] = len(packed)
        view["byteLength"] = len(chunk)
        packed += chunk
    packed = _pad(packed, b"\x00")
    gltf["buffers"][0]["byteLength"] = len(packed)
    text = _pad(json.dumps(gltf, separators=(",", ":")).encode(), b" ")
    body = struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(packed), 0x004E4942) + packed
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, 12 + len(body)) + body)
    return True


def used_motions(dresser: Path) -> dict[str, set[str]]:
    """The animations the game plays, by library, read from CharacterDresser
    MOTIONS, plus the pose every turn is measured from (CharacterPose.T_POSE)."""
    import re
    text = dresser.read_text()
    used: dict[str, set[str]] = {}
    for lib, name in re.findall(r'\["(ual\d)",\s*"([^"]+)"\]', text):
        used.setdefault(lib, set()).add(name)
    pose = re.search(r'const T_POSE := "([^"]+)"', (dresser.parent / "character_pose.gd").read_text())
    for names in used.values():
        names.add(pose.group(1))
    return used


def keep_animations(path: Path, keep: set[str]) -> int:
    """Drops from a .glb every animation not in [keep], and the data only they
    used. Returns how many were dropped."""
    data = path.read_bytes()
    json_length = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + json_length])
    offset = 20 + json_length
    bin_length = struct.unpack_from("<I", data, offset)[0]
    binary = data[offset + 8:offset + 8 + bin_length]
    before = gltf.get("animations", [])
    gltf["animations"] = [a for a in before if a.get("name") in keep]
    dropped = len(before) - len(gltf["animations"])
    if dropped == 0:
        return 0
    # Accessors still used: meshes, skins, animations.
    used: set[int] = set()
    for mesh in gltf.get("meshes", []):
        for prim in mesh["primitives"]:
            used.update(prim["attributes"].values())
            if "indices" in prim:
                used.add(prim["indices"])
            for target in prim.get("targets", []):
                used.update(target.values())
    for skin in gltf.get("skins", []):
        if "inverseBindMatrices" in skin:
            used.add(skin["inverseBindMatrices"])
    for anim in gltf["animations"]:
        for sampler in anim["samplers"]:
            used.update((sampler["input"], sampler["output"]))
    accessors = gltf["accessors"]
    order = sorted(used)
    new_index = {old: new for new, old in enumerate(order)}
    gltf["accessors"] = [accessors[i] for i in order]

    def remap(value: int) -> int:
        return new_index[value]
    for mesh in gltf.get("meshes", []):
        for prim in mesh["primitives"]:
            prim["attributes"] = {k: remap(v) for k, v in prim["attributes"].items()}
            if "indices" in prim:
                prim["indices"] = remap(prim["indices"])
            if "targets" in prim:
                prim["targets"] = [{k: remap(v) for k, v in t.items()} for t in prim["targets"]]
    for skin in gltf.get("skins", []):
        if "inverseBindMatrices" in skin:
            skin["inverseBindMatrices"] = remap(skin["inverseBindMatrices"])
    for anim in gltf["animations"]:
        for sampler in anim["samplers"]:
            sampler["input"] = remap(sampler["input"])
            sampler["output"] = remap(sampler["output"])
    # Buffer views still used, laid out again.
    views = gltf["bufferViews"]
    used_views = sorted({a["bufferView"] for a in gltf["accessors"] if "bufferView" in a} | {i["bufferView"] for i in gltf.get("images", []) if "bufferView" in i})
    view_index = {old: new for new, old in enumerate(used_views)}
    packed = b""
    new_views = []
    for old in used_views:
        view = dict(views[old])
        start = view.get("byteOffset", 0)
        chunk = binary[start:start + view["byteLength"]]
        packed = _pad(packed, b"\x00")
        view["byteOffset"] = len(packed)
        packed += chunk
        new_views.append(view)
    packed = _pad(packed, b"\x00")
    gltf["bufferViews"] = new_views
    for accessor in gltf["accessors"]:
        if "bufferView" in accessor:
            accessor["bufferView"] = view_index[accessor["bufferView"]]
    for image in gltf.get("images", []):
        if "bufferView" in image:
            image["bufferView"] = view_index[image["bufferView"]]
    gltf["buffers"][0]["byteLength"] = len(packed)
    text = _pad(json.dumps(gltf, separators=(",", ":")).encode(), b" ")
    body = struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(packed), 0x004E4942) + packed
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, 12 + len(body)) + body)
    return dropped


def _read_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    json_length = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + json_length])
    offset = 20 + json_length
    binary = b""
    if offset < len(data):
        bin_length = struct.unpack_from("<I", data, offset)[0]
        binary = data[offset + 8:offset + 8 + bin_length]
    return gltf, binary


def _write_glb(path: Path, gltf: dict, chunks: list[bytes]) -> None:
    """Writes [gltf] with one view per chunk of [chunks], in order: every
    bufferView's byteOffset is set to where its chunk lands."""
    packed = b""
    for view, chunk in zip(gltf["bufferViews"], chunks):
        packed = _pad(packed, b"\x00")
        view["byteOffset"] = len(packed)
        view["byteLength"] = len(chunk)
        packed += chunk
    packed = _pad(packed, b"\x00")
    gltf["buffers"][0]["byteLength"] = len(packed)
    text = _pad(json.dumps(gltf, separators=(",", ":")).encode(), b" ")
    body = struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(packed), 0x004E4942) + packed
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, 12 + len(body)) + body)


def pack_attributes(path: Path) -> int:
    """Stores the skin weights, and the texture coordinates when they lie in
    0..1, as normalized 16-bit numbers instead of 32-bit floats (core glTF:
    a reader takes both). The weights of a vertex still add up to one.
    Returns how many attributes were packed."""
    import numpy as np
    gltf, binary = _read_glb(path)
    views = gltf.get("bufferViews", [])
    accessors = gltf.get("accessors", [])
    chunks = []
    for view in views:
        start = view.get("byteOffset", 0)
        chunks.append(binary[start:start + view["byteLength"]])
    width = {"VEC2": 2, "VEC4": 4}
    packed = 0
    done: set[int] = set()
    for mesh in gltf.get("meshes", []):
        for prim in mesh["primitives"]:
            for name in ("WEIGHTS_0", "TEXCOORD_0"):
                index = prim["attributes"].get(name)
                if index is None or index in done:
                    continue
                accessor = accessors[index]
                if accessor.get("componentType") != 5126 or "sparse" in accessor or accessor["type"] not in width:
                    continue
                view = views[accessor["bufferView"]]
                n = width[accessor["type"]]
                stride = view.get("byteStride", 4 * n)
                raw = chunks[accessor["bufferView"]]
                at = accessor.get("byteOffset", 0)
                rows = np.ndarray((accessor["count"], n), dtype="<f4", buffer=raw, offset=at, strides=(stride, 4)).copy()
                if name == "TEXCOORD_0":
                    if rows.size and (rows.min() < 0.0 or rows.max() > 1.0):
                        continue
                    shorts = np.round(rows * 65535.0).astype("<u2")
                else:
                    total = rows.sum(axis=1, keepdims=True)
                    total[total == 0.0] = 1.0
                    shorts = np.floor(rows / total * 65535.0).astype(np.int64)
                    # The rounding left over goes to the heaviest bone.
                    rest = 65535 - shorts.sum(axis=1)
                    heaviest = shorts.argmax(axis=1)
                    has_any = rows.sum(axis=1) > 0.0
                    shorts[np.arange(len(shorts))[has_any], heaviest[has_any]] += rest[has_any]
                    shorts = shorts.astype("<u2")
                chunks.append(shorts.tobytes())
                views.append({"buffer": 0, "byteLength": 0})
                accessor["bufferView"] = len(views) - 1
                accessor["byteOffset"] = 0
                accessor["componentType"] = 5123
                accessor["normalized"] = True
                if name == "TEXCOORD_0":
                    accessor["min"] = [float(v) for v in shorts.min(axis=0) / 65535.0] if shorts.size else accessor.get("min")
                    accessor["max"] = [float(v) for v in shorts.max(axis=0) / 65535.0] if shorts.size else accessor.get("max")
                else:
                    accessor.pop("min", None)
                    accessor.pop("max", None)
                done.add(index)
                packed += 1
    if packed == 0:
        return 0
    # Views nobody reads any more are left out.
    used = {a["bufferView"] for a in accessors if "bufferView" in a} | {i["bufferView"] for i in gltf.get("images", []) if "bufferView" in i}
    for accessor in accessors:
        for key in ("indices", "values"):
            if key in accessor.get("sparse", {}):
                used.add(accessor["sparse"][key]["bufferView"])
    order = sorted(used)
    remap = {old: new for new, old in enumerate(order)}
    for accessor in accessors:
        if "bufferView" in accessor:
            accessor["bufferView"] = remap[accessor["bufferView"]]
        for key in ("indices", "values"):
            if key in accessor.get("sparse", {}):
                accessor["sparse"][key]["bufferView"] = remap[accessor["sparse"][key]["bufferView"]]
    for image in gltf.get("images", []):
        if "bufferView" in image:
            image["bufferView"] = remap[image["bufferView"]]
    gltf["bufferViews"] = [views[i] for i in order]
    _write_glb(path, gltf, [chunks[i] for i in order])
    return packed


def main() -> None:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/people")
    # The pictures a body names (its skin and face) keep the bodies' size.
    import re
    body_pictures = frozenset(re.findall(r'"textures/([^"]+)"', "".join(p.read_text() for p in root.glob("bodies/*.json"))))
    pictures = sum(slim_picture(p, body_pictures) for p in root.rglob("*") if p.suffix.lower() in (".webp", ".png"))
    models = sum(slim_glb(p) for p in root.rglob("*.glb"))
    print(f"slimmed {pictures} pictures and the pictures inside {models} models to at most {PIECE_MAX} px (pieces) and {MAX} px (bodies)")
    attributes = sum(pack_attributes(p) for p in root.rglob("*.glb"))
    print(f"packed {attributes} skin weights and texture coordinates to 16 bits")
    animations = root.parent / "animations"
    if animations.is_dir():
        used = used_motions(Path("src/characters/character_dresser.gd"))
        for lib, names in used.items():
            glb = animations / f"{lib.upper()}_Standard.glb"
            if glb.exists():
                print(f"{glb.name}: dropped {keep_animations(glb, names)} animations, kept {len(names)}")


if __name__ == "__main__":
    main()
