-- Bark tables (§7.6). Sound paths are [VERIFY]: at boot each path is checked
-- with file.Exists(path, "GAME") and dropped if missing; a set with no
-- usable sound for a key falls back to the radio click (combine) or nothing,
-- and the text always shows on the debug overlay.
-- Citizen lines are male01 only for now (see DEFERRALS: voice matching).
ETAI.Data = ETAI.Data or {}

ETAI.Data.Barks = {
	combine = {
		fallback = { "npc/combine_soldier/vo/on1.wav", "npc/combine_soldier/vo/off1.wav" },
		flank    = { text = "Flanking!", "npc/combine_soldier/vo/unitismovingin.wav", "npc/combine_soldier/vo/sweepingin.wav" },
		suppress = { text = "Suppressing!", "npc/combine_soldier/vo/coverme.wav", "npc/combine_soldier/vo/prosecuting.wav" },
		moving   = { text = "Moving!", "npc/combine_soldier/vo/movein.wav" },
		assault  = { text = "Go go go!", "npc/combine_soldier/vo/unitisclosing.wav", "npc/combine_soldier/vo/flush.wav" },
		contact  = { text = "Contact!", "npc/combine_soldier/vo/contactconfirmprosecuting.wav" },
	},
	metropolice = {
		flank    = { text = "Flanking!", "npc/metropolice/vo/converging.wav" },
		suppress = { text = "Cover me!", "npc/metropolice/vo/covermegoingin.wav" },
		moving   = { text = "Moving!", "npc/metropolice/vo/moveit.wav" },
		assault  = { text = "Go!", "npc/metropolice/vo/movein.wav" },
		contact  = { text = "Contact!", "npc/metropolice/vo/contactwith243suspect.wav" },
	},
	citizen = {
		flank    = { text = "I'll go around!", "vo/npc/male01/letsgo01.wav", "vo/npc/male01/letsgo02.wav" },
		suppress = { text = "Keep their heads down!", "vo/npc/male01/coverwhilereload01.wav" },
		moving   = { text = "Moving!", "vo/npc/male01/okimready01.wav" },
		assault  = { text = "Get 'em!", "vo/npc/male01/overhere01.wav" },
		contact  = { text = "Over there!", "vo/npc/male01/headsup01.wav", "vo/npc/male01/watchout.wav" },
	},
}
