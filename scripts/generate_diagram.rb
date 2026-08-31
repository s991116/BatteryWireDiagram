#!/usr/bin/env ruby
# frozen_string_literal: true

# Generates diagram.drawio from data/components.yaml and data/wires.yaml
# Regenerate: ruby scripts/generate_diagram.rb

require "yaml"

ROOT = File.expand_path("..", __dir__)
COMPONENTS = YAML.load_file(File.join(ROOT, "data/components.yaml"))["components"]
WIRES = YAML.load_file(File.join(ROOT, "data/wires.yaml"))["wires"]
STYLES = YAML.load_file(File.join(ROOT, "data/diagram_styles.yaml"))
COMPONENTS_BY_ID = COMPONENTS.to_h { |c| [c["id"], c] }

LAYOUT = {
  "PV-A1" => [40, 40], "PV-A2" => [230, 40], "SW-PV-A" => [165, 130], "MPPT-SOL-A" => [120, 220],
  "PV-B1" => [420, 40], "PV-B2" => [610, 40], "SW-PV-B" => [545, 130], "MPPT-SOL-B" => [500, 220],
  "SHORE-IN" => [820, 40], "CHG-AC" => [820, 130],
  "BUS-MAIN" => [280, 320], "BAT-HOUSE-1" => [120, 400], "BAT-HOUSE-2" => [320, 400],
  "SHUNT-HOUSE" => [220, 500], "BUS-NEG" => [280, 600],
  "BAT-START" => [40, 400], "SW-START" => [85, 500], "LOAD-ENGINE" => [40, 620],
  "SW-HOUSE-LOAD" => [530, 300], "LOAD-PANEL" => [680, 300],
  "SW-HOUSE-SURV" => [530, 400], "BUS-SURV" => [680, 400],
  "LOAD-BILGE" => [860, 380], "LOAD-SERVER" => [860, 440], "LOAD-ROUTER" => [860, 500]
}.freeze

def xml_escape(text)
  text.to_s
      .gsub("&", "&amp;")
      .gsub("<", "&lt;")
      .gsub(">", "&gt;")
      .gsub('"', "&quot;")
end

def terminal_def(component, terminal_id)
  component.fetch("terminals").find { |t| t["id"] == terminal_id }
end

def box_size(comp)
  sizes = STYLES["box_sizes"]
  key = comp["type"] == "switch" ? "switch" : comp["type"]
  spec = sizes[key] || sizes["default"]
  [spec["width"], spec["height"]]
end

def fill_color(comp)
  return comp["fill_color"] if comp["fill_color"]

  colors = STYLES["fill_colors"]
  case comp["type"]
  when "charger"
    charger_colors = colors["charger"] || {}
    charger_colors[comp["charger_type"]] || charger_colors["default"] || colors["default"]
  else
    colors[comp["type"]] || colors["default"]
  end
end

def component_style(comp)
  fill = fill_color(comp)
  "rounded=1;whiteSpace=wrap;html=1;fillColor=#{fill};strokeColor=#333333;strokeWidth=2;fontSize=12;"
end

def wire_stroke(wire)
  from = COMPONENTS_BY_ID[wire["from_id"]]
  to = COMPONENTS_BY_ID[wire["to_id"]]
  from_term = terminal_def(from, wire["from_terminal"])
  to_term = terminal_def(to, wire["to_terminal"])

  return "#888888" if wire["voltage_domain"] == "230VAC"
  return "#888888" if from["type"] == "pv" && to["type"] == "pv"

  polarities = [from_term&.dig("polarity"), to_term&.dig("polarity")].compact
  return "#CC0000" if polarities.include?("positive")
  return "#1565C0" if polarities.include?("negative")

  "#888888"
end

def fraction(index, total, align)
  if total == 1
    case align
    when "left" then 0.25
    when "right" then 0.75
    else 0.5
    end
  else
    (index + 1) / (total + 1.0)
  end
end

STUB_PX = 10

def anchor(term, index, total)
  side = term["side"]
  align = term["align"] || "center"
  f = fraction(index, total, align)

  case side
  when "left"  then [0, f]
  when "right" then [1, f]
  when "top"   then [f, 0]
  when "bottom" then [f, 1]
  else [0.5, 0.5]
  end
end

