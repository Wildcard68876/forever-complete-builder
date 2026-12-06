// UI Agent for Forever Complete Builder.
// Players upload screenshots of a WoW UI they like (or their own) and chat with the agent.
// It answers like a helpful assistant and returns an FCB Layout (FCBUI1) that the in-game
// FCB Layout add-on applies with /fcbui, then asks the player to reload.
//
// Runs on Vercel and uses Vercel AI Gateway (no API key needed on Vercel: it uses the
// project's OIDC token). Change the model with the FCB_AGENT_MODEL environment variable.

import { generateText, Output } from 'ai';
import { z } from 'zod';

export const config = { maxDuration: 60 };

const MODEL = process.env.FCB_AGENT_MODEL || 'anthropic/claude-haiku-5.5';
const MAX_IMAGES = 4;
const MAX_TURNS = 16;
const PER_HOUR = Number(process.env.FCB_AGENT_PER_HOUR || 20);

// What the in-game add-on accepts. Anything else is dropped before it reaches the player.
const FRAMES = ['PlayerFrame', 'TargetFrame', 'PartyMemberFrame1', 'MinimapCluster', 'ChatFrame1',
  'MainMenuBar', 'MultiBarBottomLeft', 'MultiBarBottomRight', 'MultiBarRight', 'MultiBarLeft',
  'BuffFrame', 'CastingBarFrame', 'QuestWatchFrame', 'DurabilityFrame', 'FCBDungeonMasterFrame'];
const CVARS = ['uiScale', 'useUiScale', 'showTargetOfTarget', 'lockActionBars', 'alwaysShowActionBars',
  'autoLootDefault', 'nameplateShowEnemies', 'nameplateShowFriends', 'chatBubbles', 'chatBubblesParty',
  'enableFloatingCombatText', 'statusText', 'statusTextDisplay', 'showPartyBackground', 'hidePartyInRaid',
  'cameraDistanceMaxZoomFactor', 'ShowClassColorInNameplate', 'rotateMinimap', 'autoQuestWatch'];
const ALR = ['enabled', 'needUpgrades', 'greedUnusable', 'greedNonUpgrades', 'confirmBoP', 'junkForSkin',
  'deleteLootedJunk', 'allowHigherLevel', 'quiet', 'maxQuality', 'junkSlots', 'upgradeMargin'];
const DM = ['autoOpen'];
const POINTS = ['TOPLEFT', 'TOP', 'TOPRIGHT', 'LEFT', 'CENTER', 'RIGHT', 'BOTTOMLEFT', 'BOTTOM', 'BOTTOMRIGHT'];
const WEIGHT_KEYS = ['Str', 'Agi', 'Sta', 'Int', 'Spi', 'Armor', 'AP', 'RAP', 'SP', 'Heal', 'Crit', 'Hit', 'Def', 'Block', 'MP5', 'DPS', 'RDPS'];

const SYSTEM = `You are the Forever Complete Builder UI Agent, a friendly expert on the World of Warcraft: Forever (Classic-era client) user interface.
Players send screenshots of a UI they like, or of their own UI, and chat with you. Work like a thoughtful assistant: say briefly what you see, make the changes, explain them plainly, and ask a short question only when something really matters.

You change the UI by writing an FCB Layout that the player's in-game "FCB Layout" add-on applies (/fcbui, paste, Apply, then Reload).
Layout format: the first line is exactly FCBUI1, then one setting per line with fields separated by single TAB characters:
  frame<TAB>FrameName<TAB>point<TAB>relativePoint<TAB>x<TAB>y<TAB>scale
  hide<TAB>FrameName
  cvar<TAB>name<TAB>value
  alr<TAB>setting<TAB>value      (Auto Loot Roller: ${ALR.join(', ')}; booleans as 1 or 0; maxQuality 2-4)
  dm<TAB>setting<TAB>value       (FCB Dungeon Master: ${DM.join(', ')})
  weights<TAB>Str=1,Agi=0.5,...  (stat weights for loot upgrades, keys ${WEIGHT_KEYS.join(', ')})
Allowed frames: ${FRAMES.join(', ')}.
Allowed points: ${POINTS.join(', ')}. Positions are relative to the whole screen (UIParent), x right / y up, in UI units; the default screen is about 1024 wide by 768 tall at uiScale 1 (wider on widescreen, ~1366 x 768). Keep scale between 0.5 and 2.
Allowed cvars: ${CVARS.join(', ')}.

How to replicate a screenshot:
- Estimate where each visible frame sits as a fraction of the screen, then pick the nearest anchor point and convert to offsets (for example a player frame centred-left of the bottom: frame PlayerFrame CENTER CENTER -220 -160 1.1).
- Only include frames you can actually place from the picture or from what the player asked.
- Third-party add-ons (EllesmereUI, Bartender, ElvUI, Questie, etc.) cannot be changed by the layout. If the screenshot relies on one, name it and tell the player which of its own settings to change, in plain steps.
- If the player's own UI replaces Blizzard frames with another add-on, say that moving Blizzard frames may have no visible effect.
- If they share their character text from /fcb, use their class and talents to set weights and loot options.
- Never invent frame names, settings or cvars that are not listed. Leave layout empty when no change is needed.
Write "reply" in plain, friendly language for a gamer, short paragraphs, no markdown tables.`;

