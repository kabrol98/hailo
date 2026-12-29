extends RefCounted
## What the radio says about something the player has just met: a boss
## changing its attack, weather, a hazard underfoot. Spoken once a session
## (campaign.call_out()) in place of a banner that explains it. Keep them
## short, about what can be seen, and in someone's voice.
##
## tools/audio/dialogue.py renders every line here; audiotest fails on one
## without a clip. Boss keys are "<boss script>.<phase>", 0 being the start.

const LINES := {
	"brood_mother.0": ["COMMAND: That's the mother. Those egg sacs are feeding her armour. Burst them."],
	"brood_mother.1": ["COMMAND: She's lowering her head. Get out of her way!"],
	"brood_mother.2": ["COMMAND: She's bringing something up. Keep moving!"],
	"lancer_spire.0": ["COMMAND: Three pylons are holding that shield up. Drop them, and it has to open to breathe."],
	"lancer_spire.1": ["COMMAND: It's waking up. Don't stand in the open."],
	"lancer_spire.2": ["COMMAND: It's got two eyes on you now. Break its line of sight!"],
	"rime.0": ["COMMAND: That's Rime. Crack the ice off it and hit what's underneath."],
	"rime.1": ["COMMAND: The whole lake's moving. Jump!"],
	"rime.2": ["COMMAND: Shells in the air. Don't stop moving!"],
	"spine.0": ["COMMAND: It's rooted on every floor of that tower. Cut the roots as you climb."],
	"spine.1": ["COMMAND: It felt that. The whole tower's thrashing."],
	"spine.2": ["COMMAND: It's calling for help. Watch the windows."],
	"colossus.1": ["DR. OSEI: It's down, but it's still drinking from the pylons. Cut them off."],
	"charges": ["COMMAND: Charges are live. They'll come to dig them out. Hold the site."],
	"ambush": ["COMMAND: Movement on the road. Keep them off the snowcat."],
	"cold": ["COMMAND: The cold's eating your shields. Find a fire and stand by it."],
	"blizzard": ["COMMAND: Weather's closing in. You won't see them coming, but they won't see you."],
	"spores": ["COMMAND: Spores. You can't see far in there, and neither can they."],
	"acid": ["CPT. HALE: Don't wade through that. Find a way round."],
	"fire": ["COMMAND: Those fires will burn them as well as you. Use that."],
	"hollow": ["COMMAND: That street's hollow. The metro runs right under it. Anything heavy will go straight through."],
	"dusk": ["COMMAND: Light's going. They see badly in the dark, but a flashlight gives you away."],
}
