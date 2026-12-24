// The Tool Belt's pure storage engine: how many slots a belt has, which items
// it accepts, where an inserted stack goes, what an extraction takes, and how
// the belt's slots round-trip through the item component.
//
// Game-free: the use hook, the menu sync and the `/toolbelt` command are thin
// adapters over these functions, and this file is the standalone library's
// `cargo test` target.
//
// Read from Tool Belt 2.2.10 (`ToolBeltItem`, `ConfigData.isItemStackAllowed`,
// `BeltContainer`, `ItemContainerWrapper`). See `../FINDINGS.md`.

/// The belt item id (`ToolBeltItem`, upstream `toolbelt:belt`).
pub const BELT_ITEM: &str = "toolbelt:belt";

/// A missing `belt_size` reads as two slots; upstream clamps to 2..=9.
pub const DEFAULT_SIZE: u8 = 2;
pub const MIN_SIZE: u8 = 2;
pub const MAX_SIZE: u8 = 9;

/// `minecraft:bundle` is always refused (`ConfigData.isItemStackAllowed`).
pub const BUNDLE_ITEM: &str = "minecraft:bundle";

/// The pouch item (`ToolBelt.POUCH`, a plain item): the anvil's right input that
/// grows a belt by one slot.
pub const POUCH_ITEM: &str = "toolbelt:pouch";

/// `ToolBelt.XP_COSTS`, one entry per step: two slots to three costs 3 levels,
/// three to four 5, and so on up to eight to nine at 30.
pub const UPGRADE_XP_COSTS: [i32; (MAX_SIZE - MIN_SIZE) as usize] = [3, 5, 8, 12, 15, 20, 30];

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BeltStack {
    pub item: String,
    pub count: u32,
    pub max_stack: u32,
    /// A stable fingerprint of the stack's components: two stacks only merge
    /// when item *and* components agree (`ItemStack.isSameItemSameComponents`).
    pub variant: u64,
    /// Whether the stack itself can hold other stacks: a shulker box, a bundle,
    /// or any item declaring a `minecraft:container` component. Such a stack is
    /// refused: a belt inside a shulker box inside a belt would otherwise nest
    /// without a bound (a review finding of 2026-11-18).
    pub container_bearing: bool,
}

/// The insert gate, upstream's `ConfigData.isItemStackAllowed` precedence:
/// whitelist forces in, blacklist forces out, otherwise
/// `allowAllNonStackableItems && max_stack == 1` decides (so the flag's
/// default `true` admits non-stackables only, and `false` admits nothing by
/// default). The belt/bundle/container hard refusals in [`allows`] stand
/// above the whitelist (this port's nesting repair).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Policy {
    pub whitelist: Vec<String>,
    pub blacklist: Vec<String>,
    /// `allowAllNonStackableItems` (upstream default `true`).
    pub allow_all_non_stackable: bool,
}

impl Default for Policy {
    fn default() -> Self {
        Self {
            whitelist: Vec::new(),
            blacklist: Vec::new(),
            allow_all_non_stackable: true,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Insertion {
    /// The stack can top up an existing equal stack in `slot` by `room`.
    Merge { slot: usize, room: u32 },
    /// The stack fits whole in the first empty slot.
    Empty { slot: usize },
    /// No slot can take it.
    Full,
}

pub fn clamp_size(size: u8) -> u8 {
    size.clamp(MIN_SIZE, MAX_SIZE)
}

pub fn slot_count(size: u8) -> usize {
    usize::from(clamp_size(size))
}

/// The levels an anvil upgrade costs for a belt of `size` slots
/// (`ToolBelt.getUpgradeXP`), or `None` at nine slots: a full belt has no result.
/// Every size is clamped first, as `getBeltSize` clamps, so upstream's own
/// unreachable `slots < 2` branch (one level) never applies here either.
pub fn upgrade_cost(size: u8) -> Option<i32> {
    let size = clamp_size(size);
    if size >= MAX_SIZE {
        return None;
    }
    Some(UPGRADE_XP_COSTS[usize::from(size - MIN_SIZE)])
}

/// The size after one anvil upgrade (`ToolBeltItem.makeUpgradedStack`), or
/// `None` when the belt is already at nine slots.
pub fn upgraded_size(size: u8) -> Option<u8> {
    let size = clamp_size(size);
    (size < MAX_SIZE).then_some(size + 1)
}

/// Whether `item` is the stack the anvil consumes for an upgrade: exactly the
/// pouch (`ToolBelt.anvilChange` tests `right.getItem() == POUCH`).
pub fn is_upgrade_material(item: &str) -> bool {
    item == POUCH_ITEM
}

/// The belt's tooltip line key (`ToolBeltItem.appendHoverText`):
/// `"text.toolbelt.tooltip"` = `Upgrades: %s (%s slots)`.
pub const TOOLTIP_KEY: &str = "text.toolbelt.tooltip";

/// The tooltip line's two arguments for a belt of `size` slots: the upgrades
/// applied beyond the base two, and the slot count itself. Every read clamps
/// to 2..=9 first, as `getBeltSize` does.
pub fn tooltip_args(size: u8) -> (u8, u8) {
    let size = clamp_size(size);
    (size - MIN_SIZE, size)
}

/// The conditional item model property the dyed belt variant switches on:
/// upstream's `toolbelt:has_custom_color` (the jar's belt model override
/// `{"predicate": {"toolbelt:has_custom_color": 1}, "model": …/dyed_belt}`).
pub const HAS_CUSTOM_COLOR_PROPERTY: &str = "toolbelt:has_custom_color";

/// The vanilla component whose presence makes a belt draw dyed:
/// `DataComponents.DYED_COLOR` in upstream's `HasCustomColor`.
pub const DYED_COLOR_COMPONENT: &str = "minecraft:dyed_color";

/// Red dye's colour (`DyeColor` red, as vanilla's dye table carries it): one
/// red dye on an undyed belt is exactly this RGB.
pub const RED_DYE_COLOR: u32 = 0xB02E26;

/// Whether a stack draws with its dyed look: the custom-colour property
/// exactly when the stack carries a dyed colour, and only for this mod's own
/// property — another mod's property asked of the same stack is never
/// answered here.
#[must_use]
pub fn dyed_look(property: &str, has_dyed_color: bool) -> bool {
    property == HAS_CUSTOM_COLOR_PROPERTY && has_dyed_color
}

/// Vanilla's dye mix (`DyeRecipe`/`apply_dyes`): average the current colour
/// (when dyed) and every dye channel-wise, then scale each channel by the
/// mean of the colours' brightest channels over the average's brightest
/// channel. No colour at all is no colour.
#[must_use]
#[allow(dead_code)] // the recipe is data; this pins its formula for the tests and the e2e expectation.
pub fn mixed_dye_color(current: Option<u32>, dyes: &[u32]) -> Option<u32> {
    let (mut red, mut green, mut blue, mut intensity, mut count) = (0i32, 0i32, 0i32, 0i32, 0i32);
    let mut add = |rgb: u32| {
        let (r, g, b) = (
            (rgb >> 16 & 0xFF) as i32,
            (rgb >> 8 & 0xFF) as i32,
            (rgb & 0xFF) as i32,
        );
        intensity += r.max(g.max(b));
        red += r;
        green += g;
        blue += b;
        count += 1;
    };
    if let Some(rgb) = current {
        add(rgb);
    }
    for dye in dyes {
        add(*dye);
    }
    if count == 0 {
        return None;
    }
    let (red, green, blue) = (red / count, green / count, blue / count);
    let average = intensity as f32 / count as f32;
    let brightest = red.max(green.max(blue)) as f32;
    let scale = |channel: i32| (channel as f32 * average / brightest) as u32;
    Some((scale(red) << 16) | (scale(green) << 8) | scale(blue))
}

/// `ConfigData.isItemStackAllowed` (:249-267), with one recorded deviation:
/// this port's hard belt/bundle/container refusal (the nesting repair) stands
/// above the whitelist, where upstream checks the whitelist first. Otherwise
/// the order is upstream's: whitelist forces in, blacklist forces out, and
/// `allowAllNonStackableItems && max_stack == 1` decides the rest.
pub fn allows(policy: &Policy, stack: &BeltStack) -> bool {
    if stack.count == 0 {
        return true;
    }
    if stack.item == BELT_ITEM || stack.item == BUNDLE_ITEM || stack.container_bearing {
        return false;
    }
    if policy.whitelist.iter().any(|id| id == &stack.item) {
        return true;
    }
    if policy.blacklist.iter().any(|id| id == &stack.item) {
        return false;
    }
    policy.allow_all_non_stackable && stack.max_stack <= 1
}

/// Upstream's `anvilUpgrading` three-way choice (`ConfigData.java:269-273`).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum AnvilUpgrading {
    Off,
    #[default]
    Auto,
    On,
}

/// The server settings (`toolbelt-server.toml`): upstream's synced
/// whitelist/blacklist/`allowAllNonStackableItems` plus `anvilUpgrading`
/// (a common key upstream; read server-side here — identical in integrated
/// play, the recorded deviation).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ServerConfig {
    pub whitelist: Vec<String>,
    pub blacklist: Vec<String>,
    /// `allowAllNonStackableItems` (upstream default `true`).
    pub allow_all_non_stackable: bool,
    pub anvil_upgrading: AnvilUpgrading,
    /// Which creative-tab edit set the content hook applies (see
    /// [`CreativeTabProbe`]): upstream has no such key, and its absence is
    /// upstream's shape.
    pub creative_tab_probe: CreativeTabProbe,
}

impl Default for ServerConfig {
    fn default() -> Self {
        Self {
            whitelist: Vec::new(),
            blacklist: Vec::new(),
            allow_all_non_stackable: true,
            anvil_upgrading: AnvilUpgrading::Auto,
            creative_tab_probe: CreativeTabProbe::Default,
        }
    }
}

impl ServerConfig {
    /// The insert gate these settings describe.
    pub fn policy(&self) -> Policy {
        Policy {
            whitelist: self.whitelist.clone(),
            blacklist: self.blacklist.clone(),
            allow_all_non_stackable: self.allow_all_non_stackable,
        }
    }

