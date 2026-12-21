"""Local acceptance fixtures and paired release reports. No recording or network."""
import array, collections, hashlib, json, math, pathlib, random, re, statistics, subprocess, sys, wave

SETS = {
    "dev": ["Open Obsidian.", "Повтори ще раз.", "Відкрий GitHub.", "No no no, stop.",
            "Set a timer for 15 minutes.", "Скажи ще раз ще раз.", "<silence>", "<noise>"],
    "eval": ["Open GitHub.", "Відкрий теку.", "Покажи нотатки Obsidian.", "Wait, wait, wait.",
             "Set a timer for 16 minutes.", "Зачекай, зачекай.", "<silence>", "<noise>"]
}

def fixtures(root):
    for name, phrases in SETS.items():
        directory = root / name
        directory.mkdir(parents=True, exist_ok=False, mode=0o700)
        (directory / "phrases.txt").write_text("\n".join(phrases))
        for i, phrase in enumerate(phrases, 1):
            target = directory / ("%02d.wav" % i)
            if phrase.startswith("<"):
                rng = random.Random(17)
                a = array.array("h", [rng.randint(-800,800) if phrase == "<noise>" else 0 for _ in range(32000)])
                with wave.open(str(target),"wb") as w:
                    w.setparams((1,2,16000,0,"NONE","NONE"))
                    w.writeframes(a.tobytes())
            else:
                voice = "Lesya" if re.search("[а-яіїє]", phrase.lower()) else "Samantha"
                subprocess.run(["say","-v",voice,"-o",str(target),"--file-format=WAVE","--data-format=LEI16@16000",phrase],check=True)
        print(directory, fingerprint(directory))

def fingerprint(directory):
    h = hashlib.sha256()
    for f in sorted(directory.glob("*.wav")):
        h.update(f.name.encode())
        h.update(f.read_bytes())
    return h.hexdigest()

def tokens(s):
    return re.findall(r"\w+", s.casefold())

def measures(rows):
    terms = {"github","obsidian","claude","клод","ollama","gemma"}
    out = collections.Counter()
    for r in rows:
        a,b = tokens(r["expected"]),tokens(r["heard"])
        out["cases"] += 1
        out["lostFirst"] += bool(a and a[:1]!=b[:1])
        out["falseSpeech"] += int(not a and bool(b))
        out["wrongNumber"] += re.findall(r"\d+",r["expected"]) != re.findall(r"\d+",r["heard"])
        out["terms"] += len(terms.intersection(a))
        out["missedTerms"] += len(terms.intersection(a).difference(b))
        out["wrongActions"] += int(r.get("wrongAction", False))
        out["actionsReviewed"] += int("wrongAction" in r)
        out["retries"] += int(r.get("retried",False))
    for metric in ("ms","firstAudioMs","peakMB","idleCPU"):
        for first in (True,False):
            times = sorted(r[metric] for r in rows if r["first"] == first and metric in r)
            if times:
                label = ("first." if first else "warm.") + metric
                out[label+".median"] = statistics.median(times)
                out[label+".p95"] = times[math.ceil(.95*len(times))-1]
    return dict(out)

def report(file):
    groups = collections.defaultdict(list)
    for line in pathlib.Path(file).read_text().splitlines():
        if line.startswith("RESULT "):
            row=json.loads(line[7:])
            groups[row["engine"],row["language"]].append(row)
    if not groups:
        raise ValueError("No scored cases")
    return groups

def compare(current, prior):
    for key in sorted(set(current)|set(prior)):
        new, old = current.get(key,[]),prior.get(key,[])
        if old and [(r["id"],r["expected"],r.get("digest")) for r in old] != [(r["id"],r["expected"],r.get("digest")) for r in new]:
            raise ValueError("Missing or changed cases for "+str(key))
        values = measures(new)
        before = measures(old)
        worse = [k for k,v in values.items() if k in before and v>before[k] and k not in ("cases","terms","actionsReviewed")]
        print(*key, json.dumps(values,sort_keys=True), "increases",worse)

if __name__ == "__main__":
    action,*args=sys.argv[1:]
    if action=="playback":
        d=pathlib.Path(args[0])
        idle=(d/"app-idle-cost.log").read_text().split()
        clips=re.findall(r"sound after ([0-9.]+) s",(d/"app-speech-delay.log").read_text())
        if len(clips)<2: raise ValueError("missing playback results")
        print("Idle CPU %",idle[idle.index("cpu_percent")+1])
        print(measures([dict(expected="",heard="",first=i==0,firstAudioMs=round(float(t)*1000)) for i,t in enumerate(clips)]))
    elif action=="fixtures":
        fixtures(pathlib.Path(args[0]))
    elif action=="report":
        compare(report(args[0]),report(args[1]) if len(args)>1 else {})
    elif action=="selftest":
        rows=[dict(expected="Open GitHub 15",heard="16",first=False,ms=10,wrongAction=True),
              dict(expected="",heard="ghost",first=False,ms=20)]
        score=measures(rows)
        assert all(score[k]==1 for k in ("falseSpeech","missedTerms","wrongActions","wrongNumber","lostFirst"))
        assert score["warm.ms.p95"]==20 and score["warm.ms.median"]==15
        assert not set(SETS["dev"][:-2]) & set(SETS["eval"][:-2])
        print("paired voice metrics passed")
