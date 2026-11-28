# ItemRack – per-set item queues

ItemRack for WoW 1.12 (Turtle WoW / Octo WoW): equipment bar, item sets and automatic gear swapping through events.

This version adds **item queues**, inspired by TrinketMenu: each set can define, slot by slot, which items to rotate and in what order.

## Contents

- [Installation](#installation)
- [Quick start](#quick-start)
- [Sets](#sets)
- [Item queues](#item-queues)
- [Events](#events)
- [Slash commands](#slash-commands)
- [Mount troubleshooting](#mount-troubleshooting)
- [Other features](#other-features)
- [Credits](#credits)

## Installation

1. Download the addon (**Code** > **Download ZIP**).
2. Extract it into `Interface\AddOns\`.
3. Rename the folder to **`ItemRack`** (not `ItemRack-master`).
4. Restart the game completely.

If you use **TrinketMenu**, disable it or turn its auto queue off, otherwise both addons will swap your trinkets.

**FuBar:** to use ItemRackFu, drag the `ItemRackFu` folder into the main `AddOns` folder.

## Quick start

- **Add a slot to the bar:** open the character window and Alt+click an equipment slot. Alt+click it again to remove it.
- **Swap an item:** mouse over a slot on the bar and click an item in the menu.
- **Use an item:** click it on the bar, or use its key binding.
- **Move or resize the bar:** drag its border to move it, drag the grip in the corner to resize it.
- **Open the options:** click the minimap button.

While the bar is locked, hold Alt over it to get the control buttons back.

In combat, only weapons, off hand and ranged/relic can be swapped. Other items you pick are queued (shown as a small icon on the slot) and equipped when you leave combat or come back to life.

## Sets

1. Open the sets window from the minimap button.
2. Highlight the slots that belong to the set. Darkened slots are not saved.
3. Choose the items, give the set a name and an icon, then click **Save**.

A set can be equipped from the **Set** slot on the bar, with a key binding, with `/itemrack equip <name>`, or from a macro:

```
/script EquipSet("setname")
```

Sets are saved per character.

## Item queues

A queue is an ordered list of items for **one slot of one set**. While that set is active, ItemRack swaps the slot automatically according to cooldowns.

### Setting up a queue

1. Open the sets window and select a **saved** set.
2. Click the small gear in the corner of a slot that belongs to the set.
3. Tick **Queue enabled**.
4. Order the items with **Top**, **Up**, **Down** and **Bottom**.
5. Click **Back**, then close the sets window and equip the set.

The list is filled automatically with every item you can equip in that slot (worn and in your bags; the bank is not searched). Right-click an item you no longer carry to remove it.

**Stop line:** only the items **above** the stop line are used. A new queue starts with the set item above the stop and everything else below it, so move items up to include them in the rotation.

### Item settings

These settings belong to the **item** and apply in every queue that contains it.

| Setting | Effect |
|---|---|
| **Priority** | Equip this item as soon as it is ready, even if the worn item is ready too. |
| **Pause Queue** | Do not replace this item while it is worn and ready. |
| **Delay (s)** | After use, keep the item worn for this many seconds before swapping it. |

An item is considered **ready** when its cooldown is 30 seconds or less.

Items without a "Use" effect have no cooldown: during play they only move when an item placed higher in the queue is marked **Priority**.

### When swaps happen

- **Out of combat:** every slot except ammo.
- **In combat:** only main hand, off hand and ranged/relic. Other slots wait, and show the next item in their top left corner.
- **Dead:** nothing is swapped.
- **Sets window open:** nothing is swapped.
- **Equipping a set:** the first ready item of each queue is equipped directly.

### Several sets

Each slot follows the **last equipped set that contains it**.

- Equipping a set changes only the slots it contains. The other slots keep their current queue.
- If the new set contains a slot without an enabled queue, the set item stays.
- Unequipping a set (`LoadSet` or toggle) gives its slots back to the previous set, and restores your previous gear.

Example: with a *PVP* set active, a *Mount* set that only changes the trinket in the bottom slot leaves every other PVP queue running. When you dismount and *Mount* is unloaded, the PVP queue takes the bottom trinket back.

Saving a set makes it the active set for its slots. Note that **Save** records what you are wearing at that moment, including items put there by a queue.

### Two-handed weapons

- The off hand stays empty while a two-handed weapon is worn, and its queue fills it again when you return to a one-hander.
- A two-handed weapon is skipped if the off hand item is held (Pause Queue, Delay or manual pause) or if your bags are full.
- **Include the off hand in any set that can use a two-handed weapon**, otherwise unloading the set may not give your off hand back.

### Gear indicator

A gear in the top right corner of a bar slot shows that a queue drives it.

| Colour | Meaning |
|---|---|
| Gold | The queue is active. |
| Grey | A **Delay** is running. |
| Red | The queue is paused (manual swap, or **Pause Queue** item). |

In the sets window, the gear is gold when the queue of that slot is enabled and dimmed otherwise.

### Pause queue on manual swap

This option is at the bottom of the ItemRack options list. It is **off** by default.

- **Off:** the queue may replace an item you equipped yourself.
- **On:** swapping an item yourself pauses the queue of that slot. It resumes the next time you equip a set containing the slot (or save one).

Swaps made by macros or other addons count as manual. Changes made while the sets window is open do not pause anything. A manual change made within 2 seconds after equipping a set is not detected.

## Events

Events equip sets automatically (mounting, drinking, stances, and so on).

1. Open the **Events** tab and tick **Enable Events**.
2. Click the question mark next to an event and choose its set.

Helper functions available in event scripts:

| Function | Effect |
|---|---|
| `EquipSet("name")` | Equips a set. |
| `SaveSet("name")` | Remembers the gear in the slots of the set. |
| `LoadSet("name")` | Restores the previous gear. |
| `ToggleSet("name")` | Alternates between equipping and restoring. |

Without a name, they apply to the set associated with the event. See [events manual.txt](events%20manual.txt) to write your own events.

Included additions:

- **Mount detection (Turtle WoW):** based on spell IDs, with improved fallback handling.
- **"Mount(Not ZG/AQ)" event:** swaps when mounting, but not in Zul'Gurub or Ahn'Qiraj.
- **Goblin Brainwashing Device:** events "Brainwashing 1-4", one per specialization.

## Slash commands

| Command | Effect |
|---|---|
| `/itemrack` | Shows or hides the bar. |
| `/itemrack opt` | Opens the options window. |
| `/itemrack equip <set>` | Equips a set. |
| `/itemrack toggle <set>` | Equips or unequips a set. |
| `/itemrack lock` / `unlock` | Locks or unlocks the bar. |
| `/itemrack scale <number>` | Sets the bar scale. |
| `/itemrack reset` | Resets the bar position and size. |
| `/itemrack reset events` | Restores the default events. |
| `/itemrack reset everything` | Wipes sets, queues, events and settings (asks first). |
| `/irq status` | Shows, for each queued slot, why it is or is not swapping. |
| `/irq active` | Shows which set drives each slot. |
| `/irq reset` | Forgets which set drives each slot (queues are kept). |

## Mount troubleshooting

If your mount is no longer detected by ItemRack:

1. Run this macro in game while mounted:
```
/run for i=1,32 do local t,_,g=UnitBuff("player",i);if not t then break end print(t,g) end
```
2. Take a screenshot of what the macro prints and of the tooltip of your mount buff.
3. Post it in an issue, or send it to @McPewPew on the TurtleWoW Discord.
4. Meanwhile, you can replace the text of your Mount event with:
```
local mount
if UnitIsMounted then mount = UnitIsMounted("player") else mount = ItemRack_PlayerMounted(true) end
if not IR_MOUNT and mount then
  EquipSet()
elseif IR_MOUNT and not mount then
  LoadSet()
end
IR_MOUNT=mount
--[[Equips set to be worn while mounted.]]
```
<img width="1566" height="933" alt="image" src="https://github.com/user-attachments/assets/9aa10ed9-d70d-4e0d-b361-a0fc9be86a30" />

This should work, but it is much less efficient.

## Other features

- **Bank:** with the bank open, picking an item or set in the menu moves it between bank and bags (Ctrl+click).
- **Hidden items:** with the option enabled, Alt+click items in a menu to hide or show them.
- **Notify:** optional message when a used item is ready again.
- **Localization:** includes initial Chinese (zhCN) client support. The queue interface is in English only.

## Credits

- **Gello**: original author of ItemRack and TrinketMenu.
- **Khalil, McPewPew and many turtles**: modifications for Turtle WoW.
- [Sleepybear](https://github.com/McPewPew/ItemRack/pull/13/changes/bbc8d6ea784373ffa5c4c2a7325c40bb62bd9fd5): help with mounting improvements and Goblin Brainwashing Device support.
- [Otari98/ItemRack](https://github.com/Otari98/ItemRack): the base of this fork.
