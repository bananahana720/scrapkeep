window.SITTING = {
  build:
    "The Wave 52 Full-Alpha sitting build: flat main as the packed Linux Scrapkeep.AppImage (+ 4-action .desktop launcher) on a fresh saving profile. All three worlds and six stages — Spillway (Dam, Flume, Brindle), Dig (Pit, Sinkhole, Waking), and Highdraft (Islands, Crown, Mind) — plus the camp, 6 skill-cadence pilots, hidden 7th pilot Patch, 3-stem AceSequencer, and 11/11 TLA+ formal models.",
  build_hint: "main head (Wave 52 Full-Alpha)",
  controls: [
    ["Roll", "W A S D"],
    ["Look", "Mouse"],
    ["Jump", "Space"],
    ["Fire", "Left mouse"],
    ["Harpoon", "Right mouse"],
    ["Brake / Slam", "Ctrl"],
    ["Reel / Smash", "Z"],
    ["Boost", "Shift"],
    ["Special / Active", "F / D-pad Down"],
    ["Interact / Mount / Called Shot", "E"],
    ["Reroll start pick / Field notes", "V / Tab"],
    ["Reroll gate draft", "G"],
    ["Radio next track", "."],
    ["Pause / Restart", "P or Esc / Hold R"],
  ],
  areas: [
    {
      id: "core-feel",
      name: "Core feel",
      question:
        "Accept: rolling, ramming, grappling, 120 ms input buffers, and slam-plant cancels feel joyful and instant across all three worlds. The harpoon tethers at once and a cruise slam throws foes far.",
      try: [
        "Roll with WASD, jump with Space, and chain a jump or boost inside the 120 ms input buffer window.",
        "Fire with left mouse; press right mouse to bite a foe, hold to keep it, release to fling it.",
        "Slam with Ctrl in the air, test a slam-plant cancel into roll, and within 3 s press Z on a hooked body to cash the dunk.",
        "As a Warden wakes, keep facing it with no line out, then press E while the call you want shows to make a Called Shot (a missed call risks a spare core).",
        "Skim past attacks at cruise+ to build Redline heat and feel the high-risk payoff without losing handling.",
        "Ride a half-pipe wall in the Flume and carve the glazed Sinkhole tube walls above cruise speed.",
      ],
      where: [
        "Stage 1 (Dam) through Stage 6 (Crown)",
        "Any Spillway, Dig, or Highdraft pack",
        "Any fight with ordinary or elite crews",
        "Any Warden beacon circle",
        "Any run from the Scrapkeep launcher (Redline active)",
        "Stage 2 (Flume) and Stage 4 (Sinkhole)",
      ],
      rulings: [
        {
          text: "Walls grip automatically above cruise speed and let go when slow; 120 ms input buffers and slam-plant cancels keep flow unbroken.",
          src: "DECISIONS.md section 6; STATE.md Wave 51",
        },
        {
          text: "Past 60 m/s the ball stops getting faster. Extra speed becomes hit damage and a blazing trail.",
          src: "DECISIONS.md section 6",
        },
        { text: "Bowling hits throw foes up to about 36 m.", src: "DECISIONS.md section 6" },
        {
          text: "Hitting on the beat pays off in sound only, with no gameplay bonus.",
          src: "DECISIONS.md section 4",
        },
        {
          text: "Damage taken never shakes the camera. Events never stop the ball.",
          src: "DECISIONS.md, older rulings",
        },
        {
          text: "Redline skims count only at cruise+; hot shell raises damage taken 1.5x without slowing handling, and cook-off at rest blasts at cruise floor.",
          src: "OPEN-INQUIRIES.md assumption 16",
        },
      ],
      vetos: [],
      watch: [
        'Dunk cash-in tip ("Slam in the air, then reel into what you hooked to land the slam on it."): with the coil glow and jackpot, did you start cashing dunks naturally?',
        "120 ms input buffers and slam-plant cancels: do buffered jumps and slam cancels feel crisp without accidental inputs?",
      ],
    },
    {
      id: "wardens-bosses",
      name: "Wardens and bosses",
      question:
        "Accept: all six Wardens plus Brindle, the Waking, and the Mind are readable, distinct, and fair under ruling cu — pressing a ball that stalls while rewarding motion.",
      try: [
        "Fight the Dam and Flume Wardens (break clamp crews first) and note first stagger times.",
        "Fight Brindle in the Slag Bowl across all three phases: watch the arrival arc, phase-turn glance, brass banked damage, and slow-mo scooter rout.",
        "Fight the Pit and Sinkhole Wardens in World 2 (Dig), then fight the Waking through its burrow lanes, cave-ins, and bore breaches.",
        "Fight the Islands and Crown Wardens in World 3 (Highdraft), then fight the Mind ('All hands') and read its HIRED stamp and epitaph.",
        "Read each boss's pilot-specific line and check Eurodance final-phase music hand-over.",
      ],
      where: [
        "Stage 1 (Dam) and Stage 2 (Flume) beacons",
        "World 1 boss: Slag Bowl",
        "Stages 3-4 (Pit, Sinkhole) and Waking arena",
        "Stages 5-6 (Islands, Crown) and Mind arena",
        "All three boss arenas",
      ],
      rulings: [
        {
          text: "Ordinary pilots take 45 to 70 s to first stagger a Warden (60 to 85 s for the stage 3 hive Warden). Grown builds stagger faster (up to 3x hit weight, 70% ult fill at heft III+).",
          src: "DECISIONS.md section 5",
        },
        {
          text: "The three bosses are Brindle (Spillway), the Waking (Dig), and the Mind (Highdraft), each with pilot-specific lines and Eurodance final-phase scores.",
          src: "DECISIONS.md sections 4 and 7",
        },
        {
          text: "The Mind is a hand ('All hands'), shown by gloves, six crew-log lines, a HIRED victory stamp, and the epitaph 'Glove set by the empty place.'",
          src: "DECISIONS.md section 7; OPEN-INQUIRIES.md section 3.5",
        },
        {
          text: "World 1-3 Warden and boss posture calibration holds under rulings ct, cu, cv (posture_bands_mind_test graduated at 29.6 s grown, 2.25x, 0 camper).",
          src: "STATE.md Wave 51; rulings cu, eq",
        },
        {
          text: "A boss charge leads a straight line and may miss a ball that dead-stops for 0.25 s; ROUTED stamp and Tarn sign-on play simultaneously inside Brindle's 2 s victory hold.",
          src: "OPEN-INQUIRIES.md assumptions 4 and 7",
        },
      ],
      vetos: [
        {
          text: "Overpowered pays: the higher stagger ceiling (3.0x, ultimate 70) applies only to heft class III and up. Ordinary pilots keep 1.5x and 45.",
          src: "veto list, 18 Oct",
        },
      ],
      watch: [
        "Dam Warden water sheet (ruling cm): approach once from the east (~39 deg) and once at ~4 m/s — does it read as 'come in faster on the water road'?",
        "Brindle duel: arrival arc (1.4 s), slow-mo inset (0.3x for 2.3 s), phase-3 'Make him hit walls' toast, and rout scooter flight (1.2 s).",
        "Waking brawler early first stagger (35-46 s vs 65-71 s skipper) and Stage 3 hive rare ranged-only camper break (~1/16 seeds).",
      ],
    },
    {
      id: "in-run-growth",
      name: "In-run growth",
      question:
        "Accept: Kinetic, Summon, and Overheat compounding synergies, ability mutations, kit-swap relics, and Redline/Overtime/CalledShot make a grown run feel unmistakably mightier.",
      try: [
        "Collect parts across Stages 1-6 and build toward a Kinetic, Summon, or Overheat compounding synergy.",
        "Equip an ability mutation or kit-swap relic (ruling eg) and trigger Molten Slag or Steam element chains.",
        "Trigger Redline heat, push an Overtime yard wave, and cash a Called Shot for elevated gate cards (all active in sitting launches).",
        "Watch item panels climb from mint to cobalt FLEET GRADE and seat modules on SPIL-9 until its signature assist fires.",
        "Open Field Notes (Tab) to inspect synergies, buy from rolling gate drafts and scrap forges, and open rib caches.",
      ],
      where: [
        "Start to end of a Stages 1-6 run",
        "Reward gates, rib caches, and scrap forges",
        "Dam yard (Overtime) and any Warden (Called Shot)",
        "Companion on your ball across all stages",
        "Any stage",
      ],
      rulings: [
        {
          text: "Late runs look mightier through presence: hotter colour, bigger comic words, ink edges, and aura. Burst size stays bounded and warnings stay on top.",
          src: "DECISIONS.md section 6",
        },
        {
          text: "Ability mutations and kit-swap relics (ruling eg), Kinetic/Summon/Overheat compounding synergies, and Molten Slag & Steam element chains are active across Worlds 1-3.",
          src: "STATE.md Wave 51; ruling eg",
        },
        {
          text: "SPIL-9 grows with each seated module and fires a signature assist on the next ram when full; full multi-bot crew waits post-alpha (OI-07).",
          src: "DECISIONS.md section 6; OPEN-INQUIRIES.md OI-07",
        },
        {
          text: "Overtime waves repeat the final yard wave + 1 plated brute, paying panel -> rare -> rare + core across rings 1-3; met Called Shot lifts both gate cards above common.",
          src: "OPEN-INQUIRIES.md assumptions 17 and 18",
        },
        {
          text: "Bad matchups nudge counter items 1.5x across gates, shop, caches, fabricators, vault, and hook. Level-ups mean heft class-ups (no XP curve).",
          src: "DECISIONS.md section 5; older rulings",
        },
      ],
      vetos: [
        {
          text: "The 1.5x loot nudge applies wherever parts roll: gates, shop, caches, fabricators, vault, hook.",
          src: "veto list, 18 Oct",
        },
      ],
      watch: [
        "Kinetic, Summon, and Overheat synergy callouts: do compounding payoffs read immediately on screen without cluttering warnings?",
        "Overtime rings 1-3 and Called Shot timing: do risk-reward stakes feel intuitive and worth taking?",
      ],
    },
    {
      id: "progression",
      name: "Progression across runs",
      question:
        "Accept: unlocks, secrets, hidden 7th pilot Patch, 18 cosmetics, scrapbook comics, and the 5-rung HARD ladder carry over, save cleanly across crashes, and pull you back in.",
      try: [
        "Open Camp and Achievements from the main menu; equip a cosmetic and a pilot paint and confirm they appear in-run.",
        "Follow the hidden unlock trail across Worlds 1-3 for 7th pilot Patch and verify Patch unlocks and saves.",
        "Win a run, inspect the comic page in the camp scrapbook, check Brindle/Waking/Mind marks, and pick a rung on the 5-rung HARD ladder (Crowd, Hits, Regen, Pay).",
        "Quit and relaunch to confirm unlocks, cosmetics, scrapbook pages, and Patch state persist cleanly.",
      ],
      where: [
        "Main menu -> Camp and Achievements",
        "Across Worlds 1-3 secret trail -> Camp",
        "Camp after a win, then Stage 1 start card",
        "Quit and relaunch AppImage",
      ],
      rulings: [
        {
          text: "Only unlocks carry over between runs. A full-alpha run is three worlds (Stages 1-6), earned Spare Frame (EarnedSave.tla), 30 to 45 minutes.",
          src: "DECISIONS.md, older rulings",
        },
        {
          text: "Patch (7th pilot) is active behind the hidden unlock trail (HIDDEN_PILOTS/HIDDEN_SHELLS). Tally unlocks via INVENTORY cage on Highdraft islands or three ledger leaves.",
          src: "STATE.md Wave 51; DECISIONS.md section 9",
        },
        {
          text: "Rewards and earned saves are formally verified (Rewards.tla, EarnedSave.tla) to bank once and never lose progress across crashes.",
          src: "STATE.md Wave 51; scrapkeep-verify-formal",
        },
        {
          text: "There are 18 cosmetics; every run ends as a comic page collected in the camp scrapbook, and the camp reacts to the last run with one dry line.",
          src: "DECISIONS.md sections 3 and 9",
        },
      ],
      vetos: [],
      watch: [
        "Start card tier gauges (Crowd, Hits, Regen, Pay): after your first win, does the 5-rung HARD ladder explain itself cleanly by mouse and pad?",
        "Patch hidden trail: does discovering the 7th pilot feel rewarding without feeling obscure or unfair?",
      ],
    },
    {
      id: "pilots",
      name: "Pilots",
      question:
        "Accept: all six skill-cadence pilots (Sable, Rivet, Kest, Tarn, Tally, Remembered Cannon) plus hidden Patch play distinctly, win cleanly, and show clear personality.",
      try: [
        "Open Pilot Select and watch each pilot's 2-bar resting move and cutaway heroic weapon silhouette.",
        "Play Sable (slingshot + flight), Rivet (heavy Breach), and Kest (harpoonist detline/snap) through Spillway.",
        "Rout Brindle to watch Tarn sign on, then test Tarn, Tally (stamp/ledger), and Remembered Cannon (barrage/rail).",
        "Unlock and play Patch (7th pilot) and test Shift boost and F special across all unlocked pilots.",
      ],
      where: [
        "Main menu -> Play -> Pilot Select",
        "World 1 (Spillway)",
        "Slag Bowl victory -> any run",
        "Any Stages 1-6 run",
      ],
      rulings: [
        {
          text: "Six core skill-cadence pilots (WeaponCadence.tla) plus hidden 7th pilot Patch; movement belongs to the pilot while shared parts change what a verb does.",
          src: "DECISIONS.md section 6; STATE.md Wave 51",
        },
        {
          text: "Cutaway heroic pilot weapons (rulings dm, en) are the 3D authoring target, raising pilot visibility in chase view from ~52% to ~88%.",
          src: "DECISIONS.md section 9; rulings dm, en",
        },
        {
          text: "Pilots climb out for two bars (~3.7 s) on Pilot Select for their signature bit; Sable is exempt from Sinkhole 'Wall pays' as a flyer.",
          src: "DECISIONS.md sections 3 and 8",
        },
      ],
      vetos: [
        {
          text: "Nemesis maps pilot to axis to every kind on that axis. The Cannon gains the burrower; Tally gains the deflector and the netcaster.",
          src: "veto list, 18 Oct",
        },
      ],
      watch: [
        "Cutaway ball (--ball-look=cutaway, OI-04): should cutaway heroic proportions flip from flag to default for all pilots?",
        "Skill cadence across all 6 core pilots + Patch: does every primary weapon cadence feel distinct and rhythmic?",
      ],
    },
    {
      id: "stage-world",
      name: "Stage and world design",
      question:
        "Accept: all six parks across Spillway, Dig, and Highdraft ride as one continuous dawn-to-dusk journey with 5-tier destructibles, neutral Old Works haulers, behavioral elites, and cross-faction hazards.",
      try: [
        "Ride World 1 Spillway (Dam -> Flume -> Slag Bowl): test the Dam east fin jump, the Flume pre-gate ledge, breakable shortcuts, and Mend Ward (clear 3 guards, rest 8 s).",
        "Ride World 2 Dig (Pit -> Sinkhole -> Waking): test Cutting Torch heavy plates, Sinkhole glazed wall carving vs non-lethal lava floor (1.5 s free, 4 hull/s), and burrow lanes.",
        "Ride World 3 Highdraft (Islands -> Crown -> Mind): ride mesa lips, chain grapple lines, check Stage 6 Crown exit gates, and enjoy the 60 s Meteor Crater ending free roll.",
        "Ram 5-tier heft-scaled destructibles (ruling eh) as your heft grows, interact with neutral Old Works haulers, and lure enemies into cross-faction hazards.",
        "Test paid scrap contraption levers (OI-01) and verify any added risk falls only on a slow or stopped ball.",
      ],
      where: [
        "Stages 1-2 (Dam, Flume)",
        "Stages 3-4 (Pit, Sinkhole)",
        "Stages 5-6 (Islands, Crown) and Meteor Crater",
        "All six parks",
        "Dam and Flume contraption sites",
      ],
      rulings: [
        {
          text: "Every park is held to the ten-point map standard (ruling ct); dawn in Spillway shifts continuously to dusk at the Mind, ending with a 60 s Meteor Crater free roll.",
          src: "DECISIONS.md section 8; ruling ct",
        },
        {
          text: "5-tier heft-scaled destructibles (ruling eh, Destructibles.tla) pay once and break cleanly at tier heft; neutral Old Works haulers and cross-faction hazards (HazardCycle.tla) hit both ball and enemies.",
          src: "STATE.md Wave 51; ruling eh",
        },
        {
          text: "Paid contraption levers cost scrap and any added hazard presses only a slow or stopped ball (OI-01, ruling cu). Shortcuts stay optional and net decks catch every fall.",
          src: "OPEN-INQUIRIES.md OI-01; DECISIONS.md",
        },
        {
          text: "Park flood hold cap counts 2 s inside the footprint whether grounded or airborne (ParkFlood.tla); hazard kills grant no player on-kill triggers.",
          src: "OPEN-INQUIRIES.md assumptions 1 and 2",
        },
      ],
      vetos: [
        {
          text: "The sinkhole ring is closed with a visual-only timber trestle over the 41 degree tube-mouth trough.",
          src: "veto list, 19 Oct",
        },
      ],
      watch: [
        "Paid contraption levers (OI-01): confirm scrap cost and slow-ball-only hazard feel fair and rewarding.",
        "Neutral Old Works haulers & cross-faction hazards: do haulers read immediately as neutral bounty/world actors rather than hostile packs?",
        "Stage 6 Crown exit gates (5 m beside 25 m drop) and Flume pre-gate ledge (271, 0.4, 480): smooth human roll-off?",
      ],
    },
    {
      id: "look",
      name: "Look",
      question:
        "Accept: graphic-novel ink outlines, Four-Hand ScrapFrame UI, cutaway hero proportions, CVD-safe palette, and soft-toy 3D world assets read cleanly across Worlds 1-3 with zero placeholders.",
      try: [
        "Inspect the graphic-novel ink outlines, halftone shading, boss plates, flourishes, and Four-Hand ScrapFrame HUD with Nixie buff rail.",
        "Inspect the cutaway hero ball geometry in Pilot Select and compare authored crew silhouettes in motion.",
        "Check Foreman's Kindness magenta (#D936B0) at golden hour and in the Mind arena against hostile warnings and lilac life cues.",
        "Hunt across all six parks (Dam, Flume, Pit, Sinkhole, Islands, Crown) and three boss arenas for any plain sphere, grey post, or placeholder box.",
        "Check dawn-to-dusk lighting shifts, uranium-glass ancient light (#9dff3c), and late-run hit presence.",
      ],
      where: [
        "Title deck, Pilot Select, and any combat frame",
        "Dam and Pilot Select with launch flags",
        "World 1 Kindness sites, Stage 5 golden hour, Mind arena",
        "All six parks and three boss arenas",
        "Full Stages 1-6 run",
      ],
      rulings: [
        {
          text: "Graphic-novel elevation (ink outlines, Four-Hand ScrapFrame UI, Nixie buff rail, boss plates, Pilot Select, ending sequence) ships across Worlds 1-3.",
          src: "STATE.md Wave 51",
        },
        {
          text: "Cutaway heroic pilot weapons (rulings dm, en) and per-model accepted Tripo assets (rulings do, dr) are ready for default flip call at the sitting (OI-04).",
          src: "OPEN-INQUIRIES.md OI-04; rulings dm, do, dr, en",
        },
        {
          text: "Palette.KINDNESS (#D936B0, ruling ek) uses WorldLook.consumed_material to hold magenta hue (316-328 deg) across golden hour and Mind lighting without colliding with hostile red or lilac life cues (OI-02).",
          src: "OPEN-INQUIRIES.md OI-02; ruling ek",
        },
        {
          text: "Zero placeholders across all six parks and shared assets; soft-toy smooth crews and crisp bevelled machines target 80-90% of concept art.",
          src: "DECISIONS.md section 8",
        },
      ],
      vetos: [{ text: "The landmarks opt into the soft-toy polish.", src: "veto list, 19 Oct" }],
      watch: [
        "OI-02 (Palette.KINDNESS): verify by eye at golden hour and Mind arena that consumed purple stays distinct from hostile warnings.",
        "OI-04 (--ball-look=cutaway and --models=tripo): confirm whether to flip cutaway and accepted Tripo World 1 props to defaults.",
        "Brindle petrol/bone ship over Fleet oxide arena, Dam oxide enemies in dawn shade, and 80-100 m far-prop LOD darkening.",
      ],
    },
    {
      id: "sound-music",
      name: "Sound and music",
      question:
        "Accept: Sound V4 arbiter, 3-stem AceSequencer across Worlds 1-3, Anthem Jukebox takes, --set-director DJ transitions, and paired hit/enemy cues are seamless and musical.",
      try: [
        "Listen to the 3-stem AceSequencer (drums/bass/lead) ramp with speed and combo across Spillway, Dig, and Highdraft.",
        "Listen to the default adaptive score across stage roams and Warden hand-overs (and compare the bar-reactive DJ director if toggled).",
        "Listen to Warden reactive form (3/4-broken build, stagger drop-out, next-beat shatter) and Eurodance final phases on Brindle, Waking, and Mind.",
        "Cycle the in-game radio (period key), listen to cute mouth-babble voices (Moss, callers), and check loop seams on titles A/B, Theme C, and camp.",
      ],
      where: [
        "Stages 1-6 roaming",
        "Stages 1-6 roaming and Warden transitions",
        "All six Wardens and three bosses",
        "Main menu, camp, run summary, and radio",
      ],
      rulings: [
        {
          text: "Sound V4 arbiter/DJ (SoundArbiter.tla) and Hybrid Stem-Context Lyria 3.5 -> htdemucs 3-stem AceSequencer drive Worlds 1-3.",
          src: "STATE.md Wave 51",
        },
        {
          text: "--set-director=on (ruling di) is held behind a flag until Andrew listens on vs off at the sitting; suggested Anthem Jukebox / 81 radio takes are wired as defaults (OI-03).",
          src: "OPEN-INQUIRIES.md OI-03; rulings cq, cr, di",
        },
        {
          text: "Hit sounds land within 5 ms; musical answers land on the next beat; Eurodance boss finals override pinned radio tracks; music never freezes in pause or calm bays.",
          src: "DECISIONS.md section 4; older rulings",
        },
        {
          text: "Each special enemy has its own presence loop, wind-up tell, and death sting; radio record names omit 'Warden' and boss bar names.",
          src: "DECISIONS.md section 4; OPEN-INQUIRIES.md assumption 19",
        },
      ],
      vetos: [
        {
          text: "The pilot radio stays off the pad. D-pad down keeps the active.",
          src: "veto list, 18 Oct",
        },
      ],
      watch: [
        "OI-03: should --set-director=on become the default, and which Anthem Jukebox / 2010 roaming tune takes should swap?",
        "Roam-to-Warden 1-beat drum-only pivot and cute mouth-babble voices (Moss octave-up, zero low growl): do they land cleanly by ear?",
      ],
    },
    {
      id: "clarity",
      name: "Clarity",
      question:
        "Accept: Four-Hand ScrapFrame HUD, LEGIBILITY section 13 word discipline, striped tape telegraphs, resting FOV, and pause/menu flows stay readable at full speed.",
      try: [
        "Start a fresh run and check the run-start briefing (ruling cl): free cursor, 1-3 / click / pad selection, V reroll, instant mouse-look return.",
        "Check striped tape telegraphs (ruling es, closing UF-03) and test resting FOV framing (A1: 65/72/80) in a busy pack.",
        "Test pause/pointer edges: Esc/P/Start over unlocked tier card, Esc on summary -> Camp, and Hyprland workspace switch auto-pause.",
        "Check HEALTH/ARMOUR bars, 3-step THREAT blink, overhead danger diamond, target brackets (MAGNET, VENT CAP, COCKPIT, SCOOTER), and Reduce flashes toggle.",
        "Click every main-menu item (Play, Camp, Settings, Help, Achievements, Quit) and confirm zero dead buttons and zero word slop.",
      ],
      where: [
        "Stage 1 fresh drop and after a win",
        "Any Dam or Flume pack",
        "Start card, run summary, Hyprland",
        "Any fight and Settings -> Display",
        "Main menu",
      ],
      rulings: [
        {
          text: "No slop in anything the player meets (ruling cx, LEGIBILITY.md section 13): word lint and HUD word budgets pass mechanically.",
          src: "DECISIONS.md; ruling cx",
        },
        {
          text: "One global warning grammar across all three worlds (no per-world telegraph colours); warnings space >= 0.2 s across packs except near live hives.",
          src: "DECISIONS.md section 5; older rulings",
        },
        {
          text: "A1 resting FOV (65/72/80) and dash kick (+7/+10) stay on matched-trial defaults while keeping centered roll, >= 0.6 s tells, and Arizona sandstone floor.",
          src: "OPEN-INQUIRIES.md A1",
        },
        {
          text: "1 px ShotBits line flair (0 reticle occlusion), THREAT HUD label, BACK 88.1 sign, and MOUNT verb are active defaults.",
          src: "OPEN-INQUIRIES.md assumption 19",
        },
      ],
      vetos: [],
      watch: [
        "A1 resting FOV (65/72/80): which resting FOV reads fastest at cruise speed alongside the adopted striped tape telegraphs (ruling es)?",
        "Pad active glyph (F chip vs D-pad cap) and Reduce flashes toggle: does every active and flash obey FlashGuard cleanly?",
        "Overhead pending-hit danger diamond (danger_mark.gd): helpful at speed or flickery?",
      ],
    },
    {
      id: "difficulty-pacing",
      name: "Difficulty and pacing",
      question:
        "Accept: fights are chaotic, learnable, and fair under ruling cu; Normal-tier behavioral elites add variety without HP bloat; a full 6-stage run lands in 30-45 minutes.",
      try: [
        "Play through Spillway (Dam, Flume, Brindle) and compare your pace against bot medians (7.2 min skipper, 20.8 min completionist).",
        "Play a full Stages 1-6 run through Dig and Highdraft and note total wall time (target 30-45 min), Spare Frame usage, and difficulty curve.",
        "Fight Normal-mode behavioral elites across Worlds 1-3 and confirm they change tactics rather than inflating health bars.",
        "Leave a Dispatcher unanswered briefly and judge whether its drop escalation (chaser 8 s -> hooker 4.5 s -> brute 3 s) feels fair.",
        "Test HARD ladder rungs after a win and verify pressure punishes stalling without stopping a rolling, turning ball.",
      ],
      where: [
        "World 1 (Stages 1-2 + Brindle)",
        "Full Stages 1-6 run",
        "Any Spillway, Dig, or Highdraft elite pack",
        "Any Dispatcher pack",
        "Start card HARD ladder -> any stage",
      ],
      rulings: [
        {
          text: "Difficulty is tuned harder, never easier (ruling cu): hardness presses a ball that slows or stops, and never stops a ball that keeps rolling and turning.",
          src: "DECISIONS.md section 5; ruling cu",
        },
        {
          text: "Normal-mode EliteAffixes add behavioral pressure without raising base enemy HP; under ruling al, enemy HP never scales with run tier (stage threat only), while RunTier scales pace, attack, and top-rung regen dials with world damage capped at 1.3x (Wardens excluded).",
          src: "DECISIONS.md ruling al; run_tier.gd; Wave 51 baseline",
        },
        {
          text: "Attacker budget starts at 6, +1 per heft class, +2 per world, cap 12 in late Highdraft (hive defenders and bosses exempt); earned Spare Frame (EarnedSave.tla).",
          src: "DECISIONS.md section 5; older rulings",
        },
        {
          text: "Four narrow 48-seed calibration tails remain tracked in OI-06 (ahana w46: w2:learner5 72.9%, w2:expert 83.3%, brindle 2 learner deaths <45 s, brindle:expertTop 95.8%; Batch E-5 Mac Studio 24-seed CRN: w2:learner5 66.7%, w2:expert 91.7%, w2:expertTop 100.0%, brindle 0/24 learner <45 s, brindle:expertTop 91.7%) without lowering any ruling cu floor.",
          src: "STATE.md Wave 51; OPEN-INQUIRIES.md OI-06",
        },
      ],
      vetos: [
        {
          text: "HIVE-GRIND bar fill: option A, the queued card default.",
          src: "veto list, 18 Oct",
        },
      ],
      watch: [
        "Human-to-bot run clock (rulings ag, ax, be) for Spillway and full Stages 1-6: does pacing feel brisk through Dig and Highdraft?",
        "Normal-tier behavioral elites (EliteAffixes): are their tells readable in a crowd without feeling spongy?",
      ],
    },
    {
      id: "stability",
      name: "Stability",
      question:
        "Accept: zero crashes or blockers, 11/11 TLA+ formal models green, RTX 4080 holds <= 16.7 ms p99 across all 6 parks and 3 boss arenas, and the AppImage launches cleanly.",
      try: [
        "Launch the packed Linux Scrapkeep.AppImage via the desktop app-menu entry and time cold boot to the interactive 2D title (~2 s).",
        "Watch every stage hand-over across Stages 1-6 (Dam -> Flume -> Slag Bowl -> Pit -> Sinkhole -> Waking -> Islands -> Crown -> Mind) for hitches > 33 ms.",
        "Pause (P/Esc), resume, hold R to restart, unplug/replug gamepad if used, and switch Hyprland workspaces to confirm clean auto-pause.",
        "Quit from main menu, relaunch with the saved profile, and log any crash, soft-lock, or visual bug in your sitting notes.",
      ],
      where: [
        "Desktop app menu (.desktop launcher)",
        "All 9 stage and boss-arena transitions",
        "Any stage on Linux PC (ahana)",
        "Main menu -> Quit -> relaunch",
      ],
      rulings: [
        {
          text: "RTX 4080 frame budget: p99 <= 16.7 ms across every stage and boss arena, no repeating hitch > 33 ms, no stage-swap launch hitch. Any crash, soft-lock, lost save, or dead menu item is a blocker.",
          src: "BUG-BAR.md; DECISIONS.md section 10",
        },
        {
          text: "11/11 TLA+ formal models (RunFlow, Rewards, EarnedSave, HazardCycle, ParkFlood, Destructibles, YardLock, DeferredEffects, SoundArbiter, BrindleReel, WeaponCadence) pass live TLC.",
          src: "STATE.md Wave 51",
        },
        {
          text: "Accepted at the sitting means all 11 areas marked, none Not yet, zero open blockers, 0 overdue KNOWN-FAILING.tsv rows, frame times in budget, and zero placeholders.",
          src: "DECISIONS.md section 1; scripts/alpha-bands.mjs",
        },
        {
          text: "Packed Linux Scrapkeep.AppImage + 4-action .desktop launcher is verified; packed macOS .app (OI-05) stays held for explicit go-ahead.",
          src: "STATE.md Wave 51; OPEN-INQUIRIES.md OI-05",
        },
      ],
      vetos: [],
      watch: [
        "Cold launch and Flume drop (~58 ms entry + 20-34 ms over frames +1..+5 on 4080): reads as one landing beat or a stutter?",
        "Ultrawide 21:9 pillarbox vs fill preference and first-draw Warden engage (~28-32 ms) / first-telegraph (~25 ms) frames on RTX 4080.",
      ],
    },
  ],
};
