# Changelog — shupaz ForeverQuestLog

All notable changes to **shupaz ForeverQuestLog** are documented in this file.

---

## [v1.0.21] - 2026-12-28

### Added
- **Spoken AddOn Integration (Quest Details & Overflow Tracker Blocks)**: Added zero-dependency integration with Spoken's public API (`src/Utils.lua`, `src/QuestLog.lua`, `src/Tracker.lua`, `src/Init.lua`):
  - Displays Spoken's `24×24` round Play/Stop button in the top-right of the standalone Quest Details pane (beside any special quest item button, with automatic title wrapping and live Play/Stop state updates).
  - Displays matching `14×14` Spoken Play/Stop buttons on FQL's custom overflow tracker blocks (quests 26–40 beyond Blizzard's native 25-quest cap).
  - Subscribes to Spoken's `AUDIO_CHANGED`, `PLAY_BUTTONS_SWITCHED`, `VOICE_PACKS_LOADED`, and `PART_SWITCHED` callbacks so button visibility and glyphs stay in sync automatically.

### Fixed
- **Spoken & Third-Party Objective Tracker Buttons Blocked by Click Overlay**: Lowered FQL's native tracker block click overlay (`AcquireTrackerClickOverlay`) in `src/Tracker.lua` from `baseLevel + 5` to `baseLevel + 1` (matching block strata) and ensured any visible, mouse-enabled, unprotected third-party child button attached to a tracker block sits strictly above our click overlay (`ovLevel + 2`), restoring click/hover access to Spoken's tracker Play buttons and other tracker addons.
- **Bartender4 Status Bar Support**: Extended `RefreshStatusBars()` in `src/StatusBars.lua` to scan `_G.BT4BarStatus` so Enhanced XP & Reputation Bars work when Bartender4 reparents Blizzard's status bars.
- **Mouseover MicroMenu Compatibility**: Updated `SyncMicroButtonOverlay()` in `src/Hooks.lua` to hide `shupaz_ForeverQuestLogMicroButtonOverlay` when `QuestLogMicroButton:GetEffectiveAlpha() <= 0.01`, preventing interference with mouseover-fading microbars in Bartender4, ElvUI, and Dominos.

---

## [v1.0.20] - 2026-12-22

### Added
- **Hide Objective Tracker Header Bars**: Added two new options under **Objective Tracker** in `/fql options` (`src/Options.lua`, `src/Tracker.lua`, `src/Utils.lua`):
  - **Hide 'All Objectives' Header** (`trackerHideAllObjectivesHeader`, enabled by default): Hides the top `All Objectives` container header bar and collapses its height so tracked quests sit cleanly at the top of the tracker.
  - **Hide 'Quests' Header** (`trackerHideQuestsHeader`, disabled by default): Hides the `Quests` module header bar above your tracked quests and reclaims its vertical height for tracked quests.
  - Both headers automatically reappear whenever their respective tracker/module is collapsed so you can always expand it, and cleanly restore their original height, visibility, and anchors when unchecked or reset to defaults.

---

## [v1.0.19] - 2026-12-21

### Fixed
- **Options Checkboxes Staying Visually Checked**: Replaced the Lua `and/or` ternary expression in `AddCheckbox` → `Refresh()` (`src/Options.lua`) with an explicit `if db[key] ~= nil` branch so unchecking default-`true` options (such as **Auto-Track Accepted Quests**) no longer falls through to the default value and snaps the checkmark back on.

---

## [v1.0.18] - 2026-12-15

### Fixed
- **Objective Tracker Formatting During Combat**: Restored per-frame `CanRelayoutTrackerInCombat()` checks in `src/Tracker.lua` and removed the blanket `InCombatLockdown()` bailouts in `ApplyTrackerZoneLayout()`, `RefreshObjectiveTracker()`, and `ScheduleTrackerRefresh()` (`src/Init.lua`) so unprotected tracker blocks preserve zone headers, sorting, difficulty colors, `[level]` tags, overflow blocks, click overlays, and scrollbar live during combat without reintroducing Battleground/EditMode taint (`ObjectiveTrackerFrame` scaling, mousewheel hooks, and tracker module hooking remain out-of-combat only). When any tracked quest includes a protected usable quest-item button, font/level/color text styling still stays applied while anchor changes defer cleanly to `PLAYER_REGEN_ENABLED`.
- **Forbidden Frame Guard**: Added an `IsForbidden()` check to `CanChangeFrame()` in `src/Utils.lua` alongside `IsProtected()`.

