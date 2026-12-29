"""Act out the campaign's lines with Qwen3-TTS VoiceDesign and keep the best takes.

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
    "CPT. HALE": "A tired, dry woman in her forties, an army captain, low husky voice, Northern English accent, economical with words.",
    "DR. OSEI": "A quick, curious woman in her thirties, a scientist, bright clear voice, Ghanaian British accent.",
    "ENG. VARGA": "A blunt, heavyset engineer, a man in his fifties, thick low voice, Hungarian accent, few words.",
    "LT. ABARA": "A formal young police lieutenant, a woman in her late twenties, clear mid voice, Nigerian accent, trying hard to be brave.",
    "PARAMEDIC LIN": "A gentle paramedic in their thirties, soft light voice, slight Chinese accent, unhurried and kind.",
    "DR. SANTOS": "A worn-out agronomist, a man in his sixties, thin hoarse voice, Brazilian Portuguese accent.",
    "CPL. VANCE": "A young corporal, a man in his early twenties, plain light voice, Welsh accent, conscientious and a bit nervous.",
    "SCOUT REYES": "A scout, a woman in her late twenties, low quick voice, Filipino American accent, used to whispering outdoors.",
    "LT. HASSAN": "A precise army lieutenant, a man in his thirties, warm clear baritone, Egyptian accent, methodical.",
    "DR. OYELARAN": "A field geologist, a woman in her forties, rich mid voice, Nigerian British accent, interested in everything.",
    "ENG. PARK": "A water engineer, a man in his fifties, soft dry voice, Korean American accent, wry.",
    "DR. HALVORSEN": "A station chief, a woman in her fifties, clear firm voice, Norwegian accent, stubborn.",
    "FOREMAN OYELARAN": "A depot foreman, a man in his fifties, big rough voice, Nigerian accent, good-humoured.",
    "TECH WIRTH": "A radio technician, a young man, thin careful voice, German accent, does not like attention.",
    "CAPT. MOREAU": "A ship's captain, a woman in her sixties, deep weathered voice, French accent, unhurried.",
    "FOREMAN DIAS": "A crane operator, a man in his forties, warm hoarse voice, Portuguese accent, talkative because he is alone.",
    "DR. OKONJO": "A seismologist, a woman in her thirties, crisp low voice, Nigerian accent, very controlled.",
    "HERON": "A cargo pilot, a woman in her thirties, husky flat voice, Scottish accent, in pain and ignoring it.",
    "MAGPIE": "A cargo pilot, a man in his forties, light tense voice, Irish accent, on a headset.",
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
    "OKAFOR: Fertiliser. My mother farmed for thirty years. She never needed a guard on the fertiliser.": "He is dry and thoughtful, talking low over engine noise, working something out as he speaks.",
    "KESTREL: Hold on to something. Hold on to something!": "He is suddenly terrified, shouting over an alarm, the second time much louder.",
    "OKAFOR: Up. Come on, up. It's looking for us.": "He is hoarse, urgent and close, hauling a dazed friend to their feet, not shouting.",
    "CPT. HALE: Don't answer this. They're listening to you, not to me. Look in the hold.": "She speaks low and fast, close to the microphone, wary of being overheard.",
    "CPT. HALE: Six ships down in this canyon. Every one was carrying that.": "She is tired and matter of fact, laying out evidence.",
    "CPT. HALE: Now ask yourself what the tower's been shooting at.": "She is dry and level, letting the listener work it out.",
    "OKAFOR: They're not here for us.": "He is flat and quiet, disappointed, understanding it as he says it.",
    "COMMAND: Thank you, Hold. You've no idea how long we've waited for that sky.": "She is moved, warm and quietly triumphant, looking at something she has waited years for.",
    "CPT. HALE: Now you've seen it. Go to Frost. Find Santos.": "She is weary and certain, a short pause between each sentence.",
    "OKAFOR: Stay on my light. If you lose it, stop walking.": "He calls it over a strong wind, firm and steady, breathing hard from the climb.",
    "OKAFOR: Please tell me there's a lift.": "He is out of breath and deadpan, looking up at something very high.",
    "OKAFOR: Tell me that's just a hill.": "He whispers it, slowly, with a dread he is trying to joke away.",
    "DR. SANTOS: Eleven bad harvests, and then this. One gram of it, and the ground just woke up.": "He is worn out and ashamed, remembering a moment of wonder, speaking into a recorder.",
    "DR. SANTOS: We should have asked what it was. We asked how much more we could cut.": "He is bitter with himself, slow, very tired.",
    "DR. OSEI: That's not an echo. Something answered.": "She is suddenly quiet, her usual quickness gone, frightened by what she is seeing on a screen.",
    "OKAFOR: Director. Did you know?": "He is quiet and grave, hurt, forcing himself to ask.",
    "COMMAND: Forty thousand people ate this winter, Sergeant. Yes. I knew.": "She is calm and unashamed, with real sorrow under it. She lets a silence fall, then admits it plainly.",
    "LT. ABARA: You're the relief? There were supposed to be sixty of you.": "She is stiff and formal, holding panic down, out of breath, with gunfire around her.",
    "OKAFOR: You got the good two.": "He is deadpan and kind, a small smile in his voice.",
    "LT. ABARA: It's leaving. Is it leaving?": "She is breathless, hoping, almost laughing, then unsure.",
    "CPT. HALE: It's blind. It's coming down. Get off that roof. Hold, get off that roof!": "She begins stunned and quiet and ends shouting an order, frightened for them.",
    "LT. ABARA: Go! There's no room, go!": "She shouts it over engines, brave and frightened, sending friends away.",
    "COMMAND: That's it down. Well done, Hold. Bring me the keys.": "She is satisfied and gentle, as if nothing terrible has happened. A quiet order at the end.",
    "COMMAND: Your heading is wrong, Hold. Come home.": "She is perfectly pleasant, a mild reproach, the way one speaks to a child who has wandered off.",
    "CPT. HALE: Took you long enough. There's a hole in its left side. Bring a torch.": "She is dry and relieved, nearly amused, very tired.",
    "ENG. VARGA: Nobody said it walked.": "He is flat and stunned, very quiet, a blunt man with nothing else to say.",
    "COMMAND: Put them in. That's all. It stops fighting us, and nobody goes hungry again.": "She is soft, persuasive and tired, offering something kind that is not kind.",
    "CPT. HALE: And who's holding the leash, Director?": "She is dry and cold, a challenge spoken softly.",
    "COMMAND: Someone who's thought about it longer than you have.": "She is cool and certain, a little wounded, closing the argument.",
    "OKAFOR: What do we tell them?": "He is exhausted and gentle, after everything, almost a whisper.",
    "CPT. HALE: Everything.": "She says it quietly and finally, one word, after a long breath.",
    "PARAMEDIC LIN: Nineteen of us walked out. I counted them twice. It's a good number to say out loud.": "They are exhausted and tender, close to tears, smiling.",
    "CPT. HALE: It's over. They've stopped. All of them, everywhere.": "She is hushed and hollow, hardly believing it, a breath between the sentences.",
    "OKAFOR: Come on, then. Let's go home.": "He is worn out and gentle, a hand on a friend's shoulder.",
    "ENG. VARGA: My switch is at its foot, and it is still live. Hold it, and the heart starts to burn.": "He is gruff and urgent, proud of his machine.",
    "DR. OSEI: It isn't guarding the heart. It's part of it.": "She is awed and afraid, understanding it as she says it.",
    "OKAFOR: Sandstorm, coming over the ridge. We won't see much in it. Nor will they.": "He is wary, raising his voice over a growing wind, dry at the end.",
}
# Everything outside the cutscenes, by where it is said: one direction a line.
PLACES = {
    "jungle.landing": ["She is warm and a little rueful, as if visiting a patient.", "She is informative and unhurried, sorry about the ship but not dwelling on it.", "She is kind and coaxing, a small smile at the end.", "She adds it lightly, an afterthought that matters."],
    "jungle.ruins": ["He mutters into a recorder at night, uneasy.", "He is puzzled, working it out as he talks, low.", "He is suspicious and dry.", "He is grim and practical, already packing."],
    "jungle.crash": ["He is hurt and winded, trying to stay cheerful and not managing.", "He whispers, bewildered, listening to something in the next room.", "He is ashamed and urgent, close to the microphone."],
    "jungle.relay": ["He reads out a log, then forgets to be formal because it is strange.", "He is certain and a little proud of working it out.", "He is hurt, repeating an order he does not understand."],
    "jungle.spring": ["She whispers, amused, watching through grass.", "She whispers, slower, puzzled by what she has found.", "She whispers with respect, almost fond."],
    "desert.landing": ["She breathes out, really relieved, warm.", "She is grave and gentle, explaining a hard thing.", "She is reassuring, giving a friend instructions.", "She is brisk and light."],
    "desert.relay": ["He dictates a log, dry and exact.", "He reads his evidence out slowly, troubled, a pause before the last sentence.", "He is tired and businesslike, with a little hope at the end."],
    "desert.ruins": ["She is fascinated, describing it to colleagues, wind around her.", "She is brisk and practical.", "She drops her voice, confiding something that disturbs her."],
    "desert.wreck": ["She is in pain and puzzled, stating facts.", "She talks through her teeth, irritated.", "She is exhausted and finished with it, bitter at the last words."],
    "desert.pumps": ["He is dry and curious, telling a small mystery.", "He is flat, reading a number he does not like.", "He is wistful, then ashamed, very quiet at the end."],
    "frost.landing": ["She is worried and personal, asking a favour.", "She is practical and light.", "She is motherly, a real concern.", "She is delicate and careful, warning them about a friend."],
    "frost.array": ["She is formal and proud, frightened underneath.", "She is appalled, keeping it steady.", "She is defiant, shivering, with a bleak joke in it."],
    "frost.depot": ["He is friendly and rough, giving advice to strangers.", "He is quiet and let down.", "He is low and wary, looking over his shoulder."],
    "frost.masts": ["He is methodical, a bit embarrassed by his mistake.", "He is hushed and slow, reliving it.", "He says it very quietly, after a silence."],
    "frost.seed": ["He is tender and guilty, remembering.", "He reads a list with growing shame, a long pause before the end.", "He is worn out and almost admiring, whispering."],
    "frost.ship": ["She states it for the record, disapproving of herself.", "She is calm, measuring each word, unsettled.", "She is hospitable, then very serious."],
    "meridian.landing": ["She is moved, looking at a city she loves.", "She is measured, choosing her words.", "She is persuasive and sincere, and leaves something out.", "She is light and polite."],
    "meridian.precinct": ["She is formal and exhausted, her voice catching near the end.", "She is awed, speaking carefully.", "She is prim, then almost laughs."],
    "meridian.site": ["He is chatty and hoarse, keeping himself company.", "He is observant and pleased to be useful.", "He is generous and lonely, trying to sound cheerful."],
    "meridian.square": ["They are gentle and tired, noticing flowers.", "They are astonished and very soft.", "They have made up their mind, quiet and kind."],
    "meridian.crater": ["She is exact and controlled.", "She is absorbed, and slowly more frightened.", "She is urgent, insisting on being understood.", "She is flat and bitter."],
    "hulk.landing": ["She murmurs it close to the microphone, dry.", "She is steady and certain, tired.", "She states a terrible number plainly.", "She is brisk, with affection in it."],
    "hulk.base": ["She is dry in the dark, half smiling.", "She is matter of fact, planning.", "She is quiet and wry, and it hurts."],
    "hulk.hatchery": ["She is fascinated, whispering.", "She is quick, then slows down as she hears what she is saying.", "She is very quiet, personal, ashamed.", "She is suddenly brisk again."],
    "hulk.dropship": ["He is tense and professional over engines.", "He is baffled and frightened, half laughing.", "He speaks fast and low, hopeful, before the signal goes."],
    "hulk.bulkhead": ["He is gruffly proud.", "He is flat and practical.", "He is annoyed, as if it were a personal insult.", "He is giving a grudging tip."],
    "hulk.survivors": ["They are hoarse and frightened, then flooded with relief.", "They are bewildered, speaking low so the others don't hear, a chill at the end.", "They are exhausted and quietly sure of themselves, giving someone else courage."],
    "hulk.gate": ["She is quiet, at the end of a long road.", "She is grave and clear.", "She is honest, and it costs her.", "She says it softly and finally."],
    "start": ["He is easy and helpful, showing a friend round.", "He is relaxed, giving a tip."],
    "spotted": ["He mutters, tense, watching something.", "He is low and steady, coaching."],
    "salvage": ["He is dry and pleased.", "He is teasing, a warning underneath."],
    "terminal": ["He is relaxed and practical."],
    "upgrade": ["He is approving and gruff."],
    "outpost": ["He is satisfied, breathing out after a fight.", "He is wary, thinking ahead."],
    "brood_mother.0": "He shouts advice over noise, urgent.",
    "brood_mother.1": "He shouts a warning, quick and hard.",
    "brood_mother.2": "He shouts, alarmed, with exasperation.",
    "lancer_spire.0": "He calls it out loud and clear over a wind.",
    "lancer_spire.1": "He warns, urgent, low.",
    "lancer_spire.2": "He shouts, alarmed.",
    "rime.0": "He calls out over wind, awed and practical.",
    "rime.1": "He shouts, the last word a bark.",
    "rime.2": "He shouts a warning, hoarse.",
    "spine.0": "He calls up from below, breathing hard.",
    "spine.1": "He is awed and pleased, over noise.",
    "spine.2": "He shouts a warning.",
    "colossus.1": "She calls out fast, urgent, thinking aloud.",
    "charges": "He is brisk and tense.",
    "ambush": "He snaps it, alert.",
    "cold": "He speaks through chattering teeth, firm.",
    "blizzard": "He is grim, then dryly amused.",
    "spores": "He is muffled and dry.",
    "acid": "She is quick and dry, stopping a friend.",
    "fire": "He is grim and approving.",
    "hollow": "He warns, stepping carefully.",
    "dusk": "He is quiet and watchful.",
}
# Spoken in passing, over the noise of what is going on.
LOOSE = "They speak over a radio in the middle of a fight, urgent but clear."
TAKES = 5


def direction(line, place):
    if line in DIRECTIONS:
        return DIRECTIONS[line]
    name, i = place.rsplit("#", 1)
    note = PLACES.get(name, LOOSE)
    return note if isinstance(note, str) else note[int(i)]


def words(text):
    return re.sub(r"[^a-z ]", "", text.lower().replace("-", " ")).split()


def main(design, base, only, new, takes):
    import mlx.core as mx
    from mlx_audio.stt.utils import load_model as load_ears
    from mlx_audio.tts.utils import load_model

    actor = load_model(str(design))
    judge = load_model(str(base))
    ears = load_ears("mlx-community/parakeet-tdt-0.6b-v3")
    anchors = {}
    # what is recorded first, then the cutscenes: they set the voices
    script = sorted(
        dialogue.script(),
        key=lambda item: (
            not (new and (dialogue.DRY / f"{item[0]}.ogg").exists()),
            bool(item[2].place.strip("#0123456789")) or item[2].line not in DIRECTIONS,
        ),
    )
    for key, text, tx in script:
        line = tx.line
        who = line.split(": ", 1)[0]
        if only and who not in only:
            continue
        clip = dialogue.DRY / f"{key}.ogg"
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
                        instruct=f"{PEOPLE[who]} {direction(line, tx.place)}",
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
