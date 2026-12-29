extends RefCounted
## What the radio says about something the player has just met: a boss
## changing its attack, weather, a hazard underfoot. Spoken once a session
## (campaign.call_out()) in place of a banner that explains it. Keep them
## short, about what can be seen, and in someone's voice.
##
## tools/audio/direct.py acts every line here; audiotest fails on one
## without a clip. Boss keys are "<boss script>.<phase>", 0 being the start.

const LINES := {
	"brood_mother.0": ["OKAFOR: Those sacs are feeding her armour. Burst them!"],
	"brood_mother.1": ["OKAFOR: Head's down. She's coming. Move!"],
	"brood_mother.2": ["OKAFOR: She's bringing something up. Don't stand there and look at it!"],
	"lancer_spire.0": ["OKAFOR: Three pylons, one shield. Drop them, and it'll have to open up to breathe."],
	"lancer_spire.1": ["OKAFOR: It's waking up. Get off the open ground."],
	"lancer_spire.2": ["OKAFOR: It's got two eyes on you now. Get something between you and it!"],
	"rime.0": ["OKAFOR: It's wearing the lake. Crack that off, and hit what's underneath."],
	"rime.1": ["OKAFOR: The ice is moving. All of it. Jump!"],
	"rime.2": ["OKAFOR: Shells in the air! Keep moving!"],
	"spine.0": ["OKAFOR: It's rooted on every floor. Cut it loose as you climb."],
	"spine.1": ["OKAFOR: It felt that. The whole tower felt that."],
	"spine.2": ["OKAFOR: It's calling its friends. Watch the windows!"],
	"colossus.1": ["DR. OSEI: It's down, but it's still drinking from the pylons. Cut them off!"],
	"charges": ["OKAFOR: Charges are live. They'll come and dig them out. Don't let them."],
	"ambush": ["OKAFOR: Movement on the road. Keep them off the snowcat!"],
	"cold": ["OKAFOR: The cold's eating your shields. Find a fire and stand by it."],
	"blizzard": ["OKAFOR: Weather's closing in. You won't see them coming. Good news is, same for them."],
	"spores": ["OKAFOR: Spores. Can't see a thing in there. Neither can they."],
	"acid": ["CPT. HALE: Don't wade through that. Find a way round."],
	"fire": ["OKAFOR: That fire doesn't care who it burns. Use it."],
	"hollow": ["OKAFOR: Street's hollow. Metro's right under it. Anything heavy goes straight through."],
	"dusk": ["OKAFOR: Light's going. They see badly in the dark. They see a torch just fine."],
}