    /// Upstream's `enableAnvilUpgrading` (:217-218): on, or auto while the
    /// sewing kit is absent (it is not in this port's registry).
    pub fn anvil_enabled(&self) -> bool {
        self.anvil_upgrading != AnvilUpgrading::Off
    }
}

fn parse_item_list(value: &str) -> Vec<String> {
    let inner = value.trim().trim_start_matches('[').trim_end_matches(']');
    inner
        .split(',')
        .map(|entry| entry.trim().trim_matches('"').to_owned())
        .filter(|entry| !entry.is_empty())
        .collect()
}

/// Parses the server settings file (upstream's key names, `key = value`
/// lines): unknown keys and malformed values keep the defaults, so a bad
/// line never fails the load.
pub fn parse_config(text: &str) -> ServerConfig {
    let mut config = ServerConfig::default();
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };
        let value = value.trim();
        match key.trim() {
            "whitelist" => config.whitelist = parse_item_list(value),
            "blacklist" => config.blacklist = parse_item_list(value),
            "allowAllNonStackableItems" => match value {
                "true" => config.allow_all_non_stackable = true,
                "false" => config.allow_all_non_stackable = false,
                _ => {}
            },
            "anvilUpgrading" => match value.to_ascii_lowercase().as_str() {
                "off" => config.anvil_upgrading = AnvilUpgrading::Off,
                "on" => config.anvil_upgrading = AnvilUpgrading::On,
                "auto" => config.anvil_upgrading = AnvilUpgrading::Auto,
                _ => {}
            },
            "creativeTabProbe" => match value {
                "lane" => config.creative_tab_probe = CreativeTabProbe::Lane,
                _ => config.creative_tab_probe = CreativeTabProbe::Default,
            },
            _ => {}
        }
    }
    config
}

fn format_item_list(items: &[String]) -> String {
    let joined = items
        .iter()
        .map(|item| format!("\"{item}\""))
        .collect::<Vec<_>>()
        .join(", ");
    format!("[{joined}]")
}

/// The file the game writes when `toolbelt-server.toml` is missing: upstream's
/// keys at this port's defaults.
pub fn format_config(config: &ServerConfig) -> String {
    format!(
        "# Tool Belt (Horizon) - server settings.\n\
         # Items to force-allow in the belt. Takes precedence over blacklist.\n\
         whitelist = {}\n\
         # Items to disallow from the belt. (whitelist takes precedence)\n\
         blacklist = {}\n\
         # When false, non-stackable items are no longer allowed by default.\n\
         allowAllNonStackableItems = {}\n\
         # Anvil upgrading: off, auto or on (auto enables it while the sewing kit is absent).\n\
         anvilUpgrading = {}\n\
         # Which creative-tab edit set the toolbelt applies: `default` is the\n\
         # upstream belt+pouch append; `lane` additionally proves the ordered\n\
         # edit kinds (insert before/after, remove) in the creative catalog.\n\
         creativeTabProbe = {}\n",
        format_item_list(&config.whitelist),
        format_item_list(&config.blacklist),
        config.allow_all_non_stackable,
        match config.anvil_upgrading {
            AnvilUpgrading::Off => "off",
            AnvilUpgrading::Auto => "auto",
            AnvilUpgrading::On => "on",
        },
        config.creative_tab_probe.label()
    )
}

/// The swap keybind's registration id within this mod and its default key:
/// upstream's `key.toolbelt.open` ("Swap Tool", default `R`).
pub const SWAP_KEY_ID: &str = "swap";
pub const SWAP_KEY_DEFAULT: &str = "key.keyboard.r";

/// The chat line a swap-key press sends as the player's own chat, so the
/// server runs the swap acting-player-scoped (`run_mod_command`).
pub const SWAP_COMMAND: &str = "/toolbelt swap";

/// Whether a key event is a press of the swap keybind's bound key, by its
/// physical name or the name the keyboard layout produced for it.
pub fn swap_presses(bound: Option<&str>, key: &str, layout_key: Option<&str>, press: bool) -> bool {
    press
        && bound
            .is_some_and(|bound| bound == key || layout_key.is_some_and(|layout| bound == layout))
}

/// What a swap gesture (main hand against belt slot 0) may do.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SwapDecision {
    /// The held stack and slot 0 trade places (either side may be empty).
    Exchange,
    /// The held stack is one the belt refuses, so nothing moves.
    HeldRefused,
    /// Empty hand over an empty slot 0: nothing to trade.
    Nothing,
}

/// The slot-0 swap rule: an allowed held stack exchanges with belt slot 0
/// (into an empty slot, or out of it into an empty hand); a held stack the
/// belt refuses - a plain stackable, a belt, a container - swaps nothing.
pub fn swap_decision(held: Option<&BeltStack>, slot0: Option<&BeltStack>) -> SwapDecision {
    swap_decision_with(&Policy::default(), held, slot0)
}

/// [`swap_decision`] under a configured policy (the server settings).
pub fn swap_decision_with(
    policy: &Policy,
    held: Option<&BeltStack>,
    slot0: Option<&BeltStack>,
) -> SwapDecision {
    let held = held.filter(|stack| stack.count > 0);
    match held {
        Some(held) if !allows(policy, held) => SwapDecision::HeldRefused,
        Some(_) => SwapDecision::Exchange,
        None if slot0.is_some() => SwapDecision::Exchange,
        None => SwapDecision::Nothing,
    }
}

/// The radial wheel's radii in GUI pixels (`GenericRadialMenu`): the ring
/// runs from 30 to 60 around the hub, and the items sit at the mid-radius 45.
pub const RADIAL_RADIUS_IN: f32 = 30.0;
pub const RADIAL_RADIUS_OUT: f32 = 60.0;
pub const RADIAL_ITEM_RADIUS: f32 = 45.0;

/// The chat line a radial sector pick sends as the player's own chat, so the
/// server runs the swap acting-player-scoped (`run_mod_command`), exactly as
/// the slot-0 swap key's line does.
pub fn pick_command(slot: usize) -> String {
    format!("/toolbelt pick {slot}")
}

/// Upstream's sector angle (`GenericRadialMenu.getAngleFor`): slot `index` of
/// `count` is centred on `((index/count)+0.25)*2PI+PI`; fractional indices
/// give the sector edges. `count` must be non-zero.
pub fn radial_angle(index: f64, count: f64) -> f64 {
    ((index / count) + 0.25) * std::f64::consts::TAU + std::f64::consts::PI
}

