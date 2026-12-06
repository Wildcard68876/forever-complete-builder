# Forever Complete Builder

A World of Warcraft: Forever character builder: talents, gear, enchants, buffs and consumables.

It's a static site with no build step. Deploy the folder as-is (for example on Vercel, with Framework Preset "Other").

Item, spell and talent data come from Wowhead's Forever data.

## Add-ons

All in `addon/` (and bundled as `FCB-Addons.zip` at the site root):

- **FCBExport** (`/fcb`): copies your character into the builder.
- **Auto Loot Roller** (`/alr`): Need on upgrades for your talent build, Greed on anything you can't equip, junks greys when bags are nearly full so the corpse empties and you can skin.
- **FCB Dungeon Master** (`/dm`): dungeon run panel with timer, kills, bosses, deaths, an upgrade-aware loot log and the loot options.
- **FCB Layout** (`/fcbui`): applies a layout from the UI Agent, then offers to reload.

## UI Agent

`agent.html` + `api/agent.js`. Players upload screenshots; the agent replies and returns an FCB Layout. Runs on Vercel AI Gateway (OIDC, no key needed on Vercel). Model: `FCB_AGENT_MODEL` env var (default `anthropic/claude-haiku-5.5`). Requests per IP per hour: `FCB_AGENT_PER_HOUR` (default 20).

## To do

- [ ] Battleground add-on
