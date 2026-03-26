# VOID DOCTRINE — Game Design Document
### A 2D Tactical Fleet Combat & Ship Builder | Godot 4.6

---

## TABLE OF CONTENTS

1. [Project Overview](#1-project-overview)
2. [Tech Stack](#2-tech-stack)
3. [Terminal UI System](#3-terminal-ui-system)
4. [Ship Designer](#4-ship-designer)
   - [4.X Hull Diagram Renderer (Vector Ship Generator)](#4x-hull-diagram-renderer)
5. [Component Library (Aurora 4X Faithful)](#5-component-library)
6. [Fleet Builder](#6-fleet-builder)
7. [Combat System (WeGo)](#7-combat-system-wego)
8. [Simulation Engine](#8-simulation-engine)
9. [Scene Structure](#9-scene-structure)
10. [Data Architecture](#10-data-architecture)
11. [File & Save System](#11-file--save-system)
12. [Development Milestones](#12-development-milestones)

---

## 1. PROJECT OVERVIEW

**Genre:** Tactical Skirmish / Fleet Builder  
**Engine:** Godot 4.6 (GDScript)  
**Perspective:** 2D Top-Down  
**Player Count:** Single Player (Sandbox)  
**UI Paradigm:** Sci-fi Computer Terminal Readout (ASCII panels, monospace font, ANSI-style color)  
**Input:** Mouse + Keyboard  

### Design Philosophy
> Spreadsheet-deep simulation dressed in a glowing terminal aesthetic.  
> Every number matters. Every component has mass, volume, power draw, and cost.  
> The ship designer is a puzzle. Combat is its proof.

This game strips Aurora 4X down to its two most compelling loops:

```
BUILD A FLEET → THROW IT INTO BATTLE → LEARN → REBUILD
```

No strategic map. No empire management. Just the cold math of ship design and the brutal test of WeGo combat.

---

## 2. TECH STACK

| Layer | Technology |
|---|---|
| Engine | Godot 4.6 |
| Language | GDScript |
| UI Framework | Custom `TerminalPanel` Control nodes |
| Font | Bitmap monospace (e.g. `CourierPrime`, `IBM Plex Mono`, or Godot's built-in `Hack`) |
| Data Format | JSON (component library, ship designs, fleet saves) |
| Rendering | 2D (CanvasItem, custom draw calls for grid/overlay) |
| Input | InputEventMouse + InputEventKey with a unified `UIInputRouter` |

### Godot Node Philosophy
- All UI is built from `Control` → `TerminalPanel` (custom class)
- No `Label` nodes that look "videogame" — everything renders inside terminal panels
- Combat view is a pure `Node2D` scene with overlaid terminal HUD panels
- Signals drive all inter-system communication (no direct node references across systems)

---

## 3. TERMINAL UI SYSTEM

### Visual Style
```
╔══════════════════════════════════════════╗
║  VOID DOCTRINE  //  FLEET COMMAND v1.0   ║
╠══════════════════════════════════════════╣
║  SECTOR: SANDBOX-01   CYCLE: 0042        ║
║  [SHIP DESIGNER]  [FLEET]  [BATTLE]      ║
╚══════════════════════════════════════════╝
```

- **Background:** Near-black `#0A0E14`
- **Primary text:** Phosphor green `#39FF14` or amber `#FFB000` (player choice)
- **Accent / selected:** Bright cyan `#00FFFF`
- **Warning:** Yellow `#FFFF00`
- **Critical / damage:** Red `#FF2D2D`
- **Inactive / comment:** Dark grey `#4A5568`
- **Box-drawing:** Full Unicode box characters (╔ ╗ ╚ ╝ ║ ═ ╠ ╣ ╦ ╩ ╬)

### `TerminalPanel` Custom Control
A reusable Godot `Control` node that:
- Draws its own bordered box using `draw_string` / `draw_rect` in `_draw()`
- Accepts a `title: String`, `lines: Array[String]`, and optional `scrollable: bool`
- Emits `line_clicked(index: int)` signal for mouse interaction
- Supports cursor/highlight row on hover
- Color-codes lines automatically based on prefix tokens:
  - `[OK]` → green, `[WARN]` → yellow, `[CRIT]` → red, `[//]` → grey comment

### Screen Layout — Ship Designer
```
┌─────────────────┬──────────────────────┬────────────────┐
│  COMPONENT      │   SHIP HULL DIAGRAM  │  STATS READOUT │
│  LIBRARY        │   (2D sprite canvas) │  (live totals) │
│                 │                      │                │
│  [scrollable]   │  slot grid overlay   │  mass / power  │
│                 │                      │  crew / cost   │
├─────────────────┴──────────────────────┴────────────────┤
│  COMPONENT DETAIL PANEL  (selected item full stats)      │
└──────────────────────────────────────────────────────────┘
```

### Screen Layout — Combat
```
┌──────────────────────────────────┬─────────────────────┐
│                                  │  FLEET STATUS       │
│      BATTLE VIEWPORT (2D)        │  ─────────────────  │
│                                  │  Ship list + HP     │
│   ships rendered as 2D sprites   │  shield / armor     │
│   with trajectory trails         │                     │
├──────────────────────────────────┤  ORDERS PANEL       │
│  COMBAT LOG (scrolling)          │  ─────────────────  │
│  > [0042] TCS Ajax fires Rail-3  │  Move / Fire /      │
│  > [0042] Impact: 847 dmg        │  Withdraw / Hold    │
└──────────────────────────────────┴─────────────────────┘
```

### Input Conventions
| Action | Input |
|---|---|
| Select item | Left Click |
| Context menu | Right Click |
| Scroll panels | Mouse Wheel |
| Drag to reorder | Left Drag |
| Keyboard shortcut | Single key (shown in `[K]` brackets) |
| Close panel | `Escape` or `[X]` button |
| Confirm order | `Enter` |

---

## 4. SHIP DESIGNER

### Core Concept
Ships have **no artificial tonnage cap**. Tonnage is a calculated output, not an input constraint.

```
total_tonnage = hull_framework.base_structure_tons
              + sum(component.size_tons for all installed components)
              + sum(armor_layer_tons for all zones)
```

The player starts with a **Hull Framework** — a lightweight structural skeleton that defines zone layout, sprite tier, and structural scaling formulas. They then add components freely. All ship stats (HP, speed, turn rate, crew requirement) emerge from the math of what was built. There are no slots to fill, no caps to hit.

**The real constraints are physics:**
- More mass → slower unless you add more engines (which also add mass — a feedback loop)
- More components → more power draw → need more reactors (more tonnage)
- More components → more crew required → need crew quarters (more tonnage)
- More tonnage → higher build cost (sandbox budget is the actual ceiling)
- Hangar bays store craft up to `hangar_capacity_tons` — fighters must physically fit

The ship's "class" name (Destroyer, Cruiser, etc.) is **auto-labeled** in the terminal UI based on total tonnage bracket. It is cosmetic only — it affects nothing mechanically.

### Hull Frameworks
A framework defines the structural skeleton and zone geometry. It has **no tonnage limit** — it sets physics scaling constants only.

| Framework | Base Structure Tons | Zone Layout | Sprite Tier | HP/ton | Turn Rate Base | Notes |
|---|---|---|---|---|---|---|
| **Light** | 50t | 3 zones (Bow, Stern, Core only) | Fighter/Corvette sprites | 8 | 180°/s | For craft naturally < ~500t; no independent broadside zones |
| **Standard** | 200t | 5 zones (full) | Frigate–Cruiser sprites | 6 | 90°/s | General purpose; suits ~500t–30,000t naturally |
| **Capital** | 2,000t | 5 zones + expanded Core | Battleship–Dreadnought sprites | 5 | 30°/s | Heavier structural base; reduced turn rate scaling |

> **Why three frameworks and not one?**  
> Zone layout is the meaningful structural difference. A fighter physically cannot have independent port/starboard broadside zones — it's too small for that geometry. Framework choice is about *shape and zone count*, not a tonnage permission slip.

### Emergent Class Labels (Cosmetic)
The terminal UI auto-assigns a flavor label based on `total_tonnage` at design time:

| Tonnage Range | Auto-Label |
|---|---|
| < 100t | Fighter |
| 100t – 499t | Corvette |
| 500t – 1,999t | Frigate |
| 2,000t – 7,999t | Destroyer |
| 8,000t – 19,999t | Cruiser |
| 20,000t – 49,999t | Battlecruiser |
| 50,000t – 99,999t | Battleship |
| ≥ 100,000t | Dreadnought |

This label appears in the fleet roster and combat log for readability. It affects nothing mechanically.

### Emergent Stat Scaling
All stats are derived from total tonnage and installed components at design-save time. Never authored directly.

```
# Speed
engine_thrust    = sum(comp.engine_power for comp in engines)
ship_speed_kms   = engine_thrust / total_tonnage
# Natural pressure: doubling tonnage halves speed unless you add more engines

# Hull HP (per zone, proportional to zone component mass)
zone_hp          = zone.structural_fraction * total_tonnage * framework.hp_per_ton
# structural_fraction defaults: Bow 0.15, Port 0.20, Starboard 0.20, Stern 0.20, Core 0.25

# Turn rate
turn_rate_degs   = framework.turn_rate_base / sqrt(total_tonnage / 1000.0)
# A 100,000t dreadnought turns agonizingly slowly

# Crew
total_crew_req   = sum(comp.crew_req for all installed components)
# Must be met by installed crew quarters

# Power
power_surplus    = sum(reactor.power_output) - sum(comp.power_draw)
# Must be >= 0 or non-essential systems are auto-shed

# Cost
total_cost_credits   = framework.base_cost + sum(comp.cost_credits * comp.count)
# cost_credits is the monetary budget gate used in fleet building

total_cost_materials = sum(comp.cost_materials for all components)
# cost_materials is a per-type dict summed across all components:
#   { "thalite": N, "neutronium": N, "electronics": N, "fissiles": N, "composites": N }
# Each component type contributes to specific material categories (see Section 5).
# Material totals are displayed in the stats readout and cached in the design.
# They have no sandbox gameplay effect yet — reserved for the future campaign layer.

total_crew_req = sum(comp.crew_req for all installed components)
# crew_req is the third axis of cost: the manpower to operate the ship.
# Crew must be met by installed crew quarters.
# Like materials, crew tracking is architecturally present now for the future campaign layer.
```

### Engine Efficiency Curve
Each engine adds its own `size_tons` to total tonnage while adding `engine_power` thrust. The net speed gain shrinks as the ship grows heavier, creating a natural sweet spot per engine type:

```
# Adding a 500t engine to a 10,000t ship:
#   speed before = thrust / 10,000
#   speed after  = (thrust + engine_power) / 10,500
#   net delta is smaller than the previous engine you added
# At some point extra engines cost more mass than they gain in speed
```

This feedback loop naturally produces ship size brackets without enforcing them.

### Thermal Signature (Design Stat)
Total ship thermal signature is surfaced as a first-class design stat alongside speed and cost. It is the sum of all installed engine thermal outputs and reactor thermal outputs:

```
total_thermal = sum(comp.thermal_signature for comp in engines)
              + sum(comp.thermal_output    for comp in reactors)
```

The live readout shows detection risk context:
```
THERMAL SIG:   1,847  [HIGH — detectable at ~450 mkm passive]
THERMAL SIG:     312  [LOW  — detectable at  ~75 mkm passive]
```

This makes **low-signature builds** a real design archetype: sacrifice speed (Ion Drive instead of Nuclear Pulse) to become hard to detect passively. High-power builds accept visibility in exchange for firepower and speed.

### Power Priority Routing
When a reactor is destroyed in combat and power drops below demand, systems are shed in a configurable order. The player sets the priority list in the designer — it is stored in the ship design and followed automatically during combat:

```
POWER PRIORITY  (shed from bottom up when under-powered)
  1. Engines          [never shed — loss of propulsion = death]
  2. Shields          [high priority — primary defense]
  3. Weapons          [offensive capability]
  4. CIWS             [point defense]
  5. Active Sensors   [targeting data]
  6. ECM              [electronic warfare]
  7. Non-combat sys   [medical, maintenance, etc. — shed first]
```

A player who moves Active Sensors above Weapons will go blind before going unarmed — a deliberate doctrinal choice. The priority array is drag-reorderable in the designer UI and stored in the ship design JSON.

### Hull Zone System
Every ship is divided into **5 distinct zones**. Components are assigned to a zone during design. Incoming fire strikes a zone determined by the **angle of attack** relative to the target's heading. Each zone maintains its **own independent armor layers**.

```
        ┌──────────────────────────────────────────┐
        │            BOW  (0°–30° / 330°–360°)    │
        │   ┌──────────────────────────────────┐  │
        │   │  PORT      CORE      STARBOARD   │  │
        │   │  (±30°     (all      (±30°       │  │
        │   │  to ±90°)  angles)  to ±90°)    │  │
        │   └──────────────────────────────────┘  │
        │           STERN (150°–210°)              │
        └──────────────────────────────────────────┘
```

| Zone | Arc (from attacker relative to target heading) | Natural Components |
|---|---|---|
| **BOW** | ±30° (direct head-on) | Sensors, fire controls, forward weapons |
| **PORT** | 30°–150° from port side | Port broadside weapons, secondary systems |
| **STARBOARD** | 30°–150° from starboard side | Starboard broadside weapons, secondary systems |
| **STERN** | 150°–210° (direct stern chase) | Engines, fuel tanks |
| **CORE** | Always reachable via deep penetration | Reactors, magazines, crew quarters, hangars |

**Zone affinity** — Components have a default zone (e.g. engines → STERN) but the player can override placement. This is a core design decision: burying your reactor in the CORE means it's harder to hit but takes up precious central space.

**Cross-Sectional Area** — A ship presenting its broadside exposes ~3× the area of a bow-on ship. This directly modifies hit chance and biases which zone gets struck.

```
cross_section_modifier:
  ≤ 30° (BOW / STERN): × 0.60  (narrow profile, harder to hit)
  ≤ 60°:               × 1.10
  ≤ 90° (broadside):   × 1.80  (full broadside, easiest to hit)
  ≤ 120°:              × 1.50
  ≤ 150°:              × 1.10
  > 150° (STERN):      × 0.60  (stern narrow aspect)
```

This creates real tactical incentive to **angle bow-on** toward incoming fire (smaller target, strongest armor facing) at the cost of only being able to bring forward weapons to bear.

### Per-Zone Armor Assignment

#### Stacking and Depth
The player adds armor components to zones in any quantity and combination. There is no limit on how many armor components can be assigned to a zone — the only constraint is tonnage (more layers = heavier ship). This is where the Aurora-faithful depth system lives: every layer you add is one more hit the enemy must burn through before reaching your components.

**Each armor component placed in a zone adds its `layers` count to that zone's armor stack.** Multiple components of the same material merge into a deeper homogeneous stack. Multiple components of different materials stack in the order they were added — the first placed is the outermost facing. The player can freely reorder the stack in the armor panel.

```
# Example zone stack (BOW, outward → inward):
[1] Laser Reflective Coating  ×3 layers   → faces beam weapons first
[2] Neutronium                ×5 layers   → high raw absorption behind it
[3] Thalite                   ×4 layers   → fallback layer if neutronium stripped

Total BOW depth: 12 layers
Total BOW tonnage: (3 × 0.8t) + (5 × 2.5t) + (4 × 1.0t) = 2.4 + 12.5 + 4.0 = 18.9t
```

**Why mixed stacks matter:** The damage engine processes layers outer → inner with material-specific resistance. A beam weapon hits the Laser Reflective Coating first (×2.0 resistance — it barely scratches it), then must chew through Neutronium. A railgun penetrates past the first two layers entirely and hits the Thalite directly at its baseline rating. The composition of the stack is a direct counter-doctrine decision: who are you expecting to fight?

**The armor diagram panel** in the designer shows the full stack per zone, ordered outer → inner, with a visual depth bar and running tonnage total:

```
  ZONE       DEPTH   STACK (outer → inner)                      TONS
  ─────────  ─────   ──────────────────────────────────────────  ─────
  Bow        ████████████  12  [LRC×3][Neutronium×5][Thalite×4]  18.9t
  Starboard  █████████      9  [Thalite×6][ERA×3]                9.0t
  Port       █████████      9  [Thalite×6][ERA×3]                9.0t
  Stern      ████           4  [Thalite×4]                        4.0t
  Core       ───            0  (internal — never directly struck)  0.0t
```

**Adding depth:** Click a zone in the panel → select material → set layer count → click `[ADD LAYER]`. The new layers are appended to the inner end of the stack by default (innermost position) — drag to reorder. Removing a layer component removes it from the stack; any outer layers shift inward.

**Depth protects components:** The more total layers a zone has, the more damage must be absorbed before any component is at risk. A zone with 20 layers of Neutronium (2,000 damage capacity) will never lose a component to a small-caliber weapon. A zone with 0 layers is naked — any hit immediately rolls against the component table.

**Penetration interacts with depth:** A high-penetration weapon (e.g. mass driver with caliber 500mm → penetration 10) skips the outermost 10 layers entirely. Against a 12-layer BOW stack it ignores the LRC and most of the Neutronium and hits directly at layer 11 (Thalite). Against a 4-layer STERN stack it punches straight through and hits components with full unabsorbed damage.

The designer enforces: `total_armor_tonnage = sum(layers × layer_tons per component per zone)` — this feeds directly into `total_tonnage` in the emergent stat calculation.

### Designer Workflow
```
1. Select Hull Framework  (Light / Standard / Capital)
2. Name the ship  (e.g. "TCS Ajax")
3. Add components from library, assigning each to a zone and mount type
4. Assign armor layers per zone in the armor diagram panel
5. Set power priority order (drag to reorder)
6. Live readout updates all stats in real time:
     Total Tonnage → auto-label → speed → turn rate → HP → thermal sig → cost
7. Validation panel shows errors and redundancy warnings
8. Save design to fleet roster
```

### Refit Mode
An existing saved design can be opened in **Refit Mode** instead of being rebuilt from scratch. The UI is identical to the standard designer with one addition: the delta panel.

```
╔══════════════════════════════════════════════════╗
║  REFIT: TCS AJAX  //  STANDARD FRAMEWORK         ║
╠══════════════════════════════════════════════════╣
║  BASE DESIGN tonnage:  11,840t  cost: 284,000 ¢  ║
║  REFIT DELTA:          +800t    +12,400 ¢        ║
║  TOTAL AFTER REFIT:    12,640t  296,400 ¢        ║
╠══════════════════════════════════════════════════╣
║  [+] MCF Engine III  (replaced MCF Engine II)    ║
║  [-] Thalite Armor ×2  (removed from PORT)        ║
╚══════════════════════════════════════════════════╝
```

- Add, remove, or swap any component freely — same interaction as building new
- Refit cost = `sum(new_components.cost_credits) - sum(removed_components.cost_credits * 0.4)`  
  (removed components are partially recouped at 40% credit value)  
  Reclaimed materials = `sum(removed_components.cost_materials)` returned in full (material is recoverable; labour is not)
- All cached stats recalculate live as changes are made
- Saving in refit mode **updates the design in place** — the old version is overwritten
- Any fleet ship using that design shows a `[REFIT AVAILABLE]` flag in the fleet roster

### Component Workshop
The Component Workshop is a sub-screen accessible from the Ship Designer. Instead of picking a weapon or engine from a fixed stat block, the player designs the component instance itself by tuning parameters within the physics constraints of the chosen technology type. The result is saved as a named custom component that appears in their personal library alongside the standard entries.

```
╔════════════════════════════════════════════════════════╗
║  COMPONENT WORKSHOP  //  NEW DESIGN                    ║
╠════════════════════════════════════════════════════════╣
║  TYPE:  [ LASER ]  TECH: [ MCF ENGINE ]  [ SENSOR ]   ║
╠════════════════════════════════════════════════════════╣
║  FOCAL SIZE       ████████░░  50cm                    ║
║  RECHARGE MOD     ████░░░░░░  0.40                    ║
║  RANGE MOD        ██████░░░░  0.60                    ║
╠════════════════════════════════════════════════════════╣
║  → DAMAGE:        60.0 pts    RANGE:   1.92 mkm       ║
║  → POWER DRAW:    50 EP/shot  RECHARGE: 4 cycles      ║
║  → SIZE:          37.5t       COST:    3,000 RP       ║
╠════════════════════════════════════════════════════════╣
║  NAME: [Ajax-Pulse Laser Mk.I          ]              ║
║  [SAVE TO LIBRARY]              [CANCEL]              ║
╚════════════════════════════════════════════════════════╝
```

**Workshop flow:**
1. Select component category (Weapon / Engine / Sensor)
2. Select technology type within that category (e.g. "Laser", "MCF Engine", "Active Sensor")
3. Tune parameters with slider controls — stat preview updates live
4. Name the component
5. Save — custom component appears in the library panel under a **[CUSTOM]** header

Custom components are saved to `user://custom_components.json` and travel with the fleet save file. The base library entries remain unchanged and are always available as quick defaults.

**Editing an existing custom component:** Opens the workshop with current parameters pre-loaded. Any ship design using it shows `[COMPONENT UPDATED]` and recalculates stats. Changing a saved component does not retroactively alter designs that used the old version — those keep their own snapshot.

---

### Fire Control Assignment

Every weapon must be linked to a compatible fire control before the design can be saved. The link is established in the designer by selecting an unlinked weapon (highlighted `[UNLINKED]` in yellow in the validation panel) and clicking `[ASSIGN FC]`, then selecting an installed fire control from the list.

**Assignment rules:**
- Each fire control component entry gets a designer-time `instance_id` (e.g. `"fc_a"`, `"fc_b"`) when placed. Weapon entries store a matching `fire_control_id`.
- One FC can link to any number of weapons of a **compatible type**: Beam FC → beam weapons only. Missile FC → missiles only. Torpedo FC → torpedoes only. Combined Arms FC → all types including torpedoes.
- **CIWS and Laser PD** are never FC-linked — they operate autonomously. Their `fire_control_id` is always `null`.
- **Meson cannons and mass drivers** do not benefit from FC accuracy bonuses but still require a linked FC for `simultaneous_targets` grouping.

**In the ship design JSON:** Weapon entries carry `fire_control_id` (a string matching an FC's `instance_id`) and `facing_offset` (degrees: 0°=BOW/forward, 90°=STARBOARD, 180°=STERN, 270°=PORT — derived automatically from zone, except CORE weapons which must be declared explicitly). Fire control entries carry `instance_id`. **FC entries must always be `count: 1`** — each copy of a fire control is a separate entry with a unique `instance_id`. This is required because weapons identify their FC by `instance_id`; two FCs with the same ID would be ambiguous at runtime.

**At runtime:** When a fire control is destroyed, all linked weapons lose targeting for the remainder of that cycle. In the next planning phase the player may re-assign surviving weapons to a remaining FC — re-assignment takes the full planning phase; weapons fire normally the cycle after.

---

### Live Validation Rules

**Critical (design cannot be saved):**
- `[CRIT]` No engine installed
- `[CRIT]` No bridge / command center installed
- `[CRIT]` Power generation < power draw
- `[CRIT]` Weapons without fire control linkage
- `[CRIT]` Missiles with no magazine or launch tubes
- `[CRIT]` Torpedoes with no torpedo fire control or torpedo magazine
- `[CRIT]` Kinetic weapons with no matching-caliber kinetic magazine
- `[CRIT]` Mine layer installed with no mine storage bay

**Warnings (design can be saved but problem noted):**
- `[WARN]` Fuel range < 30 days
- `[WARN]` Crew capacity below minimum
- `[WARN]` No active sensors
- `[WARN]` No damage control engineering bays
- `[WARN]` Engineering bays installed but no spare parts storage
- `[WARN]` Marine quarters installed but no boarding pod bays
- `[WARN]` Peak weapon power draw exceeds reactor output — consider capacitor banks
- `[WARN]` Spinal weapon installed — ship has no meaningful off-axis firepower; bow must face target to fire
- `[WARN]` Mine storage present — magazine destruction = catastrophic internal detonation
- `[WARN]` CORE weapon has no declared facing — defaulting to 0° (forward)

**Redundancy warnings (surfaced explicitly):**
- `[WARN]` Single fire control — all weapons offline if FC destroyed
- `[WARN]` Single reactor — complete power loss if reactor destroyed
- `[WARN]` All engines in one zone — propulsion lost if STERN destroyed
- `[WARN]` Single magazine — all missiles unavailable if magazine destroyed
- `[WARN]` No CIC installed — bridge destruction = full command collapse
- `[OK]` Dual fire control zones — targeting redundancy confirmed
- `[OK]` Dual reactor zones — power redundancy confirmed
- `[OK]` Split engine zones — propulsion redundancy confirmed
- `[OK]` CIC installed — bridge destruction degraded, not fatal

**Thermal / signature:**
- `[WARN]` Thermal signature EXTREME — detectable at > 1,000 mkm passive
- `[INFO]` Thermal signature LOW — suitable for stealth doctrine

**Crew survival:**
- `[INFO]` No escape pods — crew lost if ship destroyed

**Status:**
- `[OK]` All systems nominal — design ready

---

### 4.X Hull Diagram Renderer (Vector Ship Generator)

The central panel of the Ship Designer displays the ship as a **pre-authored vector silhouette scaled to the ship's computed dimensions** — no art assets. This is exactly how Rule the Waves 3 works: hull shapes are stored as data (polar coordinate point arrays), and the engine scales them at render time using the ship's displacement.

The pipeline is:

```
hull_style selection → load template from hull_shapes.json
                     → compute_dimensions(tonnage)
                     → scale polar points → draw_polygons()
```

#### How RTW3 Stores Hull Shapes (Reference)

An actual RTW3 ship file stores hull points as **polar coordinate pairs** measured from the amidships center:

```ini
[HullPoints]
HullPoint0Angle=0           HullPoint0Distance=10930   ; bow tip (angle 0 = dead ahead)
HullPoint1Angle=9398421     HullPoint1Distance=10636   ; ~1.7° — near bow
HullPoint2Angle=18001574    HullPoint2Distance=8263    ; ~3.2°
HullPoint5Angle=151623513   HullPoint5Distance=2745    ; ~27° — fore body max beam
HullPoint6Angle=868417721   HullPoint6Distance=3937    ; ~156° — jumps to stern section
HullPoint7Angle=923451793   HullPoint7Distance=7171    ; ~166°
HullPoint10Angle=964861715  HullPoint10Distance=10410  ; ~173° — near stern tip
; Port side is the negative-angle mirror of all starboard points
```

RTW angle unit: integer where **2,000,000,000 = full circle** (i.e., degrees × ~5,555,556).  
Control points cluster densely at the rapidly-curving bow and stern; the parallel midship has almost none — only two points bracket a 130° arc of flat hull.

The shape is entirely pre-authored. Displacement drives only the **scale** applied to the normalized template, never the shape itself.

#### Our Data Format (`hull_shapes.json`)

We store the same concept in JSON with normalized distances (relative to half-length at bow, so bow tip = 1.0) and radians (0 = bow, π = stern). Only the **starboard half** is stored; the renderer mirrors it for the port side.

**One primary hull template exists for each auto-label class** (Fighter through Dreadnought), matching the same eight tonnage brackets defined in Section 4. The player picks from the styles available for their chosen framework. Additional variant styles (alternate bow forms, carrier flush-deck, monitor profile) supplement the primaries.

```json
{
  "hull_shapes": [

    {
      "id": "light_fighter",
      "name": "Fighter Hull",
      "framework": "light",
      "class_label": "Fighter",
      "description": "Needle-fine entry, minimal beam, almost no parallel midship — pure speed geometry",
      "l_b_ratio": 12.0,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.017, "dist": 0.992 },
        { "angle": 0.070, "dist": 0.900 },
        { "angle": 0.175, "dist": 0.500 },
        { "angle": 0.524, "dist": 0.180 },
        { "angle": 2.618, "dist": 0.180 },
        { "angle": 3.000, "dist": 0.560 },
        { "angle": 3.072, "dist": 0.860 },
        { "angle": 3.107, "dist": 0.940 },
        { "angle": 3.142, "dist": 0.910 }
      ],
      "superstructures": [
        {
          "id": "ss_cockpit",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.052, "dist": 0.540 },
            { "angle": 0.175, "dist": 0.440 },
            { "angle": 0.524, "dist": 0.160 },
            { "angle": 0.698, "dist": 0.130 },
            { "angle": 0.698, "dist": 0.130 }
          ]
        }
      ]
    },

    {
      "id": "light_corvette",
      "name": "Corvette Hull",
      "framework": "light",
      "class_label": "Corvette",
      "description": "Clipper bow, fine entry, narrow beam — small combatant and fast patrol craft",
      "l_b_ratio": 10.0,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.035, "dist": 0.980 },
        { "angle": 0.105, "dist": 0.820 },
        { "angle": 0.210, "dist": 0.520 },
        { "angle": 0.524, "dist": 0.260 },
        { "angle": 2.618, "dist": 0.260 },
        { "angle": 2.932, "dist": 0.520 },
        { "angle": 3.037, "dist": 0.820 },
        { "angle": 3.107, "dist": 0.960 },
        { "angle": 3.142, "dist": 0.940 }
      ],
      "superstructures": [
        {
          "id": "ss_fore",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.100, "dist": 0.340 },
            { "angle": 0.262, "dist": 0.280 },
            { "angle": 0.524, "dist": 0.200 },
            { "angle": 0.785, "dist": 0.160 },
            { "angle": 0.785, "dist": 0.160 }
          ]
        }
      ]
    },

    {
      "id": "standard_frigate",
      "name": "Frigate Hull",
      "framework": "standard",
      "class_label": "Frigate",
      "description": "Sharp clipper bow, fine midship entry, slim stern — a fast escort hull",
      "l_b_ratio": 9.0,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.030, "dist": 0.975 },
        { "angle": 0.063, "dist": 0.820 },
        { "angle": 0.122, "dist": 0.590 },
        { "angle": 0.209, "dist": 0.420 },
        { "angle": 0.490, "dist": 0.270 },
        { "angle": 2.653, "dist": 0.290 },
        { "angle": 2.827, "dist": 0.560 },
        { "angle": 2.932, "dist": 0.760 },
        { "angle": 3.037, "dist": 0.930 },
        { "angle": 3.107, "dist": 0.955 },
        { "angle": 3.142, "dist": 0.910 }
      ],
      "superstructures": [
        {
          "id": "ss_fore",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.052, "dist": 0.540 },
            { "angle": 0.157, "dist": 0.520 },
            { "angle": 0.524, "dist": 0.400 },
            { "angle": 0.698, "dist": 0.320 },
            { "angle": 0.698, "dist": 0.320 }
          ]
        }
      ]
    },

    {
      "id": "standard_destroyer",
      "name": "Destroyer Hull",
      "framework": "standard",
      "class_label": "Destroyer",
      "description": "Long and lean, sharp clipper bow, fine stern — emphasis on speed over protection",
      "l_b_ratio": 9.5,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.030, "dist": 0.972 },
        { "angle": 0.057, "dist": 0.800 },
        { "angle": 0.109, "dist": 0.590 },
        { "angle": 0.186, "dist": 0.462 },
        { "angle": 0.476, "dist": 0.251 },
        { "angle": 2.728, "dist": 0.360 },
        { "angle": 2.901, "dist": 0.655 },
        { "angle": 2.940, "dist": 0.755 },
        { "angle": 2.999, "dist": 0.927 },
        { "angle": 3.031, "dist": 0.952 },
        { "angle": 3.142, "dist": 0.900 }
      ],
      "superstructures": [
        {
          "id": "ss_main",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.057, "dist": 0.510 },
            { "angle": 0.175, "dist": 0.490 },
            { "angle": 0.559, "dist": 0.390 },
            { "angle": 0.698, "dist": 0.310 },
            { "angle": 0.698, "dist": 0.310 }
          ]
        }
      ]
    },

    {
      "id": "standard_cruiser",
      "name": "Cruiser Hull",
      "framework": "standard",
      "class_label": "Cruiser",
      "description": "Balanced bow entry, broad parallel midship, moderate stern — the workhorse hull",
      "l_b_ratio": 8.5,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.030, "dist": 0.972 },
        { "angle": 0.057, "dist": 0.755 },
        { "angle": 0.109, "dist": 0.589 },
        { "angle": 0.186, "dist": 0.462 },
        { "angle": 0.476, "dist": 0.300 },
        { "angle": 2.618, "dist": 0.340 },
        { "angle": 2.749, "dist": 0.480 },
        { "angle": 2.880, "dist": 0.700 },
        { "angle": 2.967, "dist": 0.880 },
        { "angle": 3.072, "dist": 0.960 },
        { "angle": 3.142, "dist": 0.940 }
      ],
      "superstructures": [
        {
          "id": "ss_fore",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.052, "dist": 0.600 },
            { "angle": 0.157, "dist": 0.575 },
            { "angle": 0.524, "dist": 0.440 },
            { "angle": 0.698, "dist": 0.360 },
            { "angle": 0.698, "dist": 0.360 }
          ]
        },
        {
          "id": "ss_aft",
          "color": "#1E301E",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.785, "dist": 0.340 },
            { "angle": 0.524, "dist": 0.370 },
            { "angle": 2.618, "dist": 0.330 },
            { "angle": 2.793, "dist": 0.300 },
            { "angle": 2.793, "dist": 0.300 }
          ]
        }
      ]
    },

    {
      "id": "standard_battlecruiser",
      "name": "Battlecruiser Hull",
      "framework": "standard",
      "class_label": "Battlecruiser",
      "description": "Long hull with moderate bow flare — cruiser speed, battleship reach, reduced armor volume",
      "l_b_ratio": 8.0,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.025, "dist": 0.985 },
        { "angle": 0.063, "dist": 0.830 },
        { "angle": 0.122, "dist": 0.640 },
        { "angle": 0.227, "dist": 0.470 },
        { "angle": 0.490, "dist": 0.330 },
        { "angle": 2.618, "dist": 0.370 },
        { "angle": 2.793, "dist": 0.550 },
        { "angle": 2.914, "dist": 0.760 },
        { "angle": 2.999, "dist": 0.920 },
        { "angle": 3.072, "dist": 0.970 },
        { "angle": 3.142, "dist": 0.950 }
      ],
      "superstructures": [
        {
          "id": "ss_fore",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.052, "dist": 0.640 },
            { "angle": 0.175, "dist": 0.620 },
            { "angle": 0.559, "dist": 0.490 },
            { "angle": 0.698, "dist": 0.390 },
            { "angle": 0.698, "dist": 0.390 }
          ]
        },
        {
          "id": "ss_aft",
          "color": "#1E301E",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.785, "dist": 0.370 },
            { "angle": 0.524, "dist": 0.400 },
            { "angle": 2.618, "dist": 0.360 },
            { "angle": 2.827, "dist": 0.320 },
            { "angle": 2.827, "dist": 0.320 }
          ]
        }
      ]
    },

    {
      "id": "capital_battleship",
      "name": "Battleship Hull",
      "framework": "capital",
      "class_label": "Battleship",
      "description": "Wide beam, blunt semi-ram bow, heavy stern quarters — maximum armor volume",
      "l_b_ratio": 7.0,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.025, "dist": 0.990 },
        { "angle": 0.070, "dist": 0.920 },
        { "angle": 0.140, "dist": 0.760 },
        { "angle": 0.262, "dist": 0.560 },
        { "angle": 0.524, "dist": 0.380 },
        { "angle": 2.618, "dist": 0.400 },
        { "angle": 2.880, "dist": 0.580 },
        { "angle": 3.002, "dist": 0.800 },
        { "angle": 3.072, "dist": 0.960 },
        { "angle": 3.107, "dist": 0.990 },
        { "angle": 3.142, "dist": 0.980 }
      ],
      "superstructures": [
        {
          "id": "ss_main",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.070, "dist": 0.720 },
            { "angle": 0.209, "dist": 0.700 },
            { "angle": 0.698, "dist": 0.560 },
            { "angle": 0.873, "dist": 0.460 },
            { "angle": 0.873, "dist": 0.460 }
          ]
        },
        {
          "id": "ss_aft",
          "color": "#1E301E",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.873, "dist": 0.440 },
            { "angle": 0.698, "dist": 0.500 },
            { "angle": 2.618, "dist": 0.480 },
            { "angle": 2.967, "dist": 0.400 },
            { "angle": 2.967, "dist": 0.400 }
          ]
        }
      ]
    },

    {
      "id": "capital_dreadnought",
      "name": "Dreadnought Hull",
      "framework": "capital",
      "class_label": "Dreadnought",
      "description": "Massive beam, near-vertical bow face, broadened stern — the ultimate armored hull",
      "l_b_ratio": 6.5,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.020, "dist": 0.995 },
        { "angle": 0.052, "dist": 0.960 },
        { "angle": 0.105, "dist": 0.820 },
        { "angle": 0.209, "dist": 0.640 },
        { "angle": 0.436, "dist": 0.440 },
        { "angle": 2.618, "dist": 0.460 },
        { "angle": 2.880, "dist": 0.640 },
        { "angle": 3.002, "dist": 0.860 },
        { "angle": 3.072, "dist": 0.980 },
        { "angle": 3.107, "dist": 1.000 },
        { "angle": 3.142, "dist": 0.990 }
      ],
      "superstructures": [
        {
          "id": "ss_main",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.052, "dist": 0.780 },
            { "angle": 0.175, "dist": 0.760 },
            { "angle": 0.698, "dist": 0.620 },
            { "angle": 0.873, "dist": 0.510 },
            { "angle": 0.873, "dist": 0.510 }
          ]
        },
        {
          "id": "ss_aft",
          "color": "#1E301E",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.873, "dist": 0.490 },
            { "angle": 0.698, "dist": 0.560 },
            { "angle": 2.618, "dist": 0.540 },
            { "angle": 2.967, "dist": 0.450 },
            { "angle": 2.967, "dist": 0.450 }
          ]
        }
      ]
    },

    {
      "id": "capital_carrier",
      "name": "Carrier Hull",
      "framework": "capital",
      "class_label": null,
      "description": "VARIANT — Long and narrow for a capital ship, flush-deck silhouette, minimal superstructure footprint",
      "l_b_ratio": 9.0,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.035, "dist": 0.985 },
        { "angle": 0.087, "dist": 0.860 },
        { "angle": 0.175, "dist": 0.630 },
        { "angle": 0.349, "dist": 0.430 },
        { "angle": 0.698, "dist": 0.360 },
        { "angle": 2.443, "dist": 0.360 },
        { "angle": 2.793, "dist": 0.420 },
        { "angle": 2.967, "dist": 0.650 },
        { "angle": 3.072, "dist": 0.900 },
        { "angle": 3.142, "dist": 0.970 }
      ],
      "superstructures": [
        {
          "id": "ss_island",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.262, "dist": 0.480 },
            { "angle": 0.175, "dist": 0.450 },
            { "angle": 0.524, "dist": 0.360 },
            { "angle": 0.698, "dist": 0.350 },
            { "angle": 0.698, "dist": 0.350 }
          ]
        }
      ]
    },

    {
      "id": "capital_monitor",
      "name": "Monitor Hull",
      "framework": "capital",
      "class_label": null,
      "description": "VARIANT — Very wide and short, near-circular midship, shallow bow entry — maximum broadside, minimal speed",
      "l_b_ratio": 5.5,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.035, "dist": 0.998 },
        { "angle": 0.105, "dist": 0.980 },
        { "angle": 0.262, "dist": 0.920 },
        { "angle": 0.524, "dist": 0.680 },
        { "angle": 0.785, "dist": 0.500 },
        { "angle": 2.356, "dist": 0.500 },
        { "angle": 2.618, "dist": 0.680 },
        { "angle": 2.880, "dist": 0.900 },
        { "angle": 3.037, "dist": 0.990 },
        { "angle": 3.107, "dist": 1.000 },
        { "angle": 3.142, "dist": 0.995 }
      ],
      "superstructures": [
        {
          "id": "ss_turret_deck",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.105, "dist": 0.740 },
            { "angle": 0.349, "dist": 0.700 },
            { "angle": 0.698, "dist": 0.460 },
            { "angle": 0.873, "dist": 0.400 },
            { "angle": 0.873, "dist": 0.400 }
          ]
        }
      ]
    },

    {
      "id": "light_torpedo",
      "name": "Torpedo Boat Hull",
      "framework": "light",
      "class_label": null,
      "description": "VARIANT — Extremely fine entry, maximum length-to-beam ratio, minimal topside — torpedo doctrine",
      "l_b_ratio": 13.0,
      "hull_points": [
        { "angle": 0.000, "dist": 1.000 },
        { "angle": 0.012, "dist": 0.995 },
        { "angle": 0.052, "dist": 0.950 },
        { "angle": 0.140, "dist": 0.620 },
        { "angle": 0.436, "dist": 0.160 },
        { "angle": 2.705, "dist": 0.160 },
        { "angle": 3.002, "dist": 0.500 },
        { "angle": 3.072, "dist": 0.820 },
        { "angle": 3.107, "dist": 0.930 },
        { "angle": 3.142, "dist": 0.900 }
      ],
      "superstructures": [
        {
          "id": "ss_bridge",
          "color": "#223322",
          "outline": "#39FF14",
          "points": [
            { "angle": 0.052, "dist": 0.580 },
            { "angle": 0.175, "dist": 0.500 },
            { "angle": 0.436, "dist": 0.140 },
            { "angle": 0.611, "dist": 0.110 },
            { "angle": 0.611, "dist": 0.110 }
          ]
        }
      ]
    }

  ]
}
```

**Hull styles — primary (one per class label) and variants:**

| Framework | Style ID | Class Label | Type | Character |
|---|---|---|---|---|
| **Light** | `light_fighter` | Fighter | Primary | Needle bow, near-zero beam, pure speed |
| **Light** | `light_corvette` | Corvette | Primary | Clipper bow, fine entry, narrow beam |
| **Light** | `light_torpedo` | — | Variant | Extreme length/beam ratio, torpedo doctrine |
| **Standard** | `standard_frigate` | Frigate | Primary | Sharp bow, slim midship, fast escort lines |
| **Standard** | `standard_destroyer` | Destroyer | Primary | Long, lean, clipper bow, emphasis on speed |
| **Standard** | `standard_cruiser` | Cruiser | Primary | Broad midship, balanced entry, workhorse hull |
| **Standard** | `standard_battlecruiser` | Battlecruiser | Primary | Moderate bow flare, cruiser speed, battleship reach |
| **Capital** | `capital_battleship` | Battleship | Primary | Blunt bow, heavy quarters, maximum armor volume |
| **Capital** | `capital_dreadnought` | Dreadnought | Primary | Near-vertical bow face, massive beam, full-belt hull |
| **Capital** | `capital_carrier` | — | Variant | Long and narrow, flush-deck, minimal topside |
| **Capital** | `capital_monitor` | — | Variant | Near-circular midship, shallow bow, maximum broadside |

**Primary styles** default-select automatically when an auto-label changes (e.g. ship crosses the 8,000t Cruiser threshold — hull style switches to `standard_cruiser` if the player has not manually overridden it). **Variant styles** are always opt-in and never auto-selected.

Hull style is a **cosmetic choice only**. It affects no simulation stats. Two ships with identical components but different hull styles are mechanically identical.

#### Step 1 — Compute Physical Dimensions (unchanged)

`compute_dimensions()` provides the scale parameters. The `l_b_ratio` in the template overrides the fallback ratio so each style has correct hull proportions:

```gdscript
static func compute_dimensions(tonnage: float, l_b_ratio: float = 8.5) -> Dictionary:
    var length_m: float = 4.5 * pow(tonnage, 1.0 / 3.0)
    var beam_m:   float = length_m / l_b_ratio
    return { "length": length_m, "beam": beam_m, "half_length": length_m / 2.0 }
```

#### Step 2 — Convert Polar Template to Screen Polygon

Points are stored in the template as `(angle_rad, dist_normalized)` in the starboard half (0 = bow → π = stern). The renderer converts them to Cartesian screen coordinates by:
- Scaling `dist_normalized` by `half_length` (so bow tip always sits at the physical bow)
- Using beam derived from the template's `l_b_ratio` to clamp the transverse axis
- Mirroring each starboard point to produce the port side

```gdscript
# ShipRenderer.gd
static func polar_to_screen(angle_rad: float, dist_norm: float,
                             half_len: float, beam: float, px_per_m: float) -> Vector2:
    # In top-down view: bow = +X, starboard = -Y (Godot Y-down)
    # angle=0 → pure bow; angle=π/2 → pure beam; angle=π → pure stern
    var r: float = dist_norm * half_len * px_per_m
    return Vector2(r * cos(angle_rad), r * sin(angle_rad))

static func build_hull_poly(template: Dictionary, dims: Dictionary,
                             px_per_m: float) -> PackedVector2Array:
    var pts: PackedVector2Array = PackedVector2Array()
    var hl: float = dims.half_length

    # Starboard half (angle 0 → π, sin positive → -Y in screen space)
    for pt: Dictionary in template.hull_points:
        pts.append(polar_to_screen(pt.angle, pt.dist, hl, dims.beam, px_per_m))

    # Port half: mirror by negating the Y component, reversed order to close the polygon
    var starboard_count: int = pts.size()
    for i in range(starboard_count - 2, 0, -1):
        var p: Vector2 = pts[i]
        pts.append(Vector2(p.x, -p.y))

    return pts

static func build_superstructure_poly(ss_pts: Array,
                                       dims: Dictionary, px_per_m: float) -> PackedVector2Array:
    var pts: PackedVector2Array = PackedVector2Array()
    var hl: float = dims.half_length
    for pt: Dictionary in ss_pts:
        pts.append(polar_to_screen(pt.angle, pt.dist, hl, dims.beam, px_per_m))
    # Mirror port side (same as hull)
    var n: int = pts.size()
    for i in range(n - 2, 0, -1):
        var p: Vector2 = pts[i]
        pts.append(Vector2(p.x, -p.y))
    return pts
```

#### Step 3 — Turret Positions from Component Data

Turret circles are placed along the hull centerline at positions derived from the weapon component's `zone` and `facing_offset`. Bow weapons cluster toward +X; stern weapons toward −X:

```gdscript
static func get_turret_positions(design: Dictionary, dims: Dictionary,
                                  px_per_m: float) -> Array[Vector2]:
    var positions: Array[Vector2] = []
    var weapons: Array = design.components.filter(
        func(c): return c.get("mount_type") != null and c.get("mount_type") != "")
    var hl_px: float = dims.half_length * px_per_m

    for w: Dictionary in weapons:
        var zone: String = w.get("zone", "core")
        var x_pos: float = 0.0
        match zone:
            "bow":       x_pos =  hl_px * 0.55
            "stern":     x_pos = -hl_px * 0.55
            "port":      x_pos =  0.0
            "starboard": x_pos =  0.0
            _:           x_pos =  0.0
        # Spread multiple weapons in the same zone along the X axis
        positions.append(Vector2(x_pos, 0.0))   # spread handled by caller
    return positions
```

#### Step 4 — The Renderer Node

`ShipRenderer` is a `Node2D` in `HullDiagramView`. It loads a shape template from `HullShapeLibrary` (singleton) and calls `queue_redraw()` on any design change.

```gdscript
# ShipRenderer.gd
extends Node2D

const PX_PER_M: float = 2.0      # pixel scale for the designer preview panel
var ship_design: Dictionary = {}
var _zone_tints: Dictionary = {}  # populated during combat; empty = full health colors

func load_ship(design: Dictionary) -> void:
    ship_design = design
    queue_redraw()

func apply_damage_tint(zone_hp_fractions: Dictionary) -> void:
    _zone_tints = zone_hp_fractions
    queue_redraw()

func _draw() -> void:
    if ship_design.is_empty():
        return

    var style_id: String  = ship_design.get("hull_style", "standard_cruiser")
    var tonnage:  float   = ship_design.get("cached_stats", {}).get("total_tonnage", 1000.0)
    var thermal:  float   = ship_design.get("cached_stats", {}).get("total_thermal", 0.0)

    var template: Dictionary = HullShapeLibrary.get_shape(style_id)
    var dims:     Dictionary = compute_dimensions(tonnage, template.get("l_b_ratio", 8.5))
    var hull:     PackedVector2Array = build_hull_poly(template, dims, PX_PER_M)

    # Hull fill — lerp toward damage red per zone tint
    var core_frac:  float = _zone_tints.get("core",  1.0)
    var hull_color: Color = Color("#1A2A1A").lerp(Color("#4A0A0A"), 1.0 - core_frac)
    draw_colored_polygon(hull, hull_color)
    draw_polyline(hull + PackedVector2Array([hull[0]]), Color("#39FF14"), 1.5)

    # Superstructure polygons (each is its own authored shape layer)
    for ss: Dictionary in template.get("superstructures", []):
        var ss_pts: PackedVector2Array = build_superstructure_poly(ss.points, dims, PX_PER_M)
        if ss_pts.size() < 3:
            continue
        var ss_color: Color = Color(ss.get("color", "#223322"))
        draw_colored_polygon(ss_pts, ss_color)
        draw_polyline(ss_pts + PackedVector2Array([ss_pts[0]]),
                      Color(ss.get("outline", "#39FF14")), 1.0)

    # Turret circles
    var turret_r: float = dims.beam * PX_PER_M * 0.10
    for pos: Vector2 in get_turret_positions(ship_design, dims, PX_PER_M):
        draw_circle(pos, turret_r, Color("#00FFFF"))
        draw_arc(pos, turret_r, 0, TAU, 12, Color("#39FF14"), 1.0)

    # Thermal halo at stern
    if thermal > 0.0:
        var halo_r:    float   = dims.beam * PX_PER_M * clampf(thermal / 3000.0, 0.1, 1.2)
        var stern_pos: Vector2 = Vector2(-dims.half_length * PX_PER_M * 0.95, 0.0)
        draw_arc(stern_pos, halo_r, deg_to_rad(120), deg_to_rad(240), 16,
                 Color(1.0, 0.4, 0.0, 0.35), halo_r * 0.5)

    # Spinal weapon centerline
    var has_spinal: bool = ship_design.components.any(
        func(c): return c.get("mount_type") == "spinal")
    if has_spinal:
        draw_line(Vector2(dims.half_length * PX_PER_M, 0.0), Vector2(0.0, 0.0),
                  Color("#00FFFF"), 1.5)
```

#### Hull Style Selection in the Designer

Hull style is chosen in **Step 1** of the designer workflow, immediately after framework selection. Primary styles are grouped at the top; variant styles appear below a separator. When the ship's auto-label changes as tonnage grows, the hull style **auto-updates to the matching primary** — unless the player has manually selected a variant (null `class_label`), in which case it is never touched.

```
HULL FRAMEWORK:  [LIGHT]  [STANDARD ✓]  [CAPITAL]
HULL STYLE:      [Destroyer Hull ✓]  [Frigate Hull]  [Cruiser Hull]  [Battlecruiser Hull]
                 ── VARIANTS ──       [Carrier Hull]  [Monitor Hull]
                 ┌─────────────┐
                 │  (preview)  │   Long and lean, sharp clipper bow,
                 │   ~~~~~~~   │   fine stern — emphasis on speed.
                 └─────────────┘
```

#### `HullShapeLibrary` Singleton

```gdscript
# autoload/HullShapeLibrary.gd
extends Node

var _shapes: Dictionary = {}   # id → shape Dictionary

# Maps auto-label → primary hull style id
const PRIMARY_STYLE: Dictionary = {
    "Fighter":      "light_fighter",
    "Corvette":     "light_corvette",
    "Frigate":      "standard_frigate",
    "Destroyer":    "standard_destroyer",
    "Cruiser":      "standard_cruiser",
    "Battlecruiser":"standard_battlecruiser",
    "Battleship":   "capital_battleship",
    "Dreadnought":  "capital_dreadnought",
}

func _ready() -> void:
    var data: Dictionary = JSON.parse_string(
        FileAccess.get_file_as_string("res://data/hull_shapes.json"))
    for shape: Dictionary in data.hull_shapes:
        _shapes[shape.id] = shape

func get_shape(id: String) -> Dictionary:
    return _shapes.get(id, _shapes.get("standard_cruiser", {}))

func get_shapes_for_framework(framework: String) -> Array:
    return _shapes.values().filter(func(s): return s.get("framework") == framework)

func get_primary_style_for_label(auto_label: String) -> String:
    return PRIMARY_STYLE.get(auto_label, "standard_cruiser")

# Called when tonnage crosses a class label boundary.
# Returns the new default style id only if the player has NOT manually overridden their style.
func suggest_style_on_label_change(new_label: String, current_style: String) -> String:
    var current_template: Dictionary = get_shape(current_style)
    if current_template.get("class_label") == null:
        return current_style   # player is on a variant — never auto-change
    return get_primary_style_for_label(new_label)
```

#### Zone Damage Tinting Detail (Combat)

During combat each zone's HP fraction independently drives its polygon fill color. The hull template's starboard points are split into bow / midship / stern sub-polygons at render time based on which angular range each point falls in:

```
Bow zone polygon:   hull points where angle_rad < π/3   (0° – 60°)
Midship zone:       hull points where π/3 ≤ angle ≤ 2π/3 (60° – 120°)
Stern zone polygon: hull points where angle_rad > 2π/3  (120° – 180°)
```

Each sub-polygon is filled independently using `_zone_tints.get("bow" / "stern" etc.)` so bow damage tints orange/red while the rest of the ship stays green.

#### Integration Points

| GDD System | Renderer Hook |
|---|---|
| **Ship Designer live preview** | `renderer.load_ship(design)` on every component add/remove or hull style change |
| **Hull style picker** | `HullShapeLibrary.get_shapes_for_framework(fw)` populates the style selector |
| **Fleet roster thumbnails** | Same renderer, `PX_PER_M = 0.4` for thumbnail scale |
| **Zone damage in combat** | `apply_damage_tint(zone_hp_fractions)` lerps fill colors per angular zone |
| **Thermal halo** | `draw_arc` at stern, radius from `total_thermal` stat |
| **Spinal weapon** | Bright centerline from bow tip to midships when spinal mount present |

---

## 5. COMPONENT LIBRARY

### Universal Size Scaling
All non-armor components support a **size multiplier** applied at design time. This is not a separate component variant — it is a scalar the player sets when adding a component, from `0.1×` to `5×` in discrete steps (0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 5.0).

```
scaled_size_tons     = base_size_tons     * size_multiplier
scaled_cost_credits  = base_cost_credits  * size_multiplier
scaled_cost_materials = { k: v * size_multiplier for k, v in base_cost_materials.items() }
scaled_crew_req      = ceil(base_crew_req * size_multiplier)
scaled_htk           = ceil(base_htk      * size_multiplier)

# Output stats scale with multiplier:
# Engine:   engine_power       *= size_multiplier
# Reactor:  power_output       *= size_multiplier
# Weapon:   damage             *= size_multiplier
#           power_draw         *= size_multiplier
# Sensor:   detection_range    *= sqrt(size_multiplier)  # diminishing return
# CIWS:     rof                *= size_multiplier
```

This lets a player fit a 0.25× laser on a 300t corvette, or mount a 3× railgun on a battleship. The trade-off is always the same: bigger version = more tonnage + more cost + more crew, but proportionally more output. Some stats use square-root scaling (sensors) to prevent linear stacking exploits.

All components have these **universal base stats**:
```
size_tons        : float    # hull space consumed (before size multiplier)
crew_req         : int      # crew required to operate (before size multiplier)
cost_credits     : int      # monetary build cost — the sandbox budget gate
cost_materials   : dict     # { "thalite": int, "neutronium": int, "electronics": int, "fissiles": int, "composites": int }
                            # most entries will be 0; only relevant types are non-zero per component
                            # stub for future campaign use — no sandbox gameplay effect yet
htk              : int      # hit points of component itself
research_level   : int      # tech tier (1–10, always unlocked in sandbox)
default_zone     : String   # suggested zone (player can override)
```

---

### 5.1 ENGINES
Aurora-faithful engine types. All engines provide **thrust** and consume **fuel**. Engine instances are designed in the Component Workshop — the player sets size and power modifier, and all output stats derive from those two choices.

**Engine Technology Types (base constants per type):**

| Technology | Base thrust/ton | Base fuel/ton/hr | Base thermal/ton | Base cost/ton | Notes |
|---|---|---|---|---|---|
| Conventional | 10 | 2.0 | 80 | 20 | Cheap, high thermal |
| Nuclear Thermal | 25 | 1.5 | 50 | 60 | Balanced |
| Nuclear Pulse | 50 | 3.0 | 120 | 120 | Fast, very high thermal |
| Ion Drive | 15 | 0.3 | 10 | 80 | Low thermal, efficient |
| Magneto-Plasma (MPD) | 30 | 0.8 | 20 | 140 | High efficiency |
| Internal Confinement Fusion (ICF) | 60 | 1.2 | 40 | 200 | Fast, moderate thermal |
| Magnetic Confinement Fusion (MCF) | 45 | 0.5 | 25 | 180 | High efficiency |
| Inertial Confinement Fusion | 80 | 0.4 | 15 | 320 | Top tier, low thermal |
| Photonic Drive | 200 | 0.1 | 5 | 800 | Near-lightspeed, extreme |

#### Custom Engine Design (Component Workshop)
Two parameters are set by the player:

| Parameter | Range | Description |
|---|---|---|
| `size_tons` | 1t – no limit | Physical size of the engine installed |
| `power_modifier` | 0.1 – 1.0 | Engineering efficiency tradeoff |

**Derived output stats:**
```
# All values for a chosen technology type:
engine_power      = tech.base_thrust_per_ton  * size_tons * power_modifier
# More power_mod = more thrust per ton of engine

fuel_consumption  = tech.base_fuel_per_ton    * size_tons * power_modifier ^ 2.5
# Fuel scales superlinearly — doubling power_mod more than doubles fuel burn
# This means low power_mod engines are dramatically more fuel-efficient per unit thrust

thermal_signature = tech.base_thermal_per_ton * size_tons * power_modifier
# Thermal scales with power — a low-mod engine runs cool (less output = less waste heat)

cost_credits      = tech.base_cost_per_ton    * size_tons * power_modifier
cost_materials    = {
    "thalite":     size_tons * 0.5,
    "fissiles":    size_tons * 0.5 * power_modifier,   # more power = more fissile material
    "neutronium":  0, "electronics": 0, "composites": 0
}
# Precision engineering at low mod is cheaper to build but needs more tons
```

**The tradeoff in plain language:**
- **High power_modifier (0.8–1.0):** Maximum thrust per ton of engine. Larger fuel bill. More heat. Best for ships that need speed and have the reactor/fuel to support it.
- **Low power_modifier (0.1–0.3):** Less thrust per ton, but fuel consumption collapses (mod^2.5 effect). A 0.2-mod engine burns roughly 1% the fuel of a 1.0-mod engine for the same size. Build a fleet of low-mod long-endurance ships that can outlast higher-powered enemies.
- **Sweet spot:** A player who wants both speed and range will find themselves stacking multiple low-mod engines to match the thrust of one high-mod engine — but the total fuel burn is still far lower.

**Fuel efficiency ratio example (MCF tech, same size_tons):**
| power_mod | thrust | fuel/hr | thrust per fuel unit |
|---|---|---|---|
| 1.0 | 45 | 0.50 | 90 |
| 0.5 | 22.5 | 0.088 | 254 |
| 0.1 | 4.5 | 0.0016 | 2,850 |

---

### 5.2 REACTORS (POWER PLANTS)
Ships need power. Reactors generate it.

| Stat | Description |
|---|---|
| `power_output` | EP (Energy Points) generated per turn |
| `thermal_output` | Heat signature added |
| `explosion_chance` | % chance to explode if destroyed |
| `explosion_radius` | Damage to nearby components if it explodes |

**Reactor Types:**
- Pressurized Water Reactor (PWR)
- Pebble Bed Reactor
- Gas-Cooled Fast Reactor
- Stellarator Fusion Reactor
- Tokamak Fusion Reactor
- Helion Fusion Reactor
- Gravitational Confinement Reactor

---

### 5.3 ARMOR
Layered armor. Each armor component adds one or more layers to a specific zone. Layers are consumed from outer to inner as damage arrives.

| Stat | Description |
|---|---|
| `armor_rating` | Damage absorbed by one full layer of this material |
| `layers` | Number of layers this component adds to the assigned zone |
| `layer_tons` | Tonnage per layer (total tonnage = layers × layer_tons) |
| `resistance_type` | See material table — some materials resist specific damage types |

**Armor Materials:**

| Material | armor_rating | layer_tons | resistance_type | Notes |
|---|---|---|---|---|
| Conventional Steel | 20 | 0.5t | — | Cheap baseline |
| Thalite | 50 | 1.0t | — | Standard military armor |
| Neutronium | 100 | 2.5t | — | Very heavy, very tough |
| Composite Laminate | 70 | 1.5t | kinetic ×1.3 | Extra vs kinetic/railgun |
| Laser Reflective Coating | 40 | 0.8t | beam ×2.0 | Strong vs all beam weapons; weak vs kinetic |
| Explosive Reactive Armor | 80 | 2.0t | kinetic ×1.5 | Detonates on kinetic impact — single use per layer |
| Radiation Dampening | 60 | 1.8t | meson ×3.0, particle ×2.0 | Required to survive repeated meson/particle hits |

**`resistance_type` in the damage cascade:** When a weapon's `damage_type` matches a layer's `resistance_type`, the effective `armor_rating` is multiplied by that factor before absorbing damage. This means Laser Reflective Coating absorbs 80 damage from a beam weapon hit (40 × 2.0) but only 40 from a railgun slug.

**Explosive Reactive Armor:** On first kinetic impact in a cycle, the ERA layer detonates — it absorbs the hit and is permanently consumed, but deals `explosion_damage = 20` back to the zone's own components (backblast). Subsequent hits in the same cycle on a stripped zone find no ERA.

---

### 5.4 SHIELDS
Regenerating energy barrier. Depletes before armor is reached. Shields are **facing-weighted** — the zone being struck draws proportionally more shield coverage than the ship's aft or flanks.

| Stat | Description |
|---|---|
| `shield_points` | Total shield HP (shared pool across the whole ship) |
| `regen_rate` | Shield points recovered per combat cycle |
| `power_draw` | EP consumed while active |
| `recharge_delay` | Cycles after last hit before regen begins |

**Facing-weighted shield absorption:**
Shields are a single pool but incoming damage draws from it at a rate scaled by the cross-section of the struck zone. A bow-on hit draws only 60% of its raw damage from the shield pool; a broadside hit draws 180%. This reflects the shield emitter array covering a larger projected area on the broadside face.

```gdscript
# Shield absorption step (before armor):
shield_draw = incoming_damage * cross_section_mod
# cross_section_mod is the same value used in hit chance (0.60 bow/stern, 1.80 broadside)

shield_absorbed   = min(shield_draw, ship.shield_hp)
ship.shield_hp   -= shield_absorbed
damage_to_armor   = incoming_damage - shield_absorbed
# Shield strip case (shield_draw > ship.shield_hp before this hit):
#   The shield absorbs shield_hp_before from its pool, covering that many points of shield_draw.
#   The damage that passed through = incoming_damage - (shield_hp_before / cross_section_mod)
#   i.e. only the geometrically-weighted portion is absorbed per HP of shield pool spent.
#   Correct formula: damage_to_armor = incoming_damage - (ship.shield_hp_before / cross_section_mod)
```

**Effect:** A ship with shields angled bow-on gets MORE shield cycles before strip — the shields are physically doing less work per hit. A broadside hit strips shields fast. Tactically, charging bow-on is best for shield preservation as well as armor (same reason, different mechanic).

**Shield Types:**

| Type | shield_points | regen_rate | power_draw | recharge_delay | Notes |
|---|---|---|---|---|---|
| Ablative | 200 | 5 | 5 EP | 3 cycles | Light, cheap |
| Dispersal | 500 | 10 | 12 EP | 3 cycles | Standard |
| Flux | 1,000 | 18 | 22 EP | 4 cycles | Heavy cruiser tier |
| Barrier | 2,000 | 30 | 40 EP | 4 cycles | Capital ship tier |
| Fortress | 4,000 | 45 | 70 EP | 5 cycles | Maximum shield HP |
| Pulse | 800 | 80 | 30 EP | 1 cycle | Low HP, very fast regen — effective against sustained fire, bad against alpha strikes |

---

### 5.5 BEAM WEAPONS

All beam weapons fire instantly (no travel time). Hit chance based on fire control + target signature + range + **mount type**.

#### Weapon Mount Types
Every weapon component has a `mount_type` chosen at placement. This is the primary tonnage/flexibility tradeoff in ship design:

| Mount Type | Tonnage Multiplier | Cost Multiplier | Fire Arc | Notes |
|---|---|---|---|---|
| **Fixed** | ×1.0 | ×1.0 | ±15° | Must point ship to fire; lightest option |
| **Barbette** | ×1.4 | ×1.3 | ±60° | Limited traverse; common for heavy weapons |
| **Turret** | ×2.0 | ×1.8 | 360° | Full rotation; most expensive and heavy |
| **Box Launcher** | ×1.2 | ×1.1 | ±90° | Missile tubes only; no beam weapons |

**Fire arc in hit calculation:** A weapon can only fire if `abs(attack_angle_relative_to_weapon_facing) ≤ mount_fire_arc`. Fixed weapons on the BOW zone fire only while the ship is roughly bow-on to the target. Turrets fire regardless of heading.

This makes heading decisions in combat a direct function of ship design:
- A fixed-weapon ship must commit its bow to the enemy to fire at all
- A turret ship can fire while retreating, circling, or kiting
- A mixed design (fixed bow battery + turret secondary) has layered choices

```
# During weapon resolution:
weapon_can_fire = abs(attack_angle_to_target - weapon.facing_offset) <= mount.fire_arc_deg
if not weapon_can_fire:
    log("[weapon] out of arc — not firing this cycle")
```

#### Zone Placement → Weapon Facing
The player has **full placement freedom** — any weapon can go in any zone. The zone a weapon is placed in determines its default `facing_offset`. A Turret (360° arc) is unaffected by this; a Fixed or Barbette weapon faces the direction natural to its hull zone.

| Zone | Default facing_offset | Natural weapon role |
|---|---|---|
| BOW | 0° (forward) | Primary bow battery, spinal weapons |
| PORT | 270° (left broadside) | Port broadside sluggers |
| STARBOARD | 90° (right broadside) | Starboard broadside sluggers |
| STERN | 180° (aft) | Aft chase guns, rear defense |
| CORE | Player-chosen at placement (0°/90°/180°/270°) | No natural face — must be declared |

**The freedom and its consequences:**

You can place a Fixed laser in the PORT zone — it fires to port. You can also place it in the BOW zone — it fires forward. Combinatorially:

- **Guns in CORE:** Deeply protected — only reachable after stripping through zone armor and components. Trade-off: no natural facing (must declare), and CORE is usually packed with reactors/magazines/crew quarters. An unusual but legally valid choice.
- **Guns in STERN:** Fixed aft-chasers. A fleeing ship that can still fire back. Combines well with high-speed builds.
- **Mixed-zone battery:** Port weapons + Starboard weapons + Bow weapons with Turret mounts = a ship that can engage any angle. Expensive in tonnage and cost.
- **All-fixed bow battery:** Maximum firepower per ton on a fixed axis. Must keep bow aimed at target. Cheapest gun-per-ton ratio.

**CORE weapon facing declaration** is set in the designer when placing the component. It is stored as `facing_offset` in the design JSON and cannot be changed in combat. A player who forgets to set it gets a `[WARN]` at validation: `[WARN]` CORE weapon has no declared facing — defaulting to 0° (forward).

#### Custom Weapon Design (Component Workshop)
All beam and kinetic weapons are designed in the Component Workshop. Players tune parameters and read off the derived stat block before saving the design.

**Laser parameters:**

| Parameter | Range | Effect |
|---|---|---|
| `focal_size_cm` | 10 – 100 | Larger focal = more damage, much larger component |
| `recharge_mod` | 0.1 – 1.0 | Lower = faster ROF but shorter range and more power per second |
| `range_mod` | 0.1 – 1.0 | Lower = shorter range, smaller, less power |
| `barrel_count` | 1 – 4 | Number of focusing arrays on one mount; combined damage, shared destruction |

```
# Laser derived stats:
damage          = focal_size_cm * 2.0 * range_mod * barrel_count   # one combined hit
power_draw      = focal_size_cm * 0.4 / recharge_mod * barrel_count
range_mkm       = recharge_mod  * range_mod * 8.0                   # range unchanged by barrel_count
recharge_cycles = max(1, round(recharge_mod * 10))
size_tons       = focal_size_cm * 0.5 * range_mod / recharge_mod * barrel_count * 0.85
# 0.85 multiplier: shared mount frame gives a 15% tonnage efficiency per extra barrel
cost_credits    = size_tons * 80
cost_materials  = {
    "thalite":    size_tons * 0.3,
    "electronics": size_tons * 0.7,
    "neutronium": 0, "fissiles": 0, "composites": 0
}
```

**Particle Beam parameters:**

| Parameter | Range | Effect |
|---|---|---|
| `aperture_cm` | 10 – 80 | Damage and penetration scale with aperture |
| `recharge_mod` | 0.1 – 1.0 | Faster ROF = shorter range, more power |
| `barrel_count` | 1 – 4 | Number of emitter arrays; combined hit, shared mount |

```
damage              = aperture_cm * 3.0 * barrel_count
armor_penetration   = aperture_cm / 20.0      # penetration does NOT multiply with barrel_count
                                               # more barrels = wider beam, not deeper punch
range_mkm           = recharge_mod * 4.0
power_draw          = aperture_cm * 0.6 / recharge_mod * barrel_count
recharge_cycles     = max(1, round(recharge_mod * 12))
size_tons           = aperture_cm * 0.7 / recharge_mod * barrel_count * 0.85
cost_credits        = size_tons * 100
cost_materials      = {
    "thalite":    size_tons * 0.2,
    "electronics": size_tons * 0.8,
    "neutronium": 0, "fissiles": 0, "composites": 0
}
```

**Gauss / Railgun / Mass Driver parameters:**

| Parameter | Range | Effect |
|---|---|---|
| `caliber_mm` | 20 – 500 | Caliber sets damage and required magazine caliber |
| `barrel_length_mod` | 0.1 – 1.0 | Longer barrel = more range, heavier weapon |
| `rof_mod` | 0.1 – 1.0 (Gauss only) | Higher ROF = smaller per-shot damage, less range |
| `barrel_count` | 1 – 4 | Number of barrels; all fire simultaneously as one combined hit |

```
# Gauss:
damage_per_round    = caliber_mm * 1.5 * barrel_count   # combined impact
rof                 = round(rof_mod * 6)                 # rounds per cycle (unchanged)
range_mkm           = barrel_length_mod * 3.0
ammo_per_cycle      = rof * barrel_count                 # magazine drains faster
size_tons           = caliber_mm * 0.04 * barrel_length_mod / rof_mod * barrel_count * 0.85
cost_credits        = size_tons * 60
cost_materials      = { "thalite": size_tons * 0.8, "electronics": size_tons * 0.2,
                        "neutronium": 0, "fissiles": 0, "composites": 0 }

# Railgun (no rof_mod — always 1 round/cycle per barrel):
damage_per_round    = caliber_mm * 4.0 * barrel_count
kinetic_penetration = caliber_mm / 100.0                 # penetration unchanged (same caliber)
ammo_per_cycle      = barrel_count                       # one round per barrel
range_mkm           = barrel_length_mod * 8.0
size_tons           = caliber_mm * 0.08 * barrel_length_mod * barrel_count * 0.85
cost_credits        = size_tons * 70
cost_materials      = { "thalite": size_tons * 0.5, "neutronium": size_tons * 0.3,
                        "electronics": size_tons * 0.2, "fissiles": 0, "composites": 0 }

# Mass Driver (no rof_mod, no guidance — geometry hit model applies):
damage_per_round    = caliber_mm * 6.0 * barrel_count
penetration         = caliber_mm / 50.0                  # penetration unchanged
ammo_per_cycle      = barrel_count
range_mkm           = barrel_length_mod * 1.5
size_tons           = caliber_mm * 0.06 * barrel_length_mod * barrel_count * 0.85
cost_credits        = size_tons * 50
cost_materials      = { "thalite": size_tons * 0.4, "neutronium": size_tons * 0.6,
                        "electronics": 0, "fissiles": 0, "composites": 0 }
```

> **Magazine consumption note:** A twin-barrel railgun fires 2 rounds per cycle, consuming twice the kinetic magazine stock per cycle. A `barrel_count: 3` Gauss at `rof_mod: 0.5` fires 3 × 3 = 9 rounds per cycle. Account for this when sizing magazines — the validation panel checks that the magazine caliber matches but does not warn about ammo endurance. That’s the designer’s problem.

**Missile / Torpedo parameters** (set per missile design, not per launcher):

| Parameter | Range | Effect |
|---|---|---|
| `size_cm` | 9 / 12 / 15 / 24 | Physical diameter — must match launch tube; sets base mass |
| `warhead_strength` | 0.1 – 1.0 | Higher = more damage, heavier, shorter range |
| `engine_mod` | 0.1 – 1.0 | Higher = faster missile, heavier, shorter range |
| `agility_mod` | 0.1 – 1.0 | Higher = harder for CIWS to intercept, heavier |
| `ecm_mod` | 0.0 – 1.0 | Higher = resists fire control lock, heavier |

```
damage          = warhead_strength * size_cm * 15.0
speed           = engine_mod * 10.0
agility         = agility_mod * 1.0
ecm_rating      = ecm_mod * 5.0
range_mkm       = (1.0 - warhead_strength) * (1.0 - engine_mod) * 20.0 + 2.0
# Heavier warhead + bigger engine both eat into fuel budget = shorter legs
cost_credits    = size_cm * (warhead_strength + engine_mod + agility_mod + ecm_mod) * 40
cost_materials  = {
    "thalite":    size_cm * 0.3,
    "composites": size_cm * 0.4 * (warhead_strength + agility_mod),   # warhead casing + agility fins
    "electronics": size_cm * 0.3 * ecm_mod,
    "neutronium": 0, "fissiles": 0
}
```

#### Lasers
| Stat | Description |
|---|---|
| `damage` | Base damage per shot |
| `range_mkm` | Effective range in millions of km |
| `power_draw` | EP per shot |
| `recharge_time` | Cycles to recharge |
| `focal_size` | 10cm to 50cm (determines size/damage ratio) |

#### Particle Beams
- Lower range than lasers, higher damage, armor-piercing
- `armor_penetration: float` (bypasses X layers)

#### Plasma Carronades
- Short range only, massive damage burst
- `min_range_mkm` and `max_range_mkm` (no use at long range)
- `splash_radius` (can hit nearby ships)

#### Meson Cannons
- Ignores armor AND shields entirely — damages internal components directly
- Very low damage per hit but bypasses all defenses
- `internal_targeting: true`

#### Microwave Beams
- Minimal structural damage
- `crew_kill_multiplier` — extremely effective vs crew
- `electronics_disrupt` — chance to knock out sensors/fire controls

#### Gauss Cannons
- Kinetic projectile (near-instant travel at combat ranges)
- High damage, countered by armor (no energy draw, no heat)
- `rof` (rate of fire, multiple rounds per cycle)
- `caliber_mm` — matches kinetic magazine caliber; no magazine = no fire

#### Railguns
- Slower ROF than Gauss but larger caliber, longer range
- `kinetic_penetration` — reduced armor effectiveness
- `caliber_mm` — matches kinetic magazine caliber; no magazine = no fire

#### Mass Drivers
Fires unguided inert slugs at extreme velocity. No guidance system — hit chance uses a flat geometry model based purely on range and target cross-section. Fire control accuracy bonuses do **not** apply.

| Stat | Description |
|---|---|
| `damage` | Very high kinetic impact damage |
| `range_mkm` | Short effective range |
| `slug_velocity` | Near-lightspeed — no appreciable travel time below 0.1 mkm |
| `caliber_mm` | Matches kinetic magazine caliber |
| `guidance` | Always `false` — fire control accuracy bonus does NOT apply |
| `penetration` | Armor penetration depth (bypasses moderate armor layers) |

**Hit chance model (unique to mass drivers):**
```
# No fire control tracking bonus. Pure geometric probability.
base_hit = target_cross_section_m2 / (PI * range_mkm^2 * spread_factor)
# At close range (<0.05 mkm): near-guaranteed hit — slug crosses in microseconds
# At long range:  hit probability collapses toward zero
# Countered by armor (physical impact — no energy component); shields have no effect
```

Fills the **brawler doctrine** niche: devastating in a knife-fight, useless beyond close range. Requires a kinetic magazine of matching caliber (same as Gauss/railguns).

#### Spinal Weapons
A single weapon that runs the full length of the ship along its centerline. The mount type `"spinal"` is a superset of `"fixed"` — it commits the entire bow to the enemy and cannot be turreted. Fire arc is locked to ±5°.

Uniquely, a spinal weapon uses `size_fraction` (percentage of total ship tonnage) rather than a flat component tonnage, because its physical barrel/conduit scales with the hull length.

| Stat | Description |
|---|---|
| `size_fraction` | Fraction of total ship tonnage consumed (0.20 – 0.40) |
| `damage` | Enormous base damage — scales with hull size |
| `range_mkm` | Effective range |
| `fire_arc_deg` | Always 5 — cannot be overridden |
| `charge_cycles` | Full-cycle charge time before the weapon can fire |
| `power_draw` | EP per shot (very high) |
| `spinal_type` | See table below |

**Spinal Types:**
| Type | Damage Profile | Notes |
|---|---|---|
| Accelerator Rail | Kinetic, massive penetration | Requires dedicated spinal kinetic magazine; ignores shields |
| Plasma Lance | Thermal, moderate shield bypass | Splash damage to adjacent zone on impact |
| Superheavy Laser | Energy, normal shield/armor | Extreme range; single focal impact |
| Graviton Projector | Exotic, bypasses armor and shields | Damages structural HP directly; extreme charge time |

**Behavior notes:**
- A ship with a spinal weapon fires at most once every `charge_cycles` turns regardless of capacitor state.
- The weapon occupies the BOW zone exclusively. BOW must be the largest zone on a spinal ship.
- Design doctrine: a spinal ship commits to closing range with its bow aimed dead-on. It lives or dies by BOW armor quality and the damage of its one massive opening shot.
- Validation: `[WARN]` Spinal weapon installed — ship has no meaningful off-axis firepower. Consider a mixed doctrine.

---

### 5.6 MISSILES & LAUNCH SYSTEMS

#### Launch Tubes
| Stat | Description |
|---|---|
| `tube_size_cm` | Diameter (matches missile size) |
| `reload_time` | Cycles to reload one tube |
| `salvo_size` | Tubes in this component |

Launch tube sizes: 9cm, 12cm, 15cm, 24cm (matching magazine missile sizes)

#### Magazines
| Stat | Description |
|---|---|
| `capacity_cm9` | Number of 9cm missiles stored |
| `capacity_cm12` | etc. |
| `explosion_chance` | If magazine is hit |
| `explosion_damage` | Internal damage if detonated |

Magazines must be linked to launch tubes. Missiles loaded from magazine on demand.

#### Missile Warhead Types
Each missile is defined as a data record with:

| Stat | Description |
|---|---|
| `size_cm` | 9 / 12 / 15 / 24 |
| `warhead_type` | See below |
| `damage` | Base damage |
| `speed` | Missile speed modifier |
| `agility` | Evasion vs CIWS |
| `range_mkm` | Maximum flight range |
| `ecm_rating` | Electronic countermeasures built into missile |
| `fuel` | Burn time |

**Warhead Types:**
- Standard HE (High Explosive)
- Armor Piercing
- Nuclear (very high damage, splash)
- Laser Warhead (Internal laser burst on impact — ignores armor)
- EMP (disables electronics)
- MIRVs (splits into submunitions)
- Fragmentation (anti-missile / anti-fighter)

#### Torpedo Launchers
Torpedoes are capital-ship-killing weapons — distinct from standard missiles in every dimension. They are slower, far more physically durable (CIWS-resistant), much higher damage per hit, and use their own dedicated tube type and magazine. They cannot share tubes or storage with standard missiles.

| Stat | Description |
|---|---|
| `tube_type` | Always `"torpedo"` — incompatible with standard missile tubes |
| `reload_time` | Long (typically 3–6 cycles per tube) |
| `salvo_size` | Usually 1–2 per component |

**Torpedo Magazine:**
| Stat | Description |
|---|---|
| `capacity` | Number of torpedoes stored |
| `explosion_chance` | % if magazine is structurally destroyed |
| `explosion_damage` | Catastrophic — each torpedo is a large warhead |

**Torpedo stats record:**
| Stat | Description |
|---|---|
| `damage` | Very high — designed to mission-kill capital ships |
| `speed` | Slow (roughly half a standard missile) |
| `pod_armor` | High HP — CIWS intercept chance is halved vs torpedoes |
| `agility` | Very low — easy to dodge if target has speed advantage |
| `range_mkm` | Long — compensates for slow approach speed |
| `warhead_type` | HE, Nuclear, or EMP variants |
| `guidance` | `true` — requires torpedo fire control |

**The tradeoff:** Torpedoes are nearly unstoppable by point defense but trivially dodged by a fast-moving ship. A torpedo engagement forces the target to choose: maneuver away (breaking firing arc, burning fuel, disrupting its own shot) or hold course and absorb a massive hit. Counter-doctrine: high speed + maneuvering thrusters.

Weapons must be **linked** to a fire control. One fire control can link to multiple weapons but has range/accuracy limits.

| Stat | Description |
|---|---|
| `max_range_mkm` | Max targeting range |
| `tracking_speed` | Max target speed it can track |
| `accuracy_modifier` | Added to hit chance |
| `fire_control_type` | Beam / Missile / Combined |
| `simultaneous_targets` | How many targets can be engaged at once |

**Fire Control Types:**
- Point Fire Control (beam only, single target, high accuracy)
- Area Fire Control (lower accuracy, multiple targets)
- Missile Fire Control (dedicated missile guidance)
- Torpedo Fire Control (dedicated torpedo guidance — separate from missile FC; torpedoes will not fire without it)
- Combined Arms Fire Control (all weapon types including torpedoes, lower accuracy across the board)

> **Note — no FC accuracy bonus for spinal weapons or mass drivers:** Spinal weapons use an integrated targeting scope hardcoded to the weapon; fire controls may be linked for `simultaneous_targets` grouping but grant zero accuracy modifier. Mass drivers use the raw geometry hit model — fire controls similarly have no accuracy effect.

---

### 5.8 SENSORS

#### Custom Sensor Design (Component Workshop)
Sensors have a coupled range/resolution tradeoff. A sensor that sweeps wide detects large objects at extreme range but misses small ships. A high-resolution sensor sees fighters and corvettes but only within a short bubble. The player sets three parameters:

| Parameter | Range | Effect |
|---|---|---|
| `aperture_mod` | 0.1 – 1.0 | Physical aperture size — scales range and EM signature emitted |
| `resolution_mod` | 0.1 – 1.0 | Higher = detects smaller targets, but shorter effective range |
| `sensitivity_mod` | 0.1 – 1.0 | Passive sensitivity — affects passive EM and thermal sensors only |

```
# Active sensor derived stats:
detection_range_mkm  = aperture_mod * 50.0 / sqrt(resolution_mod)
# Range shrinks as resolution increases — physics of focusing vs. sweeping

resolution_tons      = resolution_mod * 100.0
# Minimum detectable target size in tons
# resolution_mod 1.0 detects everything ≥ 100t (misses fighters)
# resolution_mod 0.1 detects everything ≥ 10t (sees fighters at cost of range)

em_signature_emitted = aperture_mod * 200.0
# Larger aperture broadcasts a stronger signal — detectable by enemy passive sensors

power_draw           = aperture_mod * resolution_mod * 20.0
size_tons            = aperture_mod * 10.0 / resolution_mod
# High resolution in a large aperture = very large sensor array
cost_credits         = size_tons * 100
cost_materials       = {
    "thalite":    size_tons * 0.1,
    "electronics": size_tons * 0.9,
    "neutronium": 0, "fissiles": 0, "composites": 0
}

# Passive sensor derived stats (thermal / EM):
thermal_sensitivity  = sensitivity_mod * 500.0   # detect thermal sources at this range (mkm)
em_sensitivity       = sensitivity_mod * 300.0   # detect active sensors / engine EM
size_tons            = sensitivity_mod * 8.0      # large dish needed for long-range passive
power_draw           = sensitivity_mod * 5.0      # low power — passive sensors are cheap to run
cost_credits         = size_tons * 80
cost_materials       = {
    "thalite":    size_tons * 0.2,
    "electronics": size_tons * 0.8,
    "neutronium": 0, "fissiles": 0, "composites": 0
}
```

**Design doctrines:**
- **Picket ship:** Maximum `aperture_mod`, minimum `resolution_mod` — see everything large at extreme range, don't care about fighters. Trade-off: enormous EM signature, will be detected by any passive sensor in the area.
- **Fighter/drone hunter:** Low `aperture_mod`, high `resolution_mod` — tight beam, short range, finds small targets. Suitable for point defense coordination.
- **Stealth scout:** Low `aperture_mod` passive sensors only — no active emission at all. Can detect enemy thermals without being detected. Must get closer.

#### Active Sensors
| Stat | Description |
|---|---|
| `detection_range_mkm` | Range in millions of km |
| `resolution` | Minimum target size detectable (lower = detects small ships) |
| `em_signature_emitted` | Gives away your position when active |
| `power_draw` | EP per cycle |

#### Passive EM Sensors
- Detect enemy **active sensor** and **engine EM emissions**
- `sensitivity` stat — higher = detects at longer range
- No emission (stealthy)

#### Thermal Sensors
- Detect **heat signatures** (engine thermal output)
- `thermal_sensitivity`

#### Geological Sensors
- Not relevant to combat — stub for future
- Can be excluded from combat builds but present in library

#### Deep Field Array (DFA)
- Extended range passive sensor
- Enormous size — typically takes up a full zone on a dedicated sensor ship
- Used on picket vessels and fleet scouts; detects thermal and EM signatures at extreme range

---

### 5.9 FUEL STORAGE
| Stat | Description |
|---|---|
| `fuel_capacity` | Vantium liters stored |
| `explosion_chance` | If destroyed |

Fuel tanks enable engine operation. Combat endurance is calculated at battle start. Ships out of fuel lose engine and power bonuses.

> **Vantium** is the game's coined propellant/fuel resource. It is a dense exotic isotope stored as a cryogenic slurry. All engine types consume Vantium regardless of their technology level — the difference is how efficiently they burn it (`fuel_consumption` stat).

---

### 5.10 CREW QUARTERS
| Stat | Description |
|---|---|
| `crew_capacity` | Crew members housed |
| `grade` | Standard / Officers / Maintenance |

Every component aboard has a `crew_req`. Total crew requirement must be met. Crew reduces effective function of systems if below minimum.

**Crew Types:**
- Engineering Crew (repairs)
- Weapons Crew (fire rate modifier)
- Sensors/Electronics Crew
- Command Staff (officers — reduce all penalties)

---

### 5.11 DAMAGE CONTROL (ENGINEERING BAYS)
| Stat | Description |
|---|---|
| `repair_rate` | HP repaired per cycle (in combat) |
| `maintenance_mod` | Reduces ongoing degradation |
| `automation_level` | Reduces crew_req for repairs |

Without engineering bays, ships cannot repair in combat.

---

### 5.12 CIWS (Close-In Weapon Systems)
Kinetic point defense — rotating autocannons or similar burst-fire weapons. Fires automatically during the missile/torpedo detonation phase. Not player-directed.

| Stat | Description |
|---|---|
| `intercept_chance` | % per incoming missile |
| `torpedo_intercept_chance` | % per incoming torpedo (always lower — torpedoes are armored, `pod_armor` halves base roll) |
| `fighter_intercept_chance` | % per attacking fighter |
| `rof` | Rounds per cycle |
| `max_intercept_range` | Distance at which CIWS fires |
| `power_draw` | EP per cycle active |

---

### 5.12b LASER POINT DEFENSE (LASER PD)
Active-power point defense. Higher per-shot intercept accuracy than kinetic CIWS but consumes EP per interception attempt and has a hard cap on simultaneous engagements each cycle. Operates in addition to kinetic CIWS — both fire in the same phase.

| Stat | Description |
|---|---|
| `intercept_chance` | % per incoming missile (higher than kinetic CIWS baseline) |
| `torpedo_intercept_chance` | % per incoming torpedo |
| `fighter_intercept_chance` | % per attacking fighter |
| `shots_per_cycle` | Maximum intercept attempts per resolution cycle |
| `power_draw_per_shot` | EP consumed per intercept attempt |
| `power_draw_idle` | EP consumed while on standby (always active if powered) |

**Key distinction:** Laser PD is power-limited, not ammo-limited. A ship with a large reactor and full capacitor banks can sustain very high intercept rates — but if power is being shed under priority routing, Laser PD degrades before weapons. Competent design stacks both kinetic CIWS (free rof) and Laser PD (accuracy) for layered point defense. Laser PD also fires during the **fighter engagement phase** before fighters can strafe.

---

### 5.13 ECM / ECCM
Electronic warfare.

#### ECM (Electronic Countermeasures)
| Stat | Description |
|---|---|
| `ecm_rating` | Penalty applied to enemy fire control accuracy |
| `missile_ecm_rating` | Degrades incoming missile guidance |
| `power_draw` | EP per cycle |

#### ECCM (Electronic Counter-Countermeasures)
| Stat | Description |
|---|---|
| `eccm_rating` | Cancels enemy ECM rating point-for-point |
| `power_draw` | EP per cycle |

ECM vs ECCM is resolved as: `net_ecm = attacker_ecm - defender_eccm`. Net ECM reduces hit chance.

---

### 5.14 JUMP DRIVES
*(Stubbed for future strategic map expansion — present in library, inert in combat)*
| Stat | Description |
|---|---|
| `jump_rating` | Jump distance in light-years |
| `squadron_jump` | Can bring escort ships through |
| `cooldown` | Cycles before reuse |

---

### 5.15 HANGAR BAYS
Store and launch fighters/small craft.

| Stat | Description |
|---|---|
| `hangar_capacity_tons` | Tonnage of craft stored |
| `launch_rate` | Craft launched per cycle |
| `recovery_rate` | Craft recovered per cycle |

Fighters operate as sub-units in combat — they have their own simplified ship records.

**Fighter Loadout System**
When designing a carrier, the player also defines the fighter loadout for each hangar bay. Fighters use a stripped-down version of the ship designer (Light framework only, single component pool — no zone assignment).

Fighter-specific weapon components (stored in `weapons_fighter.json`):

| Component | Stat | Description |
|---|---|---|
| **Strafing Cannon** | `damage` | Short-range beam or kinetic attack fired during engagement phase |
| | `range_mkm` | Very short (0.001–0.01 mkm) |
| | `power_draw` | EP per shot |
| **Fighter Torpedo** | `damage` | Single-use guided warhead |
| | `speed` | Fast — faster than capital torpedoes |
| | `pod_armor` | Low — vulnerable to CIWS and Laser PD |
| | `warhead_type` | HE or EMP |
| | `reload_note` | One use per sortie — fighter must return to carrier to rearm |
| **Anti-Missile Rocket Pod** | `intercept_chance` | Fighter acts as escort point defense |
| | `salvo_size` | Rockets per cycle |
| | `note` | Consumes the fighter's attack action for the cycle |

**Fighter engagement phase** (resolves between beam weapons and torpedo detonation):
```
Step 4b: Fighter engagements
  ├─ Launched fighters advance toward their assigned target ship
  ├─ Laser PD on target fires at each fighter (shots_per_cycle budget consumed here)
  ├─ Kinetic CIWS on target fires at each fighter (fighter_intercept_chance)
  ├─ Surviving fighters fire strafing cannons or launch fighter torpedoes
  ├─ Fighters with Anti-Missile Rocket Pods intercept incoming missiles for parent fleet
  └─ Fighters return to carrier or hold engagement (player order)
```

Fighters track their own `hull_hp`, `speed`, and `fuel` per unit. A fighter with all engines destroyed is stranded in space. A fighter with no fuel must be recovered immediately or is lost.

---

### 5.16 MARINE QUARTERS
| Stat | Description |
|---|---|
| `marine_capacity` | Number of marines stored |
| `boarding_modifier` | Combat bonus during boarding actions |

Boarding is a combat action. Marines launch in boarding pods (auto-resolved simulation).

---

### 5.17 MEDICAL BAYS
| Stat | Description |
|---|---|
| `treatment_capacity` | Casualties treated per cycle |
| `crew_recovery_rate` | Slows crew attrition |

---

### 5.18 TRACTOR BEAMS
| Stat | Description |
|---|---|
| `tractor_strength` | Max tonnage that can be pulled |
| `range_mkm` | Operating range |
| `power_draw` | EP per cycle |

Used to capture disabled ships or tow allies.

---

### 5.19 MAINTENANCE FACILITIES
| Stat | Description |
|---|---|
| `maintenance_capacity` | Tonnage of other ships that can be supported |
| `supply_storage` | Maintenance supply units stored |

Large ships (tenders) can field-maintain smaller ships.

---

### 5.20 CRYOGENIC STORAGE
| Stat | Description |
|---|---|
| `cryo_capacity` | Personnel in suspension (not active crew) |
| `revival_time` | Cycles to revive one batch |

Used for troop transport and extended missions. Minimal combat role.

---

### 5.21 MESON FOCI
Upgrades Meson Cannons — larger focal array = more damage.
Must be paired with a Meson Cannon component. Acts as a modifier, not standalone.

| Stat | Description |
|---|---|
| `focal_multiplier` | Damage multiplier applied to linked meson cannon |
| `size_tons` | Adds to total hull slot usage |

---

### 5.22 KINETIC MAGAZINES
Ammo storage for Gauss cannons and railguns. Without a linked kinetic magazine of matching caliber, kinetic weapons cannot fire — identical relationship to missile tubes and missile magazines.

| Stat | Description |
|---|---|
| `caliber_mm` | Round diameter this magazine stores (must match weapon) |
| `capacity` | Number of rounds stored |
| `rounds_per_volley` | Rounds consumed per weapon firing cycle |
| `explosion_chance` | % if magazine is destroyed |
| `explosion_damage` | Damage to host zone if it detonates |

**Caliber sizes:** 20mm (Gauss light), 50mm (Gauss heavy), 100mm (Railgun light), 200mm (Railgun heavy)

A ship that expends all kinetic ammo mid-battle loses those weapons for the remainder of the engagement. Ammo count is tracked per magazine instance and displayed in the combat fleet status panel.

---

### 5.23 POWER CAPACITOR BANKS
Store surplus EP between cycles and release it on demand. Allows a ship to mount a smaller baseline reactor while still firing multiple energy weapons simultaneously in a burst cycle.

| Stat | Description |
|---|---|
| `capacitor_storage` | Maximum EP that can be stored |
| `charge_rate` | EP absorbed from surplus power per cycle |
| `discharge_rate` | Maximum EP released per cycle |
| `power_draw` | Idle EP draw to maintain charge |
| `explosion_chance` | % if capacitor bank is destroyed while charged |

**How it works in the power model:**
```
# Each cycle, after resolving power_surplus:
if power_surplus > 0:
    capacitor.stored = min(capacitor.stored + charge_rate, capacitor_storage)

# When weapon demand exceeds reactor output in a given cycle:
peak_demand_gap  = total_weapon_draw_this_cycle - power_generated
if peak_demand_gap > 0:
    drawn_from_cap   = min(peak_demand_gap, capacitor.stored, discharge_rate)
    capacitor.stored -= drawn_from_cap
    # remaining gap (if any) follows power_priority shedding
```

This opens a genuine build archetype: **burst-fire ship** — small reactor, large capacitor banks, fires everything in one massive cycle then waits to recharge. The design tradeoff is capacitor tonnage vs. reactor tonnage.

---

### 5.24 BRIDGE / COMMAND CENTER
The nerve center of the ship. Every ship must have exactly one bridge. If it is destroyed the ship suffers severe command degradation.

| Stat | Description |
|---|---|
| `command_rating` | Baseline officer bonus applied to all systems |
| `htk` | Hit points — bridges are relatively fragile |
| `redundant_control` | If `true`, secondary CIC takes over at 50% penalty on bridge destruction |
| `crew_req` | Command staff required |

**Default zone:** BOW (gives the bow zone a uniquely critical component alongside sensors)

**On bridge destruction:**
```
[CRIT]  Bridge destroyed — command degradation active
  fire_rate_modifier     *= 0.5
  repair_rate_modifier   *= 0.6
  order_change_allowed    = false   # WeGo: cannot issue new orders until repaired
  crew_morale_penalty     = -30%
```

If `redundant_control = true`, a secondary Combat Information Center (CIC) component (also in the library, defaults to CORE zone) absorbs command at a 50% penalty instead of full collapse. Installing both is a meaningful redundancy investment.

**Companion component — Combat Information Center (CIC):**
| Stat | Description |
|---|---|
| `cic_command_rating` | Command rating when acting as backup (typically lower than bridge) |
| `activation_condition` | `"bridge_destroyed"` — inert while bridge is intact |

---

### 5.25 BOARDING POD BAYS
Required to actually deploy marines in combat. Marine Quarters (5.16) house marines; Boarding Pod Bays launch them. Without a pod bay, marines aboard are inert.

| Stat | Description |
|---|---|
| `pod_capacity` | Number of boarding pods stored (each carries ~10 marines) |
| `launch_range_mkm` | Maximum range pods can be fired |
| `pod_speed` | Travel speed of pods (interceptable by CIWS) |
| `reload_time` | Cycles to reload one pod |
| `pod_armor` | Pod hit points vs CIWS interception |

**Boarding resolution (auto-simulated):**
```
1. Player orders boarding action on target ship (must be within launch_range_mkm)
2. Pods launch — CIWS on target ship rolls intercept checks per pod
3. Surviving pods breach — marines_landed = pods_survived * 10
4. Combat resolved: attacker marines vs defender crew * boarding_modifier
5. If attacker wins: ship captured (disabled, can be tractor-beamed)
6. If defender wins: boarding repelled, pods lost
```

This makes Marine Quarters + Boarding Pod Bays a deliberate two-component boarding build, not a free feature.

---

### 5.26 SPARE PARTS STORAGE
Engineering bays repair components during combat, but repairs consume spare parts. A ship with no spare parts remaining cannot repair regardless of how many engineering bays it has.

| Stat | Description |
|---|---|
| `parts_capacity` | Total spare parts units stored |
| `parts_per_hp_repaired` | Consumption rate (default: 1 unit per 10 HP repaired) |
| `explosion_chance` | If storage bay is destroyed |

**Parts consumption in the repair tick:**
```
hp_to_repair      = engineering_bay.repair_rate * active_bay_count
parts_required    = hp_to_repair * parts_per_hp_repaired
parts_available   = spare_parts_storage.parts_remaining

actual_hp_repaired = hp_to_repair * min(1.0, parts_available / parts_required)
spare_parts_storage.parts_remaining -= parts_required
```

A Maintenance Facility ship (tender) carries large spare parts storage and can resupply other ships between engagements. Within a single battle, parts are a finite resource — a ship that takes heavy damage early may run dry before the fight ends.

---

### 5.27 ESCAPE PODS
Small, cheap, low-tonnage. No combat function. Determines crew survival when the ship is destroyed.

| Stat | Description |
|---|---|
| `pod_capacity` | Number of crew that can evacuate |
| `launch_time` | Cycles required to fully abandon ship |
| `stealth_rating` | How hard pods are to detect / target |

**On ship destruction:**
```
if escape_pods installed and abandon_ship_ordered:
    crew_saved = min(crew_current, escape_pods.pod_capacity)
    # crew_saved carries forward as experienced personnel available for next design
else:
    crew_saved = 0
    # all hands lost
```

Currently minimal mechanical impact in sandbox mode. Escape pods are a stub for a future crew experience system — a ship with experienced veterans and no escape pods is a design risk the player should consciously choose to accept. The validation panel flags it:
- `[INFO]` No escape pods — crew lost if ship destroyed

---

### 5.28 MINE LAYERS
Deploys passive contact mines during the movement phase. Mines are stationary map objects placed along the ship's movement path. They are invisible to passive sensors and detonate when an enemy ship moves within proximity.

| Stat | Description |
|---|---|
| `deploy_rate` | Mines laid per movement cycle |
| `power_draw` | EP per cycle when deploying |

A mine layer with no mine storage bay installed has nothing to deploy — treat it like missiles with no magazine.

**Mine lifecycle:**
```
DEPLOY:    Ship executes movement order — player can order mines laid at any waypoint
           Mine object placed at current map position
DETECT:    Active sensors with sufficient range resolution can detect mines
           Passive sensors cannot detect mines at all
DETONATE:  Enemy ship moves within mine_detection_radius — immediate contact damage
           Damage applies to the zone determined by approach angle (usually BOW)
           Full penetration cascade: shields → zone armor → zone components
SWEEP:     If detected, a ship ordered to sweep fires CIWS/Laser PD at mine before passing
           Roll vs mine_armor HP to destroy the mine before detonation
```

Mine layers enable an **area denial doctrine**: a fast ship lays a field in the enemy's predicted intercept path, then retreats to force the enemy to either slow down for sweeping (wasting cycles) or eat mine hits.

---

### 5.29 MINE STORAGE
Stores the physical mine inventory deployed by the mine layer. Without mine storage, a mine layer has nothing to deploy.

| Stat | Description |
|---|---|
| `mine_capacity` | Maximum mines stored |
| `mine_type` | Defines stats of each mine stored |
| `explosion_chain_chance` | % if the storage bay is structurally destroyed |

**Mine stats (defined per mine type record):**
| Stat | Description |
|---|---|
| `mine_damage` | Damage dealt on detonation |
| `mine_detection_radius` | Proximity trigger range |
| `mine_armor` | HP of the mine itself (for sweep rolls) |
| `mine_warhead_type` | HE, EMP, or Fragmentation |

**Destruction:** If mine storage is destroyed, all stored mines detonate simultaneously inside the hull — catastrophic internal damage. Always flag with: `[WARN]` Mine storage present — destruction = catastrophic internal detonation.

---

### 5.30 DECOY / SHROUD LAUNCHERS
Fires clouds of thermal, EM, and radar-reflective decoy packages. Confuses incoming missiles and degrades enemy active sensor targeting. Provides a physical EW component to complement electronic ECM suites.

| Stat | Description |
|---|---|
| `decoy_capacity` | Total decoy packages stored (consumable) |
| `deploy_rate` | Packages deployed per cycle |
| `ecm_spoof_rating` | Phantom contacts added to enemy sensor readout while active |
| `missile_confusion_chance` | % chance an incoming missile loses lock and misses |
| `duration_cycles` | How long a deployed cloud persists before dispersal |
| `power_draw` | EP per cycle when actively deploying |

**Missile confusion interaction:**
```gdscript
# During missile detonation phase, for each incoming missile:
if decoys_active and randf() < decoy.missile_confusion_chance:
    # Missile flies past or detonates on decoy — no damage to ship
    decoy.active_packages_remaining -= 1

# ECM and decoys stack additively (not multiplicatively):
net_miss_chance = ecm_penalty + (decoy.missile_confusion_chance if decoys_active else 0)
```

**Sensor spoofing:** While decoys are active, enemy active sensors report `ecm_spoof_rating` additional phantom contacts. Fire controls must resolve which contact is the real ship — adds a 1-cycle targeting delay to the first weapon shot after decoy deployment. This makes decoys valuable against beam weapons and torpedoes, not just missiles.

**EW ship doctrine:** Install ECM + ECCM + decoy launchers; strip all offensive weapons entirely. The EW ship degrades every enemy firing solution by its presence alone. Paired with fast engines and low thermal signature, it becomes a force multiplier that is very difficult to kill before it does its job.

---

## 6. FLEET BUILDER

### Fleet Management Screen
```
╔══════════════════════════════════════════════╗
║  FLEET ROSTER  //  SANDBOX BATTLE ALPHA      ║
╠══════════════════════════════════════════════╣
║  BUDGET: 1,200,000 ¢  USED: 847,400 ¢       ║
╠══════════════════════════════════════════════╣
║  [1] TCS Ajax         (Heavy Cruiser)  ACT   ║
║  [2] TCS Hammer       (Destroyer x3)  ACT   ║
║  [3] TCS Vanguard     (Patrol Boat)   ACT   ║
╠══════════════════════════════════════════════╣
║  [ADD SHIP]  [REMOVE]  [EDIT DESIGN]         ║
║  [DEPLOY TO BATTLE]                          ║
╚══════════════════════════════════════════════╝
```

### Fleet Rules
- Player fleet vs AI fleet (or mirror match sandbox)
- Both fleets have a **Credit budget** (¢, configurable at sandbox start)
- AI fleet assembles from same component library using configurable difficulty
- Fleet composition is saved as a JSON file

### AI Fleet Builder
The AI uses a weighted priority system:
1. Ensure power budget covered first
2. Add engines for target speed threshold
3. Fill remaining tonnage: 40% weapons, 20% defense, 20% sensors/FC, 20% support
4. AI difficulty scales accuracy of this weighting (Easy AI makes inefficient choices)

---

## 7. COMBAT SYSTEM (WEGO)

### WeGo Definition
**WeGo (We-Go):** Both sides issue ALL orders simultaneously during the Planning Phase. Then both sides' orders execute simultaneously during the Resolution Phase. Neither side can react *during* resolution — only plan before it.

```
PLANNING PHASE → RESOLUTION PHASE → REPEAT
```

### Combat Turn Structure

```
┌─────────────────────────────────────────────────────┐
│  CYCLE [0001]                                       │
│                                                     │
│  PHASE 1: PLANNING  (player issues orders)          │
│    └─ Move orders  (speed, heading, formation)      │
│    └─ Fire orders  (target selection per weapon)    │
│    └─ Special orders (ECM active, CIWS mode, etc.)  │
│                                                     │
│  PHASE 2: RESOLUTION  (auto-executed simultaneously) │
│    └─ Step 1:  Movement applied + mines laid         │
│    └─ Step 2:  Missile/torpedo travel + new launches │
│    └─ Step 3:  Spinal weapons fire (charge check)    │
│    └─ Step 4:  Beam + kinetic weapons fire           │
│    └─ Step 4b: Fighter engagements                   │
│    └─ Step 5:  CIWS + Laser PD intercept missiles    │
│    └─ Step 6:  Missile + torpedo detonations         │
│    └─ Step 7:  Mine trigger checks                   │
│    └─ Step 8:  Damage application + crew loss        │
│    └─ Step 9:  Repair/engineering ticks              │
│    └─ Step 10: Sensor updates (new contacts)         │
│                                                     │
│  PHASE 3: COMBAT LOG  (results displayed)           │
│    └─ Scroll through events                         │
│    └─ Click ship to see damage readout              │
└─────────────────────────────────────────────────────┘
```

### Pauseable Real-Time Option
If `settings.wego_mode = false`, combat runs in real-time with:
- **Spacebar** = pause/unpause
- Speed control: `1×` `2×` `4×` `8×` `MAX`
- Orders can be issued while paused

### Movement
- Ships move on a 2D plane (no grid — continuous coordinates)
- Speed is in km/s derived from `engine_power / ship_total_mass`
- Turning rate limited by ship tonnage (larger ships turn slower)
- Formation flying: ships can be set to maintain distance/bearing from a flagship
- **No teleportation** — ships must travel to firing range

### Hit Calculation

**Step 1 — Determine attack angle and hit zone**
```
attack_vector   = normalize(target.position - attacker.position)
relative_angle  = angle_between(attack_vector, target.heading)   # 0° = bow-on

hit_zone:
  abs(relative_angle) ≤ 30°          → BOW
  30° < abs(relative_angle) ≤ 150°
    and attack_vector is port side    → PORT
    and attack_vector is starboard    → STARBOARD
  abs(relative_angle) > 150°         → STERN
  (CORE is never directly hit — only reached by penetration)
```

**Step 2 — Cross-sectional area modifier**
```
angle_deg = abs(relative_angle)
cross_section_mod:
  angle_deg ≤ 30°   → 0.60   # bow/stern narrow aspect
  angle_deg ≤ 60°   → 1.10
  angle_deg ≤ 90°   → 1.80   # full broadside
  angle_deg ≤ 120°  → 1.50
  angle_deg ≤ 150°  → 1.10
  angle_deg > 150°  → 0.60   # stern narrow aspect
```

**Step 3 — Final hit chance**
```
base_hit_chance = fire_control.accuracy_modifier
range_penalty   = (distance / fire_control.max_range_mkm) ^ 1.5   # non-linear falloff
speed_penalty   = clamp(target.speed / fire_control.tracking_speed - 1.0, 0.0, 0.8)
ecm_penalty     = max(0, target.ecm_rating - attacker.eccm_rating) * 0.05
signature_bonus = (target.active_sensor_em + target.engine_thermal) / 1000.0

final_hit_chance = clamp(
  (base_hit_chance - range_penalty - speed_penalty - ecm_penalty + signature_bonus)
  * cross_section_mod, 0.02, 0.98)
```

### Missile Flight Model

**Cycle duration:** One combat cycle represents **10 seconds** of simulated time. All speed, range, and timing values use this as the base unit.

**Movement per cycle (`_advance_missiles()` and `_advance_torpedoes()`):**
```gdscript
const CYCLE_DURATION_SEC: float = 10.0

func _advance_missile(m: MissileInstance) -> void:
    m.position += m.velocity_kms * CYCLE_DURATION_SEC   # velocity in km/s → km per cycle
    if m.is_burning:
        m.fuel_remaining -= 1
        if m.fuel_remaining <= 0:
            m.is_burning = false   # engine out — missile coasts at last velocity
            # Coasting missiles still track, but can no longer accelerate;
            # a fast target can outrun a fuel-exhausted missile
    var dist_to_target: float = m.position.distance_to(m.target_ship.position)
    if dist_to_target <= m.detonation_radius_km:
        m.ready_to_detonate = true   # flagged for _resolve_missile_detonations()
```

**`speed` stat mapping:** `engine_mod × 10.0` km/s. A missile with `engine_mod = 0.8` (speed = 8.0 km/s) travels **80 km per cycle**.

**Fuel:** `fuel` is the number of burning cycles. After exhaustion the missile coasts. If a maneuvering target moves beyond `detonation_radius_km` while the missile coasts, the missile misses and is removed next cycle.

**Torpedoes** use identical movement math. `_advance_torpedoes()` is a separate pass only because torpedo `pod_armor` changes the CIWS intercept roll.

---

### Damage Resolution

Damage flows as a **penetrating shot** through layers of the struck zone, from outer hull inward. Each layer absorbs what it can based on its material rating and the weapon's damage type; remaining damage continues deeper.

```
 INCOMING DAMAGE
       │
       ▼
 ┌─────────────┐
 │  SHIELDS    │  shield draw = incoming_damage × cross_section_mod
 │  (global,   │  shields absorb up to their remaining HP
 │  facing-    │  bow-on hit: draws only 60% from pool (narrow aspect)
 │  weighted)  │  broadside hit: draws 180% from pool (wide aspect)
 └──────┬──────┘
        │ remaining damage after shield absorption
        ▼
 ┌─────────────┐
 │  ZONE ARMOR │  layers processed outer → inner
 │  (per-zone) │  each layer: effective_rating = armor_rating × resistance(damage_type)
 │             │  ERA layers detonate on kinetic hit (single use; backblast 20 dmg)
 │             │  weapon penetration skips layers before absorbing begins
 └──────┬──────┘
        │ remaining damage after all armor layers
        ▼
 ┌─────────────┐
 │  ZONE COMPS │  components in the struck zone are hit
 │  (by zone)  │  weighted by component size_tons (larger = more likely hit)
 │             │  component loses HP; if HTK = 0 → destroyed + special effect
 └──────┬──────┘
        │ overpenetration (if remaining damage > threshold)
        ▼
 ┌─────────────┐
 │  CORE COMPS │  shot punches through into the ship's core
 │  (always    │  reactor, magazines, crew quarters now at risk
 │  internal)  │  weighted by component size_tons
 └──────┬──────┘
        │
        ▼
  HULL STRUCTURAL HP reduced by any remaining damage
```

**Overpenetration threshold:**
```
overpenetration_threshold = zone_base_hp * 0.15
# If damage remaining after zone components > threshold, it reaches CORE
```

**Component hit weighting (size-proportional):**
```
# Larger components present more area and are more likely to be struck
total_zone_tons  = sum(comp.size_tons for comp in zone.components if comp.active)
hit_roll         = randf() * total_zone_tons
cumulative       = 0.0
for comp in zone.components:
    cumulative += comp.size_tons
    if hit_roll <= cumulative:
        struck_component = comp
        break
```

**Multi-barrel weapons fire as one combined hit:**
A weapon with `barrel_count > 1` deals its full combined damage in a single application — all barrels fire simultaneously into the same point. This is mechanically different from two separate `count: 1` weapons:
- **Combined hit** (`barrel_count: 2`, one component): 2× damage in one pass through the armor stack. A single layer absorbs `min(damage_total, effective_rating)` — a large burst strips layers faster and punches deeper.
- **Two separate weapons** (`count: 1` each, two entries): Two independent hit rolls, each resolved separately through the armor stack. Damage is distributed across two passes; armor regenerates nothing between them in the same cycle, but each pass is smaller and absorbed more efficiently per layer.
- **Failure mode differs:** A multi-barrel component is destroyed as one unit — both/all barrels lost together. Two `count: 1` entries can each be independently destroyed.

**Armor layer consumption (with penetration and type resistance):**
```gdscript
# weapon.penetration      = layers to skip before armor starts absorbing
# weapon.damage_type      = "beam", "kinetic", "thermal", "exotic"

layers_skipped = 0
for layer in zone.armor_layers:   # outer → inner
    if damage <= 0:
        break

    # Penetration: skip this layer entirely
    if layers_skipped < weapon.penetration:
        layers_skipped += 1
        continue

    # ERA special case: kinetic hit detonates the layer
    if layer.material == "explosive_reactive" and weapon.damage_type == "kinetic":
        zone_components_take_damage(20)   # backblast
        zone.armor_layers.erase(layer)    # ERA consumed
        continue                          # ERA absorbed the hit regardless

    # Resistance modifier based on material vs damage type
    effective_rating = layer.armor_rating * layer.get_resistance(weapon.damage_type)

    absorbed           = min(damage, effective_rating)
    layer.hp_remaining -= absorbed
    damage             -= absorbed
    if layer.hp_remaining <= 0:
        zone.armor_layers.erase(layer)    # layer fully stripped

# Damage type reference:
# beam   — lasers, particle beams, plasma, microwave, meson
# kinetic — gauss, railgun, mass driver, spinal accelerator rail
# thermal — plasma lance, fuel explosion, mine detonation
# exotic  — graviton projector (bypasses all armor regardless of material)
```

**Penetration values by weapon (derived from Component Workshop):**
```
# Particle beam:  weapon.penetration = floor(aperture_cm / 20.0)
# Railgun:        weapon.penetration = floor(caliber_mm / 100.0)
# Mass driver:    weapon.penetration = floor(caliber_mm / 50.0)
# Gauss:          weapon.penetration = 0  (no armor bypass)
# Laser:          weapon.penetration = 0  (surface energy deposit)
# Spinal Rail:    weapon.penetration = floor(caliber_mm / 30.0)  (massive penetration)
# Graviton:       weapon.penetration = 9999  (skips ALL layers — exotic type)
```

**Special component destruction effects:**
| Component | On Destruction |
|---|---|
| Reactor | explosion_chance% → deals explosion_damage to CORE zone |
| Magazine (missile) | always explodes → deals stored_missile_count × 50 to CORE |
| Torpedo Magazine | always explodes → deals stored_torpedo_count × 200 to CORE |
| Kinetic Magazine | explosion_chance% → deals stored_rounds × 2 to host zone |
| Mine Storage | all mines detonate simultaneously → massive internal explosion to host zone |
| Capacitor Bank | explosion_chance% → deals stored_EP × 0.5 to host zone |
| Fuel Tank | explosion_chance% → deals fuel_current × 0.001 fire damage |
| Engine | ship speed recalculated immediately; may strand ship |
| Fire Control | all linked weapons lose targeting until replaced |
| Active Sensor | ship loses targeting data; must rely on passive |
| Bridge | fire rate ×0.5, no new orders, morale −30%; if CIC present: ×0.75 penalty only |
| Spare Parts Storage | all remaining parts lost; engineering bays cannot repair |
| Decoy Launcher | decoy cloud collapses immediately; spoofed contacts resolve next cycle |

**Crew casualties (zone-aware):**
```
crew_in_zone      = sum(comp.crew_req for comp in zone.active_components)
casualty_fraction = zone_damage_taken / zone_total_hp
crew_lost         = int(crew_in_zone * casualty_fraction * 0.3)  # 30% conversion
total_crew       -= crew_lost
```

**Meson cannons and particle beams bypass the zone model:**
- Meson: ignores shields AND all armor, rolls directly against CORE component table
- Particle beam: ignores armor entirely, hits zone component directly (ECM still applies)

### Victory Conditions (Sandbox)
- **Annihilation**: Destroy all enemy ships
- **Withdrawal**: Ships below 50% hull flee if ordered (or auto-flee if `auto_withdraw = true`)
- **Flagship Kill**: First to destroy enemy flagship wins
- **Point Threshold**: Custom RP value destroyed

---

## 8. SIMULATION ENGINE

### Core Simulation Loop (`CombatSimulator` class)
```gdscript
# Pseudo-code structure
class CombatSimulator:
    var cycle: int = 0
    var all_ships: Array[ShipInstance]
    var missiles_in_flight: Array[MissileInstance]
    var combat_log: Array[LogEntry]

    func process_cycle():
        cycle += 1
        _apply_movement()
        _lay_mines()                    # mine layer deploys mines along movement path
        _advance_missiles()
        _advance_torpedoes()            # separate pass — torpedoes are slower, armored
        _resolve_spinal_weapons()       # charge check; fires only if charge_cycles met
        _resolve_beam_weapons()
        _resolve_kinetic_weapons()      # Gauss, railguns, mass drivers
        _resolve_fighter_engagements()  # Laser PD + CIWS fire at fighters; fighters strafe
        _resolve_ciws()                 # kinetic CIWS intercepts missiles/torpedoes BEFORE detonation
        _resolve_laser_pd()             # Laser PD intercepts missiles/torpedoes BEFORE detonation
        _resolve_missile_detonations()  # surviving missiles detonate against targets
        _resolve_torpedo_detonations()  # surviving torpedoes detonate against targets
        _check_mine_triggers()          # did any ship enter a mine's detection radius?
        _apply_damage()
        _process_repairs()
        _update_sensors()
        _check_victory()
        _emit_log_entries()
```

### Ship Instance (`ShipInstance` class)
```gdscript
class ZoneState:
    var zone_id: String                      # "bow" "port" "starboard" "stern" "core"
    var armor_layers: Array[ArmorLayer]      # ordered outer → inner, each has hp_remaining
    var components: Array[ComponentState]    # components assigned to this zone
    var structural_hp: float                 # zone's own structural integrity

class ArmorLayer:
    var material: String                     # "thalite", "neutronium", etc.
    var rating: float                        # total damage this layer absorbs before stripping
    var hp_remaining: float                  # initialized to rating; reduced per hit; layer erased at <= 0

    # Resistance multipliers per material per damage_type (unlisted types default to 1.0)
    const RESISTANCE_TABLE: Dictionary = {
        "conventional_steel":  {},
        "thalite":             {},
        "neutronium":          {},
        "composite_laminate":  { "kinetic": 1.3 },
        "laser_reflective":    { "beam": 2.0 },
        "explosive_reactive":  { "kinetic": 1.5 },
        "radiation_dampening": { "meson": 3.0, "particle": 2.0 },
    }

    func get_resistance(damage_type: String) -> float:
        var mat_res: Dictionary = RESISTANCE_TABLE.get(material, {})
        return mat_res.get(damage_type, 1.0)

class ComponentState:
    var component_id: String
    var hp_remaining: float
    var is_active: bool                      # false = destroyed or powered down
    var crew_assigned: int

class ShipInstance:
    var design: ShipDesign                   # Reference to design record
    var hull_hp: float                       # total structural HP remaining
    var shield_hp: float                     # global shield pool
    var zones: Dictionary                    # zone_id → ZoneState
    var crew_current: int
    var fuel_current: float
    var power_available: float               # recalculated each cycle
    var position: Vector2
    var velocity: Vector2
    var heading: float                       # radians, 0 = facing right
    var orders: ShipOrders

    func get_zone_for_attack(attack_angle_deg: float) -> ZoneState:
        var a := absf(attack_angle_deg)
        if a <= 30.0:   return zones["bow"]
        if a >= 150.0:  return zones["stern"]
        if attack_angle_deg < 0: return zones["port"]
        return zones["starboard"]

    func get_cross_section_mod(attack_angle_deg: float) -> float:
        var a := absf(attack_angle_deg)
        if a <= 30.0:   return 0.60
        if a <= 60.0:   return 1.10
        if a <= 90.0:   return 1.80
        if a <= 120.0:  return 1.50
        if a <= 150.0:  return 1.10
        return 0.60
```

### Stats That Are Calculated (Not Stored)
Everything derived at runtime from components. Never hard-code a "speed stat":
```
ship_speed     = sum(engine_power) / ship_total_tons
power_budget   = sum(reactor_output) - sum(active_power_draw)
sensor_range   = max(active_sensor.detection_range) if powered
total_crew_req = sum(component.crew_req)
```

---

## 9. SCENE STRUCTURE

```
res://
├── main.tscn                    # Entry point, top-level navigation
├── scenes/
│   ├── ship_designer/
│   │   ├── ShipDesigner.tscn
│   │   ├── ShipDesigner.gd
│   │   ├── ComponentLibraryPanel.tscn
│   │   ├── HullDiagramView.tscn
│   │   ├── HullDiagramView.gd        # hosts ShipRenderer; calls load_ship() on design change
│   │   ├── ShipRenderer.gd           # Node2D — procedural vector hull draw, zone tinting
│   │   ├── StatsReadoutPanel.tscn
│   │   ├── ComponentWorkshop.tscn    # sub-screen: weapon / engine / sensor designer
│   │   └── ComponentWorkshop.gd
│   ├── fleet_builder/
│   │   ├── FleetBuilder.tscn
│   │   └── FleetBuilder.gd
│   └── combat/
│       ├── CombatScene.tscn
│       ├── CombatScene.gd
│       ├── ShipSprite.tscn
│       ├── MissileSprite.tscn
│       ├── PlanningHUD.tscn
│       ├── FleetStatusPanel.tscn
│       └── CombatLogPanel.tscn
├── systems/
│   ├── CombatSimulator.gd
│   ├── HitCalculator.gd
│   ├── DamageResolver.gd
│   ├── AIFleetBuilder.gd
│   └── AIOrderIssuer.gd
├── ui/
│   ├── TerminalPanel.gd          # Base reusable terminal panel
│   ├── TerminalButton.gd
│   ├── TerminalScrollList.gd
│   └── theme/
│       ├── terminal_theme.tres
│       └── fonts/
│           └── hack_regular.ttf
├── data/
│   ├── components/
│   │   ├── engines.json
│   │   ├── reactors.json
│   │   ├── armor.json
│   │   ├── shields.json
│   │   ├── weapons_beam.json
│   │   ├── weapons_kinetic.json
│   │   ├── weapons_missiles.json
│   │   ├── fire_controls.json
│   │   ├── sensors.json
│   │   ├── fuel_storage.json
│   │   ├── crew_quarters.json
│   │   ├── damage_control.json
│   │   ├── ciws.json
│   │   ├── ecm_eccm.json
│   │   ├── hangars.json
│   │   ├── marines.json
│   │   ├── medical.json
│   │   ├── tractor_beams.json
│   │   ├── maintenance.json
│   │   ├── cryogenics.json
│   │   ├── jump_drives.json
│   │   ├── meson_foci.json
│   │   ├── kinetic_magazines.json
│   │   ├── capacitor_banks.json
│   │   ├── bridge_cic.json
│   │   ├── boarding_pod_bays.json
│   │   ├── spare_parts_storage.json
│   │   ├── escape_pods.json
│   │   ├── weapons_spinal.json
│   │   ├── weapons_torpedoes.json
│   │   ├── weapons_fighter.json
│   │   ├── weapons_mass_drivers.json
│   │   ├── laser_pd.json
│   │   ├── mine_layers.json
│   │   ├── mine_storage.json
│   │   └── decoy_launchers.json
│   ├── hull_frameworks.json     # Light / Standard / Capital scaling constants
│   └── hull_shapes.json         # Pre-authored polar coord hull + superstructure templates
# NOTE: Runtime save files are NOT in res:// — they are written to user:// by Godot.
#   user://ship_designs/*.json    — saved ship designs
#   user://fleets/*.json          — saved fleet rosters
#   user://custom_components.json — Workshop custom components
#   user://settings.json          — display + gameplay prefs
# See Section 11 (File & Save System) for the full list.
└── autoload/
    ├── ComponentLibrary.gd       # Singleton: loads all component JSON, provides lookup
    ├── HullFrameworkLibrary.gd   # Singleton: loads hull_frameworks.json
    ├── HullShapeLibrary.gd       # Singleton: loads hull_shapes.json; get_shape(id), get_shapes_for_framework(fw)
    ├── GameState.gd              # Singleton: current game mode, active fleet
    └── Settings.gd               # Singleton: display prefs, wego vs paused RT
```

---

## 10. DATA ARCHITECTURE

### Component JSON Schema (example: engines.json)
```json
{
  "category": "engines",
  "components": [
    {
      "id": "engine_conventional_1",
      "name": "Conventional Drive I",
      "tech_level": 1,
      "size_tons": 25.0,
      "crew_req": 5,
      "cost_credits": 1200,
      "cost_materials": { "thalite": 8, "fissiles": 4, "neutronium": 0, "electronics": 0, "composites": 0 },
      "htk": 5,
      "engine_power": 0.2,
      "fuel_consumption": 2.5,
      "thermal_signature": 50,
      "modifier_efficiency": 0.5,
      "engine_type": "conventional",
      "description": "A standard reaction drive. Cheap, visible, adequate."
    }
  ]
}
```

### Ship Design JSON Schema
```json
{
  "design_id": "uuid-here",
  "name": "TCS Ajax",
  "hull_framework": "standard",
  "hull_style": "standard_cruiser",
  "components": [
    { "component_id": "engine_mcf_3",         "count": 2, "zone": "stern",     "size_multiplier": 1.0,  "mount_type": null,     "facing_offset": null, "fire_control_id": null,   "instance_id": null  },
    { "component_id": "reactor_tokamak_2",     "count": 1, "zone": "core",      "size_multiplier": 1.0,  "mount_type": null,     "facing_offset": null, "fire_control_id": null,   "instance_id": null  },
    { "component_id": "weapon_laser_25cm_3",   "count": 4, "zone": "port",      "size_multiplier": 1.5,  "mount_type": "turret", "facing_offset": 270,  "fire_control_id": "fc_a", "instance_id": null  },
    { "component_id": "weapon_laser_25cm_3",   "count": 4, "zone": "starboard", "size_multiplier": 1.5,  "mount_type": "turret", "facing_offset": 90,   "fire_control_id": "fc_b", "instance_id": null  },
    { "component_id": "weapon_laser_25cm_3",   "count": 2, "zone": "bow",       "size_multiplier": 2.0,  "mount_type": "fixed",  "facing_offset": 0,    "fire_control_id": "fc_c", "instance_id": null  },
    { "component_id": "fire_control_point_3",  "count": 1, "zone": "bow",       "size_multiplier": 1.0,  "mount_type": null,     "facing_offset": null, "fire_control_id": null,   "instance_id": "fc_a" },
    { "component_id": "fire_control_point_3",  "count": 1, "zone": "bow",       "size_multiplier": 1.0,  "mount_type": null,     "facing_offset": null, "fire_control_id": null,   "instance_id": "fc_b" },
    { "component_id": "fire_control_point_3",  "count": 1, "zone": "core",      "size_multiplier": 1.0,  "mount_type": null,     "facing_offset": null, "fire_control_id": null,   "instance_id": "fc_c" }
  ],
  "armor_zones": {
    "bow":       [ { "material": "neutronium",         "layers": 8 } ],
    "port":      [ { "material": "thalite",            "layers": 5 } ],
    "starboard": [ { "material": "thalite",            "layers": 5 } ],
    "stern":     [ { "material": "conventional_steel", "layers": 2 } ],
    "core":      []
  },
  "power_priority": [
    "engines", "shields", "weapons", "ciws", "active_sensors", "ecm", "non_combat"
  ],
  "cached_stats": {
    "total_tonnage": 12640,
    "auto_label": "Cruiser",
    "speed_kms": 3940,
    "turn_rate_degs": 7.9,
    "power_surplus": 45,
    "total_crew": 387,
    "total_thermal": 1240,
    "total_cost_credits": 301200,
    "total_cost_materials": {
      "thalite":     4200,
      "neutronium":  0,
      "electronics": 1180,
      "fissiles":    48,
      "composites":  0
    }
  }
}
```

> `cached_stats` is recalculated from scratch whenever the design is opened or saved. It is stored only for fast display in the fleet roster. Tonnage and auto-label are derived values — never authored directly.

### `hull_frameworks.json` Schema
```json
{
  "frameworks": [
    {
      "id": "light",
      "name": "Light Framework",
      "base_structure_tons": 50.0,
      "hp_per_ton": 8.0,
      "turn_rate_base": 180.0,
      "zones": ["bow", "stern", "core"],
      "structural_fraction": { "bow": 0.25, "stern": 0.35, "core": 0.40 },
      "base_cost": 5000
    },
    {
      "id": "standard",
      "name": "Standard Framework",
      "base_structure_tons": 200.0,
      "hp_per_ton": 6.0,
      "turn_rate_base": 90.0,
      "zones": ["bow", "port", "starboard", "stern", "core"],
      "structural_fraction": { "bow": 0.15, "port": 0.20, "starboard": 0.20, "stern": 0.20, "core": 0.25 },
      "base_cost": 20000
    },
    {
      "id": "capital",
      "name": "Capital Framework",
      "base_structure_tons": 2000.0,
      "hp_per_ton": 5.0,
      "turn_rate_base": 30.0,
      "zones": ["bow", "port", "starboard", "stern", "core"],
      "structural_fraction": { "bow": 0.15, "port": 0.20, "starboard": 0.20, "stern": 0.20, "core": 0.25 },
      "base_cost": 150000
    }
  ]
}
```

### Custom Component JSON Schema (`user://custom_components.json`)
Custom components from the Component Workshop are stored here. Each record preserves the tuned input parameters **and** a snapshot of derived stats so the library panel can display them without recomputing on load.

```json
{
  "custom_components": [
    {
      "id": "custom_laser_001",
      "name": "Ajax-Pulse Laser Mk.I",
      "category": "weapons_beam",
      "tech_type": "laser",
      "parameters": {
        "focal_size_cm": 50,
        "recharge_mod": 0.40,
        "range_mod": 0.60
      },
      "derived_stats": {
        "damage": 60.0,
        "range_mkm": 1.92,
        "power_draw": 50.0,
        "recharge_cycles": 4,
        "size_tons": 37.5,
        "cost_credits": 3000,
        "cost_materials": { "thalite": 11, "electronics": 26, "neutronium": 0, "fissiles": 0, "composites": 0 }
      },
      "created_at": "2026-01-01T00:00:00Z"
    }
  ]
}
```

> Custom components referenced by a ship design are looked up by `id` in `custom_components.json` at design-load time. If a referenced `id` is missing, the loader flags it as `[COMPONENT MISSING]` and skips that entry.

---

## 11. FILE & SAVE SYSTEM

- All saves stored under `user://` (Godot's user data directory)
- Ship designs: `user://ship_designs/*.json`
- Fleets: `user://fleets/*.json`
- Custom components (Workshop): `user://custom_components.json`
- Settings: `user://settings.json`
- No cloud save in scope (single player sandbox)
- Import/Export: player can copy JSON files manually (data is human-readable)

---

## 12. DEVELOPMENT MILESTONES

> **Progress key:** ✅ Complete · 🔄 In progress · ⬜ Not started
> **Last updated:** 2026-03-24

### Milestone 1 — Foundation ✅ COMPLETE
- [x] Project structure established (scenes, autoloads, folders)
- [x] `TerminalPanel` base control stub created
- [x] `ComponentLibrary` singleton loading all JSON data (`data/components/*.json` — 36 files)
- [x] `HullFrameworkLibrary` singleton with Light / Standard / Capital frameworks
- [x] `hull_frameworks.json` defined with scaling constants
- [x] `hull_shapes.json` — 8 hull templates with normalized polar `[angle_deg, radius_norm]` coordinates
- [x] `HullShapeLibrary` singleton loading `hull_shapes.json` (with framework filter + style suggest)
- [x] `GameState` autoload (active fleet + design slots)
- [x] `Settings` autoload (display + gameplay prefs)
- [x] All scene/system stubs created (19 `.gd` files)

### Milestone 2 — Ship Designer ✅ COMPLETE
- [x] `ShipStats.gd` — full emergent stat derivation (tonnage → auto-label → speed → turn rate → HP → thermal → cost)
- [x] `ShipValidator.gd` — redundancy-aware validation (CRIT / WARN / OK / INFO levels)
- [x] `ShipSaveLoad.gd` — save/load/list/delete designs (`user://ship_designs/`)
- [x] `ShipRenderer.gd` — polar coord hull draw, `polar_to_screen()`, port-side mirror, turret circles, thermal halo, spinal centerline, per-zone damage tinting
- [x] `HullDiagramView.gd` — hosts ShipRenderer, zone-click detection, design-change hook
- [x] `ComponentLibraryPanel.gd` — scrollable panel, all categories, search + framework filter
- [x] `StatsReadoutPanel.gd` — terminal-style live stat readout (BBCode, color-coded levels)
- [x] `ComponentWorkshop.gd` — engine / weapon / sensor parameter designers with derived-stat preview
- [x] `ShipDesigner.gd` — master controller, 6-step workflow (Framework → Name → Design → Armor → Power → Validate/Save), refit mode, workshop toggle

### Milestone 3 — Fleet Builder ✅ COMPLETE
- [x] `FleetBuilder.gd` — data model + roster UI: add/remove ships, budget enforcement, design picker, AI-fill, save/load (`user://fleets/`)
- [x] `AIFleetBuilder.gd` — greedy budget-fill with difficulty presets (easy/normal/hard/elite), role split (line/screen/carrier), player counter-weighting

### Milestone 4 — Combat Foundation ✅ COMPLETE
- [x] `CombatSimulator.gd` — WeGo resolution engine: beam weapons, range checks, hit rolls, damage routing to zone HP, repair ticks, victory detection
- [x] `HitCalculator.gd` — hit probability: FC bonus, quadratic range falloff, crew efficiency, evasion penalty, EW modifier, thermal bonus
- [x] `DamageResolver.gd` — layered damage: shields → armor DR (material × type mod) → zone HP → 30% spillover → component destruction
- [x] `CombatScene.gd` — 2D battle viewport: ship sprite spawning, parallel-Tween movement animation, damage tinting, camera pan
- [x] `PlanningHUD.gd` — WeGo order input UI (Move/Attack/Evade/Repair/Hold per ship, target selector, confirm)
- [x] `CombatLogPanel.gd` — scrolling BBCode terminal log, colour-coded by event type
- [x] `FleetStatusPanel.gd` — live HP/shields/crew ProgressBar rows per ship, player-first ordering

### Milestone 5 — Full Combat 🔄 IN PROGRESS
- [x] `MissileManager.gd` — in-flight missile tracking: spawn, travel, CIWS intercept, detonation
- [ ] `CombatSimulator.gd` — extend `_fire_weapons` to handle kinetic + missile weapon categories
- [ ] ECM/ECCM resolution (attacker EW vs defender ECM already seeded in HitCalculator)
- [ ] Crew casualties (DamageResolver zone breach → crew loss roll)
- [ ] Engineering repair ticks (already stubbed: `_tick_repair` in CombatSimulator)
- [ ] `AIOrderIssuer.gd` — competent enemy tactician (focus-fire, retreat below 30% HP, CIWS prioritisation)

### Milestone 6 — Polish ✅ COMPLETE
- [x] Pauseable real-time alternative mode (`CombatScene.set_realtime_mode(true)`, RT bar with ⏸/▶/×1/×2/×4/WeGo buttons, auto-turn countdown, `PlanningHUD.collect_current_orders()`)
- [x] Sound effects — `ui/SoundManager.gd` autoload, 25-entry SFX catalogue, 6-player polyphony pool, SFX audio bus auto-provisioning, graceful no-op when assets absent
- [x] Scanlines / CRT shader — `shaders/crt_scanlines.gdshader` (scanlines, vignette, chromatic aberration, per-frame flicker noise; apply via ColorRect + CanvasLayer)
- [x] Fleet save/load (implemented in Milestone 3 — `FleetBuilder.save_fleet()` / `load_fleet()`)
- [x] Victory/defeat screen — `scenes/combat/VictoryScreen.gd` modal overlay, animated fade-in, per-side ship loss stats, turn count, Continue button with fade-out, SoundManager integration

---

*Document Version: 0.1 — Initial Draft*  
*Engine: Godot 4.6 | Language: GDScript | Style: Spreadsheet Simulation + Sci-Fi Terminal UI*