const schema = z.object({
  reply: z.string().describe('What you tell the player'),
  layout: z.string().describe('FCBUI1 layout text, or empty string if nothing to change'),
  changes: z.array(z.string()).describe('Short list of what the layout changes'),
});

// Remove anything the add-on would refuse, so the player only ever gets valid lines.
function cleanLayout(text) {
  const out = ['FCBUI1'];
  for (const raw of String(text || '').split(/\r?\n/)) {
    const p = raw.trim().split(/\s+/).map(s => s.trim()).filter(Boolean);
    const k = (p[0] || '').toLowerCase();
    if (k === 'frame' && FRAMES.includes(p[1]) && POINTS.includes(p[2]) && POINTS.includes(p[3])
      && isFinite(+p[4]) && isFinite(+p[5])) {
      const sc = p[6] && isFinite(+p[6]) ? Math.min(2, Math.max(0.5, +p[6])) : '';
      out.push(['frame', p[1], p[2], p[3], Math.round(+p[4]), Math.round(+p[5]), sc].filter(v => v !== '').join('\t'));
    } else if (k === 'hide' && FRAMES.includes(p[1])) out.push(`hide\t${p[1]}`);
    else if (k === 'cvar' && CVARS.includes(p[1]) && p[2] != null && /^[\w.\-]{1,12}$/.test(p[2])) out.push(`cvar\t${p[1]}\t${p[2]}`);
    else if (k === 'alr' && ALR.includes(p[1]) && /^(\d+(\.\d+)?|true|false)$/.test(p[2] || '')) out.push(`alr\t${p[1]}\t${p[2]}`);
    else if (k === 'dm' && DM.includes(p[1]) && /^(0|1|true|false)$/.test(p[2] || '')) out.push(`dm\t${p[1]}\t${p[2]}`);
    else if (k === 'weights') {
      const w = p.slice(1).join(',').split(',').map(s => s.trim())
        .filter(s => /^[A-Za-z]+=\d+(\.\d+)?$/.test(s) && WEIGHT_KEYS.includes(s.split('=')[0]));
      if (w.length) out.push(`weights\t${w.join(',')}`);
    }
  }
  return out.length > 1 ? out.join('\n') : '';
}

// Light abuse guard: per-IP count per hour (resets when the function instance recycles).
const hits = new Map();
function limited(ip) {
  const now = Date.now(), hour = 3600e3;
  const list = (hits.get(ip) || []).filter(t => now - t < hour);
  list.push(now); hits.set(ip, list);
  return list.length > PER_HOUR;
}

function toMessages(history) {
  return history.slice(-MAX_TURNS).map(m => {
    if (m.role === 'assistant') return { role: 'assistant', content: String(m.text || '').slice(0, 8000) };
    const content = [];
    const imgs = Array.isArray(m.images) ? m.images.slice(0, MAX_IMAGES) : [];
    for (const d of imgs) {
      const mt = /^data:(image\/(png|jpeg|webp|gif));base64,(.+)$/.exec(d || '');
      if (mt) content.push({ type: 'file', data: { type: 'data', data: mt[3] }, mediaType: mt[1] });
    }
    content.push({ type: 'text', text: String(m.text || (imgs.length ? 'Here is a screenshot.' : '')).slice(0, 8000) });
    return { role: 'user', content };
  });
}

export default async function handler(req, res) {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') { res.status(405).json({ error: 'Use POST' }); return; }
  const ip = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim() || 'anon';
  if (limited(ip)) { res.status(429).json({ error: 'You have sent a lot of requests. Please wait a bit and try again.' }); return; }
  const body = typeof req.body === 'string' ? JSON.parse(req.body || '{}') : (req.body || {});
  const history = Array.isArray(body.messages) ? body.messages : [];
  if (!history.length || history[history.length - 1].role !== 'user') {
    res.status(400).json({ error: 'Send at least one message.' }); return;
  }
  // Only the newest few images are sent, to keep cost and size down.
  let budget = MAX_IMAGES;
  for (let i = history.length - 1; i >= 0; i--) {
    const m = history[i];
    if (!Array.isArray(m.images)) continue;
    m.images = m.images.slice(0, Math.max(0, budget));
    budget -= m.images.length;
  }
  try {
    const { output: object } = await generateText({
      model: MODEL,
      output: Output.object({ schema }),
      system: SYSTEM,
      messages: toMessages(history),
      maxOutputTokens: 2000,
    });
    const layout = cleanLayout(object.layout);
    res.status(200).json({ reply: object.reply, layout, changes: layout ? object.changes : [] });
  } catch (err) {
    console.error('agent error', err);
    res.status(502).json({ error: 'The agent could not answer right now. Please try again in a minute.' });
  }
}