/// Where slot `index` of `count` is drawn: on the item ring (mid-radius 45)
/// at its sector's centre angle, around the wheel hub `centre`.
pub fn sector_center(index: usize, count: usize, centre: [f32; 2]) -> [f32; 2] {
    let angle = radial_angle(index as f64, count as f64);
    [
        centre[0] + RADIAL_ITEM_RADIUS * angle.cos() as f32,
        centre[1] + RADIAL_ITEM_RADIUS * angle.sin() as f32,
    ]
}

/// The sector under the pointer `mouse` around hub `centre`, by upstream's
/// `processMouse` rule: the pointer's angle (normalised into the wheel's
/// sweep, which starts at `angle(-0.5)`) falls in a sector, and its distance
/// is inside the ring `[RADIAL_RADIUS_IN, RADIAL_RADIUS_OUT)`. The hub and
/// everything outside the ring pick nothing — upstream's click-outside cancel.
pub fn sector_at(mouse: [f32; 2], centre: [f32; 2], count: usize) -> Option<usize> {
    sector_at_with(mouse, centre, count, false)
}

/// [`sector_at`] with upstream's outside-bounds rule
/// (`GenericRadialMenu.java:452`): the pointer must be at or beyond the
/// inner radius, and beyond the outer radius only when
/// `allow_click_outside_bounds` is on. The hub interior never selects.
pub fn sector_at_with(
    mouse: [f32; 2],
    centre: [f32; 2],
    count: usize,
    allow_click_outside_bounds: bool,
) -> Option<usize> {
    if count == 0 {
        return None;
    }
    let dx = mouse[0] - centre[0];
    let dy = mouse[1] - centre[1];
    let distance = (dx * dx + dy * dy).sqrt();
    if distance < RADIAL_RADIUS_IN || (!allow_click_outside_bounds && distance >= RADIAL_RADIUS_OUT)
    {
        return None;
    }
    let count = count as f64;
    let mut angle = f64::from(dy.atan2(dx));
    let start = radial_angle(-0.5, count);
    let end = radial_angle(count - 0.5, count);
    while angle < start {
        angle += std::f64::consts::TAU;
    }
    while angle >= end {
        angle -= std::f64::consts::TAU;
    }
    (0..count as usize).find(|&index| {
        let index = index as f64;
        angle >= radial_angle(index - 0.5, count) && angle < radial_angle(index + 0.5, count)
    })
}

/// What picking a radial sector (main hand against that belt slot) may do:
/// the same rule as the slot-0 swap, for the picked slot — an allowed held
/// stack exchanges; a held stack the belt refuses swaps nothing.
pub fn pick_decision(held: Option<&BeltStack>, stored: Option<&BeltStack>) -> SwapDecision {
    swap_decision(held, stored)
}

/// [`pick_decision`] under a configured policy (the server settings).
pub fn pick_decision_with(
    policy: &Policy,
    held: Option<&BeltStack>,
    stored: Option<&BeltStack>,
) -> SwapDecision {
    swap_decision_with(policy, held, stored)
}

/// One sector the radial wheel draws, in wheel order: a belt slot, or the
/// insert sector (always last when shown).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VisibleSector {
    Slot(usize),
    Insert,
}

/// Upstream's wheel visibility (`RadialMenuScreen.java:229-236,264`): a slot
/// sector shows iff the slot is occupied or `display_empty_slots` is on; the
/// insert sector shows iff empty slots are hidden, not every slot is already
/// visible, and the hand is non-empty. `occupied` holds one flag per belt
/// slot. An empty result draws no sector (upstream's EMPTY hub).
pub fn visible_sectors(
    occupied: &[bool],
    hand_nonempty: bool,
    display_empty_slots: bool,
) -> Vec<VisibleSector> {
    let mut visible: Vec<VisibleSector> = occupied
        .iter()
        .enumerate()
        .filter_map(|(index, &slot_occupied)| {
            (slot_occupied || display_empty_slots).then_some(VisibleSector::Slot(index))
        })
        .collect();
    let all_visible = visible.len() == occupied.len();
    if !display_empty_slots && !all_visible && hand_nonempty {
        visible.push(VisibleSector::Insert);
    }
    visible
}

/// The client display settings (`toolbelt-client.toml`): upstream's client
/// keys this port carries, both defaulting false.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ClientDisplay {
    /// `displayEmptySlots` (`ConfigData.java:189-192`).
    pub display_empty_slots: bool,
    /// `releaseToSwap` (`ConfigData.java:177-180`): letting go of the open
    /// key trades the hovered sector instead of closing/tapping.
    pub release_to_swap: bool,
    /// `allowClickOutsideBounds` (`ConfigData.java:185-188`): a pointer
    /// beyond the outer radius still activates its sector.
    pub allow_click_outside_bounds: bool,
    /// `clipMouseToCircle` (`ConfigData.java:183-186`): upstream also warps
    /// the OS pointer back onto the ring; this pin exposes no pointer-write
    /// surface, so the key carries upstream's selection OR only (the warp
    /// half is `blocked(mod_screen_pointer_warp)` — see the 0.2.13 notes).
    pub clip_mouse_to_circle: bool,
    /// `minecraftHasNoCircles` (`ConfigData.java:193-196`, upstream default
    /// `false`): false draws pie-arc sectors, true draws filled tiles.
    pub minecraft_has_no_circles: bool,
}

/// The client config key that selects the creative-tab edit probe.
pub const CREATIVE_TAB_PROBE_KEY: &str = "creativeTabProbe";

/// Which edit set `edit_creative_mode_tab_contents` applies to the tools tab.
///
/// Upstream only appends its two items (`ToolBelt.java:145-152`). The `Lane`
/// value is the gate's probe: it keeps the belt append and adds one ordered
/// edit of each remaining kind around it (`InsertBefore`, `InsertAfter`,
/// `Remove`), so the in-game readback can prove every kind the lane carries
/// against the default catalog. It is off unless `toolbelt-client.toml` asks
/// for it.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum CreativeTabProbe {
    /// Upstream's shape: append the belt, append the pouch.
    #[default]
    Default,
    /// The append plus one edit of each ordered kind, and the tab's first
    /// default stack removed.
    Lane,
}

impl CreativeTabProbe {
    /// The value written to (and read from) the client config.
    pub fn label(self) -> &'static str {
        match self {
            Self::Default => "default",
            Self::Lane => "lane",
        }
    }
}

/// Parses [`CREATIVE_TAB_PROBE_KEY`] out of the client config text: `lane`
/// turns the probe on, every other value (and a missing key) is upstream's
/// default shape.
pub fn parse_creative_tab_probe(text: &str) -> CreativeTabProbe {
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some((name, value)) = line.split_once('=')
            && name.trim() == CREATIVE_TAB_PROBE_KEY
        {
            return if value.trim() == CreativeTabProbe::Lane.label() {
                CreativeTabProbe::Lane
            } else {
                CreativeTabProbe::Default
            };
        }
    }
    CreativeTabProbe::Default
}

/// The last `n` entries of `codes` as `index:code` pairs, comma joined (the
/// creative readback's tail line: the belt's neighbours with their places).
pub fn tail_of(codes: &[String], n: usize) -> String {
    let start = codes.len().saturating_sub(n);
    codes[start..]
        .iter()
        .enumerate()
        .map(|(offset, code)| format!("{}:{code}", start + offset))
        .collect::<Vec<_>>()
        .join(",")
}

fn client_bool(text: &str, key: &str) -> bool {
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some((name, value)) = line.split_once('=')
            && name.trim() == key
        {
            return value.trim() == "true";
        }
    }
    false
}

/// Parses the client settings file's text; malformed values keep the
/// upstream defaults (both false).
pub fn parse_client_display(text: &str) -> ClientDisplay {
    ClientDisplay {
        display_empty_slots: client_bool(text, "displayEmptySlots"),
        release_to_swap: client_bool(text, "releaseToSwap"),
        allow_click_outside_bounds: client_bool(text, "allowClickOutsideBounds"),
        clip_mouse_to_circle: client_bool(text, "clipMouseToCircle"),
        minecraft_has_no_circles: client_bool(text, "minecraftHasNoCircles"),
    }
}