---

## [v1.0.17] - 2026-12-15

### Changed
- **Pure Lazy Canvas Options Panel**: Replaced Blizzard's `SettingsListTemplate`, `CreateVerticalLayout`, `Settings.RegisterAddOnSetting`, and `InitFrame` hooks in `src/Options.lua` with a standalone lazy Canvas layout (`Settings.RegisterCanvasLayoutCategory`) that builds controls on first `OnShow` using native local widgets (`MinimalSliderWithSteppersTemplate`, `SettingsCheckboxTemplate`, `WowStyle1DropdownTemplate`, and `MinimalScrollBar` via `ScrollUtil`), wider label columns, and a clickable XP preview color swatch.
- **Quest Sharing Re-Enabled with Combat & Eligibility Validation**: Re-enabled the **Push Quest** bottom button and **Share Quest with Party** right-click menu action in `src/Utils.lua`, `src/QuestLog.lua`, and `src/Init.lua` with dynamic `CanShareQuestNow()` / `UpdateShareButtonState()` checks for pushability, party/raid membership, and combat lockdown (`PLAYER_REGEN_DISABLED` / `PLAYER_REGEN_ENABLED`) plus descriptive tooltips.

### Fixed
- **Battleground ActionBar / StanceBar / OverrideActionBar `ADDON_ACTION_BLOCKED` Taint**: Eliminated the taint vectors causing thousands of blocked protected calls (`StanceBar`, `StanceButton`, `MainActionBar`, `MultiBar*`, `ActionButton*`, `OverrideActionBarButton*`) during Battlegrounds and combat:
  - **Status Bars (`src/StatusBars.lua`)**: Added `InCombatLockdown()` guards and `IsForbidden()` checks across bar hooking and refresh paths with deferred post-combat refresh (`_needsStatusBarCombatRefresh`), removed direct `bar:HideText()`, `bar:UpdateText()`, and `C_QuestLog.SetSelectedQuest` calls during bar updates, replaced `statusBar:CreateTexture(...)` inside Blizzard's `ExpStatusBar` with a standalone `UIParent`-parented overlay positioned via `GetRect()` + effective-scale ratio, and skipped scanning when both bar enhancements are disabled.
  - **Objective Tracker (`src/Tracker.lua`)**: Restored strict `InCombatLockdown()` bailouts in `ApplyTrackerZoneLayout()`, `RefreshObjectiveTracker()`, and tracker hooking (hiding only FQL's own overlays on mid-combat Blizzard layouts and restoring cleanly on `PLAYER_REGEN_ENABLED`), replaced direct `QuestObjectiveTracker.OnBlockHeaderClick` / `CampaignQuestObjectiveTracker.OnBlockHeaderClick` overwrites with pooled addon-owned click overlays, skipped `ObjectiveTrackerFrame` scaling at default `1.0` (using `SetScaleBase` / raw `SetScale` when customized), and switched mousewheel hooking to `HookScript`-only.
  - **MicroButton & Quest Details Hooks (`src/Hooks.lua`)**: Replaced direct `QuestLogMicroButton:RegisterForClicks` and `:SetScript("OnClick", ...)` mutations (which tainted `MicroMenu` / `OverrideActionBar` in BG vehicles) with a `UIParent`-parented screen-space overlay button (`shupaz_ForeverQuestLogMicroButtonOverlay`) synced via `GetRect()` and `GetHitRectInsets()`, switched `_G.QuestMapFrame_OpenToQuestDetails` from global overwrite to `hooksecurefunc`, and added combat deferral (`_needsMapSuppressCombatRefresh`) to `SuppressMapQuestLog()`.
  - **UIPanel Hook Scoping & Event Deferral (`src/QuestLog.lua`, `src/Init.lua`)**: Scoped `hooksecurefunc("ShowUIPanel", ...)` to run only while the standalone Quest Log window is open, switched `hookedBlizzardPanels` to a weak-keyed table, skipped hooking during combat or on forbidden/protected panels, suppressed in-combat tracker/status-bar timer queuing, flushed deferred combat refreshes on `PLAYER_REGEN_ENABLED`, and synced overlays on `UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED`, `UPDATE_OVERRIDE_ACTIONBAR`, and `UPDATE_BONUS_ACTIONBAR`.

---

## [v1.0.16] - 2026-12-05

### Added
- **Tracker Hover Diagnostic Command**: Added `/fql debugtracker` (`src/Tracker.lua`, `src/Init.lua`) to inspect the frames under the cursor, mouse state, frame levels, and overflow tracker counts in-game.

### Fixed
- **World Map `SetPassThroughButtons` `ADDON_ACTION_BLOCKED` Taint**: Replaced Blizzard's `POIButtonTemplate` on overflow tracker blocks with a pure custom atlas-backed POI button and removed `_G.QuestCache:Get` from `TryShowAutoCompleteQuest()` (`src/Tracker.lua`), preventing `EventRegistry` (`"Supertracking.OnChanged"`) and `QuestCache` taint from propagating into `QuestDataProvider:AcquirePin` when opening the World Map.
- **Unresponsive Overflow Tracker Quests (>25 Watch Cap) & Z-Order**: Raised overflow quest blocks and zone headers above native `HeaderButton` frame levels, explicitly re-applied mouse/frame-level state on reuse, showed overflow blocks with `SetHeight(0)` before measuring wrapped text heights, added objective hover highlights and party progress tooltips, and synced super-tracked POI state cleanly on every reuse (`src/Tracker.lua`).
- **Native Block Height Overlap & Shift-Click Untracking**: Applied tracker fonts before measuring block heights via `MeasureBlockHeight()` so wrapped/scaled titles no longer overlap adjacent entries, handled auto-complete quests (`ShowQuestComplete`) and `CHATLINK` before `QUESTWATCHTOGGLE` on both native and overflow blocks, and synced `QUEST_WATCH_LIST_CHANGED` removals in `src/Init.lua` so Shift-clicking native quests or POI buttons cleanly untracks them and promotes queued overflow quests.
- **Post-Combat Tracker Refresh & Error-Safe Layout Guard**: Wrapped `ApplyTrackerZoneLayout()` in `pcall` so `_inTrackerLayout` can never wedge on unexpected errors, and tracked in-combat tracker updates (`_hadCombatTrackerUpdate`) so `PLAYER_REGEN_ENABLED` always performs a clean post-combat refresh (`src/Tracker.lua`, `src/Init.lua`).

---

## [v1.0.15] - 2026-12-04

### Added
- **Link in Chat Action**: Added a **Link in Chat** button to the standalone Quest Log bottom bar and a **Link Quest in Chat** option to the quest row right-click menu (`src/QuestLog.lua`), with `ChatFrameUtil.InsertLink` / `ChatFrameUtil.OpenChat` support in `InsertOrOpenQuestChatLink()` (`src/Utils.lua`).

### Fixed
- **Protected `QuestLogPushQuest` `ADDON_ACTION_BLOCKED` Error**: Removed direct addon calls to Blizzard's protected `QuestLogPushQuest()` API in `src/Utils.lua` and kept the **Push Quest** bottom button and **Share Quest with Party** context-menu item disabled with hover tooltips explaining that WoW Forever restricts quest sharing to Blizzard's default Quest Log.

---

## [v1.0.14] - 2026-12-03

### Added
- **Quest Text Contrast Support**: Integrated WoW's built-in **Quest Text Contrast** accessibility setting (**Options → Accessibility → Interface → Quest Text Contrast**, CVar `questTextContrast`) into the standalone Quest Log detail pane (`src/QuestLog.lua`, `src/Init.lua`). Supports all 5 presets (`0` Default, `1` Light 1, `2` Light 2, `3` Light 3, `4` Dark) using Blizzard's accessibility parchment/dark atlases with matching inset borders, `Stone`/`Parchment` material text colors, adjusted drop shadows, high-contrast `(Complete)` / `(Failed)` / completed-objective colors, reward card styling, and instant live updates on `CVAR_UPDATE` and `VARIABLES_LOADED`.
- **Enhanced XP & Reputation Bars**: Added `src/StatusBars.lua` and an **Enhance XP and Reputation bars** section in AddOn Options (`src/Options.lua`) with customizable format strings (`{cur}`, `{max}`, `{%}`, `{need}`, `{need%}`, `{rested}`, `{rested%}`, `{qxp}`, `{q%}`, `{lvl}`, `{name}`, `{standing}`), Always Show Text toggles, font/size/outline controls, and a Completed Quest XP Bar Overlay with customizable color and opacity.

### Fixed
- **In-Combat Objective Tracker Updates & Quest Item Looting**: Fixed the Objective Tracker reverting/breaking when looting quest items or updating quest objectives during combat (`src/Tracker.lua`). Replaced the blanket combat bailout with `CanRelayoutTrackerInCombat()` so FQL immediately re-applies zone headers, collapsed zones, sorting, difficulty colors, overflow blocks, and scrollbar right after Blizzard's `EndLayout` on the same frame whenever tracker frames are unprotected, while safely deferring relayout to `PLAYER_REGEN_ENABLED` if any protected frame is present.
- **Objective Tracker Taint & Attachment Tracking**: Removed direct writes to Blizzard's `block.height` (moved compact completed-quest height and hidden-line restoration to private weak-keyed `BState` tables), coordinated `BeginLayout` / `EndLayout` / `Update` hooks so early-returned `Update` calls no longer strip custom overlays, skipped `_G.ObjectiveTrackerFrame` scale changes during combat lockdown, guarded mousewheel hooks with `CanChangeFrame`, and tracked `b.addedRegions` and `GetAttribute("questID")` so quest item buttons, timer bars, and progress bars always stay paired with their quest blocks.
- **Combat Lockdown & Frame Taint Hardening**: Guarded World Map quest-log suppression hooks against combat lockdown and redirected `QuestMapFrame_OpenToQuestDetails` directly to the standalone Quest Log (`src/Hooks.lua`), moved `src/StatusBars.lua` frame metadata into private weak-keyed state tables (`BarState`, `TextState`, `hookedBars`), and routed native tracker block right-clicks cleanly to the custom context menu without mutating World Map panels.

---

## [v1.0.13] - 2026-11-21

### Fixed
- **Quest Log Gold & Money Rewards**: Added `FormatCoinString()` in `src/Utils.lua` using `C_CurrencyInfo.GetCoinTextureString` (with fallback to `GetCoinTextureString` and native coin icon formatting) and a `C_QuestLog` money reward fallback in `GetQuestRewardsData()`, and updated `src/QuestLog.lua` so money rewards and required money render properly in the quest detail pane on `_forever_` (11.x+ engine).

---

## [v1.0.12] - 2026-11-19

### Fixed
- **Objective Tracker Updates**: Reverted the per-frame `_lastHookTime` and `GetQuestZoneLookup()` caches in `src/Tracker.lua` so `ObjectiveTrackerFrame.Update` and `Update` hooks always run after `EndLayout` and quest-log lookups stay fresh mid-frame.
- **Completed Quest Display in Tracker**: Updated `ApplyBlockHeaderColor()` and `GetOverflowQuestObjectives()` in `src/Tracker.lua` so completed quests display `(Complete)` in green (and `(Failed)` in red for failed quests) on the tracker header, hide all objective steps (including `"Ready for turn-in"`), and compact the block height to just the title.

---

## [v1.0.11] - 2026-11-18

### Fixed
- **Objective Tracker & Equipment-Swap / Quest Turn-In Stutter**:
  - **Cached Font Enumeration (`GetTrackerFonts`)**: Cached `GetTrackerFonts()` in `src/Utils.lua` (`self._cachedTrackerFonts`) and added a `"DEFAULT"` fast-path in `GetTrackerFontPath()`, eliminating repeated `LibSharedMedia-3.0`, `_G.GetFonts()`, and `fontProbeFS:SetFont(...)` scans on every tracker layout.
  - **Item Info & Event Filtering**: Handled `GET_ITEM_INFO_RECEIVED` and `GROUP_ROSTER_UPDATE` in `src/Init.lua` to only refresh the Quest Log window when open (instead of rebuilding the Objective Tracker on gear swaps or roster changes), removed redundant `ZONE_CHANGED` subzone tracker refreshes, and split `PLAYER_REGEN_ENABLED` from `PLAYER_ENTERING_WORLD` so combat exit only refreshes deferred combat updates.
  - **Tracker Layout Deduplication**: Added per-frame (`GetTime()`) deduplication across `EndLayout`, `LayoutContents`, `Update`, and `ObjectiveTrackerFrame.Update` hooks in `src/Tracker.lua`, cached `GetQuestZoneLookup()` per frame, removed duplicate `ApplyTrackerStyle()` calls, added a `0.25` float tolerance to `ApplyFontToFontString()`, and guarded `SetHeight()` calls to avoid unnecessary layout re-dirtying.

---

## [v1.0.10] - 2026-11-18

### Fixed
- **Edit Mode / Secret-Aura Taint on Level-Up**: Removed direct `availableHeight = 100000` assignments and `MarkDirty()` / `Update(...)` / `ObjectiveTrackerFrame:UpdateHeight()` calls from `src/Tracker.lua` and deferred tracker refreshes during combat lockdown, preventing `GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'shupaz_ForeverQuestLog'` in `EditModeManager` when leveling up with mouse-anchored tooltip addons.
- **Elite, Group, Dungeon & Raid Quest Tags**: Updated `GetQuestTagDetails()` in `src/Utils.lua` to detect `tagInfo.isElite`, `tagID == 1` (Group/Elite as `+`), `tagID == 81` (Dungeon as `D`), and `tagID == 62/82/83` (Raid as `R`) with fallback tag names.
- **Homologated Blizzard-Style Quest Titles**: Updated `src/QuestLog.lua` and `src/Tracker.lua` so both the Quest Log and Objective Tracker (native and overflow blocks) consistently display `[level+]` / `[levelD]` / `[levelR]` prefixes and `(Elite)` / `(Dungeon)` / `(Raid)` tags matching Blizzard's `_forever_` layout, and fixed the `0` truthiness bug in `Tracker.lua` level resolution.

---

## [v1.0.9] - 2026-11-17

### Fixed
- **Forever Trivial Quest Range (`C_QuestLog.GetTrivialRange`)**: Updated `GetDifficultyColor()` in `src/Utils.lua` to query `C_QuestLog.GetTrivialRange()` first on the `_forever_` client (with fallback to `GetQuestGreenRange()` and the level formula), so green/gray quest difficulty thresholds match Forever's World Map tooltips (e.g. level 32 quests at player level 39).

---

## [v1.0.8] - 2026-11-17

### Added
- **Auto-Track Accepted Quests**: Newly accepted quests are now automatically tracked on `QUEST_ACCEPTED` (supporting both modern and legacy event payloads), with an **Auto-Track Accepted Quests** toggle under **Objective Tracker** settings (`autoTrackQuests = true` by default).
- **Full 40-Quest Tracking Bypass**: Bypassed Blizzard's 25-quest `C_QuestLog.AddQuestWatch` cap by storing all tracked quests in `shupazForeverQuestLogCharDB.trackedQuests` while keeping up to 25 native Blizzard watch slots active and automatically promoting overflow quests when native slots free up.
- **Overflow Objective Tracker Blocks**: Added pooled custom tracker blocks in `src/Tracker.lua` for tracked quests beyond slot 25, matching Blizzard's native font/size/shadow, `[level]` prefix, POI circle buttons (`POIButtonTemplate`), and `MenuUtil.CreateContextMenu` right-click menu (**Focus**, **Open Quest Details**, **Open Quest Map**, **Untrack**, **Abandon**).
- **Party Shared Quest Notation**: Displays a `(N)` count prefix in the Quest Log list and `Party on Quest (N): ...` in row hover tooltips when party members share a quest, with live updates on `UNIT_QUEST_LOG_CHANGED` for `party1`–`party4`.
- **Auto-Scroll Selected Quest into View**: Opening the Quest Log from the Objective Tracker (`OpenToQuest`) now automatically scrolls the quest list so the selected quest is visible.

### Fixed
- **Track All Completeness & Dirty Retry**: Updated `ToggleTrackAllQuests()` to iterate deterministically with a follow-up verification pass and `skipPromote` optimization when untracking all; updated `Tracker.lua` full-height retry/refresh paths to call `MarkDirty()` and `Update(..., 100000, true)`.
- **Multiline Wrapping Overlap**: Set explicit widths on overflow block headers and objective lines before measuring height (and recalculated on 9px scrollbar narrowing) so wrapped multiline quests no longer overlap.
- **Classic Quest Difficulty Colors**: Updated `GetDifficultyColor()` in `src/Utils.lua` to use the Classic/Forever green-range formula directly instead of `16001`'s Retail-scaled `GetQuestGreenRange`/`UnitQuestTrivialLevelRangeScaling`, matching World Map quest colors.

---

## [v1.0.7] - 2026-11-16

### Fixed
- **Quest Completion Status Detection**: Updated `GetLogEntryInfo()` in `src/Utils.lua` to check `info.readyForTurnIn` (with fallback to `C_QuestLog.ReadyForTurnIn` and `C_QuestLog.IsFailed`) when `info.isComplete` is `nil` on the modern 11.x `C_QuestLog.GetInfo()` API. Restores `(Complete)` and `(Failed)` indicators in the Quest Log list, quest detail pane, and Objective Tracker completion grouping/counts without triggering `QuestCache` query loops.

---

## [v1.0.6] - 2026-11-14

### Added
- **Objective Tracker Grouping & Sorting Modes**: Replaced the binary zone-grouping checkbox with a 6-mode **Grouping & Sorting** dropdown (`trackerSortMode`) in AddOn Options and `/fql tracker` cycling:
  - **Automatic**: Default zone grouping with **Current Zone First** priority and native quest order.
  - **Group by Zone**: Collapsible zone headers sorted alphabetically (`A–Z`), with quests ordered by level inside each zone (supports **Current Zone First**).
  - **Group by Completion Status**: Collapsible **Complete**, **In Progress**, and **Failed** headers, with quests ordered by level inside each group and full right-click group context menu support.
  - **List by Level**: Flat list without group headers, ordered by quest level ascending (Low to High).
  - **List by Level (High to Low)**: Flat list without group headers, ordered by quest level descending (High to Low).
  - **List Alphabetically**: Flat list without group headers, ordered `A–Z` by quest title.
- **Native Blizzard Dropdown Tooltip Formatting**: Styled the **Grouping & Sorting** tooltip with Blizzard's native white option labels (`|cffffffffLabel:|r`) and gold descriptions separated by paragraph spacing.

### Changed
- **Quest Log Always Grouped by Zone (A–Z) & Ordered by Level**: Updated `FQL:BuildStructuredLog()` so the standalone Quest Log always groups quests by zone header, sorts zone headers alphabetically (`A–Z`), and orders quests by level inside each zone.
- **Dynamic "Current Zone First" Availability**: Linked **Current Zone First** to **Grouping & Sorting** so it is enabled only when **Automatic** or **Group by Zone** is selected, and automatically greyed out for all other modes.

---

## [v1.0.5] - 2026-11-13

### Fixed
- **Quest Difficulty Color Calculation**: Bypassed Dragonflight retail content-scaling APIs (`GetQuestDifficultyColor` and `C_PlayerInfo`) that were overriding quest colors with uniform yellow/white. Quests in both the Quest Log and Objective Tracker now accurately compute their true Classic 5-tier difficulty colors relative to player level (Red, Orange, Yellow, Green, Grey).
- **Persistent Quest Title Colors on Mouseover**: Applied inline hex color formatting to Quest Log title FontStrings alongside `SetTextColor` so that button hover highlights and font object resets cannot clear difficulty colors back to default gold.
- **Tracker Zone Metadata & Standalone Coloring**: Ensured `level` and `difficultyLevel` are stored in the tracker zone lookup table, and enabled block header difficulty color coding even when **Group Quests by Zone** is disabled.

---

## [v1.0.4] - 2026-11-12

### Added
- **Dynamic Quest Title Wrapping**: Quest titles in the standalone Quest Log now automatically wrap into multi-line rows instead of cutting off with ellipses when long titles exceed row width.
- **Quest Difficulty Color-Coding in Quest Log**: Quest titles in the Quest Log list are now color-coded dynamically based on quest level difficulty relative to the player (Red, Orange, Yellow, Green, Grey), matching the Objective Tracker.
- **Real-Time Level-Up Color Updates**: Leveling up (`PLAYER_LEVEL_UP`) now immediately updates difficulty colors across both the Quest Log and the Objective Tracker without requiring a UI reload or zone change.
- **Independent Font Size Scaling**: Added dedicated Font Size sliders (80%–160%) for both the Quest Log Window and the Objective Tracker in AddOn Options, allowing players to scale text independently from overall window/frame scale.
- **Native Blizzard Settings UI Integration**:
  - Rebuilt the options panel with Blizzard's native `SettingsListTemplate` engine (`Settings.RegisterCanvasLayoutCategory`), embedding authentic Dragonflight / The War Within section headers, hover highlights, diamond slider tracks with steppers, and native dropdowns.
  - Reorganized settings into a clean hierarchy: **Quest Log Window**, **Objective Tracker**, and **World Map**.
  - Added Blizzard's native **Defaults** header button with hover tooltip and instant full-reset capability, and synchronized `/fql reset` to reset all settings and placement.

### Changed
- Reorganized options sections so **World Map** settings appear at the bottom.
- Removed legacy canvas implementation, obsolete zone expand/collapse buttons, and redundant window position reset button in favor of the unified Defaults reset.

---

## [v1.0.3] - 2026-11-10

### Fixed
- **Full 25-Quest Objective Tracker Capacity**: Restored the unlimited height budget pass (`ForceUnlimitedTrackerHeight` / `NeedsFullHeightRetry`) using the zero-taint `TState` table so `QuestObjectiveTracker` builds blocks for all tracked quests (up to 25) instead of truncating after ~14 quests when screen `availableHeight` is reached.

---

## [v1.0.2] - 2026-11-09

### Added
- **Dedicated Copyable Wowhead URL Bar**: Added a full-width, high-contrast Wowhead URL bar (`Wowhead URL: https://www.wowhead.com/forever/quest=...`) with auto-highlight on hover/click and instant `Ctrl+C` copying.
- **Wowhead URL Bar Placement Setting**: Added a **Top | Bottom | Hidden** selector in AddOn Options (`Options -> AddOns -> shupaz ForeverQuestLog`), defaulting to **Hidden**.
- **Double-Click Quest to Show Map**: Double-clicking any quest in the Quest Log list now opens the World Map to that quest's zone (shortcut for the **Show Map** button).
- **Shift-Click Abandon to Clear All Quests**: Holding `Shift` and clicking the **Abandon** button now prompts to abandon **all** quests in your Quest Log.
- **Native UIPanel Placement & Small World Map Side-by-Side**:
  - Forever Quest Log now dynamically respects Blizzard's `UIPanelWindows` system—positioning at the default top-left slot (`16, -116`), sliding side-by-side next to narrow panels (`CharacterFrame`, `GossipFrame`, `QuestFrame`, `FriendsFrame`, etc.), and auto-closing when full-screen or wide panels open.
  - Clicking **Show Map** opens the World Map in its **small (windowed)** mode side-by-side with Forever Quest Log instead of closing the Quest Log.
  - Added **Lock to Default UIPanel Placement** option (enabled by default).
- **Game Menu & Settings Protection**: Blocked opening the Quest Log while `GameMenuFrame` or `SettingsPanel` is shown, and automatically closes the Quest Log when opening the Game Menu or Settings.

### Fixed
- **Fixed Quest Giver Gossip Dialog & Micro Menu Issues**:
  - Eliminated a 10Hz `QUEST_LOG_UPDATE` / `QuestCache` infinite refresh loop caused by `C_QuestLog.IsComplete()`, unconditional `ExpandQuestHeader(0)`, and unguarded `C_QuestLog.SetSelectedQuest()` calls.
  - Replaced all custom `_fql*` keys on Blizzard Objective Tracker frames, blocks, and FontStrings with weak-keyed private Lua state tables to prevent FrameXML taint.
  - Updated `QuestLogMicroButton` redirection to use standard `"LeftButtonUp", "RightButtonUp"` clicks without touching other Micro Menu buttons.
- **Removed `Bindings.xml`**: Replaced `Bindings.xml` (which triggered `Unrecognized XML: Binding` in `FrameXML.log` on WoW Forever `1.60.1`) with `SetOverrideBindingClick`.

### Changed
- **Dynamic Installed Font Discovery**: Replaced the hardcoded font list with dynamic discovery of fonts actually loaded and available in the user's client (`GetFonts()`, `GameFontNormal`, and `LibSharedMedia-3.0`), verified via `SetFont` probe and paired with mousewheel scrolling in the font dropdown.
- **Codebase Cleanup & Consolidation**:
  - Consolidated all shared constants, defaults, and utility functions (`SafeNum`, `SafeStr`, `IsSecret`, `CanChangeFrame`, Quest API wrappers) into `src/Utils.lua` and updated `.toc` load order so `Utils.lua` loads first.
  - Removed the inline position-toggle button from the Wowhead URL bar and the **Toggle Quest Log** button from AddOn Options.

---

## [v1.0.1] - 2026-11-08

### Changed
- Refactored the addon into a modular multi-file architecture under `src/` (`Init.lua`, `Utils.lua`, `Hooks.lua`, `QuestLog.lua`, `Tracker.lua`, `Options.lua`).
- Added CurseForge (`1788642`) and Wago (`kGr9Z7Ky`) project metadata to `shupaz_ForeverQuestLog.toc`.
- Updated `README.md` with modular architecture documentation, badges, and absolute image URLs for CurseForge and Wago compatibility.
- Added automated GitHub Actions release packaging workflow.

---

## [v1.0.0] - 2026-11-06

### Added
- **Standalone Classic Dual-Pane Quest Log Window**:
  - Left pane with collapsible zone headers, quest counts, difficulty-colored quest levels/tags (`[60D]`, `[60G]`, `[60R]`), real-time search box, and tracking checkmarks.
  - Right pane with Classic parchment styling, quest title, metadata, objectives, full description, rewards (choice, fixed, spells, XP, money), and usable quest item button.
  - Bottom action bar with **Abandon**, **Push Quest**, **Track**, **Track All / Untrack All**, **Show Map**, **Close**, and a drag-to-resize corner grip (`60%`–`160%`).
- **World Map Quest Log Removal**: Suppressed the embedded Quest Log on the retail World Map and redirected `L` (`TOGGLEQUESTLOG`) and the Quest Log Micro Menu button to Forever Quest Log.
- **Objective Tracker Enhancements**:
  - Collapsible zone headers (`[-]` / `[+]`) with active quest counts.
  - Current player zone priority sorting at the top of the tracker.
  - Custom tracker scale slider (`60%`–`160%`), custom font selector (with `LibSharedMedia-3.0` support), and mousewheel scrollbar.
- **AddOn Options Panel & Slash Commands**: Added Settings canvas category (`Options -> AddOns -> shupaz ForeverQuestLog`), Addon Compartment button, and `/fql` / `/questlog` slash commands.
