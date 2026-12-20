#!/bin/sh
# Builds the Ukrainian stress data (voices/stress/ in the data folder), used by HolosTTS and by Supertonic, once, so the
# app itself never needs Python or PyTorch:
#   stress.tsv          the 2.9 million word forms of ukrainian-word-stress's dictionary, sorted (76 MB)
#   accentor.onnx/.json its small model for words not in the dictionary, converted to ONNX (1.2 MB)
#   stress-common.json  for words with two stresses, the usual one, learned with its grammar tagger
#                       from a few hundred Ukrainian Wikipedia introductions
# Everything it installs (Python packages with PyTorch, about 1.3 GB) goes in a temporary folder that is
# deleted at the end; so is the tagger's model, which it downloads into it.
set -e
here=$(cd "$(dirname "$0")/.." && pwd); base="$HOME/Library/Application Support/Buddy"
if [ -f "$base/.storage-v1" ]; then base="$base/Models"; fi
out="${CA_VOICES:-$base/voices}/stress"; mkdir -p "$out"
# The first Python that is 3.10 or newer (Apple's Command Line Tools bring 3.9, which is too old).
py=""
for p in python3.13 python3.12 python3.11 python3.10 python3; do
  c=$(command -v "$p") || continue
  if "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)' 2>/dev/null; then py=$c; break; fi
done
[ -n "$py" ] || { echo "  Python 3.10 or newer is needed (found none)"; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
"$py" -m venv "$work/venv"
"$work/venv/bin/pip" install -q onnx "git+https://github.com/patriotyk/ukrainian-word-stress.git"
cd "$work"
HF_HOME="$work/hf" STANZA_RESOURCES_DIR="$work/stanza" "$work/venv/bin/python" - "$out" <<'PY'
import json, sys, re, time, collections, urllib.request
from importlib import resources
import marisa_trie, torch
from torch.package import PackageImporter
from ukrainian_word_stress import Stressifier
from ukrainian_word_stress.stressify_ import _parse_dictionary_value
out = sys.argv[1]
t = marisa_trie.BytesTrie(); t.load(str(resources.files("ukrainian_word_stress").joinpath("data/stress.trie")))
rows, amb = [], set()
for k, v in t.items():
    opts = []
    for tags, acc in _parse_dictionary_value(v):
        a = ",".join(map(str, acc)); tg = "+".join(tags); opts.append(a + (":" + tg if tg else ""))
    if not opts: continue
    if len({o.split(":")[0] for o in opts}) > 1: amb.add(k); rows.append((k, "|".join(opts)))
    else: rows.append((k, opts[0].split(":")[0]))
rows.sort(key=lambda r: r[0].encode("utf-8"))
with open(f"{out}/stress.tsv", "w", encoding="utf-8") as f:
    for k, v in rows: f.write(f"{k}\t{v}\n")
print("dictionary:", len(rows), "words,", len(amb), "with two stresses")
imp = PackageImporter(str(resources.files("ukrainian_accentor").joinpath("accentor-lite.pt")))
a = imp.load_pickle("uk-accentor", "model"); m = a.model.cpu().eval(); L = int(a.max_sequence_len)
torch.onnx.export(m, torch.zeros((1, L), dtype=torch.long), f"{out}/accentor.onnx", input_names=["chars"], output_names=["probs"],
                  dynamic_axes={"chars": {0: "batch"}, "probs": {0: "batch"}}, opset_version=17, dynamo=False)
json.dump({"max_len": L, "oov": a.tokenizer.oov_token_index, "index": a.tokenizer.word2index}, open(f"{out}/accentor.json", "w"), ensure_ascii=False)
texts = []
for i in range(25):
    url = "https://uk.wikipedia.org/w/api.php?action=query&generator=random&grnnamespace=0&grnlimit=20&prop=extracts&exintro=1&explaintext=1&exlimit=20&format=json"
    try:
        d = json.load(urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "stress-data/0.1"}), timeout=20))
        texts += [p["extract"][:1500] for p in d["query"]["pages"].values() if len(p.get("extract", "")) > 80]
    except Exception as e: print("a Wikipedia page failed:", e)
    time.sleep(0.5)
s, A, counts = Stressifier(), "́", collections.defaultdict(collections.Counter)
for text in texts:
    for mt in re.finditer(r"[А-ЯҐЄІЇа-яґєії́’'ʼ]+", s(text).replace("´", A)):
        word = mt.group(0); plain = word.replace(A, "")
        key = plain if plain in amb else plain.lower() if plain.lower() in amb else None
        if not key or A not in word: continue
        p, k = [], 0
        for i, c in enumerate(word):
            if c == A: p.append(i - k); k += 1
        counts[key][",".join(map(str, p))] += 1
json.dump({w: c.most_common(1)[0][0] for w, c in counts.items()}, open(f"{out}/stress-common.json", "w"), ensure_ascii=False)
print("usual stress learned for", len(counts), "words from", len(texts), "texts")
PY
echo "Stress data ready in $out"
