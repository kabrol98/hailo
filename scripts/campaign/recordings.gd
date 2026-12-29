extends RefCounted
## Every recording a player can find, by "<zone>.<site>" (a zone's sites() of
## kind "intel" have the place, this has the words). They carry the story
## between the cutscenes: who planted what, where, and who signed for it.
##
## Keep to what the speaker could know that day. No compass directions (maps
## get rebuilt), nothing about buttons or weak points a person wouldn't say.
## tools/audio/direct.py acts them; audiotest fails on a line without a clip.

const LINES := {
	"jungle.landing": [
		"COMMAND: Good morning, Hold. You're all we have left in this jungle, so let's be careful with you.",
		"COMMAND: Two nests have taken root near you. One in the old temple, one in what's left of the Kestrel.",
		"COMMAND: Get the two uplinks talking, and I can see what you see. I'd feel better.",
		"COMMAND: And something came down in the flooded trees below you last night. Burn it before it takes."],
	"jungle.ruins": [
		"OKAFOR: Okafor, temple watch, day three. It's in the walls now. You can hear it drink.",
		"OKAFOR: They're not looking for us, that's the odd part. Keep low and they walk straight past. It's the ground they want.",
		"OKAFOR: There's garden plots behind the shrine. Neat little rows. Who plants a garden out here?",
		"OKAFOR: Something big came and lay down on them last night. So we're leaving. What we can't carry is at the relay station."],
	"jungle.crash": [
		"KESTREL: Kestrel, to anyone. We're down, short of the outpost. It came up out of the trees like it was waiting for us.",
		"KESTREL: It hasn't touched us. It went for the hold. It's growing in there, out of the crates.",
		"KESTREL: I signed for those. Seed stock. Sealed, do not open. Don't let them have the rest of it."],
	"jungle.relay": [
		"CPL. VANCE: Day nine at the relay. The spring's gone white as milk, and the trees round it are a month ahead of themselves.",
		"CPL. VANCE: There's a growth on the water. Everything on this side drinks from it. Cut it out and the rest goes thirsty.",
		"CPL. VANCE: I asked Command who'd been digging up there. They told me to pull back. So we're pulling back."],
	"jungle.spring": [
		"SCOUT REYES: Eyes on the spring. They're packed in round it like cattle.",
		"SCOUT REYES: There's a digger up here. One of ours. And rows of little holes, all very neat.",
		"SCOUT REYES: The big one doesn't hunt. She goes from one planting to the next, and sits on it. We've been calling her the Brood Mother."],

	"desert.landing": [
		"COMMAND: Hold? Oh, thank goodness. I watched you go down.",
		"COMMAND: That tower has taken every ship I've sent across this canyon. While it stands, nobody down there gets out.",
		"COMMAND: Take back the relay and I can talk to you properly. Until then, stay off open ground.",
		"COMMAND: Something fell in the crater near you last night. Burn it on your way."],
	"desert.relay": [
		"LT. HASSAN: Relay log, day twelve. The tower doesn't move. It doesn't have to. It can see the whole canyon.",
		"LT. HASSAN: I've been keeping a list. Six ships. All of them on their way out with a full hold. Not one of them on its way home.",
		"LT. HASSAN: We're sealing the relay. If you can hold it, the dish still reaches home."],
	"desert.ruins": [
		"DR. OYELARAN: Survey team, sandstone ruins. It feeds through roots. Three of them, thick as a train, running under the sand.",
		"DR. OYELARAN: Blow them and the tower goes hungry. It'll be slower to see you.",
		"DR. OYELARAN: We followed one back, you know. It starts in a wreck. One of ours. It came up out of the cargo."],
	"desert.wreck": [
		"HERON: Heron, down in the canyon. One shot, from the tower, straight through the hold. It never touched the cockpit.",
		"HERON: There's a hatchery up the canyon, and it's feeding the ones in here. Somebody burn that first.",
		"HERON: I'm going to try and walk out. I'm leaving the cargo. They can keep the cargo."],
	"desert.pumps": [
		"ENG. PARK: Pump log. We sank this well for the orchard. There's no orchard on any map. I checked.",
		"ENG. PARK: Then the water dropped forty metres in a week, and something grew up the pipe.",
		"ENG. PARK: I had thirty trees out there, bearing fruit, in sand. You don't ask, do you? Not when it's fruit."],

	"frost.landing": [
		"COMMAND: The station at the top of this valley stopped answering four days ago. I have people up there, Hold. I'd like them back.",
		"COMMAND: The convoy is carrying heater cores. Walk it up. It won't go into a fight by itself.",
		"COMMAND: Stay near a fire when it gets dark. The cold goes straight through your shields.",
		"COMMAND: And if you find Doctor Santos, don't let him upset you. He hasn't been well."],
	"frost.array": [
		"DR. HALVORSEN: Station log. We've stopped answering Command. We took a vote. Nobody wanted it to be an order.",
		"DR. HALVORSEN: She wants the seed warmed. Properly awake, all of it. We've turned the heaters off instead.",
		"DR. HALVORSEN: So it's cold, and we're burning the furniture. If you've come to make us do it, you can go back down."],
	"frost.depot": [
		"FOREMAN OYELARAN: Depot. We leave the old snowcats burning, so the crews can warm their hands between runs. If you're cold, find one.",
		"FOREMAN OYELARAN: Twelve ships came in today. I thought they'd come for us. They loaded ice, and left.",
		"FOREMAN OYELARAN: They dropped a crate by the hangar. I wouldn't go in the hangar now."],
	"frost.masts": [
		"TECH WIRTH: Mast log. There's a pulse under the ice, steady as a clock. I thought it was the gear.",
		"TECH WIRTH: I put it through a speaker, and they stopped. All of them, out in the snow. They turned round and looked at me.",
		"TECH WIRTH: I've turned the speaker off."],
	"frost.seed": [
		"DR. SANTOS: Core twelve. I cut the first piece myself. It was the size of a grain of rice, and it was warm.",
		"DR. SANTOS: Planted at Verdant Hold. Planted in the canyon. Planted in the parks at Meridian. I have the list. She signed it, and so did I.",
		"DR. SANTOS: There is something down on the lake, beside the ship that took them away. It hasn't moved in months. I think it's waiting for them to come back."],
	"frost.ship": [
		"CAPT. MOREAU: Aurora, ship's log. We carried the first crates out of here. Nine tonnes, marked as fertiliser.",
		"CAPT. MOREAU: The lake froze round us the night we came back for more. It isn't cold enough for that. I've measured.",
		"CAPT. MOREAU: The stores are yours. But don't stop on the ice. There's something under it, breathing."],

	"meridian.landing": [
		"COMMAND: Those lights are the last flights out, Hold. Every hour you give them is another eighty people.",
		"COMMAND: The Thorn have grown a mast in the middle of the city. It's talking to something very large, and very close.",
		"COMMAND: Cut it down, and that something goes deaf. That's how we save them.",
		"COMMAND: Do mind the streets. The metro is under them, and it's mostly holes."],
	"meridian.precinct": [
		"LT. ABARA: Precinct Fourteen, duty log. Four nights in the yard. I've stopped writing down who's missing. I write down who's here.",
		"LT. ABARA: The array caught something before the power went. In orbit, kilometres long. It's alive, and it's steering.",
		"LT. ABARA: The desk sergeant calls it the Hulk. I told him to log it properly. He said that was properly."],
	"meridian.site": [
		"FOREMAN DIAS: Second floor of the frame, day three. They're nesting all round me. I can't get down, so I'll tell you what I can see.",
		"FOREMAN DIAS: The heavy ones won't cross the street north of here. The ground's hollow there, and they know it.",
		"FOREMAN DIAS: Keys are on the depot roof. Take what you need. And wave, if you come past. It's quiet up here."],
	"meridian.square": [
		"PARAMEDIC LIN: Triage, in the square. It came up in the flower beds. The new ones, that bloomed all winter.",
		"PARAMEDIC LIN: They aren't killing people. They're carrying them. Carefully, the way they carry each other.",
		"PARAMEDIC LIN: There are eighteen I know by name. I'm going with them. Somebody should."],
	"meridian.crater": [
		"DR. OKONJO: Impact site. It's put a root into the tower and it's climbing. A floor a day.",
		"DR. OKONJO: It's a mast. It calls, and something up there answers, and corrects its course. It's bringing it in gently.",
		"DR. OKONJO: Cut its roots on the way up and the heart opens. But I've told Command. If you kill it, that thing doesn't go away. It goes blind.",
		"DR. OKONJO: They said thank you, and to keep the line clear."],

	"hulk.landing": [
		"CPT. HALE: You're in. Good. Don't lean on the walls. They notice.",
		"CPT. HALE: Everything you've burned since the jungle grew out of this. Its heart's at the bottom. We're going to put it out.",
		"CPT. HALE: I came in with thirty people and set up a base halfway down. I've got six now, and I haven't got the base. Get it back for me.",
		"CPT. HALE: Uplinks first. Osei can't steer you if she can't see you."],
	"hulk.base": [
		"CPT. HALE: Forward base, second night. It groans. Osei says it's settling. Osei's being kind.",
		"CPT. HALE: There's a way down to the heart, and it grew shut the minute we looked at it. Three nests feed that gate. Burn them and it starves open.",
		"CPT. HALE: They told my family I was dead, you know. Renn wrote the letter herself. It was a good letter."],
	"hulk.hatchery": [
		"DR. OSEI: The pools are warm. Nothing's laid here. It's all grown, straight out of the deck.",
		"DR. OSEI: It's one animal. The ship, the nests, the soldiers. We kept cutting pieces off it, and it kept sending for them.",
		"DR. OSEI: I planted some of it. The north field, at Verdant Hold. I drew little labels for the rows.",
		"DR. OSEI: Stay out of the green pools. That isn't water."],
	"hulk.dropship": [
		"MAGPIE: Magpie, inbound with the last of Hale's people. The whole deck just moved. Pulling up.",
		"MAGPIE: Something's got the tail. It's not tearing it. It's putting us away, like cutlery.",
		"MAGPIE: If you find this, we're alive. They're taking us down, all of us. There are others. Tell Hale there are others."],
	"hulk.bulkhead": [
		"ENG. VARGA: Varga. I have built a thing. It is ugly. It goes at the foot of the heart, and makes it beat too fast.",
		"ENG. VARGA: You switch it on, you hold it there, it burns. How long? Ask the heart.",
		"ENG. VARGA: I got it in. Then something leaned on the door from the other side. So now the switch is down there, and I am up here.",
		"ENG. VARGA: The pylons light up when something in there is hurt. Break them, or you will be doing it twice."],
	"hulk.survivors": [
		"PARAMEDIC LIN: Is that a torch? Don't shoot. Please. There are nineteen of us.",
		"PARAMEDIC LIN: They never hurt anyone. They put us down here, where it's warm, and they went away. I think we were for later.",
		"PARAMEDIC LIN: You go on down. I can take them up. I counted the doors on the way in."],
	"hulk.gate": [
		"CPT. HALE: That's the gate. Three more behind it, and then the heart.",
		"CPT. HALE: I've read what Renn wants those keys for. Put them in, and it does as it's told. All of it, everywhere, for good.",
		"CPT. HALE: And I believe her. I think it would feed everyone. That's the part that keeps me up.",
		"CPT. HALE: Burn it anyway."],
}
