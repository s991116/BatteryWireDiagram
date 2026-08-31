# BatteryWireDiagram

Documentation of the boat's 12V electrical system as structured YAML data and an auto-generated draw.io diagram.

The topology (components, wires, fuses) is maintained in YAML files. A Ruby script builds `diagram.drawio`, which can be opened and edited visually in [draw.io](https://app.diagrams.net/) (diagrams.net).

## Requirements

- **Ruby** (standard library only — no gems)
- **draw.io** — web ([app.diagrams.net](https://app.diagrams.net/)) or desktop app

## Project structure

```
BatteryWireDiagram/
  data/
    components.yaml      # Components and terminals
    wires.yaml           # Wire connections
    fuses.yaml           # Fuses (linked to wires)
    diagram_styles.yaml  # Box sizes and fill colors
  scripts/
    generate_diagram.rb  # Generates diagram.drawio
  diagram.drawio         # Output — open in draw.io
```

## Workflow

### 1. Edit data in YAML

Update the electrical system by editing files in `data/`. Use stable IDs (`BAT-HOUSE-1`, `W-001`, `F-001`, etc.) — they are cross-referenced across files.

### 2. Generate the diagram

```bash
ruby scripts/generate_diagram.rb
```

The script reads the YAML files and writes `diagram.drawio` with components, wires, and correct terminal anchors.

### 3. Open and edit in draw.io

1. Go to [app.diagrams.net](https://app.diagrams.net/) or open the desktop app.
2. **File → Open from → Device** and select `diagram.drawio`.
3. Move components, adjust wire routing, and add notes as needed.

**Important:** Only re-run `generate_diagram.rb` after changing YAML (components, wires, colors). Regeneration **overwrites** manual layout changes in draw.io. Save a copy before regenerating if you have adjusted positions visually and want to keep them.

---

## YAML files

### `data/components.yaml`

Each component has a unique `id`, a `type`, a display name (`name`), and a list of `terminals`.

```yaml
- id: SW-HOUSE-LOAD
  type: switch
  name: House load switch
  switch_type: disconnect
  terminals:
    - id: in
      polarity: positive
      side: top
      align: center
      role: input
    - id: out
      polarity: positive
      side: bottom
      align: center
      role: output
```

**Component types:** `battery`, `pv`, `switch`, `charger`, `monitor`, `busbar`, `load`, `ac_source`

**Terminal fields:**

| Field | Values | Meaning |
|-------|--------|---------|
| `id` | e.g. `+`, `-`, `in`, `out`, `pv+` | Terminal ID — used in `wires.yaml` |
| `polarity` | `positive`, `negative` | Determines wire color |
| `side` | `left`, `right`, `top`, `bottom` | Which side of the box the wire connects to |
| `align` | `left`, `center`, `right` | Position along the side (optional) |
| `role` | `input`, `output`, `bidirectional` | Documentation — input typically top, output bottom |

**Terminal conventions:**

| Type | + / input | − / output |
|------|-----------|------------|
| Solar panel | + bottom right | − bottom left |
| MPPT / 230V charger | PV/L top | bat+/bat− bottom |
| Switch | in top | out bottom |
| Load | + top | − bottom |
| Battery | + right | − left |
| Busbar | in left | out right |

### `data/wires.yaml`

Connections between components via terminal IDs:

```yaml
- id: W-026
  from_id: SW-HOUSE-LOAD
  from_terminal: in
  to_id: BUS-MAIN
  to_terminal: out
  length_m: 2.0
  gauge_mm2: 25
  fuse_id: F-010
  circuit: house
  voltage_domain: 12V
```

- `from_id` / `to_id` must match an `id` in `components.yaml`
- `from_terminal` / `to_terminal` must match a terminal `id` on those components
- `fuse_id` can be `null` or reference an entry in `fuses.yaml`

### `data/fuses.yaml`

Fuses linked to the wire they protect:

```yaml
- id: F-010
  type: blade
  rating_a: 100
  location: "House load switch input"
  protects_wire_id: W-026
```

`protects_wire_id` must match an `id` in `wires.yaml`.

### `data/diagram_styles.yaml`

Visual styling for draw.io boxes — sizes and fill colors per component type:

```yaml
box_sizes:
  switch:
    width: 60
    height: 44

fill_colors:
  pv: "#B8860B"       # dark yellow — solar panels
  charger:
    mppt: "#1565C0"   # dark blue — MPPT
  monitor: "#1565C0"  # dark blue — Smart Shunt (same as MPPT)
```

Individual components can override with `fill_color` directly in `components.yaml`.

---

## Diagram generation

`scripts/generate_diagram.rb` does the following:

1. Reads `components.yaml`, `wires.yaml`, and `diagram_styles.yaml`
2. Places components according to the `LAYOUT` table in the script (x, y coordinates)
3. Draws orthogonal wires between the correct terminals
4. Colors wires by polarity:
   - **Red** (`#CC0000`) — positive (+)
   - **Blue** (`#1565C0`) — negative (−)
   - **Gray** (`#888888`) — AC and series connections between panels

Wires have 10 px stubs from the terminals and no arrowheads.

### Adding a new component to the diagram

1. Add the component in `data/components.yaml` with terminals
2. Add wires in `data/wires.yaml` (and a fuse in `fuses.yaml` if needed)
3. Add the component's `id` and `[x, y]` position to the `LAYOUT` hash in `scripts/generate_diagram.rb`
4. Run `ruby scripts/generate_diagram.rb`

Components without an entry in `LAYOUT` are not shown in the diagram (but can still be referenced in wires).

---

## Tips

- **IDs:** Use short, stable IDs — they are the key linking all files
- **Validation:** Check that all `from_id`, `to_id`, `fuse_id`, and `protects_wire_id` values point to existing entries
- **Layout:** Fine-tune placement either in `LAYOUT` in the Ruby script (reproducible) or manually in draw.io (save a copy before regenerating)
- **Colors:** Change `diagram_styles.yaml` and regenerate — no code changes needed
