---
name: rebalance
description: Rebalance Verdant Hold campaign zones using real-damage Godot bot playthroughs. Use for campaign difficulty, repeat deaths, swarms, holdouts, raids, hive alarms, boss attrition, or verifying a balance change in one zone or across the campaign.
---

# Rebalance the campaign

Start with a playable build and passing tests. Only visual changes need
pictures. Inspect a few stills or one short `tools/film.py` clip. Keep each
review folder under 50 MB. Prepare a full evidence package only when Karan
asks (see CLAUDE.md, Review evidence).

Run from the repo root. Read AGENTS.md and the campaign and automated test sections in README.md. In a fresh worktree run `tools/setup_worktree.sh`. Keep the editor and the player's saves isolated. The runner uses the repo timeout and error wrapper, a fresh HOME per process, headless fixed physics, and normal damage. Set GODOT if the executable is elsewhere.

## Establish the baseline

Use the reported difficulty and starting conditions. Default to Normal and every zone registered in `scripts/campaign/zones.gd`. Run an opening probe first for a defense complaint, then a whole route. Keep the printed directories to compare later.

```bash
runner=.claude/skills/rebalance/scripts/run.py
python3 "$runner" --scenario holdout
python3 "$runner"
python3 "$runner" --difficulty normal desert frost
python3 "$runner" --scenario night jungle
python3 "$runner" --scenario raid meridian
```

- Day runs start fresh in each zone. They cover its objectives with starter gear and local progression. Cross-zone saves and carried upgrades need separate coverage.
- Holdout starts at the first beacon. Check the first attempt, wave reached and resets. The bot may continue playing after capture. A full route also exercises secondary defenses and the Hulk finale.
- Night starts before dusk. Inspect `EVENT first night` where the mission exists. Raid starts just before night with First Night disabled and event odds forced. Verify the raid actually spawned and check its outcome. These probes still use real damage. Use eventtest for opt-in, withdrawal, capture and recovery rules.
- Use `--seconds N` for a simulated time limit and `--jobs 1` on a busy machine. Each zone writes a Godot log and wrapper output under the printed directory. Review with `python3 "$runner" --report "$dir"` and `rg -n 'player died|objectives=|HOLDOUT|HIVE|APEX|FINALE|EVENT|RAID|STUCK|STALL|AUTOTEST DONE' "$dir"/*.log`.

## Interpret the damage-enabled bot

Start with Normal. The bot now holds targets through bursts, aims for exposed
heads and reloads during breaks. In wave mode it also runs a perimeter route
and breaks contact to recharge. Campaign defenses stay on the objective.
Don't extrapolate endless survival to a defense with a capture radius.

Use matched seeds for comparisons. The scenario runner above does not pin a
seed. For repeatable fresh day routes use the isolated wrapper directly,
varying the zone and difficulty as needed. Allow 4800 seconds for Frost.

```bash
for seed in {1..10}; do
  tools/godot.py --name="day-normal-jungle-$seed" --timeout=1800 --expect='AUTOTEST DONE:' -- \
    --headless --fixed-fps 60 --audio-driver Dummy -- --autotest --zone=jungle \
    --difficulty=normal --seconds=3600 --seed="$seed" || break
done
```

Check completion, objectives, deaths per route and resets per encounter.
Even the earlier bot could finish Normal by respawning. On Hard and Nightmare
check for missed shots, dry guns and failed retreats before attributing deaths
to the encounter. Use the same bot revision for both sides of a tuning change.
The bot buys upgrades in a fixed order and uses available med-injectors.
It does not reproduce a human player's use of cover.

For scale, ten fresh Normal day starts per zone (seeds 1–10 on Apple
silicon, 3600 seconds or 4800 for Frost) finished every route with the
stronger bot. Across those ten runs Jungle had 1 death, Desert 3, Frost 3,
Meridian 3 and Hulk 5. No holdout reset. Treat those as a reference for
spotting regressions, not a difficulty target. If the bot starts running
against holdout barriers, check mode selection. Both campaign defenses and
endless waves set `Waves.auto_start`.

## Diagnose and prioritize

1. **Blockers.** Investigate script errors, stuck agents, bad navigation, endless resets, missing outcomes and incomplete routes first. Check the last objective and position before extending the time limit. Keep the watchdog intact.
2. **Unfair spikes.** Flag repeated deaths at the same location, failed openers and simultaneous attackers. Read the preceding health, shields, ammo, active enemies, alarms and wave transitions. A tracked destination can be far beyond the actual fight. An active objective is context, not proof of the killer. Check patrols, trigger radius, cover, spawn distance, stacked aggro and retreat paths.
3. **Pacing and feedback.** Check preparation, resupply, persistence after death, readable stakes and boss vulnerability. Distinguish a voluntary beacon defense from an optional territorial raid. Preserve later-zone identity and difficulty differences.

Record a short priority list with log references and an acceptance check per fix. Reproduce noisy outliers. For visible cover, sightline or HUD changes try `tools/film.py --zone=<id> --fight`. The staged bot is invulnerable, so keep damage-enabled probes for balance. Automated deaths are diagnostic, not a target for human difficulty.

## Change and verify

Start with the narrowest cause in `scripts/campaign/zones/<id>.gd`. Inspect holdout.gd and waves.gd for queues, hive.gd and squad.gd for alert behavior, events.gd for raids, and apex.gd, finale.gd and bosses/ for boss phases. Avoid bot-only advantages, global damage changes for one encounter and weakening endless mode. Add a regression check to the relevant zone or system test.

Repeat the same probes and full affected routes after changes. Run every zone after shared changes. Require clean wrapper results, zero stuck and stalls, and zone_done=true on full runs. Review deaths and defense resets even when the route clears. Repeat borderline fights and report variance. Follow the verify-change skill and run `tools/test.sh`. Godmode CI is useful for path coverage only.

Report the difficulty, start conditions, objectives, deaths, resets, any failures, and limitations. Link the logs. Keep measured results separate from recommendations.
