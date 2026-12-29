"""Act out cutscene lines with Qwen3-TTS VoiceDesign and keep the best takes.

Each character is a description and each line has its own direction. The model
invents a slightly different person for every take, so this renders several,
throws out the ones whose words are wrong, and keeps the take that sounds most
like the character's first line.

    python tools/audio/direct.py /path/to/VoiceDesign /path/to/Base [--only OKAFOR]
"""

import argparse
import difflib
import re

import numpy as np

import dialogue

PEOPLE = {
    "COMMAND": "A calm, warm, educated woman in her fifties, low and unhurried "
    "voice, British accent, a senior official who never raises her voice.",
    "OKAFOR": "A gruff, deep-voiced soldier in his forties, gravelly baritone, "
    "West African British accent, dry sense of humour.",
    "KESTREL": "A cheerful young cargo pilot, a man in his late twenties, light "
    "quick voice, Australian accent, speaking into a headset.",
}
# The first line of each character sets the voice the others are matched to.
DIRECTIONS = {
    "COMMAND: Verdant Hold, this is Director Renn. Is the cargo intact?": "She "
    "sounds politely concerned, with a slight pause before the question.",
    "COMMAND: Good work, Hold. Take the key from the body. Leave the crate.": "She "
    "is pleasant and brisk. The last sentence is a quiet order.",
    "COMMAND: Fertiliser, Sergeant. Leave the crate.": "She is still pleasant, "
    "but colder and slower, closing the subject.",
    "OKAFOR: First supply run in a month. If it's more seed, I'm sending it back.": "He "
    "is relaxed and grumbling, amused, talking to a friend beside him.",
    "OKAFOR: ...The cargo?": "He is stunned and says it slowly, in disbelief, "
    "almost under his breath.",
    "OKAFOR: That's ours. Why would she want something of ours?": "He is puzzled "
    "and uneasy, thinking aloud, quiet.",
    "OKAFOR: Director, what's in the crate?": "He is wary and firm, asking a "
    "superior a question he expects her to dodge.",
    "OKAFOR: She's asleep. Don't breathe.": "He whispers, very close, barely "
    "voiced, tense, trying not to wake something enormous.",
    "OKAFOR: That crate... that's one of ours.": "He whispers in disbelief, "
    "trailing off as he realises what he is looking at.",
    "OKAFOR: Back up. Slowly.": "A low, urgent murmur through his teeth, "
    "frightened but in control.",
    "OKAFOR: Hey! Over here! Look at me!": "He roars it from deep in his chest, "
    "low, hoarse and furious, drawing a monster away from his friend.",
    "OKAFOR: I'm fine! Shoot it!": "He shouts hoarsely through "
    "pain, winded, breathing hard, angry.",
    "KESTREL: Kestrel to Verdant Hold. Two minutes out. Put the kettle on.": "He "
    "is relaxed and friendly, nearly home after a long flight.",
}
TAKES = 5


def words(text):
    return re.sub(r"[^a-z ]", "", text.lower().replace("-", " ")).split()


def main(design, base, only, new, takes):
    import mlx.core as mx
    from mlx_audio.stt.utils import load_model as load_ears
    from mlx_audio.tts.utils import load_model

    actor = load_model(str(design))
    judge = load_model(str(base))
    ears = load_ears("mlx-community/parakeet-tdt-0.6b-v3")
    sources = {f"{k}": (text, tx) for k, _, text, tx in dialogue.script()}
    anchors = {}
    for line, direction in DIRECTIONS.items():
        who, text = line.split(": ", 1)
        if only and who not in only:
            continue
        key = dialogue.hashlib.md5(line.encode()).hexdigest()
        _, tx = sources[key]
        clip = dialogue.OUT / f"{key}.ogg"
        if new and clip.exists():
            if who not in anchors:
                old, rate = dialogue.sf.read(clip)
                old = old if old.ndim == 1 else old.mean(1)
                n = round(len(old) * 24000 / rate)
                old = np.interp(np.arange(n) * rate / 24000, np.arange(len(old)), old)
                v = np.array(judge.extract_speaker_embedding(mx.array(old.astype(np.float32)))).flatten()
                anchors[who] = v / np.linalg.norm(v)
            continue
        best = None
        for take in range(takes):
            mx.random.seed(int(key[:7], 16) + take)
            audio = np.concatenate(
                [
                    np.array(r.audio).flatten()
                    for r in actor.generate_voice_design(
                        text=dialogue.spoken(text),
                        instruct=f"{PEOPLE[who]} {direction}",
                        language="english",
                        temperature=0.8,
                        max_tokens=200,
                    )
                ]
            )
            path = f"/tmp/direct-{key}.wav"
            dialogue.sf.write(path, audio, 24000)
            heard = ears.generate(path).text
            right = difflib.SequenceMatcher(None, words(text), words(heard)).ratio()
            v = np.array(judge.extract_speaker_embedding(mx.array(audio))).flatten()
            v /= np.linalg.norm(v)
            same = float(v @ anchors[who]) if who in anchors else 1.0
            score = right + same
            print(f"  {take} words {right:.2f} voice {same:.2f} {len(audio) / 24000:.1f}s")
            if best is None or score > best[0] + 1e-6:
                best = (score, audio, v, right, same)
        anchors.setdefault(who, best[2])
        # A short line can be under a second. master() wants room round it.
        audio = np.pad(best[1], (2400, max(12000, 26400 - len(best[1]))))
        dialogue.master(key, audio, 24000, tx)
        print(f"{key[:6]} words {best[3]:.2f} voice {best[4]:.2f}  {line}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("design")
    parser.add_argument("base")
    parser.add_argument("--only", nargs="+", default=[])
    parser.add_argument("--new", action="store_true", help="only lines without a clip")
    parser.add_argument("--takes", type=int, default=TAKES)
    args = parser.parse_args()
    main(args.design, args.base, args.only, args.new, args.takes)
