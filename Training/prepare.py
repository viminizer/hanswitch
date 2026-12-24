"""Fetch pinned Universal Dependencies trees and extract isolated training words."""
import re
from pathlib import Path
from urllib.request import urlopen

DATA = Path(__file__).parent / "data"
CORPORA = {
    "en": ("English-EWT", "491be069d36e378f67c29f183699eea88308ea42", "en_ewt"),
    "ko": ("Korean-GSD", "e2f8773ea4c778157621e977155c8cf9c2298fc5", "ko_gsd"),
}
INITIAL = "rRseEfaqQtTdwWczxvg"
MEDIAL = "k o i O j p u P h hk ho hl y n nj np nl b m ml l".split()
FINAL = [""] + "r R rt s sw sg e f fr fa fq ft fx fv fg a q qt t T d w c z x v g".split()


def keyboard(word):
    parts = []
    for char in word:
        syllable, final = divmod(ord(char) - 0xAC00, 28)
        initial, medial = divmod(syllable, 21)
        parts.extend((INITIAL[initial], MEDIAL[medial], FINAL[final]))
    return "".join(parts)


def prepare():
    DATA.mkdir(exist_ok=True)
    for lang, (name, revision, prefix) in CORPORA.items():
        for split in ("train", "dev", "test"):
            url = (f"https://raw.githubusercontent.com/UniversalDependencies/UD_{name}/"
                   f"{revision}/{prefix}-ud-{split}.conllu")
            target = DATA / f"{lang}-{split}.txt"
            if target.exists():
                continue
            words = []
            pattern = r"[a-zA-Z]{2,30}" if lang == "en" else r"[가-힣]{1,15}"
            with urlopen(url, timeout=60) as response:
                for line in response:
                    columns = line.decode("utf-8").split("\t")
                    if columns[0].isdigit() and re.fullmatch(pattern, columns[1]):
                        word = columns[1]
                        words.append(word.lower() if lang == "en" else keyboard(word))
            if not words:
                raise ValueError(f"No words in {url}")
            target.write_text("\n".join(words) + "\n", encoding="ascii")
            print(target.name, len(words))


if __name__ == "__main__":
    prepare()