/// The client settings file the game writes when `toolbelt-client.toml` is
/// missing: upstream's display keys at this port's defaults.
pub fn format_client_display(display: &ClientDisplay) -> String {
    format!(
        "# Tool Belt (Horizon) - client settings.\n\
         # Always display all the slots, even when empty (and allow choosing\n\
         # which empty slot to insert into).\n\
         displayEmptySlots = {}\n\
         # Releasing the menu key (R) will activate the swap on the hovered\n\
         # sector. Requires a click otherwise (default).\n\
         releaseToSwap = {}\n\
         # Allow clicking outside the outer circle to activate the items.\n\
         allowClickOutsideBounds = {}\n\
         # Keep the mouse inside the circle while this menu is open.\n\
         clipMouseToCircle = {}\n\
         # Draw the wheel as filled squares instead of pie-arc sectors.\n\
         minecraftHasNoCircles = {}\n",
        display.display_empty_slots,
        display.release_to_swap,
        display.allow_click_outside_bounds,
        display.clip_mouse_to_circle,
        display.minecraft_has_no_circles
    )
}

/// How far the outer edge of a hovered wedge expands (upstream's
/// `radiusExpand = 4 * hoverState`, `GenericRadialMenu.java:363-365`).
pub const RADIAL_HOVER_EXPAND: f32 = 4.0;

/// The annulus-sector quads for sector `index` of `count` around `centre`
/// (upstream's pie arc, `GenericRadialMenu` extractBackground): from
/// `RADIAL_RADIUS_IN` to `RADIAL_RADIUS_OUT` (plus `RADIAL_HOVER_EXPAND`
/// when `hovered`) between the sector's edge angles, tessellated at most
/// 15 degrees per quad so every corner sits on the true arcs. Each quad's
/// corners run round its perimeter: inner start, outer start, outer end,
/// inner end. Empty for a zero sector count.
pub fn wedge_quads(
    index: usize,
    count: usize,
    centre: [f32; 2],
    hovered: bool,
) -> Vec<[[f32; 2]; 4]> {
    if count == 0 {
        return Vec::new();
    }
    let count_f = count as f64;
    let start = radial_angle(index as f64 - 0.5, count_f);
    let end = radial_angle(index as f64 + 0.5, count_f);
    let span = end - start;
    let segments = ((span / (std::f64::consts::TAU / 24.0)).ceil() as usize).max(1);
    let outer = RADIAL_RADIUS_OUT + if hovered { RADIAL_HOVER_EXPAND } else { 0.0 };
    let point = |angle: f64, radius: f32| {
        [
            centre[0] + radius * angle.cos() as f32,
            centre[1] + radius * angle.sin() as f32,
        ]
    };
    (0..segments)
        .map(|k| {
            let a0 = start + span * k as f64 / segments as f64;
            let a1 = start + span * (k + 1) as f64 / segments as f64;
            [
                point(a0, RADIAL_RADIUS_IN),
                point(a0, outer),
                point(a1, outer),
                point(a1, RADIAL_RADIUS_IN),
            ]
        })
        .collect()
}

/// Upstream's clip warp target (`GenericRadialMenu.java:488-496`): a pointer
/// beyond `radiusOut * 0.975` from `centre` is pulled back to that radius on
/// the same ray; anywhere else it is left alone. The pin exposes no
/// pointer-write surface to apply it with (see [`ClientDisplay`]); the
/// geometry rule is pinned here for when one lands.
pub fn clip_point(mouse: [f32; 2], centre: [f32; 2]) -> [f32; 2] {
    let dx = mouse[0] - centre[0];
    let dy = mouse[1] - centre[1];
    let distance = (dx * dx + dy * dy).sqrt();
    let limit = RADIAL_RADIUS_OUT * 0.975;
    if distance <= limit || distance == 0.0 {
        return mouse;
    }
    let scale = limit / distance;
    [centre[0] + dx * scale, centre[1] + dy * scale]
}

/// What letting go of the open key does (`RadialMenuScreen.java:164-172`):
/// with `releaseToSwap` on, the hovered sector trades (or the wheel closes
/// inert when nothing is hovered); off keeps this port's retained slot-0
/// tap (upstream closes inert — the standing 0.2.4 deviation).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ReleaseAction {
    Pick(usize),
    Insert,
    Close,
    TapSwap,
}

/// The release decision for one `hovered` sector under the setting.
pub fn release_action(release_to_swap: bool, hovered: Option<VisibleSector>) -> ReleaseAction {
    if !release_to_swap {
        return ReleaseAction::TapSwap;
    }
    match hovered {
        Some(VisibleSector::Slot(slot)) => ReleaseAction::Pick(slot),
        Some(VisibleSector::Insert) => ReleaseAction::Insert,
        None => ReleaseAction::Close,
    }
}

/// Upstream's cycle keybinds (`key.toolbelt.cycle.left`/`cycle.right`), with
/// reachable defaults for this port: upstream registers both unbound, so
/// comma/period are the port's deviation (rebindable), left meaning previous.
pub const CYCLE_LEFT_KEY_ID: &str = "cycle_left";
pub const CYCLE_RIGHT_KEY_ID: &str = "cycle_right";
pub const CYCLE_LEFT_KEY_DEFAULT: &str = "key.keyboard.comma";
pub const CYCLE_RIGHT_KEY_DEFAULT: &str = "key.keyboard.period";

/// The chat lines the insert sector and the cycle keys send as the player's
/// own chat, so the server resolves them acting-player-scoped.
pub const INSERT_COMMAND: &str = "/toolbelt insert";
pub const CYCLE_NEXT_COMMAND: &str = "/toolbelt cycle next";
pub const CYCLE_PREV_COMMAND: &str = "/toolbelt cycle prev";

/// Which way a cycle key walks the occupied belt slots.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CycleDirection {
    Next,
    Previous,
}

/// Upstream's insert sector (`SwapItems` with slot -1): the first empty slot
/// takes the held stack and occupied slots are never touched. `occupied`
/// holds one flag per belt slot; `None` means the belt is full (or has no
/// slots), so nothing is inserted. (Upstream also merges into a matching
/// stack first; this port's insert rule only admits non-stackables, so no
/// mergeable slot can ever be present.)
pub fn insert_target(occupied: &[bool]) -> Option<usize> {
    occupied.iter().position(|&slot_occupied| !slot_occupied)
}

/// The next occupied slot a cycle key trades with, walking `occupied` with
/// wraparound and skipping empty slots: from no current slot, next starts at
/// the first occupied slot and previous at the last; from a current slot
/// (even one that has since emptied) it continues from that slot's place.
/// `None` when no slot is occupied.
pub fn cycle_target(
    occupied: &[bool],
    current: Option<usize>,
    direction: CycleDirection,
) -> Option<usize> {
    let occupied_slots: Vec<usize> = occupied
        .iter()
        .enumerate()
        .filter_map(|(index, &slot_occupied)| slot_occupied.then_some(index))
        .collect();
    match direction {
        CycleDirection::Next => match current {
            None => occupied_slots.first().copied(),
            Some(current) => occupied_slots
                .iter()
                .copied()
                .find(|&slot| slot > current)
                .or_else(|| occupied_slots.first().copied()),
        },
        CycleDirection::Previous => match current {
            None => occupied_slots.last().copied(),
            Some(current) => occupied_slots
                .iter()
                .copied()
                .rev()
                .find(|&slot| slot < current)
                .or_else(|| occupied_slots.last().copied()),
        },
    }
}

pub fn find_insertion(slots: &[Option<BeltStack>], size: u8, stack: &BeltStack) -> Insertion {
    let len = slot_count(size).min(slots.len());
    for (index, slot) in slots.iter().take(len).enumerate() {
        if let Some(existing) = slot
            && existing.item == stack.item
            && existing.variant == stack.variant
            && existing.max_stack > 0
            && existing.count < existing.max_stack
        {
            return Insertion::Merge {
                slot: index,
                room: existing.max_stack - existing.count,
            };
        }
    }
    for (index, slot) in slots.iter().take(len).enumerate() {
        if slot.is_none() {
            return Insertion::Empty { slot: index };
        }
    }
    Insertion::Full
}

#[allow(dead_code)] // used by the standalone library tests; the injected module never calls it.
pub fn extract(slots: &mut [Option<BeltStack>], slot: usize, count: u32) -> Option<BeltStack> {
    if count == 0 {
        return None;
    }
    let existing = slots.get_mut(slot)?.as_mut()?;
    let taken = count.min(existing.count);
    if taken == 0 {
        return None;
    }
    let out = BeltStack {
        count: taken,
        ..existing.clone()
    };
    existing.count -= taken;
    if existing.count == 0 {
        slots[slot] = None;
    }
    Some(out)
}