def stub_offset(side)
  case side
  when "left"   then { dx: -STUB_PX, dy: 0 }
  when "right"  then { dx: STUB_PX, dy: 0 }
  when "top"    then { dx: 0, dy: -STUB_PX }
  when "bottom" then { dx: 0, dy: STUB_PX }
  else { dx: 0, dy: 0 }
  end
end

port_usage = Hash.new(0)

WIRES.each do |wire|
  %w[from to].each do |direction|
    comp_id = wire["#{direction}_id"]
    terminal_id = wire["#{direction}_terminal"]
    port_usage[[comp_id, terminal_id]] += 1
  end
end

terminal_totals = Hash.new(0)
COMPONENTS.each do |comp|
  comp["terminals"].each do |term|
    key = [comp["id"], term["id"]]
    terminal_totals[key] = port_usage[key]
  end
end

terminal_counters = Hash.new(0)
endpoint_anchor = {}

WIRES.each do |wire|
  %w[from to].each do |direction|
    comp_id = wire["#{direction}_id"]
    terminal_id = wire["#{direction}_terminal"]
    key = [comp_id, terminal_id]
    index = terminal_counters[key]
    terminal_counters[key] += 1
    total = terminal_totals[key]
    comp = COMPONENTS_BY_ID[comp_id]
    term = terminal_def(comp, terminal_id)
    ax, ay = anchor(term, index, total)
    endpoint_anchor["#{wire["id"]}:#{direction}"] = { x: ax, y: ay, side: term["side"] }
  end
end

cell_id = 2
comp_to_cell = {}
cells = []

COMPONENTS.each do |comp|
  id = comp["id"]
  next unless LAYOUT.key?(id)

  x, y = LAYOUT[id]
  w, h = box_size(comp)
  cid = cell_id
  comp_to_cell[id] = cid
  cell_id += 1

  cells << <<~XML.strip
    <mxCell id="#{cid}" value="#{xml_escape(comp["name"])}" style="#{component_style(comp)}" vertex="1" parent="1">
      <mxGeometry x="#{x}" y="#{y}" width="#{w}" height="#{h}" as="geometry"/>
    </mxCell>
  XML
end

WIRES.each do |wire|
  source = comp_to_cell[wire["from_id"]]
  target = comp_to_cell[wire["to_id"]]
  next unless source && target

  from_a = endpoint_anchor["#{wire["id"]}:from"]
  to_a = endpoint_anchor["#{wire["id"]}:to"]
  from_stub = stub_offset(from_a[:side])
  to_stub = stub_offset(to_a[:side])
  color = wire_stroke(wire)
  eid = cell_id
  cell_id += 1

  style = [
    "edgeStyle=orthogonalEdgeStyle",
    "rounded=0",
    "orthogonalLoop=1",
    "jettySize=auto",
    "html=1",
    "strokeColor=#{color}",
    "strokeWidth=3",
    "endArrow=none",
    "startArrow=none",
    "exitX=#{from_a[:x]}",
    "exitY=#{from_a[:y]}",
    "exitDx=#{from_stub[:dx]}",
    "exitDy=#{from_stub[:dy]}",
    "entryX=#{to_a[:x]}",
    "entryY=#{to_a[:y]}",
    "entryDx=#{to_stub[:dx]}",
    "entryDy=#{to_stub[:dy]}"
  ].join(";")

  cells << <<~XML.strip
    <mxCell id="#{eid}" value="" style="#{style};" edge="1" parent="1" source="#{source}" target="#{target}">
      <mxGeometry relative="1" as="geometry"/>
    </mxCell>
  XML
end

drawio = <<~XML
  <?xml version="1.0" encoding="UTF-8"?>
  <mxfile host="app.diagrams.net" modified="#{Time.now.utc.strftime("%Y-%m-%dT%H:%M:%S.000Z")}" agent="BatteryWireDiagram" version="22.1.0" type="device">
    <diagram name="Boat electrical" id="boat-electrical">
      <mxGraphModel dx="1200" dy="800" grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="0" fold="1" page="1" pageScale="1" pageWidth="1200" pageHeight="900" math="0" shadow="0">
        <root>
          <mxCell id="0"/>
          <mxCell id="1" parent="0"/>
          #{cells.join("\n          ")}
        </root>
      </mxGraphModel>
    </diagram>
  </mxfile>
XML

output_path = File.join(ROOT, "diagram.drawio")
File.write(output_path, drawio)
puts "Generated #{output_path} (#{comp_to_cell.size} components, #{WIRES.size} wires)"
