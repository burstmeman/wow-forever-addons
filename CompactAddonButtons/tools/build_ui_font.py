"""Build the small static UI font from the pinned upstream Noto source."""
import argparse
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory

from fontTools import subset
from fontTools.merge import Merger
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parents[1]
FONT_SHA256 = "990c807e79c25662a5a9ecf7f971baeb2bf2eab9a559e5ecf15cdfdb8561d21f"
LATIN_SHA256 = "b85c38ecea8a7cfb39c24e395a4007474fa5a4fc864f6ee33309eb4948d232d5"
OFL_SHA256 = "6a73f9541c2de74158c0e7cf6b0a58ef774f5a780bf191f2d7ec9cc53efe2bf2"


def require_digest(path, expected):
    if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError(f"Unexpected SHA-256: {path}")


def reduce(font, characters):
    options = subset.Options()
    options.name_IDs = ["*"]
    options.hinting = False
    options.drop_tables += ["GSUB", "GPOS", "GDEF", "BASE", "DSIG", "STAT", "vhea", "vmtx", "VORG"]
    sub = subset.Subsetter(options=options)
    sub.populate(unicodes=characters)
    sub.subset(font)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("font", type=Path)
    parser.add_argument("latin", type=Path)
    parser.add_argument("license", type=Path)
    args = parser.parse_args()
    require_digest(args.font, FONT_SHA256)
    require_digest(args.latin, LATIN_SHA256)
    require_digest(args.license, OFL_SHA256)

    with TTFont(args.font, recalcTimestamp=False) as source, TTFont(args.latin, recalcTimestamp=False) as latin:
        characters = {
            ord(char) for path in (ROOT / "Locales").glob("*.lua")
            for char in path.read_text(encoding="utf-8") if char.isprintable()
        }
        cjk_chars, latin_chars = source.getBestCmap().keys(), latin.getBestCmap().keys()
        available = cjk_chars | latin_chars
        missing = characters - available
        if missing:
            raise ValueError("Missing UI characters: " + "".join(chr(code) for code in sorted(missing)))
        for start, end in ((0x20, 0x24F), (0x400, 0x52F), (0x2000, 0x206F), (0x3000, 0x30FF)):
            characters.update(code for code in range(start, end + 1) if code in available)

        copyright_notice = "\n".join(
            font["name"].getDebugName(0) for font in (source, latin)
        )
        reduce(source, characters & cjk_chars)
        instantiateVariableFont(source, {"wght": 400}, inplace=True)
        reduce(latin, characters - cjk_chars)
        if latin["head"].unitsPerEm != source["head"].unitsPerEm:
            scale_upem(latin, source["head"].unitsPerEm)
        with TemporaryDirectory() as directory:
            inputs = [Path(directory) / "CJK.ttf", Path(directory) / "Latin.ttf"]
            source.save(inputs[0])
            latin.save(inputs[1])
            font = Merger().merge([str(path) for path in inputs])

    names = font["name"]
    for record in list(names.names):
        if record.nameID in {1, 2, 3, 4, 6, 13, 14, 16, 17, 18, 20, 21, 22, 25}:
            names.removeNames(record.nameID, record.platformID, record.platEncID, record.langID)
    for name_id, value in {
        0: copyright_notice,
        1: "CAB Interface",
        2: "Regular",
        3: "CAB Interface Regular 1.0",
        4: "CAB Interface Regular",
        6: "CABInterface-Regular",
        13: args.license.read_text(encoding="utf-8"),
        14: "https://openfontlicense.org/",
    }.items():
        names.setName(value, name_id, 3, 1, 0x409)
    out = ROOT / "Media" / "CABInterface.ttf"
    font.recalcTimestamp = False
    font.save(out)
    with TTFont(out) as packaged:
        assert characters <= packaged.getBestCmap().keys()
        assert "fvar" not in packaged
    print(f"{out.name}: {out.stat().st_size} bytes, {len(characters)} characters")


if __name__ == "__main__":
    main()