/// The occupied slots with their index — the entries an item component stores
/// (a container keeps a slot's position, not just its stack).
#[allow(dead_code)] // used by the standalone library tests; the injected module never calls it.
pub fn to_entries(slots: &[Option<BeltStack>]) -> Vec<(usize, BeltStack)> {
    slots
        .iter()
        .enumerate()
        .filter_map(|(slot, stack)| stack.clone().map(|stack| (slot, stack)))
        .collect()
}

/// Reads the stored entries back by slot, padding to the belt's slot count;
/// entries past the size are dropped (upstream `setBeltSize` keeps only the
/// first `min(old,new)`).
#[allow(dead_code)] // used by the standalone library tests; the injected module never calls it.
pub fn from_entries(entries: &[(usize, BeltStack)], size: u8) -> Vec<Option<BeltStack>> {
    let mut slots: Vec<Option<BeltStack>> = vec![None; slot_count(size)];
    for (index, entry) in entries {
        let Some(slot) = slots.get_mut(*index) else {
            continue;
        };
        *slot = Some(BeltStack {
            count: entry.count.max(1),
            ..entry.clone()
        });
    }
    slots
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stack(item: &str, count: u32, max_stack: u32) -> BeltStack {
        BeltStack {
            item: item.to_owned(),
            count,
            max_stack,
            variant: 0,
            container_bearing: false,
        }
    }

    fn variant(item: &str, count: u32, max_stack: u32, variant: u64) -> BeltStack {
        BeltStack {
            variant,
            ..stack(item, count, max_stack)
        }
    }

    #[test]
    fn a_belt_has_two_to_nine_slots() {
        assert_eq!(clamp_size(0), MIN_SIZE);
        assert_eq!(clamp_size(2), 2);
        assert_eq!(clamp_size(9), 9);
        assert_eq!(clamp_size(40), MAX_SIZE);
        assert_eq!(slot_count(DEFAULT_SIZE), 2);
        assert_eq!(slot_count(9), 9);
    }

    #[test]
    fn the_default_policy_takes_tools_and_refuses_stackable_items() {
        let policy = Policy::default();
        assert!(allows(&policy, &stack("minecraft:iron_pickaxe", 1, 1)));
        assert!(allows(&policy, &stack("minecraft:diamond_sword", 1, 1)));
        assert!(!allows(&policy, &stack("minecraft:stone", 1, 64)));
        assert!(!allows(&policy, &stack("minecraft:arrow", 1, 64)));
    }

    #[test]
    fn the_whitelist_may_allow_a_stackable_but_not_belts_or_bundles() {
        let permissive = Policy {
            whitelist: vec!["minecraft:stone".to_owned()],
            blacklist: Vec::new(),
            allow_all_non_stackable: true,
        };
        assert!(allows(&permissive, &stack("minecraft:stone", 64, 64)));
        assert!(!allows(&permissive, &stack(BELT_ITEM, 1, 1)));
        assert!(!allows(&permissive, &stack(BUNDLE_ITEM, 1, 1)));
    }

    #[test]
    fn a_container_bearing_stack_never_enters_a_belt() {
        let permissive = Policy {
            whitelist: vec!["minecraft:shulker_box".to_owned()],
            blacklist: Vec::new(),
            allow_all_non_stackable: true,
        };
        for item in [
            "minecraft:shulker_box",
            "minecraft:white_shulker_box",
            "minecraft:bundle",
        ] {
            let mut shulker = stack(item, 1, 1);
            shulker.container_bearing = true;
            assert!(
                !allows(&permissive, &shulker),
                "{item} can hold a belt, so a belt must not hold it"
            );
        }
        let mut sword = stack("minecraft:netherite_sword", 1, 1);
        sword.container_bearing = false;
        assert!(
            allows(&Policy::default(), &sword),
            "a plain tool still fits"
        );
    }

    #[test]
    fn a_blacklisted_tool_is_refused() {
        let policy = Policy {
            whitelist: Vec::new(),
            blacklist: vec!["minecraft:iron_pickaxe".to_owned()],
            allow_all_non_stackable: true,
        };
        assert!(!allows(&policy, &stack("minecraft:iron_pickaxe", 1, 1)));
        assert!(allows(&policy, &stack("minecraft:iron_axe", 1, 1)));
    }

    #[test]
    fn the_whitelist_beats_the_blacklist_and_a_disabled_flag() {
        // Upstream ConfigData.isItemStackAllowed order (:254-266): whitelist
        // first, then blacklist, then allowAllNonStackableItems && max == 1.
        // With the flag off a plain tool is refused, but a whitelisted
        // stackable still enters — the only way stone can ever be allowed.
        let policy = Policy {
            whitelist: vec!["minecraft:stone".to_owned()],
            blacklist: vec!["minecraft:stone".to_owned()],
            allow_all_non_stackable: false,
        };
        assert!(
            allows(&policy, &stack("minecraft:stone", 1, 64)),
            "whitelist beats blacklist and the disabled flag"
        );
        assert!(
            !allows(&policy, &stack("minecraft:iron_axe", 1, 1)),
            "flag off refuses an unlisted non-stackable"
        );
    }

    #[test]
    fn the_server_config_parses_upstreams_keys_and_formats_round_trip() {
        let default = ServerConfig::default();
        assert!(default.whitelist.is_empty() && default.blacklist.is_empty());
        assert!(default.allow_all_non_stackable, "upstream default is true");
        assert_eq!(default.anvil_upgrading, AnvilUpgrading::Auto);
        assert!(
            default.anvil_enabled(),
            "AUTO enables anvil upgrading while the sewing kit is absent"
        );
        assert_eq!(parse_config(&format_config(&default)), default);

        let parsed = parse_config(
            "# comment\n\
             whitelist = [\"minecraft:stone\", \"minecraft:dirt\"]\n\
             blacklist = [\"minecraft:iron_pickaxe\"]\n\
             allowAllNonStackableItems = false\n\
             anvilUpgrading = off\n\
             unknownKey = whatever\n",
        );
        assert_eq!(
            parsed.whitelist,
            vec!["minecraft:stone".to_owned(), "minecraft:dirt".to_owned()]
        );
        assert_eq!(parsed.blacklist, vec!["minecraft:iron_pickaxe".to_owned()]);
        assert!(!parsed.allow_all_non_stackable);
        assert_eq!(parsed.anvil_upgrading, AnvilUpgrading::Off);
        assert!(!parsed.anvil_enabled());
        assert!(
            allows(&parsed.policy(), &stack("minecraft:stone", 1, 64)),
            "the parsed whitelist admits stone through the insert gate"
        );
        assert!(
            !allows(&parsed.policy(), &stack("minecraft:iron_axe", 1, 1)),
            "the parsed flag-off refuses an unlisted tool"
        );
        // A malformed boolean keeps the default instead of failing the load.
        let malformed = parse_config("allowAllNonStackableItems = perhaps\n");
        assert!(malformed.allow_all_non_stackable);
    }

    #[test]
    fn insertion_merges_an_equal_stack_with_room() {
        let mut slots = vec![None; 2];
        slots[0] = Some(stack("minecraft:arrow", 10, 64));
        let insertion = find_insertion(&slots, 2, &stack("minecraft:arrow", 5, 64));
        assert_eq!(insertion, Insertion::Merge { slot: 0, room: 54 });
    }

    #[test]
    fn a_different_component_variant_does_not_merge() {
        let mut slots = vec![None; 2];
        slots[0] = Some(variant("minecraft:diamond_pickaxe", 1, 1, 7));
        let insertion = find_insertion(&slots, 2, &variant("minecraft:diamond_pickaxe", 1, 1, 9));
        assert_eq!(insertion, Insertion::Empty { slot: 1 });
    }

    #[test]
    fn insertion_uses_the_first_empty_slot_then_reports_full() {
        let first = find_insertion(&[None, None], 2, &stack("minecraft:iron_axe", 1, 1));
        assert_eq!(first, Insertion::Empty { slot: 0 });
        let full = vec![
            Some(stack("minecraft:iron_axe", 1, 1)),
            Some(stack("minecraft:iron_pickaxe", 1, 1)),
        ];
        assert_eq!(
            find_insertion(&full, 2, &stack("minecraft:iron_shovel", 1, 1)),
            Insertion::Full
        );
    }

    #[test]
    fn extraction_takes_up_to_the_count_and_keeps_the_rest() {
        let mut slots = vec![None; 2];
        slots[0] = Some(stack("minecraft:arrow", 10, 64));
        let taken = extract(&mut slots, 0, 3).expect("three arrows");
        assert_eq!(taken.count, 3);
        assert_eq!(slots[0].as_ref().expect("seven left").count, 7);
        let all = extract(&mut slots, 0, 64).expect("the rest");
        assert_eq!(all.count, 7);
        assert_eq!(slots[0], None);
        assert_eq!(extract(&mut slots, 0, 1), None);
    }

    #[test]
    fn the_slots_round_trip_through_the_component_shape() {
        let slots = vec![
            Some(stack("minecraft:iron_pickaxe", 1, 1)),
            None,
            Some(variant("minecraft:paper", 3, 64, 42)),
        ];
        let entries = to_entries(&slots);
        assert_eq!(entries.len(), 2);
        assert_eq!(entries[0].0, 0);
        assert_eq!(entries[1].0, 2);
        assert_eq!(entries[0].1.item, "minecraft:iron_pickaxe");
        assert_eq!(entries[0].1.count, 1);
        assert_eq!(from_entries(&entries, 3), slots);
        // A shorter belt drops the slots past its size.
        assert_eq!(from_entries(&entries, 2), {
            let mut trimmed = slots.clone();
            trimmed.truncate(2);
            trimmed
        });
    }

    #[test]
    fn an_upgrade_costs_the_jars_seven_level_steps() {
        assert_eq!(upgrade_cost(2), Some(3), "2 -> 3 slots costs 3 levels");
        assert_eq!(upgrade_cost(3), Some(5));
        assert_eq!(upgrade_cost(4), Some(8));
        assert_eq!(upgrade_cost(5), Some(12));
        assert_eq!(upgrade_cost(6), Some(15));
        assert_eq!(upgrade_cost(7), Some(20));
        assert_eq!(upgrade_cost(8), Some(30));
        assert_eq!(upgrade_cost(9), None, "a nine-slot belt cannot grow");
        assert_eq!(
            upgrade_cost(0),
            Some(3),
            "every read clamps to two slots first, as getBeltSize does"
        );
    }

    #[test]
    fn one_upgrade_adds_one_slot_and_never_past_nine() {
        assert_eq!(upgraded_size(2), Some(3));
        assert_eq!(upgraded_size(8), Some(9));
        assert_eq!(upgraded_size(9), None);
        assert_eq!(upgraded_size(40), None, "clamped to nine, so it is full");
    }

    #[test]
    fn only_the_pouch_upgrades_a_belt() {
        assert!(is_upgrade_material(POUCH_ITEM));
        assert!(!is_upgrade_material("minecraft:leather"));
        assert!(!is_upgrade_material("minecraft:string"));
        assert!(!is_upgrade_material(BELT_ITEM));
    }

    #[test]
    fn a_swap_exchanges_an_allowed_held_stack_with_belt_slot_zero() {
        let held = stack("minecraft:iron_pickaxe", 1, 1);
        let stored = stack("minecraft:iron_axe", 1, 1);
        assert_eq!(
            swap_decision(Some(&held), Some(&stored)),
            SwapDecision::Exchange,
            "an allowed held tool trades with slot 0, in either direction"
        );
        assert_eq!(
            swap_decision(Some(&held), None),
            SwapDecision::Exchange,
            "an allowed held tool goes into an empty slot 0"
        );
        assert_eq!(
            swap_decision(None, Some(&stored)),
            SwapDecision::Exchange,
            "an empty hand takes slot 0's stack out"
        );
    }

    #[test]
    fn a_swap_refuses_a_plain_stack_and_an_empty_pair() {
        let stone = stack("minecraft:stone", 64, 64);
        let stored = stack("minecraft:iron_axe", 1, 1);
        assert_eq!(
            swap_decision(Some(&stone), Some(&stored)),
            SwapDecision::HeldRefused,
            "a plain stackable in hand swaps nothing"
        );
        assert_eq!(
            swap_decision(Some(&stone), None),
            SwapDecision::HeldRefused,
            "a refused held stack never enters slot 0"
        );
        assert_eq!(
            swap_decision(None, None),
            SwapDecision::Nothing,
            "an empty hand over an empty slot 0 has nothing to trade"
        );
    }

    #[test]
    fn only_a_press_of_the_bound_swap_key_fires() {
        assert!(swap_presses(
            Some(SWAP_KEY_DEFAULT),
            "key.keyboard.r",
            None,
            true
        ));
        assert!(swap_presses(
            Some(SWAP_KEY_DEFAULT),
            "key.keyboard.unknown",
            Some("key.keyboard.r"),
            true
        ));
        assert!(!swap_presses(
            Some(SWAP_KEY_DEFAULT),
            "key.keyboard.r",
            None,
            false
        ));
        assert!(!swap_presses(
            Some(SWAP_KEY_DEFAULT),
            "key.keyboard.h",
            None,
            true
        ));
        assert!(!swap_presses(None, "key.keyboard.r", None, true));
        assert_eq!(SWAP_KEY_ID, "swap");
        assert_eq!(SWAP_COMMAND, "/toolbelt swap");
    }

    #[test]
    fn the_tooltip_line_counts_upgrades_beyond_the_base_two() {
        // Upstream's `appendHoverText` line is
        // `text.toolbelt.tooltip` = "Upgrades: %s (%s slots)" with the
        // arguments (size - 2, size): how many pouches the belt took, and
        // how many slots it now has.
        assert_eq!(tooltip_args(2), (0, 2), "a fresh belt took no upgrades");
        assert_eq!(tooltip_args(3), (1, 3));
        assert_eq!(tooltip_args(9), (7, 9), "seven pouches take a belt to nine");
        assert_eq!(tooltip_args(0), (0, 2), "every size read clamps first");
        assert_eq!(
            tooltip_args(40),
            (7, 9),
            "clamped to nine, so seven upgrades"
        );
        assert_eq!(TOOLTIP_KEY, "text.toolbelt.tooltip");
    }

    #[test]
    fn a_dyed_belt_draws_dyed_and_a_plain_belt_does_not() {
        // The jar's belt model switches on its `toolbelt:has_custom_color`
        // predicate, which upstream answers exactly when the stack carries
        // `minecraft:dyed_color` (HasCustomColor: `itemStack.has(DYED_COLOR)`).
        assert!(
            dyed_look(HAS_CUSTOM_COLOR_PROPERTY, true),
            "a belt carrying dyed_color draws the dyed variant"
        );
        assert!(
            !dyed_look(HAS_CUSTOM_COLOR_PROPERTY, false),
            "a plain belt draws the plain variant"
        );
        assert!(
            !dyed_look("example:charged", true),
            "another mod's property is not ours to answer, dyed or not"
        );
        assert_eq!(HAS_CUSTOM_COLOR_PROPERTY, "toolbelt:has_custom_color");
        assert_eq!(DYED_COLOR_COMPONENT, "minecraft:dyed_color");
    }

    #[test]
    fn dye_mixing_is_vanillas_average_scaled_by_intensity() {
        // One red dye on an undyed belt is exactly red dye's colour.
        assert_eq!(mixed_dye_color(None, &[RED_DYE_COLOR]), Some(0xB02E26));
        // Red dye over a red-dyed belt stays red; blue over red mixes to the
        // pin's own checked value (average channels, scaled by mean intensity).
        assert_eq!(
            mixed_dye_color(Some(0xB02E26), &[0x3C44AA]),
            Some(0xAD_53_98)
        );
        assert_eq!(mixed_dye_color(Some(0x123456), &[]), Some(0x123456));
        assert_eq!(mixed_dye_color(None, &[]), None);
    }

    #[test]
    fn a_radial_sector_centre_hits_its_own_slot() {
        // Upstream's wheel (`GenericRadialMenu`): `radiusIn` 30, `radiusOut` 60,
        // items at the mid-radius 45, sector `i` of `n` centred on
        // `((i/n)+0.25)*2PI+PI`. Every centre must name its own slot, for the
        // two-slot belt and the nine-slot belt alike.
        let centre = [200.0, 150.0];
        for count in [1usize, 2, 9] {
            for index in 0..count {
                let at = sector_center(index, count, centre);
                let dx = at[0] - centre[0];
                let dy = at[1] - centre[1];
                let distance = (dx * dx + dy * dy).sqrt();
                assert!(
                    (distance - RADIAL_ITEM_RADIUS).abs() < 0.01,
                    "slot {index} of {count} sits on the item ring: {distance}"
                );
                assert_eq!(
                    sector_at(at, centre, count),
                    Some(index),
                    "the centre of sector {index} of {count} picks that slot"
                );
            }
        }
    }

    #[test]
    fn a_radial_pointer_at_the_centre_or_outside_the_ring_picks_nothing() {
        let centre = [200.0, 150.0];
        assert_eq!(sector_at(centre, centre, 2), None, "the hub is no slot");
        assert_eq!(
            sector_at([centre[0] + 10.0, centre[1]], centre, 2),
            None,
            "inside radiusIn picks nothing"
        );
        assert_eq!(
            sector_at([centre[0] + 100.0, centre[1]], centre, 2),
            None,
            "beyond radiusOut picks nothing (upstream's click-outside cancel)"
        );
        assert_eq!(sector_at(centre, centre, 0), None, "no slots, no sector");
    }

    #[test]
    fn a_radial_pick_exchanges_any_belt_slot_under_the_swap_rule() {
        let held = stack("minecraft:iron_pickaxe", 1, 1);
        let stored = stack("minecraft:iron_axe", 1, 1);
        assert_eq!(
            pick_decision(Some(&held), Some(&stored)),
            SwapDecision::Exchange,
            "picking belt slot 1 trades the held stack with that slot"
        );
        assert_eq!(
            pick_decision(Some(&held), None),
            SwapDecision::Exchange,
            "picking an empty slot puts the held stack there"
        );
        assert_eq!(
            pick_decision(None, Some(&stored)),
            SwapDecision::Exchange,
            "an empty hand takes the picked slot's stack out"
        );
        let stone = stack("minecraft:stone", 64, 64);
        assert_eq!(
            pick_decision(Some(&stone), Some(&stored)),
            SwapDecision::HeldRefused,
            "a plain stackable in hand swaps nothing from any sector"
        );
        assert_eq!(
            pick_decision(None, None),
            SwapDecision::Nothing,
            "an empty hand over an empty sector has nothing to trade"
        );
    }

    #[test]
    fn the_radial_pick_sends_its_own_chat_line() {
        assert_eq!(pick_command(0), "/toolbelt pick 0");
        assert_eq!(pick_command(1), "/toolbelt pick 1");
        assert_eq!(pick_command(8), "/toolbelt pick 8");
        assert_eq!(RADIAL_RADIUS_IN, 30.0);
        assert_eq!(RADIAL_RADIUS_OUT, 60.0);
        assert_eq!(RADIAL_ITEM_RADIUS, 45.0);
    }

    #[test]
    fn insert_targets_the_first_empty_slot() {
        // Upstream's insert (`SwapItems` with slot -1): the first empty slot
        // takes the held stack; occupied slots are never touched.
        assert_eq!(insert_target(&[false, false]), Some(0));
        assert_eq!(insert_target(&[true, false, true]), Some(1));
        assert_eq!(
            insert_target(&[true, true]),
            None,
            "a full belt inserts nowhere"
        );
        assert_eq!(insert_target(&[]), None);
    }

    #[test]
    fn cycling_walks_the_occupied_slots_with_wraparound() {
        // Occupied slots 0 and 2 of a three-slot belt: next/prev skip the
        // empty slot 1 and wrap at both ends; no current slot starts at the
        // first (next) or last (prev) occupied slot.
        let occupied = [true, false, true];
        assert_eq!(cycle_target(&occupied, None, CycleDirection::Next), Some(0));
        assert_eq!(
            cycle_target(&occupied, None, CycleDirection::Previous),
            Some(2)
        );
        assert_eq!(
            cycle_target(&occupied, Some(0), CycleDirection::Next),
            Some(2),
            "next skips the empty slot 1"
        );
        assert_eq!(
            cycle_target(&occupied, Some(2), CycleDirection::Next),
            Some(0),
            "next wraps from the last occupied slot to the first"
        );
        assert_eq!(
            cycle_target(&occupied, Some(0), CycleDirection::Previous),
            Some(2),
            "previous wraps from the first occupied slot to the last"
        );
        assert_eq!(
            cycle_target(&occupied, Some(2), CycleDirection::Previous),
            Some(0)
        );
        assert_eq!(
            cycle_target(&occupied, Some(1), CycleDirection::Next),
            Some(2),
            "a current slot that emptied still cycles from its place"
        );
        assert_eq!(
            cycle_target(&[true], Some(0), CycleDirection::Next),
            Some(0)
        );
        assert_eq!(
            cycle_target(&[false, false], None, CycleDirection::Next),
            None
        );
        assert_eq!(cycle_target(&[], Some(0), CycleDirection::Previous), None);
    }

    #[test]
    fn only_occupied_slots_and_the_insert_sector_show_by_default() {
        // Upstream visibility (RadialMenuScreen.java:229-236,264) at the
        // displayEmptySlots=false default: a slot shows iff occupied; the
        // insert sector shows iff the hand is non-empty and not every slot
        // is already visible. Tools in slots 0 and 2 of nine, tool in hand:
        use VisibleSector::{Insert, Slot};
        let occupied = [true, false, true, false, false, false, false, false, false];
        assert_eq!(
            visible_sectors(&occupied, true, false),
            vec![Slot(0), Slot(2), Insert]
        );
        assert_eq!(
            visible_sectors(&occupied, false, false),
            vec![Slot(0), Slot(2)],
            "an empty hand hides the insert sector"
        );
        assert_eq!(
            visible_sectors(&[true, true], true, false),
            vec![Slot(0), Slot(1)],
            "a full belt hides insert even with a tool in hand"
        );
        assert_eq!(
            visible_sectors(&[false, false], true, false),
            vec![Insert],
            "an empty belt with a tool in hand shows only insert"
        );
        assert_eq!(visible_sectors(&[false, false], false, false), Vec::new());
        assert_eq!(visible_sectors(&[], true, false), Vec::new());
        assert_eq!(
            visible_sectors(&occupied, true, true),
            (0..9).map(Slot).collect::<Vec<_>>(),
            "displayEmptySlots=true shows every slot and never insert"
        );
    }

    #[test]
    fn wedge_quads_span_the_sector_annulus() {
        // Upstream pie arc (GenericRadialMenu.java:354-365): radiusIn..
        // radiusOut(+4 hovered) between the sector's edge angles, centre at
        // the hub. Slot 2 of 3 sectors around (100,100):
        let centre = [100.0, 100.0];
        let quads = wedge_quads(2, 3, centre, false);
        assert!(!quads.is_empty());
        let dist = |p: [f32; 2]| ((p[0] - centre[0]).powi(2) + (p[1] - centre[1]).powi(2)).sqrt();
        for quad in &quads {
            for point in quad {
                let d = dist(*point);
                assert!(
                    (RADIAL_RADIUS_IN - 0.01..=RADIAL_RADIUS_OUT + 0.01).contains(&d),
                    "every corner lies on the annulus, got {d} for {point:?}"
                );
            }
        }
        // First corner sits on the sector's start edge at the inner radius,
        // last corner on the end edge at the inner radius (angles via the
        // same radial_angle the sector maths uses).
        let angle_of = |p: [f32; 2]| f64::from((p[1] - centre[1]).atan2(p[0] - centre[0]));
        let start = radial_angle(2.0 - 0.5, 3.0);
        let mut last_angle = angle_of(quads[quads.len() - 1][3]);
        while last_angle < start {
            last_angle += std::f64::consts::TAU;
        }
        let first_angle = {
            let mut a = angle_of(quads[0][0]);
            while a < start {
                a += std::f64::consts::TAU;
            }
            a
        };
        assert!(
            (first_angle - start).abs() < 1e-4,
            "first corner on the start edge: {first_angle} vs {start}"
        );
        let end = radial_angle(2.0 + 0.5, 3.0);
        assert!(
            (last_angle - end).abs() < 1e-4,
            "last corner on the end edge: {last_angle} vs {end}"
        );
        assert!((dist(quads[0][0]) - RADIAL_RADIUS_IN).abs() < 0.01);
        // Hovered expands the outer radius by upstream's 4px.
        let hovered = wedge_quads(2, 3, centre, true);
        let outer = hovered
            .iter()
            .flatten()
            .map(|p| dist(*p))
            .fold(0.0f32, f32::max);
        assert!(
            (outer - (RADIAL_RADIUS_OUT + 4.0)).abs() < 0.01,
            "hover expands outer radius, got {outer}"
        );
        assert!(
            wedge_quads(0, 0, centre, false).is_empty(),
            "no sectors, no quads"
        );
    }

    #[test]
    fn the_client_config_carries_the_display_keys() {
        let default = parse_client_display("");
        assert!(!default.display_empty_slots && !default.release_to_swap);
        assert!(!default.allow_click_outside_bounds && !default.clip_mouse_to_circle);
        assert!(
            !default.minecraft_has_no_circles,
            "upstream default is pie arcs (false)"
        );
        let parsed = parse_client_display(
            "# comment\ndisplayEmptySlots = true\nreleaseToSwap = true\nallowClickOutsideBounds = true\nclipMouseToCircle = true\n",
        );
        assert!(parsed.display_empty_slots && parsed.release_to_swap);
        assert!(parsed.allow_click_outside_bounds && parsed.clip_mouse_to_circle);
        let malformed = parse_client_display(
            "displayEmptySlots = perhaps\nreleaseToSwap = 1\nallowClickOutsideBounds = yes\n",
        );
        assert!(
            !malformed.display_empty_slots
                && !malformed.release_to_swap
                && !malformed.allow_click_outside_bounds,
            "malformed values keep the upstream defaults (all false)"
        );
        let formatted = format_client_display(&parsed);
        assert!(formatted.contains("displayEmptySlots = true"));
        assert!(formatted.contains("releaseToSwap = true"));
        assert!(formatted.contains("allowClickOutsideBounds = true"));
        assert!(formatted.contains("clipMouseToCircle = true"));
        assert!(formatted.contains("minecraftHasNoCircles = false"));
        assert_eq!(parse_client_display(&formatted), parsed);
    }

    #[test]
    fn the_creative_tab_probe_is_upstreams_shape_unless_the_config_says_lane() {
        assert_eq!(
            parse_creative_tab_probe(""),
            CreativeTabProbe::Default,
            "no key reads as upstream's append-only shape"
        );
        assert_eq!(
            parse_creative_tab_probe("# creativeTabProbe = lane\ndisplayEmptySlots = true\n"),
            CreativeTabProbe::Default,
            "a commented key is not a value"
        );
        assert_eq!(
            parse_creative_tab_probe("creativeTabProbe = lane\n"),
            CreativeTabProbe::Lane
        );
        assert_eq!(
            parse_creative_tab_probe("creativeTabProbe = default\n"),
            CreativeTabProbe::Default
        );
        assert_eq!(
            parse_creative_tab_probe("creativeTabProbe = nonsense\n"),
            CreativeTabProbe::Default,
            "an unknown value keeps the default shape"
        );
        let lane = parse_config("creativeTabProbe = lane\n");
        assert_eq!(lane.creative_tab_probe, CreativeTabProbe::Lane);
        assert!(
            format_config(&lane).contains("creativeTabProbe = lane"),
            "the written config carries the probe key"
        );
        assert_eq!(parse_config(&format_config(&lane)), lane);
    }

    #[test]
    fn the_tail_names_the_last_entries_with_their_indexes() {
        let codes: Vec<String> = ["a", "b", "c", "d"].map(String::from).to_vec();
        assert_eq!(tail_of(&codes, 2), "2:c,3:d");
        assert_eq!(tail_of(&codes, 9), "0:a,1:b,2:c,3:d");
        assert_eq!(tail_of(&codes, 0), "");
        assert_eq!(tail_of(&[], 3), "");
    }

    #[test]
    fn only_outside_bounds_extends_the_ring_never_the_hub() {
        // Upstream processMouse (GenericRadialMenu.java:452): a sector is
        // selected iff d >= radiusIn && (d < radiusOut || outside allowed).
        // Along slot 2's centre ray of a 3-sector wheel:
        let centre = [100.0, 100.0];
        let at_dist = |distance: f32| {
            let c = sector_center(2, 3, centre);
            let scale = distance / RADIAL_ITEM_RADIUS;
            [
                centre[0] + (c[0] - centre[0]) * scale,
                centre[1] + (c[1] - centre[1]) * scale,
            ]
        };
        assert_eq!(sector_at_with(at_dist(45.0), centre, 3, false), Some(2));
        assert_eq!(sector_at_with(at_dist(45.0), centre, 3, true), Some(2));
        assert_eq!(
            sector_at_with(at_dist(80.0), centre, 3, false),
            None,
            "beyond the outer radius cancels by default"
        );
        assert_eq!(
            sector_at_with(at_dist(80.0), centre, 3, true),
            Some(2),
            "outside bounds activates the sector on its angle"
        );
        assert_eq!(
            sector_at_with(at_dist(15.0), centre, 3, true),
            None,
            "inside the hub never selects, at either setting"
        );
        assert_eq!(
            sector_at_with(at_dist(80.0), centre, 3, true),
            sector_at_with(at_dist(80.0), centre, 3, true)
        );
    }

    #[test]
    fn the_clip_warp_target_clamps_beyond_the_outer_radius() {
        // Upstream warp target (GenericRadialMenu.java:488-496): beyond
        // radiusOut * 0.975 the pointer is pulled back to that radius on
        // the same ray; inside it is left alone. (Applying the warp needs
        // a pointer-write surface this pin does not expose; the geometry
        // rule itself is pinned here.)
        let centre = [100.0, 100.0];
        let clamped = clip_point([180.0, 100.0], centre);
        let dx = clamped[0] - centre[0];
        let dy = clamped[1] - centre[1];
        let distance = (dx * dx + dy * dy).sqrt();
        assert!(
            (distance - RADIAL_RADIUS_OUT * 0.975).abs() < 0.01,
            "clamped onto radiusOut * 0.975, got distance {distance}"
        );
        assert_eq!(clamped[1], 100.0, "same ray");
        assert_eq!(
            clip_point([145.0, 100.0], centre),
            [145.0, 100.0],
            "inside untouched"
        );
        assert_eq!(
            clip_point(centre, centre),
            centre,
            "the hub itself is untouched"
        );
    }

    #[test]
    fn letting_go_trades_the_hovered_sector_only_when_release_to_swap_is_on() {
        use VisibleSector::{Insert, Slot};
        // Default (false): letting go keeps this port's retained slot-0 tap
        // whatever is hovered (upstream closes inert; deviation stands).
        assert_eq!(release_action(false, Some(Slot(2))), ReleaseAction::TapSwap);
        assert_eq!(release_action(false, None), ReleaseAction::TapSwap);
        // On: the hovered sector trades; no sector closes inert.
        assert_eq!(release_action(true, Some(Slot(2))), ReleaseAction::Pick(2));
        assert_eq!(release_action(true, Some(Insert)), ReleaseAction::Insert);
        assert_eq!(release_action(true, None), ReleaseAction::Close);
    }

    #[test]
    fn the_cycle_keys_and_commands_keep_upstreams_names() {
        assert_eq!(CYCLE_LEFT_KEY_ID, "cycle_left");
        assert_eq!(CYCLE_RIGHT_KEY_ID, "cycle_right");
        assert_eq!(CYCLE_LEFT_KEY_DEFAULT, "key.keyboard.comma");
        assert_eq!(CYCLE_RIGHT_KEY_DEFAULT, "key.keyboard.period");
        assert_eq!(INSERT_COMMAND, "/toolbelt insert");
        assert_eq!(CYCLE_NEXT_COMMAND, "/toolbelt cycle next");
        assert_eq!(CYCLE_PREV_COMMAND, "/toolbelt cycle prev");
    }

    #[test]
    fn a_full_belt_refuses_a_third_distinct_tool() {
        let mut slots: Vec<Option<BeltStack>> = (0..slot_count(2)).map(|_| None).collect();
        let tools = [
            "minecraft:iron_pickaxe",
            "minecraft:iron_axe",
            "minecraft:iron_shovel",
        ];
        assert_eq!(
            find_insertion(&slots, 2, &stack(tools[0], 1, 1)),
            Insertion::Empty { slot: 0 }
        );
        slots[0] = Some(stack(tools[0], 1, 1));
        assert_eq!(
            find_insertion(&slots, 2, &stack(tools[1], 1, 1)),
            Insertion::Empty { slot: 1 }
        );
        slots[1] = Some(stack(tools[1], 1, 1));
        assert_eq!(
            find_insertion(&slots, 2, &stack(tools[2], 1, 1)),
            Insertion::Full
        );
    }
}
